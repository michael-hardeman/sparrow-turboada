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
declare void @llvm.stackrestore.p0 (ptr)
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
; ---- Exception occurrences: the message of the current one, the
;      unhandled report's layout, and Ada.Exceptions over the copies
;      an Exception_Occurrence holds ----
@__exception_message = linkonce_odr thread_local(initialexec) global [201 x i8] zeroinitializer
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

define linkonce_odr void @__ada_pend_text(ptr %text, i64 %length) nounwind {
entry:
  %empty = icmp slt i64 %length, 1
  br i1 %empty, label %none, label %some
none:
  store ptr null, ptr @__pending_detail
  ret void
some:
  %long = icmp sgt i64 %length, 200
  %kept = select i1 %long, i64 200, i64 %length
  call void @llvm.memmove.p0.p0.i64(ptr @__exception_message, ptr %text, i64 %kept, i1 false)
  %end = getelementptr i8, ptr @__exception_message, i64 %kept
  store i8 0, ptr %end
  store ptr @__exception_message, ptr @__pending_detail
  ret void
}

define linkonce_odr void @__ada_pend_message({ptr, ptr} %message) nounwind {
entry:
  %data = extractvalue {ptr, ptr} %message, 0
  %message_bptr = extractvalue {ptr, ptr} %message, 1
  %low_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 0
  %low = load i32, ptr %low_gep
  %high_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 1
  %high = load i32, ptr %high_gep
  %low64 = sext i32 %low to i64
  %high64 = sext i32 %high to i64
  %span = sub i64 %high64, %low64
  %length = add i64 %span, 1
  call void @__ada_pend_text(ptr %data, i64 %length)
  ret void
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



; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr}, i8)
declare void @sparrow__base64__decode_s4034653504({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
@sparrow__encoding__empty = external global ptr
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_bytes_s2392387959({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__from_unicode_s3598436260({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__encode_latin_1_s2709313561({ptr, ptr})
declare void @sparrow__encoding__decode_latin_1_s4118059809({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
declare void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr}, {ptr, ptr})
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
; FUNCTION Preferred
  ; [sparrow-crypto-passwords.ads:21:4]
; ============================================================
define i8 @sparrow__crypto__passwords__preferred_s2239471012() inlinehint {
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
  ; [sparrow-crypto-passwords.ads:21:44]
  ; RETURN from Preferred
  ; [sparrow-crypto-passwords.ads:21:44]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = call i8 @sparrow__crypto__key_derivation__argon2_available_s2215151940()
  %t6 = icmp ne i8 %t5, 0
  br i1 %t6, label %L4, label %L5  ; IF expression condition
L4:
  br label %L6
L6:
  br label %L3
L5:
  br label %L7
L7:
  br label %L3
L3:
  %t9 = phi i8 [ 0, %L6 ], [ 1, %L7 ]
  ret i8 %t9
}

  ; [sparrow-crypto-passwords.ads:29:4]
  ; CONST Default_Cost : ptr
@sparrow__crypto__passwords__default_cost = global [12 x i8] zeroinitializer, align 8
  ; [sparrow-crypto-passwords.ads:41:4]
  ; CONST Default_Fallback : ptr
@sparrow__crypto__passwords__default_fallback = global [12 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Memory_Of
  ; [sparrow-crypto-passwords.ads:44:4]
; ============================================================
define i64 @sparrow__crypto__passwords__memory_of_s4247392432(ptr nonnull readonly dereferenceable(12) %p0) inlinehint {
entry:
  %using_s11934 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-passwords.ads:45:50]
  ; RETURN from Memory_Of
  ; apply Long (type conversion)
  %t6 = getelementptr i8, ptr %using_s11934, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Block_Size
  ; bound check omitted: the operands confine the value to Long
  %t8 = sext i32 %t7 to i64
  %t9 = add i32 0, 2
  %t11 = getelementptr i8, ptr %using_s11934, i64 0  ; field
  %t12 = load i32, ptr %t11  ; .Log_N
  %t14 = sext i32 %t9 to i64
  %t15 = sext i32 %t12 to i64
  %t16 = icmp slt i64 %t15, 0
  br i1 %t16, label %L11, label %L10, !prof !0
L11:
  br label %L12
L12:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; negative exponent
  unreachable
L10:
  %t18 = icmp sgt i64 %t15, 62
  br i1 %t18, label %L13, label %L14, !prof !0
L13:
  br label %L12  ; exponentiation overflow
L14:
  %t19 = icmp ult i64 %t15, 64
  %t20 = shl i64 1, %t15  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t23 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t8, i64 %t21)
  %t24 = extractvalue {i64, i1} %t23, 0
  %t25 = extractvalue {i64, i1} %t23, 1
  br i1 %t25, label %L15, label %L16, !prof !0
L15:
  br label %L12  ; arithmetic overflow
L16:
  %t26 = add i32 0, 8
  %t28 = sext i32 %t26 to i64
  %t27 = sdiv i64 %t24, %t28
  ret i64 %t27
}

  ; [sparrow-crypto-passwords.ads:48:4]
  ; CONST Max_Memory : i32
@sparrow__crypto__passwords__max_memory = linkonce_odr constant i32 1048576
  ; [sparrow-crypto-passwords.ads:50:4]
  ; CONST Max_Password_Length : i32
  ; [sparrow-crypto-passwords.ads:51:4]
  ; CONST Max_Hash_Length : i32
  ; [sparrow-crypto-passwords.adb:7:4]
  ; CONST Hash_Bytes : i32
  ; [sparrow-crypto-passwords.adb:12:4]
  ; CONST Argon2_Prefix : {ptr, ptr}
@sparrow__crypto__passwords__argon2_prefix.data = linkonce_odr constant [17 x i8] c"$argon2id$v=19$m="
@sparrow__crypto__passwords__argon2_prefix.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 17 }
@sparrow__crypto__passwords__argon2_prefix = linkonce_odr constant {ptr, ptr} { ptr @sparrow__crypto__passwords__argon2_prefix.data, ptr @sparrow__crypto__passwords__argon2_prefix.bounds }
  ; [sparrow-crypto-passwords.adb:13:4]
  ; CONST Argon2_Separator : {ptr, ptr}
@sparrow__crypto__passwords__argon2_separator.data = linkonce_odr constant [3 x i8] c",t="
@sparrow__crypto__passwords__argon2_separator.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 3 }
@sparrow__crypto__passwords__argon2_separator = linkonce_odr constant {ptr, ptr} { ptr @sparrow__crypto__passwords__argon2_separator.data, ptr @sparrow__crypto__passwords__argon2_separator.bounds }
  ; [sparrow-crypto-passwords.adb:14:4]
  ; CONST Scrypt_Prefix : {ptr, ptr}
@sparrow__crypto__passwords__scrypt_prefix.data = linkonce_odr constant [11 x i8] c"$scrypt$ln="
@sparrow__crypto__passwords__scrypt_prefix.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 11 }
@sparrow__crypto__passwords__scrypt_prefix = linkonce_odr constant {ptr, ptr} { ptr @sparrow__crypto__passwords__scrypt_prefix.data, ptr @sparrow__crypto__passwords__scrypt_prefix.bounds }
  ; [sparrow-crypto-passwords.adb:15:4]
  ; CONST Scrypt_Separator : {ptr, ptr}
@sparrow__crypto__passwords__scrypt_separator.data = linkonce_odr constant [3 x i8] c",r="
@sparrow__crypto__passwords__scrypt_separator.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 3 }
@sparrow__crypto__passwords__scrypt_separator = linkonce_odr constant {ptr, ptr} { ptr @sparrow__crypto__passwords__scrypt_separator.data, ptr @sparrow__crypto__passwords__scrypt_separator.bounds }
  ; [sparrow-crypto-passwords.adb:16:4]
  ; CONST Lanes_Separator : {ptr, ptr}
@sparrow__crypto__passwords__lanes_separator.data = linkonce_odr constant [3 x i8] c",p="
@sparrow__crypto__passwords__lanes_separator.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 3 }
@sparrow__crypto__passwords__lanes_separator = linkonce_odr constant {ptr, ptr} { ptr @sparrow__crypto__passwords__lanes_separator.data, ptr @sparrow__crypto__passwords__lanes_separator.bounds }
  ; [sparrow-crypto-passwords.adb:17:4]
  ; CONST Salt_Separator : {ptr, ptr}
@sparrow__crypto__passwords__salt_separator.data = linkonce_odr constant [1 x i8] c"$"
@sparrow__crypto__passwords__salt_separator.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 1 }
@sparrow__crypto__passwords__salt_separator = linkonce_odr constant {ptr, ptr} { ptr @sparrow__crypto__passwords__salt_separator.data, ptr @sparrow__crypto__passwords__salt_separator.bounds }

; ============================================================
; FUNCTION Prefix_Of
  ; [sparrow-crypto-passwords.adb:19:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__passwords__prefix_of_s3432012194(i8 %p0) inlinehint {
entry:
  %kind_s11951 = alloca i8
  store i8 %p0, ptr %kind_s11951
  ; [sparrow-crypto-passwords.adb:20:7]
  ; RETURN from Prefix_Of
  ; [sparrow-crypto-passwords.adb:20:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %kind_s11951, !range !7
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L20 [ i8 0, label %L21 i8 1, label %L22 ]
  ; -- CASE expression alternatives
L21:
  %t6 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__argon2_prefix
  br label %L23
L23:
  br label %L19
L22:
  %t7 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__scrypt_prefix
  br label %L24
L24:
  br label %L19
L20:
  br label %L25
L25:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; case expression: no alternative covers the selecting expression
  unreachable
L19:
  %t9 = phi {ptr, ptr} [ %t6, %L23 ], [ %t7, %L24 ]
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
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
  %t22 = mul i64 %t21, 1
  %a.block.bytes = add i64 %t22, 8  ; bounds and elements together
  %a.bounds.24 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.25 = getelementptr i8, ptr %a.bounds.24, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.24, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.25, ptr %a.data, i64 %t22, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.24, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Separators_Of
  ; [sparrow-crypto-passwords.adb:22:4]
; ============================================================
define i384 @sparrow__crypto__passwords__separators_of_s2973329932(i8 %p0) inlinehint {
entry:
  %kind_s11953 = alloca i8
  %t6 = alloca [3 x {ptr, ptr}]  ; array aggregate
  %t16 = alloca [3 x {ptr, ptr}]  ; array aggregate
  store i8 %p0, ptr %kind_s11953
  ; [sparrow-crypto-passwords.adb:23:7]
  ; RETURN from Separators_Of
  ; [sparrow-crypto-passwords.adb:23:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %kind_s11953, !range !7
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L29 [ i8 0, label %L30 i8 1, label %L31 ]
  ; -- CASE expression alternatives
L30:
  %t8 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__argon2_separator
  %t9 = getelementptr {ptr, ptr}, ptr %t6, i32 0
  store {ptr, ptr} %t8, ptr %t9
  %t11 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__lanes_separator
  %t12 = getelementptr {ptr, ptr}, ptr %t6, i32 1
  store {ptr, ptr} %t11, ptr %t12
  %t14 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__salt_separator
  %t15 = getelementptr {ptr, ptr}, ptr %t6, i32 2
  store {ptr, ptr} %t14, ptr %t15
  br label %L32
L32:
  br label %L28
L31:
  %t18 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__scrypt_separator
  %t19 = getelementptr {ptr, ptr}, ptr %t16, i32 0
  store {ptr, ptr} %t18, ptr %t19
  %t21 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__lanes_separator
  %t22 = getelementptr {ptr, ptr}, ptr %t16, i32 1
  store {ptr, ptr} %t21, ptr %t22
  %t24 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__salt_separator
  %t25 = getelementptr {ptr, ptr}, ptr %t16, i32 2
  store {ptr, ptr} %t24, ptr %t25
  br label %L33
L33:
  br label %L28
L29:
  br label %L34
L34:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; case expression: no alternative covers the selecting expression
  unreachable
L28:
  %t27 = phi ptr [ %t6, %L32 ], [ %t16, %L33 ]
  %t30 = sext i32 1 to i64
  %t31 = sext i32 3 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t38 = sext i32 1 to i64
  %t39 = sext i32 3 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = sext i32 1 to i64
  %t45 = sext i32 3 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = sext i32 1 to i64
  %t51 = sext i32 3 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = icmp ne i64 %t49, 0
  %t57 = icmp ne i64 %t35, 0
  %t58 = or i1 %t56, %t57
  %t59 = icmp ne i64 %t43, %t55
  %t60 = and i1 %t59, %t58
  br i1 %t60, label %L35, label %L36, !prof !0
L35:
  br label %L34  ; length check failed
L36:
  %t61 = load i384, ptr %t27, align 1  ; the result travels in registers
  ret i384 %t61
}


; ============================================================
; FUNCTION Unpadded
  ; [sparrow-crypto-passwords.adb:28:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__passwords__unpadded_s2511072277({ptr, ptr} %p0) {
entry:
  %data_s11955 = alloca {ptr, ptr}
  %text_s11956 = alloca {ptr, ptr}
  %last_s11957 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L38, label %L37, !prof !1  ; stack extent probe
L37:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L38
L38:
  store {ptr, ptr} %p0, ptr %data_s11955
  ; [sparrow-crypto-passwords.adb:29:7]
  ; CONST Text : {ptr, ptr}
  ; apply Encode (function)
  %t5 = load {ptr, ptr}, ptr %data_s11955
  %t7 = call {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %t5, i8 0)
  store {ptr, ptr} %t7, ptr %text_s11956  ; the object IS the result
  ; [sparrow-crypto-passwords.adb:30:7]
  ; VAR Last : i32
  %t9 = load {ptr, ptr}, ptr %text_s11956
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s11957
  ; [sparrow-crypto-passwords.adb:32:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L39
  ; -- loop header (L39)
L39:
  ; -- WHILE condition
  %t14 = load i32, ptr %last_s11957, !range !8
  %t16 = load {ptr, ptr}, ptr %text_s11956
  %a.bounds.17 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t20 = icmp sge i32 %t14, %a1.first
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check44
Landthen_check44:
  br i1 %t22, label %Landthen_right42, label %Landthen_done43
Landthen_right42:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %text_s11956
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = load i32, ptr %last_s11957, !range !8
  %a.last = sext i32 %t30 to i64
  %t32 = sext i32 %a1.first.27 to i64
  %t33 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t32  ; index - first
  %t35 = sub i64 %t33, %t32
  %t36 = add i64 %t35, 1
  %t37 = icmp slt i64 %t36, 1
  %index.room = select i1 %t37, i64 0, i64 %t36  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L45, label %L46, !prof !0
L45:
  br label %L47
L47:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; index check failed
  unreachable
L46:
  %t41 = sext i32 %t30 to i64
  %t42 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t41, %t42  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t46 = add i8 0, 61
  %t47 = icmp eq i8 %a.elt, %t46
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge48
Landthen_merge48:
  br label %Landthen_done43
Landthen_done43:
  %t50 = phi i1 [ false, %Landthen_check44 ], [ %t49, %Landthen_merge48 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L40, label %L41  ; WHILE cond -> body/exit
  ; -- loop body (L40)
L40:
  ; [sparrow-crypto-passwords.adb:33:10]
  ; ASSIGN Last :=
  %t53 = load i32, ptr %last_s11957, !range !8
  %t54 = add i32 0, 1
  %t56 = sub nsw i32 %t53, %t54  ; wrapping here is erroneous or impossible
  %t60 = icmp sge i32 %t56, 0
  %t61 = icmp sle i32 %t56, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L50, label %L49, !prof !1
L49:
  br label %L47  ; bound check
L50:
  store i32 %t56, ptr %last_s11957  ; assignment
  ; -- back to loop header
  br label %L39
  ; -- END LOOP (L41)
L41:
  ; [sparrow-crypto-passwords.adb:35:7]
  ; RETURN from Unpadded
  ; apply Text (symbol)
  %t63 = load {ptr, ptr}, ptr %text_s11956
  %a.data.64 = extractvalue {ptr, ptr} %t63, 0
  %a.bounds.65 = extractvalue {ptr, ptr} %t63, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t71 = load {ptr, ptr}, ptr %text_s11956
  %a.bounds.72 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %t75 = load i32, ptr %last_s11957, !range !8
  %t76 = icmp slt i32 %a1.first.74, %a1.first.67
  %t77 = icmp sgt i32 %a1.first.74, %a1.last.69
  %t78 = or i1 %t76, %t77
  %t79 = icmp slt i32 %t75, %a1.first.67
  %t80 = or i1 %t78, %t79
  %t81 = icmp sgt i32 %t75, %a1.last.69
  %t82 = or i1 %t80, %t81
  %t83 = icmp sle i32 %a1.first.74, %t75
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L51, label %L52, !prof !0
L51:
  br label %L47  ; slice bound outside array
L52:
  %t85 = sub i32 %a1.first.74, %a1.first.67
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.64, i32 %t85  ; &A (slice'FIRST)
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.74, ptr %a1.first.addr.88
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t75, ptr %a1.last.addr.89
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.92 = extractvalue {ptr, ptr} %fat, 0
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
  %t104 = mul i64 %t103, 1
  %a.block.bytes = add i64 %t104, 8  ; bounds and elements together
  %a.bounds.106 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.107 = getelementptr i8, ptr %a.bounds.106, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.106, ptr %a.bounds.93, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.107, ptr %a.data.92, i64 %t104, i1 false)
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %a.data.107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr %a.bounds.106, 1
  ret {ptr, ptr} %fat.109
}


; ============================================================
; FUNCTION Image
  ; [sparrow-crypto-passwords.adb:38:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %p0) inlinehint {
entry:
  %value_s11959 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L54, label %L53, !prof !1  ; stack extent probe
L53:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L54
L54:
  store i32 %p0, ptr %value_s11959
  ; [sparrow-crypto-passwords.adb:38:76]
  ; RETURN from Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %value_s11959, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  %t7 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t6)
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
; FUNCTION Derive
  ; [sparrow-crypto-passwords.adb:40:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__passwords__derive_s3398183452(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3, ptr nonnull readonly nocapture dereferenceable(12) %p4, ptr nonnull readonly nocapture dereferenceable(12) %p5) {
entry:
  %kind_s11961 = alloca i8
  %password_s11962 = alloca {ptr, ptr}
  %salt_s11963 = alloca {ptr, ptr}
  %length_s11964 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L56, label %L55, !prof !1  ; stack extent probe
L55:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L56
L56:
  store i8 %p0, ptr %kind_s11961
  store {ptr, ptr} %p1, ptr %password_s11962
  store {ptr, ptr} %p2, ptr %salt_s11963
  store i32 %p3, ptr %length_s11964
  %using_s11965 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %fallback_s11966 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  ; [sparrow-crypto-passwords.adb:43:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t5 = load i8, ptr %kind_s11961, !range !7
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L57 [ i8 0, label %L58 i8 1, label %L59 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L58)
L58:
  ; [sparrow-crypto-passwords.adb:45:13]
  ; IF statement
  ; -- evaluate condition
  %t6 = call i8 @sparrow__crypto__key_derivation__argon2_available_s2215151940()
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L61, label %L62  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L61:
  ; [sparrow-crypto-passwords.adb:46:16]
  ; RAISE sparrow__crypto__crypto_error
  %t11 = getelementptr [70 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t14 = getelementptr [43 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.15 = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat.16 = insertvalue {ptr, ptr} %fat.data.15, ptr @.bnd2, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.23 = extractvalue {ptr, ptr} %fat.16, 1
  %a1.first.addr.24 = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first.25 = load i32, ptr %a1.first.addr.24
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %a.data.28 = extractvalue {ptr, ptr} %fat.16, 0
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
  %t42 = icmp eq i64 %t34, 0
  %t43 = select i1 %t42, i32 %a1.first.25, i32 %a1.first  ; result low (null-left → right's low)
  %t44 = sext i32 %t43 to i64
  %t45 = add i64 %t44, %t41
  %t46 = sub i64 %t45, 1  ; low + total_len - 1
  %t47 = sext i32 %a1.last.27 to i64
  %t48 = select i1 %t42, i64 %t47, i64 %t46  ; result high (null-left → right's high)
  %t49 = icmp ne i64 %t41, 0
  %t51 = sext i32 2147483647 to i64
  %t52 = icmp sgt i64 %t48, %t51
  %t53 = and i1 %t52, %t49  ; upper-bound check (non-null result)
  br i1 %t53, label %L63, label %L64, !prof !0
L63:
  br label %L65
L65:
  %t54 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t54)  ; catenation result upper bound exceeds index subtype
  unreachable
L64:
  %a.block.bytes = add i64 %t41, 8  ; bounds and elements together
  %a.bounds.56 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.57 = getelementptr i8, ptr %a.bounds.56, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.57, ptr %a.data, i64 %t34, i1 false)
  %t58 = getelementptr i8, ptr %a.data.57, i64 %t34
  call void @llvm.memcpy.p0.p0.i64(ptr %t58, ptr %a.data.28, i64 %t40, i1 false)
  %t59 = trunc i64 %t48 to i32
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  store i32 %t43, ptr %a1.first.addr.60
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  store i32 %t59, ptr %a1.last.addr.61
  %fat.data.62 = insertvalue {ptr, ptr} undef, ptr %a.data.57, 0
  %fat.63 = insertvalue {ptr, ptr} %fat.data.62, ptr %a.bounds.56, 1
  call void @__ada_pend_message({ptr, ptr} %fat.63)
  %t64 = ptrtoint ptr @__exc.sparrow__crypto__crypto_error to i64
  call void @__ada_raise(i64 %t64)  ; raise statement
  unreachable
L62:
  br label %L60
  ; -- END IF
L60:
  ; [sparrow-crypto-passwords.adb:49:13]
  ; RETURN from Derive
  ; apply Argon2id (function)
  %t65 = load {ptr, ptr}, ptr %password_s11962
  %t66 = load {ptr, ptr}, ptr %salt_s11963
  %t67 = load i32, ptr %length_s11964, !range !9
  %t69 = getelementptr i8, ptr %using_s11965, i64 0  ; field
  %t70 = load i32, ptr %t69  ; .Memory
  %t72 = getelementptr i8, ptr %using_s11965, i64 4  ; field
  %t73 = load i32, ptr %t72  ; .Iterations
  %t75 = getelementptr i8, ptr %using_s11965, i64 8  ; field
  %t76 = load i32, ptr %t75  ; .Lanes
  %t77 = call {ptr, ptr} @sparrow__crypto__key_derivation__argon2id_s2251599003({ptr, ptr} %t65, {ptr, ptr} %t66, i32 %t67, i32 %t70, i32 %t73, i32 %t76)
  %a.data.78 = extractvalue {ptr, ptr} %t77, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %t77, 1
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
  %t90 = mul i64 %t89, 1
  %a.block.bytes.91 = add i64 %t90, 8  ; bounds and elements together
  %a.bounds.92 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.91)
  %a.data.93 = getelementptr i8, ptr %a.bounds.92, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.92, ptr %a.bounds.79, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.93, ptr %a.data.78, i64 %t90, i1 false)
  %fat.data.94 = insertvalue {ptr, ptr} undef, ptr %a.data.93, 0
  %fat.95 = insertvalue {ptr, ptr} %fat.data.94, ptr %a.bounds.92, 1
  ret {ptr, ptr} %fat.95
  ; -- alternative #2 body (L59)
L59:
  ; [sparrow-crypto-passwords.adb:51:13]
  ; RETURN from Derive
  ; apply Scrypt (function)
  %t96 = load {ptr, ptr}, ptr %password_s11962
  %t97 = load {ptr, ptr}, ptr %salt_s11963
  %t98 = load i32, ptr %length_s11964, !range !9
  %t100 = getelementptr i8, ptr %fallback_s11966, i64 0  ; field
  %t101 = load i32, ptr %t100  ; .Log_N
  %t103 = getelementptr i8, ptr %fallback_s11966, i64 4  ; field
  %t104 = load i32, ptr %t103  ; .Block_Size
  %t106 = getelementptr i8, ptr %fallback_s11966, i64 8  ; field
  %t107 = load i32, ptr %t106  ; .Parallelism
  %t108 = call {ptr, ptr} @sparrow__crypto__key_derivation__scrypt_s2251599003({ptr, ptr} %t96, {ptr, ptr} %t97, i32 %t98, i32 %t101, i32 %t104, i32 %t107)
  %a.data.109 = extractvalue {ptr, ptr} %t108, 0
  %a.bounds.110 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.110, i32 0
  %a1.first.112 = load i32, ptr %a1.first.addr.111
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  %a1.last.114 = load i32, ptr %a1.last.addr.113
  %t115 = sext i32 %a1.first.112 to i64
  %t116 = sext i32 %a1.last.114 to i64
  %t117 = sub i64 %t116, %t115
  %t118 = add i64 %t117, 1
  %t119 = icmp sgt i64 %t115, %t116
  %t120 = select i1 %t119, i64 0, i64 %t118
  %t121 = mul i64 %t120, 1
  %a.block.bytes.122 = add i64 %t121, 8  ; bounds and elements together
  %a.bounds.123 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.122)
  %a.data.124 = getelementptr i8, ptr %a.bounds.123, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.123, ptr %a.bounds.110, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.124, ptr %a.data.109, i64 %t121, i1 false)
  %fat.data.125 = insertvalue {ptr, ptr} undef, ptr %a.data.124, 0
  %fat.126 = insertvalue {ptr, ptr} %fat.data.125, ptr %a.bounds.123, 1
  ret {ptr, ptr} %fat.126
  ; -- END CASE (L57)
L57:
  br label %L66
L66:
  %t127 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t127)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Hash
  ; [sparrow-crypto-passwords.adb:56:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__passwords__hash_s3321507655({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(16) %p1, ptr nonnull readonly nocapture dereferenceable(12) %p2, ptr nonnull readonly nocapture dereferenceable(12) %p3, i8 %p4) {
entry:
  %password_s11967 = alloca {ptr, ptr}
  %kind_s11971 = alloca i8
  %parameters_s11972 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result_s11973 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L68, label %L67, !prof !1  ; stack extent probe
L67:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L68
L68:
  store {ptr, ptr} %p0, ptr %password_s11967
  %salt_s11968 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %using_s11969 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %fallback_s11970 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %kind_s11971
  ; [sparrow-crypto-passwords.adb:63:7]
  ; CONST Parameters : {ptr, ptr}
  ; [sparrow-crypto-passwords.adb:64:10]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %kind_s11971, !range !7
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L70 [ i8 0, label %L71 i8 1, label %L72 ]
  ; -- CASE expression alternatives
L71:
  ; apply Image (function)
  %t7 = getelementptr i8, ptr %using_s11969, i64 0  ; field
  %t8 = load i32, ptr %t7  ; .Memory
  %t9 = call {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %t8)
  %t10 = getelementptr [3 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  ; apply Image (function)
  %t14 = getelementptr i8, ptr %using_s11969, i64 4  ; field
  %t15 = load i32, ptr %t14  ; .Iterations
  %t16 = call {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %t15)
  %t17 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd4, 1
  ; apply Image (function)
  %t21 = getelementptr i8, ptr %using_s11969, i64 8  ; field
  %t22 = load i32, ptr %t21  ; .Lanes
  %t23 = call {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %t22)
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %a.data.41 = extractvalue {ptr, ptr} %t16, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %fat.19, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %a.data.47 = extractvalue {ptr, ptr} %fat.19, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %a.data.53 = extractvalue {ptr, ptr} %t23, 0
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = sext i32 %a1.first.32 to i64
  %t61 = sext i32 %a1.last.34 to i64
  %t62 = sub i64 %t61, %t60
  %t63 = add i64 %t62, 1
  %t64 = icmp sgt i64 %t60, %t61
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = add i64 %t59, %t65
  %t67 = sext i32 %a1.first.38 to i64
  %t68 = sext i32 %a1.last.40 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = add i64 %t66, %t72
  %t74 = sext i32 %a1.first.44 to i64
  %t75 = sext i32 %a1.last.46 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = add i64 %t73, %t79
  %t81 = sext i32 %a1.first.50 to i64
  %t82 = sext i32 %a1.last.52 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = add i64 %t80, %t86
  %t88 = icmp eq i64 %t59, 0
  %t89 = select i1 %t88, i32 %a1.first.32, i32 %a1.first  ; result low (null-left → right's low)
  %t90 = icmp eq i64 %t66, 0
  %t91 = select i1 %t90, i32 %a1.first.38, i32 %t89  ; result low (null-left → right's low)
  %t92 = icmp eq i64 %t73, 0
  %t93 = select i1 %t92, i32 %a1.first.44, i32 %t91  ; result low (null-left → right's low)
  %t94 = icmp eq i64 %t80, 0
  %t95 = select i1 %t94, i32 %a1.first.50, i32 %t93  ; result low (null-left → right's low)
  %t96 = sext i32 %t95 to i64
  %t97 = add i64 %t96, %t87
  %t98 = sub i64 %t97, 1  ; low + total_len - 1
  %t99 = sext i32 %a1.last.52 to i64
  %t100 = select i1 %t94, i64 %t99, i64 %t98  ; result high (null-left → right's high)
  %t101 = icmp ne i64 %t87, 0
  %t103 = sext i32 2147483647 to i64
  %t104 = icmp sgt i64 %t100, %t103
  %t105 = and i1 %t104, %t101  ; upper-bound check (non-null result)
  br i1 %t105, label %L73, label %L74, !prof !0
L73:
  br label %L75
L75:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t106)  ; catenation result upper bound exceeds index subtype
  unreachable
L74:
  %a.block.bytes = add i64 %t87, 8  ; bounds and elements together
  %a.bounds.108 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.109 = getelementptr i8, ptr %a.bounds.108, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.109, ptr %a.data, i64 %t59, i1 false)
  %t110 = getelementptr i8, ptr %a.data.109, i64 %t59
  call void @llvm.memcpy.p0.p0.i64(ptr %t110, ptr %a.data.35, i64 %t65, i1 false)
  %t111 = add i64 %t59, %t65  ; past operand 2
  %t112 = getelementptr i8, ptr %a.data.109, i64 %t111
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %a.data.41, i64 %t72, i1 false)
  %t113 = add i64 %t111, %t72  ; past operand 3
  %t114 = getelementptr i8, ptr %a.data.109, i64 %t113
  call void @llvm.memcpy.p0.p0.i64(ptr %t114, ptr %a.data.47, i64 %t79, i1 false)
  %t115 = add i64 %t113, %t79  ; past operand 4
  %t116 = getelementptr i8, ptr %a.data.109, i64 %t115
  call void @llvm.memcpy.p0.p0.i64(ptr %t116, ptr %a.data.53, i64 %t86, i1 false)
  %t117 = trunc i64 %t100 to i32
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  store i32 %t95, ptr %a1.first.addr.118
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  store i32 %t117, ptr %a1.last.addr.119
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %a.data.109, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %a.bounds.108, 1
  br label %L76
L76:
  br label %L69
L72:
  ; apply Image (function)
  %t123 = getelementptr i8, ptr %fallback_s11970, i64 0  ; field
  %t124 = load i32, ptr %t123  ; .Log_N
  %t125 = call {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %t124)
  %t126 = getelementptr [3 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd5, 1
  ; apply Image (function)
  %t130 = getelementptr i8, ptr %fallback_s11970, i64 4  ; field
  %t131 = load i32, ptr %t130  ; .Block_Size
  %t132 = call {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %t131)
  %t133 = getelementptr [3 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %t133, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr @.bnd6, 1
  ; apply Image (function)
  %t137 = getelementptr i8, ptr %fallback_s11970, i64 8  ; field
  %t138 = load i32, ptr %t137  ; .Parallelism
  %t139 = call {ptr, ptr} @sparrow__crypto__passwords__image_s4000210170(i32 %t138)
  %a.bounds.140 = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %a.data.145 = extractvalue {ptr, ptr} %t125, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %fat.128, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %a.data.151 = extractvalue {ptr, ptr} %fat.128, 0
  %a.bounds.152 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.152, i32 1
  %a1.last.156 = load i32, ptr %a1.last.addr.155
  %a.data.157 = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.158 = extractvalue {ptr, ptr} %fat.135, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %a.data.163 = extractvalue {ptr, ptr} %fat.135, 0
  %a.bounds.164 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.164, i32 0
  %a1.first.166 = load i32, ptr %a1.first.addr.165
  %a1.last.addr.167 = getelementptr inbounds i32, ptr %a.bounds.164, i32 1
  %a1.last.168 = load i32, ptr %a1.last.addr.167
  %a.data.169 = extractvalue {ptr, ptr} %t139, 0
  %t170 = sext i32 %a1.first.142 to i64
  %t171 = sext i32 %a1.last.144 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = sext i32 %a1.first.148 to i64
  %t177 = sext i32 %a1.last.150 to i64
  %t178 = sub i64 %t177, %t176
  %t179 = add i64 %t178, 1
  %t180 = icmp sgt i64 %t176, %t177
  %t181 = select i1 %t180, i64 0, i64 %t179
  %t182 = add i64 %t175, %t181
  %t183 = sext i32 %a1.first.154 to i64
  %t184 = sext i32 %a1.last.156 to i64
  %t185 = sub i64 %t184, %t183
  %t186 = add i64 %t185, 1
  %t187 = icmp sgt i64 %t183, %t184
  %t188 = select i1 %t187, i64 0, i64 %t186
  %t189 = add i64 %t182, %t188
  %t190 = sext i32 %a1.first.160 to i64
  %t191 = sext i32 %a1.last.162 to i64
  %t192 = sub i64 %t191, %t190
  %t193 = add i64 %t192, 1
  %t194 = icmp sgt i64 %t190, %t191
  %t195 = select i1 %t194, i64 0, i64 %t193
  %t196 = add i64 %t189, %t195
  %t197 = sext i32 %a1.first.166 to i64
  %t198 = sext i32 %a1.last.168 to i64
  %t199 = sub i64 %t198, %t197
  %t200 = add i64 %t199, 1
  %t201 = icmp sgt i64 %t197, %t198
  %t202 = select i1 %t201, i64 0, i64 %t200
  %t203 = add i64 %t196, %t202
  %t204 = icmp eq i64 %t175, 0
  %t205 = select i1 %t204, i32 %a1.first.148, i32 %a1.first.142  ; result low (null-left → right's low)
  %t206 = icmp eq i64 %t182, 0
  %t207 = select i1 %t206, i32 %a1.first.154, i32 %t205  ; result low (null-left → right's low)
  %t208 = icmp eq i64 %t189, 0
  %t209 = select i1 %t208, i32 %a1.first.160, i32 %t207  ; result low (null-left → right's low)
  %t210 = icmp eq i64 %t196, 0
  %t211 = select i1 %t210, i32 %a1.first.166, i32 %t209  ; result low (null-left → right's low)
  %t212 = sext i32 %t211 to i64
  %t213 = add i64 %t212, %t203
  %t214 = sub i64 %t213, 1  ; low + total_len - 1
  %t215 = sext i32 %a1.last.168 to i64
  %t216 = select i1 %t210, i64 %t215, i64 %t214  ; result high (null-left → right's high)
  %t217 = icmp ne i64 %t203, 0
  %t219 = sext i32 2147483647 to i64
  %t220 = icmp sgt i64 %t216, %t219
  %t221 = and i1 %t220, %t217  ; upper-bound check (non-null result)
  br i1 %t221, label %L77, label %L78, !prof !0
L77:
  br label %L75  ; catenation result upper bound exceeds index subtype
L78:
  %a.block.bytes.222 = add i64 %t203, 8  ; bounds and elements together
  %a.bounds.223 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.222)
  %a.data.224 = getelementptr i8, ptr %a.bounds.223, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.224, ptr %a.data.145, i64 %t175, i1 false)
  %t225 = getelementptr i8, ptr %a.data.224, i64 %t175
  call void @llvm.memcpy.p0.p0.i64(ptr %t225, ptr %a.data.151, i64 %t181, i1 false)
  %t226 = add i64 %t175, %t181  ; past operand 2
  %t227 = getelementptr i8, ptr %a.data.224, i64 %t226
  call void @llvm.memcpy.p0.p0.i64(ptr %t227, ptr %a.data.157, i64 %t188, i1 false)
  %t228 = add i64 %t226, %t188  ; past operand 3
  %t229 = getelementptr i8, ptr %a.data.224, i64 %t228
  call void @llvm.memcpy.p0.p0.i64(ptr %t229, ptr %a.data.163, i64 %t195, i1 false)
  %t230 = add i64 %t228, %t195  ; past operand 4
  %t231 = getelementptr i8, ptr %a.data.224, i64 %t230
  call void @llvm.memcpy.p0.p0.i64(ptr %t231, ptr %a.data.169, i64 %t202, i1 false)
  %t232 = trunc i64 %t216 to i32
  %a1.first.addr.233 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  store i32 %t211, ptr %a1.first.addr.233
  %a1.last.addr.234 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  store i32 %t232, ptr %a1.last.addr.234
  %fat.data.235 = insertvalue {ptr, ptr} undef, ptr %a.data.224, 0
  %fat.236 = insertvalue {ptr, ptr} %fat.data.235, ptr %a.bounds.223, 1
  br label %L79
L79:
  br label %L69
L70:
  br label %L75  ; case expression: no alternative covers the selecting expression
L69:
  %t237 = phi {ptr, ptr} [ %fat.121, %L76 ], [ %fat.236, %L79 ]
  %a.data.238 = extractvalue {ptr, ptr} %t237, 0
  %a.bounds.239 = extractvalue {ptr, ptr} %t237, 1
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
  %stack.now.250 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.251 = ptrtoint ptr %stack.now.250 to i64
  %frame.reaches = sub i64 %stack.now.addr.251, %t249  ; where this frame reaches
  %stack.floor.253 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.254 = icmp ugt i64 %frame.reaches, %stack.floor.253
  br i1 %stack.fits.254, label %L81, label %L80, !prof !1  ; stack extent probe
L80:
  call void @__ada_stack_check(i64 %t249)  ; storage exhaustion check
  br label %L81
L81:
  %t255 = alloca i8, i64 %t249, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t255)
  call void @llvm.memcpy.p0.p0.i64(ptr %t255, ptr %a.data.238, i64 %t249, i1 false)
  %a1.first.addr.257 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.241, ptr %a1.first.addr.257
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.243, ptr %a1.last.addr.258
  %fat.data.259 = insertvalue {ptr, ptr} undef, ptr %t255, 0
  %fat.260 = insertvalue {ptr, ptr} %fat.data.259, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.260, ptr %parameters_s11972
  ; [sparrow-crypto-passwords.adb:69:7]
  ; CONST Result : {ptr, ptr}
  ; apply Prefix_Of (function)
  %t261 = load i8, ptr %kind_s11971, !range !7
  %t262 = call {ptr, ptr} @sparrow__crypto__passwords__prefix_of_s3432012194(i8 %t261)
  %t263 = load {ptr, ptr}, ptr %parameters_s11972
  %t264 = getelementptr [1 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.265 = insertvalue {ptr, ptr} undef, ptr %t264, 0
  %fat.266 = insertvalue {ptr, ptr} %fat.data.265, ptr @.bnd7, 1
  ; apply Unpadded (function)
  %fat.data.268 = insertvalue {ptr, ptr} undef, ptr %salt_s11968, 0
  %fat.269 = insertvalue {ptr, ptr} %fat.data.268, ptr @.bnd8, 1
  %t270 = call {ptr, ptr} @sparrow__crypto__passwords__unpadded_s2511072277({ptr, ptr} %fat.269)
  %t271 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.272 = insertvalue {ptr, ptr} undef, ptr %t271, 0
  %fat.273 = insertvalue {ptr, ptr} %fat.data.272, ptr @.bnd9, 1
  ; apply Unpadded (function)
  ; apply Derive (function)
  %t274 = load i8, ptr %kind_s11971, !range !7
  %t275 = load {ptr, ptr}, ptr %password_s11967
  %fat.data.277 = insertvalue {ptr, ptr} undef, ptr %salt_s11968, 0
  %fat.278 = insertvalue {ptr, ptr} %fat.data.277, ptr @.bnd10, 1
  %t282 = icmp sge i32 32, 1
  %t283 = icmp sle i32 32, 2147483647
  %t284 = and i1 %t282, %t283
  br i1 %t284, label %L83, label %L82, !prof !1
L82:
  br label %L75  ; bound check
L83:
  %t287 = call {ptr, ptr} @sparrow__crypto__passwords__derive_s3398183452(i8 %t274, {ptr, ptr} %t275, {ptr, ptr} %fat.278, i32 32, ptr %using_s11969, ptr %fallback_s11970)
  %t288 = call {ptr, ptr} @sparrow__crypto__passwords__unpadded_s2511072277({ptr, ptr} %t287)
  %a.bounds.289 = extractvalue {ptr, ptr} %t262, 1
  %a1.first.addr.290 = getelementptr inbounds i32, ptr %a.bounds.289, i32 0
  %a1.first.291 = load i32, ptr %a1.first.addr.290
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.289, i32 1
  %a1.last.293 = load i32, ptr %a1.last.addr.292
  %a.data.294 = extractvalue {ptr, ptr} %t262, 0
  %a.bounds.295 = extractvalue {ptr, ptr} %t263, 1
  %a1.first.addr.296 = getelementptr inbounds i32, ptr %a.bounds.295, i32 0
  %a1.first.297 = load i32, ptr %a1.first.addr.296
  %a1.last.addr.298 = getelementptr inbounds i32, ptr %a.bounds.295, i32 1
  %a1.last.299 = load i32, ptr %a1.last.addr.298
  %a.data.300 = extractvalue {ptr, ptr} %t263, 0
  %a.bounds.301 = extractvalue {ptr, ptr} %fat.266, 1
  %a1.first.addr.302 = getelementptr inbounds i32, ptr %a.bounds.301, i32 0
  %a1.first.303 = load i32, ptr %a1.first.addr.302
  %a1.last.addr.304 = getelementptr inbounds i32, ptr %a.bounds.301, i32 1
  %a1.last.305 = load i32, ptr %a1.last.addr.304
  %a.data.306 = extractvalue {ptr, ptr} %fat.266, 0
  %a.bounds.307 = extractvalue {ptr, ptr} %t270, 1
  %a1.first.addr.308 = getelementptr inbounds i32, ptr %a.bounds.307, i32 0
  %a1.first.309 = load i32, ptr %a1.first.addr.308
  %a1.last.addr.310 = getelementptr inbounds i32, ptr %a.bounds.307, i32 1
  %a1.last.311 = load i32, ptr %a1.last.addr.310
  %a.data.312 = extractvalue {ptr, ptr} %t270, 0
  %a.bounds.313 = extractvalue {ptr, ptr} %fat.273, 1
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %a.bounds.313, i32 0
  %a1.first.315 = load i32, ptr %a1.first.addr.314
  %a1.last.addr.316 = getelementptr inbounds i32, ptr %a.bounds.313, i32 1
  %a1.last.317 = load i32, ptr %a1.last.addr.316
  %a.data.318 = extractvalue {ptr, ptr} %fat.273, 0
  %a.bounds.319 = extractvalue {ptr, ptr} %t288, 1
  %a1.first.addr.320 = getelementptr inbounds i32, ptr %a.bounds.319, i32 0
  %a1.first.321 = load i32, ptr %a1.first.addr.320
  %a1.last.addr.322 = getelementptr inbounds i32, ptr %a.bounds.319, i32 1
  %a1.last.323 = load i32, ptr %a1.last.addr.322
  %a.data.324 = extractvalue {ptr, ptr} %t288, 0
  %t325 = sext i32 %a1.first.291 to i64
  %t326 = sext i32 %a1.last.293 to i64
  %t327 = sub i64 %t326, %t325
  %t328 = add i64 %t327, 1
  %t329 = icmp sgt i64 %t325, %t326
  %t330 = select i1 %t329, i64 0, i64 %t328
  %t331 = sext i32 %a1.first.297 to i64
  %t332 = sext i32 %a1.last.299 to i64
  %t333 = sub i64 %t332, %t331
  %t334 = add i64 %t333, 1
  %t335 = icmp sgt i64 %t331, %t332
  %t336 = select i1 %t335, i64 0, i64 %t334
  %t337 = add i64 %t330, %t336
  %t338 = sext i32 %a1.first.303 to i64
  %t339 = sext i32 %a1.last.305 to i64
  %t340 = sub i64 %t339, %t338
  %t341 = add i64 %t340, 1
  %t342 = icmp sgt i64 %t338, %t339
  %t343 = select i1 %t342, i64 0, i64 %t341
  %t344 = add i64 %t337, %t343
  %t345 = sext i32 %a1.first.309 to i64
  %t346 = sext i32 %a1.last.311 to i64
  %t347 = sub i64 %t346, %t345
  %t348 = add i64 %t347, 1
  %t349 = icmp sgt i64 %t345, %t346
  %t350 = select i1 %t349, i64 0, i64 %t348
  %t351 = add i64 %t344, %t350
  %t352 = sext i32 %a1.first.315 to i64
  %t353 = sext i32 %a1.last.317 to i64
  %t354 = sub i64 %t353, %t352
  %t355 = add i64 %t354, 1
  %t356 = icmp sgt i64 %t352, %t353
  %t357 = select i1 %t356, i64 0, i64 %t355
  %t358 = add i64 %t351, %t357
  %t359 = sext i32 %a1.first.321 to i64
  %t360 = sext i32 %a1.last.323 to i64
  %t361 = sub i64 %t360, %t359
  %t362 = add i64 %t361, 1
  %t363 = icmp sgt i64 %t359, %t360
  %t364 = select i1 %t363, i64 0, i64 %t362
  %t365 = add i64 %t358, %t364
  %t366 = icmp eq i64 %t330, 0
  %t367 = select i1 %t366, i32 %a1.first.297, i32 %a1.first.291  ; result low (null-left → right's low)
  %t368 = icmp eq i64 %t337, 0
  %t369 = select i1 %t368, i32 %a1.first.303, i32 %t367  ; result low (null-left → right's low)
  %t370 = icmp eq i64 %t344, 0
  %t371 = select i1 %t370, i32 %a1.first.309, i32 %t369  ; result low (null-left → right's low)
  %t372 = icmp eq i64 %t351, 0
  %t373 = select i1 %t372, i32 %a1.first.315, i32 %t371  ; result low (null-left → right's low)
  %t374 = icmp eq i64 %t358, 0
  %t375 = select i1 %t374, i32 %a1.first.321, i32 %t373  ; result low (null-left → right's low)
  %t376 = sext i32 %t375 to i64
  %t377 = add i64 %t376, %t365
  %t378 = sub i64 %t377, 1  ; low + total_len - 1
  %t379 = sext i32 %a1.last.323 to i64
  %t380 = select i1 %t374, i64 %t379, i64 %t378  ; result high (null-left → right's high)
  %t381 = icmp ne i64 %t365, 0
  %t383 = sext i32 2147483647 to i64
  %t384 = icmp sgt i64 %t380, %t383
  %t385 = and i1 %t384, %t381  ; upper-bound check (non-null result)
  br i1 %t385, label %L84, label %L85, !prof !0
L84:
  br label %L75  ; catenation result upper bound exceeds index subtype
L85:
  %a.block.bytes.386 = add i64 %t365, 8  ; bounds and elements together
  %stack.now.387 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.388 = ptrtoint ptr %stack.now.387 to i64
  %frame.reaches.389 = sub i64 %stack.now.addr.388, %a.block.bytes.386  ; where this frame reaches
  %stack.floor.390 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.391 = icmp ugt i64 %frame.reaches.389, %stack.floor.390
  br i1 %stack.fits.391, label %L87, label %L86, !prof !1  ; stack extent probe
L86:
  call void @__ada_stack_check(i64 %a.block.bytes.386)  ; storage exhaustion check
  br label %L87
L87:
  %t392 = alloca i8, i64 %a.block.bytes.386, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t392)
  %a.data.393 = getelementptr i8, ptr %t392, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.393, ptr %a.data.294, i64 %t330, i1 false)
  %t394 = getelementptr i8, ptr %a.data.393, i64 %t330
  call void @llvm.memcpy.p0.p0.i64(ptr %t394, ptr %a.data.300, i64 %t336, i1 false)
  %t395 = add i64 %t330, %t336  ; past operand 2
  %t396 = getelementptr i8, ptr %a.data.393, i64 %t395
  call void @llvm.memcpy.p0.p0.i64(ptr %t396, ptr %a.data.306, i64 %t343, i1 false)
  %t397 = add i64 %t395, %t343  ; past operand 3
  %t398 = getelementptr i8, ptr %a.data.393, i64 %t397
  call void @llvm.memcpy.p0.p0.i64(ptr %t398, ptr %a.data.312, i64 %t350, i1 false)
  %t399 = add i64 %t397, %t350  ; past operand 4
  %t400 = getelementptr i8, ptr %a.data.393, i64 %t399
  call void @llvm.memcpy.p0.p0.i64(ptr %t400, ptr %a.data.318, i64 %t357, i1 false)
  %t401 = add i64 %t399, %t357  ; past operand 5
  %t402 = getelementptr i8, ptr %a.data.393, i64 %t401
  call void @llvm.memcpy.p0.p0.i64(ptr %t402, ptr %a.data.324, i64 %t364, i1 false)
  %t403 = trunc i64 %t380 to i32
  %a1.first.addr.404 = getelementptr inbounds i32, ptr %t392, i32 0
  store i32 %t375, ptr %a1.first.addr.404
  %a1.last.addr.405 = getelementptr inbounds i32, ptr %t392, i32 1
  store i32 %t403, ptr %a1.last.addr.405
  %fat.data.406 = insertvalue {ptr, ptr} undef, ptr %a.data.393, 0
  %fat.407 = insertvalue {ptr, ptr} %fat.data.406, ptr %t392, 1
  store {ptr, ptr} %fat.407, ptr %result_s11973  ; the object IS the result
  ; [sparrow-crypto-passwords.adb:73:7]
  ; RETURN from Hash
  %t408 = load {ptr, ptr}, ptr %result_s11973
  %a.data.409 = extractvalue {ptr, ptr} %t408, 0
  %a.bounds.410 = extractvalue {ptr, ptr} %t408, 1
  %a1.first.addr.411 = getelementptr inbounds i32, ptr %a.bounds.410, i32 0
  %a1.first.412 = load i32, ptr %a1.first.addr.411
  %a1.last.addr.413 = getelementptr inbounds i32, ptr %a.bounds.410, i32 1
  %a1.last.414 = load i32, ptr %a1.last.addr.413
  %t415 = sext i32 %a1.first.412 to i64
  %t416 = sext i32 %a1.last.414 to i64
  %t417 = sub i64 %t416, %t415
  %t418 = add i64 %t417, 1
  %t419 = icmp sgt i64 %t415, %t416
  %t420 = select i1 %t419, i64 0, i64 %t418
  %t421 = mul i64 %t420, 1
  %a.block.bytes.422 = add i64 %t421, 8  ; bounds and elements together
  %a.bounds.423 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.422)
  %a.data.424 = getelementptr i8, ptr %a.bounds.423, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.423, ptr %a.bounds.410, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.424, ptr %a.data.409, i64 %t421, i1 false)
  %fat.data.425 = insertvalue {ptr, ptr} undef, ptr %a.data.424, 0
  %fat.426 = insertvalue {ptr, ptr} %fat.data.425, ptr %a.bounds.423, 1
  ret {ptr, ptr} %fat.426
}


; ============================================================
; FUNCTION Starts_With
  ; [sparrow-crypto-passwords.adb:91:4]
; ============================================================
define i8 @sparrow__crypto__passwords__starts_with_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %text_s11977 = alloca {ptr, ptr}
  %prefix_s11978 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t122 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L89, label %L88, !prof !1  ; stack extent probe
L88:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L89
L89:
  store {ptr, ptr} %p0, ptr %text_s11977
  store {ptr, ptr} %p1, ptr %prefix_s11978
  ; [sparrow-crypto-passwords.adb:92:35]
  ; RETURN from Starts_With
  %t6 = load {ptr, ptr}, ptr %text_s11977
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
  %t19 = load {ptr, ptr}, ptr %prefix_s11978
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
  %t31 = icmp sgt i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check92
Landthen_check92:
  br i1 %t33, label %Landthen_right90, label %Landthen_done91
Landthen_right90:
  ; apply Text (symbol)
  %t34 = load {ptr, ptr}, ptr %text_s11977
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t42 = load {ptr, ptr}, ptr %text_s11977
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %t47 = load {ptr, ptr}, ptr %text_s11977
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %t52 = load {ptr, ptr}, ptr %prefix_s11978
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t58 = sext i32 %a1.first.55 to i64
  %t59 = sext i32 %a1.last.57 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t65 = sext i32 %a1.first.50 to i64
  %t66 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t65, i64 %t63)
  %t67 = extractvalue {i64, i1} %t66, 0
  %t68 = extractvalue {i64, i1} %t66, 1
  br i1 %t68, label %L93, label %L94, !prof !0
L93:
  br label %L95
L95:
  %t69 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t69)  ; arithmetic overflow
  unreachable
L94:
  %t70 = add i32 0, 1
  %t72 = sext i32 %t70 to i64
  %t73 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t67, i64 %t72)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L96, label %L97, !prof !0
L96:
  br label %L95  ; arithmetic overflow
L97:
  %t76 = trunc i64 %t74 to i32
  %t77 = icmp slt i32 %a1.first.45, %a1.first.38
  %t78 = icmp sgt i32 %a1.first.45, %a1.last.40
  %t79 = or i1 %t77, %t78
  %t80 = icmp slt i32 %t76, %a1.first.38
  %t81 = or i1 %t79, %t80
  %t82 = icmp sgt i32 %t76, %a1.last.40
  %t83 = or i1 %t81, %t82
  %t84 = icmp sle i32 %a1.first.45, %t76
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L98, label %L99, !prof !0
L98:
  br label %L95  ; slice bound outside array
L99:
  %t86 = sub i32 %a1.first.45, %a1.first.38
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t86  ; &A (slice'FIRST)
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.45, ptr %a1.first.addr.89
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t76, ptr %a1.last.addr.90
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t93 = load {ptr, ptr}, ptr %prefix_s11978
  %a.bounds.94 = extractvalue {ptr, ptr} %fat, 1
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
  %a.bounds.105 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = sext i32 %a1.first.107 to i64
  %t111 = sext i32 %a1.last.109 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = icmp eq i64 %t104, %t115
  %a.data.117 = extractvalue {ptr, ptr} %fat, 0
  %a.data.118 = extractvalue {ptr, ptr} %t93, 0
  %t119 = icmp eq i64 %t104, 0
  %t120 = icmp eq i64 %t115, 0
  %t121 = and i1 %t119, %t120
  store i1 %t116, ptr %t122
  br i1 %t116, label %L100, label %L101
L100:
  %t123 = call i32 @memcmp (ptr %a.data.117, ptr %a.data.118, i64 %t104)
  %t124 = icmp eq i32 %t123, 0
  store i1 %t124, ptr %t122
  br label %L101
L101:
  %t125 = load i1, ptr %t122
  %t126 = or i1 %t121, %t125
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br label %Landthen_merge102
Landthen_merge102:
  br label %Landthen_done91
Landthen_done91:
  %t129 = phi i1 [ false, %Landthen_check92 ], [ %t128, %Landthen_merge102 ]
  %t130 = zext i1 %t129 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t130
}


; ============================================================
; FUNCTION Parse
  ; [sparrow-crypto-passwords.adb:94:4]
; ============================================================
define ptr @sparrow__crypto__passwords__parse_s2942108026({ptr, ptr} %p0) {
entry:
  %stored_s11980 = alloca {ptr, ptr}
  %kind_s11981 = alloca i8
  %next_s11982 = alloca i32
  %values_s11983 = alloca [3 x i64]
  %index_s11984 = alloca i32  ; loop parameter
  %first_s11985 = alloca i32
  %after_s11986 = alloca {ptr, ptr}
  %t93 = alloca i384, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %valid_s11987 = alloca i8, align 4
  %a.bounds.slot.226 = alloca [2 x i32]  ; bounds for 1 dims
  %t236 = alloca i64  ; copy-in/copy-out temp
  %t239 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.336 = alloca [2 x i32]  ; bounds for 1 dims
  %t370 = alloca i1  ; whether the elements agree
  %dollar_s11988 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L104, label %L103, !prof !1  ; stack extent probe
L103:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L104
L104:
  store {ptr, ptr} %p0, ptr %stored_s11980
  ; [sparrow-crypto-passwords.adb:95:7]
  ; VAR Kind : i8
  ; [sparrow-crypto-passwords.adb:96:7]
  ; VAR Next : i32
  ; [sparrow-crypto-passwords.adb:97:7]
  ; VAR Values : ptr
  %t6 = add i32 0, 0
  %t7 = sext i32 %t6 to i64
  %t8 = getelementptr i64, ptr %values_s11983, i32 0
  store i64 %t7, ptr %t8
  %t9 = add i32 0, 0
  %t10 = sext i32 %t9 to i64
  %t11 = getelementptr i64, ptr %values_s11983, i32 1
  store i64 %t10, ptr %t11
  %t12 = add i32 0, 0
  %t13 = sext i32 %t12 to i64
  %t14 = getelementptr i64, ptr %values_s11983, i32 2
  store i64 %t13, ptr %t14
  ; [sparrow-crypto-passwords.adb:99:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load {ptr, ptr}, ptr %stored_s11980
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = add i32 0, 512
  %t30 = sext i32 %t28 to i64
  %t29 = icmp sgt i64 %t27, %t30
  %t31 = zext i1 %t29 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-crypto-passwords.adb:100:10]
  ; RETURN from Parse
  %t33 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t34 = getelementptr i8, ptr %t33, i64 0  ; field
  store i8 0, ptr %t34
  ret ptr %t33

  ; -- ELSIF #1
  ; [sparrow-crypto-passwords.adb:101:7]
L107:
  ; apply Starts_With (function)
  %t36 = load {ptr, ptr}, ptr %stored_s11980
  %t37 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__argon2_prefix
  %t38 = call i8 @sparrow__crypto__passwords__starts_with_s3429916118({ptr, ptr} %t36, {ptr, ptr} %t37)
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L108, label %L109  ; ELSIF cond
L108:
  ; [sparrow-crypto-passwords.adb:102:10]
  ; ASSIGN Kind :=
  ; bound check omitted: the operands confine the value to Algorithm
  store i8 0, ptr %kind_s11981  ; assignment
  br label %L105

  ; -- ELSIF #2
  ; [sparrow-crypto-passwords.adb:103:7]
L109:
  ; apply Starts_With (function)
  %t42 = load {ptr, ptr}, ptr %stored_s11980
  %t43 = load {ptr, ptr}, ptr @sparrow__crypto__passwords__scrypt_prefix
  %t44 = call i8 @sparrow__crypto__passwords__starts_with_s3429916118({ptr, ptr} %t42, {ptr, ptr} %t43)
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L110, label %L111  ; ELSIF cond
L110:
  ; [sparrow-crypto-passwords.adb:104:10]
  ; ASSIGN Kind :=
  ; bound check omitted: the operands confine the value to Algorithm
  store i8 1, ptr %kind_s11981  ; assignment
  br label %L105
L111:
  ; -- ELSE branch
  ; [sparrow-crypto-passwords.adb:106:10]
  ; RETURN from Parse
  %t48 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t49 = getelementptr i8, ptr %t48, i64 0  ; field
  store i8 0, ptr %t49
  ret ptr %t48
  ; -- END IF
L105:
  ; [sparrow-crypto-passwords.adb:108:7]
  ; ASSIGN Next :=
  %t52 = load {ptr, ptr}, ptr %stored_s11980
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  ; apply Prefix_Of (function)
  %t57 = load i8, ptr %kind_s11981
  %t58 = call {ptr, ptr} @sparrow__crypto__passwords__prefix_of_s3432012194(i8 %t57)
  %a.bounds.59 = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = sext i32 %a1.first.61 to i64
  %t65 = sext i32 %a1.last.63 to i64
  %t66 = sub i64 %t65, %t64
  %t67 = add i64 %t66, 1
  %t68 = icmp sgt i64 %t64, %t65
  %t69 = select i1 %t68, i64 0, i64 %t67
  %t71 = sext i32 %a1.first.55 to i64
  %t72 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t71, i64 %t69)
  %t73 = extractvalue {i64, i1} %t72, 0
  %t74 = extractvalue {i64, i1} %t72, 1
  br i1 %t74, label %L112, label %L113, !prof !0
L112:
  br label %L114
L114:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; arithmetic overflow
  unreachable
L113:
  %t79 = sext i32 -2147483648 to i64
  %t80 = sext i32 2147483647 to i64
  %t81 = icmp sge i64 %t73, %t79
  %t82 = icmp sle i64 %t73, %t80
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L116, label %L115, !prof !1
L115:
  br label %L114  ; bound check
L116:
  %t84 = trunc i64 %t73 to i32
  store i32 %t84, ptr %next_s11982  ; assignment
  ; [sparrow-crypto-passwords.adb:111:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 1, 3
  br i1 %Index.range.null, label %L120, label %L117, !prof !5  ; -> loop.exit / loop.init
L117:
  store i32 1, ptr %index_s11984
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L118
L118:
  %t89 = load i32, ptr %index_s11984
  ; [sparrow-crypto-passwords.adb:112:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-crypto-passwords.adb:113:13]
  ; CONST First : i32
  %t90 = load i32, ptr %next_s11982
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t90, ptr %first_s11985
  ; [sparrow-crypto-passwords.adb:114:13]
  ; CONST After : {ptr, ptr}
  ; apply Separators_Of (function)
  ; apply Separators_Of (function)
  %t91 = load i8, ptr %kind_s11981
  %t92 = call i384 @sparrow__crypto__passwords__separators_of_s2973329932(i8 %t91)
  store i384 %t92, ptr %t93, align 8
  %t94 = load i32, ptr %index_s11984
  %index.below.first = icmp slt i32 %t94, 1
  %index.above.last = icmp sgt i32 %t94, 3
  %t97 = or i1 %index.below.first, %index.above.last
  br i1 %t97, label %L121, label %L122, !prof !0
L121:
  br label %L114  ; index check failed
L122:
  %t98 = zext i32 %t94 to i64
  %elt.offset = sub nsw i64 %t98, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds {ptr, ptr}, ptr %t93, i64 %elt.offset  ; &A (I)
  %a.elt = load {ptr, ptr}, ptr %a.elt.addr  ; A (I)
  %a.data = extractvalue {ptr, ptr} %a.elt, 0
  %t104 = icmp eq ptr %a.data, null
  br i1 %t104, label %L123, label %L124, !prof !0
L123:
  br label %L114  ; access check (null dereference)
L124:
  %a.data.105 = extractvalue {ptr, ptr} %a.elt, 0
  %a.bounds.106 = extractvalue {ptr, ptr} %a.elt, 1
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %a.bounds.106, i32 0
  %a1.first.108 = load i32, ptr %a1.first.addr.107
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.106, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %t111 = sext i32 %a1.first.108 to i64
  %t112 = sext i32 %a1.last.110 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %stack.now.117 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.118 = ptrtoint ptr %stack.now.117 to i64
  %frame.reaches = sub i64 %stack.now.addr.118, %t116  ; where this frame reaches
  %stack.floor.120 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.121 = icmp ugt i64 %frame.reaches, %stack.floor.120
  br i1 %stack.fits.121, label %L126, label %L125, !prof !1  ; stack extent probe
L125:
  call void @__ada_stack_check(i64 %t116)  ; storage exhaustion check
  br label %L126
L126:
  %t122 = alloca i8, i64 %t116, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t122)
  call void @llvm.memcpy.p0.p0.i64(ptr %t122, ptr %a.data.105, i64 %t116, i1 false)
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.108, ptr %a1.first.addr.124
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.110, ptr %a1.last.addr.125
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %after_s11986
  ; [sparrow-crypto-passwords.adb:115:13]
  ; VAR Valid : i8
  ; [sparrow-crypto-passwords.adb:117:13]
  ; LOOP (anonymous)
  %iteration.mark.128 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L127
  ; -- loop header (L127)
L127:
  ; -- WHILE condition
  %t129 = load i32, ptr %next_s11982
  %t131 = load {ptr, ptr}, ptr %stored_s11980
  %a.bounds.132 = extractvalue {ptr, ptr} %t131, 1
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.132, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = icmp sle i32 %t129, %a1.last.134
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br label %Landthen_check132
Landthen_check132:
  br i1 %t137, label %Landthen_right130, label %Landthen_done131
Landthen_right130:
  ; apply Stored (symbol)
  %t138 = load {ptr, ptr}, ptr %stored_s11980
  %a.data.139 = extractvalue {ptr, ptr} %t138, 0
  %a.bounds.140 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = load i32, ptr %next_s11982
  %a.last = sext i32 %t145 to i64
  %t147 = sext i32 %a1.first.142 to i64
  %t148 = sext i32 %a1.last.144 to i64
  %index.offset = sub i64 %a.last, %t147  ; index - first
  %t150 = sub i64 %t148, %t147
  %t151 = add i64 %t150, 1
  %t152 = icmp slt i64 %t151, 1
  %index.room = select i1 %t152, i64 0, i64 %t151  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L133, label %L134, !prof !0
L133:
  br label %L114  ; index check failed
L134:
  %t155 = sext i32 %t145 to i64
  %t156 = sext i32 %a1.first.142 to i64
  %elt.offset.157 = sub nsw i64 %t155, %t156  ; index - A'FIRST
  %a.elt.addr.158 = getelementptr inbounds i8, ptr %a.data.139, i64 %elt.offset.157  ; &A (I)
  %a.elt.159 = load i8, ptr %a.elt.addr.158  ; A (I)
  %t160 = add i8 0, 48
  %t161 = add i8 0, 57
  %t162 = zext i8 %a.elt.159 to i32
  %t163 = zext i8 %t160 to i32
  %t164 = zext i8 %t161 to i32
  %t165 = icmp sge i32 %t162, %t163
  %t166 = icmp sle i32 %t162, %t164
  %t167 = and i1 %t165, %t166
  %t168 = zext i1 %t167 to i8
  %t169 = icmp ne i8 %t168, 0
  br label %Landthen_merge135
Landthen_merge135:
  br label %Landthen_done131
Landthen_done131:
  %t170 = phi i1 [ false, %Landthen_check132 ], [ %t169, %Landthen_merge135 ]
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br i1 %t172, label %L128, label %L129  ; WHILE cond -> body/exit
  ; -- loop body (L128)
L128:
  ; [sparrow-crypto-passwords.adb:118:16]
  ; ASSIGN Next :=
  %t173 = load i32, ptr %next_s11982
  %t174 = add i32 0, 1
  %t176 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t173, i32 %t174)
  %t177 = extractvalue {i32, i1} %t176, 0
  %t178 = extractvalue {i32, i1} %t176, 1
  br i1 %t178, label %L136, label %L137, !prof !0
L136:
  br label %L114  ; arithmetic overflow
L137:
  store i32 %t177, ptr %next_s11982  ; assignment
  ; -- back to loop header
  br label %L127
  ; -- END LOOP (L129)
L129:
  ; [sparrow-crypto-passwords.adb:120:13]
  ; IF statement
  ; -- evaluate condition
  %t180 = load i32, ptr %next_s11982
  %t181 = load i32, ptr %first_s11985
  %t182 = icmp eq i32 %t180, %t181
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br label %Lorelse_check141
Lorelse_check141:
  br i1 %t184, label %Lorelse_done140, label %Lorelse_right139
Lorelse_right139:
  %t185 = load i32, ptr %next_s11982
  %t186 = load i32, ptr %first_s11985
  %t188 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t185, i32 %t186)
  %t189 = extractvalue {i32, i1} %t188, 0
  %t190 = extractvalue {i32, i1} %t188, 1
  br i1 %t190, label %L142, label %L143, !prof !0
L142:
  br label %L114  ; arithmetic overflow
L143:
  %t191 = add i32 0, 9
  %t192 = icmp sgt i32 %t189, %t191
  %t193 = zext i1 %t192 to i8
  %t194 = icmp ne i8 %t193, 0
  br label %Lorelse_merge144
Lorelse_merge144:
  br label %Lorelse_done140
Lorelse_done140:
  %t195 = phi i1 [ true, %Lorelse_check141 ], [ %t194, %Lorelse_merge144 ]
  %t196 = zext i1 %t195 to i8
  %t197 = icmp ne i8 %t196, 0
  br i1 %t197, label %L145, label %L146  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L145:
  ; [sparrow-crypto-passwords.adb:121:16]
  ; RETURN from Parse
  %t198 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t199 = getelementptr i8, ptr %t198, i64 0  ; field
  store i8 0, ptr %t199
  ret ptr %t198
L146:
  br label %L138
  ; -- END IF
L138:
  ; [sparrow-crypto-passwords.adb:123:13]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  ; apply Stored (symbol)
  %t201 = load {ptr, ptr}, ptr %stored_s11980
  %a.data.202 = extractvalue {ptr, ptr} %t201, 0
  %a.bounds.203 = extractvalue {ptr, ptr} %t201, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.203, i32 1
  %a1.last.207 = load i32, ptr %a1.last.addr.206
  %t208 = load i32, ptr %first_s11985
  %t209 = load i32, ptr %next_s11982
  %t210 = add i32 0, 1
  %t212 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t209, i32 %t210)
  %t213 = extractvalue {i32, i1} %t212, 0
  %t214 = extractvalue {i32, i1} %t212, 1
  br i1 %t214, label %L147, label %L148, !prof !0
L147:
  br label %L114  ; arithmetic overflow
L148:
  %t215 = icmp slt i32 %t208, %a1.first.205
  %t216 = icmp sgt i32 %t208, %a1.last.207
  %t217 = or i1 %t215, %t216
  %t218 = icmp slt i32 %t213, %a1.first.205
  %t219 = or i1 %t217, %t218
  %t220 = icmp sgt i32 %t213, %a1.last.207
  %t221 = or i1 %t219, %t220
  %t222 = icmp sle i32 %t208, %t213
  %t223 = and i1 %t221, %t222
  br i1 %t223, label %L149, label %L150, !prof !0
L149:
  br label %L114  ; slice bound outside array
L150:
  %t224 = sub i32 %t208, %a1.first.205
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.202, i32 %t224  ; &A (slice'FIRST)
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.slot.226, i32 0
  store i32 %t208, ptr %a1.first.addr.227
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.slot.226, i32 1
  store i32 %t213, ptr %a1.last.addr.228
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr %a.bounds.slot.226, 1
  %t232 = load i32, ptr %index_s11984
  %t233 = zext i32 %t232 to i64
  %elt.offset.234 = sub nsw i64 %t233, 1  ; index - A'FIRST
  %a.elt.addr.235 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.234  ; &A (I)
  %t237 = load i64, ptr %a.elt.addr.235
  store i64 %t237, ptr %t236  ; copy-in
  %t240 = load i8, ptr %valid_s11987
  store i8 %t240, ptr %t239  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %fat.230, ptr %t236, ptr %t239)
  %t241 = load i64, ptr %t236  ; copy-out
  store i64 %t241, ptr %a.elt.addr.235  ; OUT param copy-back
  %t242 = load i8, ptr %t239  ; copy-out
  %t245 = sext i8 %t242 to i32
  %t246 = icmp sge i32 %t245, 0
  %t247 = icmp sle i32 %t245, 1
  %t248 = and i1 %t246, %t247
  br i1 %t248, label %L152, label %L151, !prof !1
L151:
  br label %L114  ; bound check
L152:
  store i8 %t242, ptr %valid_s11987  ; OUT param copy-back
  ; [sparrow-crypto-passwords.adb:124:13]
  ; IF statement
  ; -- evaluate condition
  %t249 = load i8, ptr %valid_s11987
  %t251 = icmp ne i8 %t249, 0
  %t252 = xor i1 %t251, 1
  %t250 = zext i1 %t252 to i8
  %t253 = icmp ne i8 %t250, 0
  br label %Lorelse_check156
Lorelse_check156:
  br i1 %t253, label %Lorelse_done155, label %Lorelse_right154
Lorelse_right154:
  %t254 = load i32, ptr %next_s11982
  %t256 = load {ptr, ptr}, ptr %after_s11986
  %a.bounds.257 = extractvalue {ptr, ptr} %t256, 1
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.257, i32 0
  %a1.first.259 = load i32, ptr %a1.first.addr.258
  %a1.last.addr.260 = getelementptr inbounds i32, ptr %a.bounds.257, i32 1
  %a1.last.261 = load i32, ptr %a1.last.addr.260
  %t262 = sext i32 %a1.first.259 to i64
  %t263 = sext i32 %a1.last.261 to i64
  %t264 = sub i64 %t263, %t262
  %t265 = add i64 %t264, 1
  %t266 = icmp sgt i64 %t262, %t263
  %t267 = select i1 %t266, i64 0, i64 %t265
  %t269 = sext i32 %t254 to i64
  %t270 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t269, i64 %t267)
  %t271 = extractvalue {i64, i1} %t270, 0
  %t272 = extractvalue {i64, i1} %t270, 1
  br i1 %t272, label %L157, label %L158, !prof !0
L157:
  br label %L114  ; arithmetic overflow
L158:
  %t273 = add i32 0, 1
  %t275 = sext i32 %t273 to i64
  %t276 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t271, i64 %t275)
  %t277 = extractvalue {i64, i1} %t276, 0
  %t278 = extractvalue {i64, i1} %t276, 1
  br i1 %t278, label %L159, label %L160, !prof !0
L159:
  br label %L114  ; arithmetic overflow
L160:
  %t280 = load {ptr, ptr}, ptr %stored_s11980
  %a.bounds.281 = extractvalue {ptr, ptr} %t280, 1
  %a1.last.addr.282 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  %a1.last.283 = load i32, ptr %a1.last.addr.282
  %t285 = sext i32 %a1.last.283 to i64
  %t284 = icmp sgt i64 %t277, %t285
  %t286 = zext i1 %t284 to i8
  %t287 = icmp ne i8 %t286, 0
  br label %Lorelse_merge161
Lorelse_merge161:
  br label %Lorelse_done155
Lorelse_done155:
  %t288 = phi i1 [ true, %Lorelse_check156 ], [ %t287, %Lorelse_merge161 ]
  %t289 = zext i1 %t288 to i8
  %t290 = icmp ne i8 %t289, 0
  br label %Lorelse_check164
Lorelse_check164:
  br i1 %t290, label %Lorelse_done163, label %Lorelse_right162
Lorelse_right162:
  ; apply Stored (symbol)
  %t291 = load {ptr, ptr}, ptr %stored_s11980
  %a.data.292 = extractvalue {ptr, ptr} %t291, 0
  %a.bounds.293 = extractvalue {ptr, ptr} %t291, 1
  %a1.first.addr.294 = getelementptr inbounds i32, ptr %a.bounds.293, i32 0
  %a1.first.295 = load i32, ptr %a1.first.addr.294
  %a1.last.addr.296 = getelementptr inbounds i32, ptr %a.bounds.293, i32 1
  %a1.last.297 = load i32, ptr %a1.last.addr.296
  %t298 = load i32, ptr %next_s11982
  %t299 = load i32, ptr %next_s11982
  %t301 = load {ptr, ptr}, ptr %after_s11986
  %a.bounds.302 = extractvalue {ptr, ptr} %t301, 1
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
  %t314 = sext i32 %t299 to i64
  %t315 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t314, i64 %t312)
  %t316 = extractvalue {i64, i1} %t315, 0
  %t317 = extractvalue {i64, i1} %t315, 1
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L114  ; arithmetic overflow
L166:
  %t318 = add i32 0, 1
  %t320 = sext i32 %t318 to i64
  %t321 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t316, i64 %t320)
  %t322 = extractvalue {i64, i1} %t321, 0
  %t323 = extractvalue {i64, i1} %t321, 1
  br i1 %t323, label %L167, label %L168, !prof !0
L167:
  br label %L114  ; arithmetic overflow
L168:
  %t324 = trunc i64 %t322 to i32
  %t325 = icmp slt i32 %t298, %a1.first.295
  %t326 = icmp sgt i32 %t298, %a1.last.297
  %t327 = or i1 %t325, %t326
  %t328 = icmp slt i32 %t324, %a1.first.295
  %t329 = or i1 %t327, %t328
  %t330 = icmp sgt i32 %t324, %a1.last.297
  %t331 = or i1 %t329, %t330
  %t332 = icmp sle i32 %t298, %t324
  %t333 = and i1 %t331, %t332
  br i1 %t333, label %L169, label %L170, !prof !0
L169:
  br label %L114  ; slice bound outside array
L170:
  %t334 = sub i32 %t298, %a1.first.295
  %slice.data.335 = getelementptr inbounds [1 x i8], ptr %a.data.292, i32 %t334  ; &A (slice'FIRST)
  %a1.first.addr.337 = getelementptr inbounds i32, ptr %a.bounds.slot.336, i32 0
  store i32 %t298, ptr %a1.first.addr.337
  %a1.last.addr.338 = getelementptr inbounds i32, ptr %a.bounds.slot.336, i32 1
  store i32 %t324, ptr %a1.last.addr.338
  %fat.data.339 = insertvalue {ptr, ptr} undef, ptr %slice.data.335, 0
  %fat.340 = insertvalue {ptr, ptr} %fat.data.339, ptr %a.bounds.slot.336, 1
  %t341 = load {ptr, ptr}, ptr %after_s11986
  %a.bounds.342 = extractvalue {ptr, ptr} %fat.340, 1
  %a1.first.addr.343 = getelementptr inbounds i32, ptr %a.bounds.342, i32 0
  %a1.first.344 = load i32, ptr %a1.first.addr.343
  %a1.last.addr.345 = getelementptr inbounds i32, ptr %a.bounds.342, i32 1
  %a1.last.346 = load i32, ptr %a1.last.addr.345
  %t347 = sext i32 %a1.first.344 to i64
  %t348 = sext i32 %a1.last.346 to i64
  %t349 = sub i64 %t348, %t347
  %t350 = add i64 %t349, 1
  %t351 = icmp sgt i64 %t347, %t348
  %t352 = select i1 %t351, i64 0, i64 %t350
  %a.bounds.353 = extractvalue {ptr, ptr} %t341, 1
  %a1.first.addr.354 = getelementptr inbounds i32, ptr %a.bounds.353, i32 0
  %a1.first.355 = load i32, ptr %a1.first.addr.354
  %a1.last.addr.356 = getelementptr inbounds i32, ptr %a.bounds.353, i32 1
  %a1.last.357 = load i32, ptr %a1.last.addr.356
  %t358 = sext i32 %a1.first.355 to i64
  %t359 = sext i32 %a1.last.357 to i64
  %t360 = sub i64 %t359, %t358
  %t361 = add i64 %t360, 1
  %t362 = icmp sgt i64 %t358, %t359
  %t363 = select i1 %t362, i64 0, i64 %t361
  %t364 = icmp eq i64 %t352, %t363
  %a.data.365 = extractvalue {ptr, ptr} %fat.340, 0
  %a.data.366 = extractvalue {ptr, ptr} %t341, 0
  %t367 = icmp eq i64 %t352, 0
  %t368 = icmp eq i64 %t363, 0
  %t369 = and i1 %t367, %t368
  store i1 %t364, ptr %t370
  br i1 %t364, label %L171, label %L172
L171:
  %t371 = call i32 @memcmp (ptr %a.data.365, ptr %a.data.366, i64 %t352)
  %t372 = icmp eq i32 %t371, 0
  store i1 %t372, ptr %t370
  br label %L172
L172:
  %t373 = load i1, ptr %t370
  %t374 = or i1 %t369, %t373
  %t375 = xor i1 %t374, 1
  %t376 = zext i1 %t375 to i8
  %t377 = icmp ne i8 %t376, 0
  br label %Lorelse_merge173
Lorelse_merge173:
  br label %Lorelse_done163
Lorelse_done163:
  %t378 = phi i1 [ true, %Lorelse_check164 ], [ %t377, %Lorelse_merge173 ]
  %t379 = zext i1 %t378 to i8
  %t380 = icmp ne i8 %t379, 0
  br i1 %t380, label %L174, label %L175  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L174:
  ; [sparrow-crypto-passwords.adb:128:16]
  ; RETURN from Parse
  %t381 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t382 = getelementptr i8, ptr %t381, i64 0  ; field
  store i8 0, ptr %t382
  ret ptr %t381
L175:
  br label %L153
  ; -- END IF
L153:
  ; [sparrow-crypto-passwords.adb:130:13]
  ; ASSIGN Next :=
  %t384 = load i32, ptr %next_s11982
  %t386 = load {ptr, ptr}, ptr %after_s11986
  %a.bounds.387 = extractvalue {ptr, ptr} %t386, 1
  %a1.first.addr.388 = getelementptr inbounds i32, ptr %a.bounds.387, i32 0
  %a1.first.389 = load i32, ptr %a1.first.addr.388
  %a1.last.addr.390 = getelementptr inbounds i32, ptr %a.bounds.387, i32 1
  %a1.last.391 = load i32, ptr %a1.last.addr.390
  %t392 = sext i32 %a1.first.389 to i64
  %t393 = sext i32 %a1.last.391 to i64
  %t394 = sub i64 %t393, %t392
  %t395 = add i64 %t394, 1
  %t396 = icmp sgt i64 %t392, %t393
  %t397 = select i1 %t396, i64 0, i64 %t395
  %t399 = sext i32 %t384 to i64
  %t400 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t399, i64 %t397)
  %t401 = extractvalue {i64, i1} %t400, 0
  %t402 = extractvalue {i64, i1} %t400, 1
  br i1 %t402, label %L176, label %L177, !prof !0
L176:
  br label %L114  ; arithmetic overflow
L177:
  %t406 = sext i32 -2147483648 to i64
  %t407 = sext i32 2147483647 to i64
  %t408 = icmp sge i64 %t401, %t406
  %t409 = icmp sle i64 %t401, %t407
  %t410 = and i1 %t408, %t409
  br i1 %t410, label %L179, label %L178, !prof !1
L178:
  br label %L114  ; bound check
L179:
  %t411 = trunc i64 %t401 to i32
  store i32 %t411, ptr %next_s11982  ; assignment
  br label %L119
L119:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %Index.at.last = icmp eq i32 %t89, 3
  br i1 %Index.at.last, label %L120, label %L180  ; -> loop.exit / loop.inc
L180:
  %t413 = add nsw i32 %t89, 1
  store i32 %t413, ptr %index_s11984
  br label %L118
L120:
  ; [sparrow-crypto-passwords.adb:134:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t414 = load i8, ptr %kind_s11981
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t414, label %L181 [ i8 0, label %L182 i8 1, label %L183 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L182)
L182:
  ; [sparrow-crypto-passwords.adb:136:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Values (symbol)
  %t416 = add i32 0, 1
  %t417 = zext i32 %t416 to i64
  %elt.offset.418 = sub nsw i64 %t417, 1  ; index - A'FIRST
  %a.elt.addr.419 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.418  ; &A (I)
  %a.elt.420 = load i64, ptr %a.elt.addr.419  ; A (I)
  %t421 = add i32 0, 8
  ; apply Long (type conversion)
  ; bound check omitted: the operands confine the value to Long
  %t423 = sext i32 1048576 to i64
  %t424 = sext i32 %t421 to i64
  %t425 = icmp sge i64 %a.elt.420, %t424
  %t426 = icmp sle i64 %a.elt.420, %t423
  %t427 = and i1 %t425, %t426
  %t428 = xor i1 %t427, 1
  %t429 = zext i1 %t428 to i8
  %t430 = icmp ne i8 %t429, 0
  br label %Lorelse_check187
Lorelse_check187:
  br i1 %t430, label %Lorelse_done186, label %Lorelse_right185
Lorelse_right185:
  ; apply Values (symbol)
  %t432 = add i32 0, 2
  %t433 = zext i32 %t432 to i64
  %elt.offset.434 = sub nsw i64 %t433, 1  ; index - A'FIRST
  %a.elt.addr.435 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.434  ; &A (I)
  %a.elt.436 = load i64, ptr %a.elt.addr.435  ; A (I)
  %t437 = add i32 0, 1
  ; apply Long (type conversion)
  %t438 = add i32 0, 1000  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t439 = sext i32 %t438 to i64
  %t440 = sext i32 %t437 to i64
  %t441 = icmp sge i64 %a.elt.436, %t440
  %t442 = icmp sle i64 %a.elt.436, %t439
  %t443 = and i1 %t441, %t442
  %t444 = xor i1 %t443, 1
  %t445 = zext i1 %t444 to i8
  %t446 = icmp ne i8 %t445, 0
  br label %Lorelse_merge188
Lorelse_merge188:
  br label %Lorelse_done186
Lorelse_done186:
  %t447 = phi i1 [ true, %Lorelse_check187 ], [ %t446, %Lorelse_merge188 ]
  %t448 = zext i1 %t447 to i8
  %t449 = icmp ne i8 %t448, 0
  br label %Lorelse_check191
Lorelse_check191:
  br i1 %t449, label %Lorelse_done190, label %Lorelse_right189
Lorelse_right189:
  ; apply Values (symbol)
  %t451 = add i32 0, 3
  %t452 = zext i32 %t451 to i64
  %elt.offset.453 = sub nsw i64 %t452, 1  ; index - A'FIRST
  %a.elt.addr.454 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.453  ; &A (I)
  %a.elt.455 = load i64, ptr %a.elt.addr.454  ; A (I)
  %t456 = add i32 0, 1
  ; apply Long (type conversion)
  %t457 = add i32 0, 64  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t458 = sext i32 %t457 to i64
  %t459 = sext i32 %t456 to i64
  %t460 = icmp sge i64 %a.elt.455, %t459
  %t461 = icmp sle i64 %a.elt.455, %t458
  %t462 = and i1 %t460, %t461
  %t463 = xor i1 %t462, 1
  %t464 = zext i1 %t463 to i8
  %t465 = icmp ne i8 %t464, 0
  br label %Lorelse_merge192
Lorelse_merge192:
  br label %Lorelse_done190
Lorelse_done190:
  %t466 = phi i1 [ true, %Lorelse_check191 ], [ %t465, %Lorelse_merge192 ]
  %t467 = zext i1 %t466 to i8
  %t468 = icmp ne i8 %t467, 0
  br label %Lorelse_check195
Lorelse_check195:
  br i1 %t468, label %Lorelse_done194, label %Lorelse_right193
Lorelse_right193:
  ; apply Values (symbol)
  %t470 = add i32 0, 1
  %t471 = zext i32 %t470 to i64
  %elt.offset.472 = sub nsw i64 %t471, 1  ; index - A'FIRST
  %a.elt.addr.473 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.472  ; &A (I)
  %a.elt.474 = load i64, ptr %a.elt.addr.473  ; A (I)
  %t475 = add i32 0, 8
  ; apply Values (symbol)
  %t477 = add i32 0, 3
  %t478 = zext i32 %t477 to i64
  %elt.offset.479 = sub nsw i64 %t478, 1  ; index - A'FIRST
  %a.elt.addr.480 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.479  ; &A (I)
  %a.elt.481 = load i64, ptr %a.elt.addr.480  ; A (I)
  %t483 = sext i32 %t475 to i64
  %t484 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t483, i64 %a.elt.481)
  %t485 = extractvalue {i64, i1} %t484, 0
  %t486 = extractvalue {i64, i1} %t484, 1
  br i1 %t486, label %L196, label %L197, !prof !0
L196:
  br label %L114  ; arithmetic overflow
L197:
  %t487 = icmp slt i64 %a.elt.474, %t485
  %t488 = zext i1 %t487 to i8
  %t489 = icmp ne i8 %t488, 0
  br label %Lorelse_merge198
Lorelse_merge198:
  br label %Lorelse_done194
Lorelse_done194:
  %t490 = phi i1 [ true, %Lorelse_check195 ], [ %t489, %Lorelse_merge198 ]
  %t491 = zext i1 %t490 to i8
  %t492 = icmp ne i8 %t491, 0
  br i1 %t492, label %L199, label %L200  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L199:
  ; [sparrow-crypto-passwords.adb:141:16]
  ; RETURN from Parse
  %t493 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t494 = getelementptr i8, ptr %t493, i64 0  ; field
  store i8 0, ptr %t494
  ret ptr %t493
L200:
  br label %L184
  ; -- END IF
L184:
  br label %L181
  ; -- alternative #2 body (L183)
L183:
  ; [sparrow-crypto-passwords.adb:144:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Values (symbol)
  %t497 = add i32 0, 1
  %t498 = zext i32 %t497 to i64
  %elt.offset.499 = sub nsw i64 %t498, 1  ; index - A'FIRST
  %a.elt.addr.500 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.499  ; &A (I)
  %a.elt.501 = load i64, ptr %a.elt.addr.500  ; A (I)
  ; apply Long (type conversion)
  %t502 = add i32 0, 1  ; First'FIRST
  ; bound check omitted: the operands confine the value to Long
  %t503 = sext i32 %t502 to i64
  ; apply Long (type conversion)
  %t504 = add i32 0, 24  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t505 = sext i32 %t504 to i64
  %t506 = icmp sge i64 %a.elt.501, %t503
  %t507 = icmp sle i64 %a.elt.501, %t505
  %t508 = and i1 %t506, %t507
  %t509 = xor i1 %t508, 1
  %t510 = zext i1 %t509 to i8
  %t511 = icmp ne i8 %t510, 0
  br label %Lorelse_check204
Lorelse_check204:
  br i1 %t511, label %Lorelse_done203, label %Lorelse_right202
Lorelse_right202:
  ; apply Values (symbol)
  %t513 = add i32 0, 2
  %t514 = zext i32 %t513 to i64
  %elt.offset.515 = sub nsw i64 %t514, 1  ; index - A'FIRST
  %a.elt.addr.516 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.515  ; &A (I)
  %a.elt.517 = load i64, ptr %a.elt.addr.516  ; A (I)
  %t518 = add i32 0, 1
  ; apply Long (type conversion)
  %t519 = add i32 0, 64  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t520 = sext i32 %t519 to i64
  %t521 = sext i32 %t518 to i64
  %t522 = icmp sge i64 %a.elt.517, %t521
  %t523 = icmp sle i64 %a.elt.517, %t520
  %t524 = and i1 %t522, %t523
  %t525 = xor i1 %t524, 1
  %t526 = zext i1 %t525 to i8
  %t527 = icmp ne i8 %t526, 0
  br label %Lorelse_merge205
Lorelse_merge205:
  br label %Lorelse_done203
Lorelse_done203:
  %t528 = phi i1 [ true, %Lorelse_check204 ], [ %t527, %Lorelse_merge205 ]
  %t529 = zext i1 %t528 to i8
  %t530 = icmp ne i8 %t529, 0
  br label %Lorelse_check208
Lorelse_check208:
  br i1 %t530, label %Lorelse_done207, label %Lorelse_right206
Lorelse_right206:
  ; apply Values (symbol)
  %t532 = add i32 0, 3
  %t533 = zext i32 %t532 to i64
  %elt.offset.534 = sub nsw i64 %t533, 1  ; index - A'FIRST
  %a.elt.addr.535 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.534  ; &A (I)
  %a.elt.536 = load i64, ptr %a.elt.addr.535  ; A (I)
  %t537 = add i32 0, 1
  ; apply Long (type conversion)
  %t538 = add i32 0, 16  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t539 = sext i32 %t538 to i64
  %t540 = sext i32 %t537 to i64
  %t541 = icmp sge i64 %a.elt.536, %t540
  %t542 = icmp sle i64 %a.elt.536, %t539
  %t543 = and i1 %t541, %t542
  %t544 = xor i1 %t543, 1
  %t545 = zext i1 %t544 to i8
  %t546 = icmp ne i8 %t545, 0
  br label %Lorelse_merge209
Lorelse_merge209:
  br label %Lorelse_done207
Lorelse_done207:
  %t547 = phi i1 [ true, %Lorelse_check208 ], [ %t546, %Lorelse_merge209 ]
  %t548 = zext i1 %t547 to i8
  %t549 = icmp ne i8 %t548, 0
  br label %Lorelse_check212
Lorelse_check212:
  br i1 %t549, label %Lorelse_done211, label %Lorelse_right210
Lorelse_right210:
  ; apply Values (symbol)
  %t551 = add i32 0, 2
  %t552 = zext i32 %t551 to i64
  %elt.offset.553 = sub nsw i64 %t552, 1  ; index - A'FIRST
  %a.elt.addr.554 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.553  ; &A (I)
  %a.elt.555 = load i64, ptr %a.elt.addr.554  ; A (I)
  %t556 = add i32 0, 2
  ; apply NATURAL (type conversion)
  ; apply Values (symbol)
  %t558 = add i32 0, 1
  %t559 = zext i32 %t558 to i64
  %elt.offset.560 = sub nsw i64 %t559, 1  ; index - A'FIRST
  %a.elt.addr.561 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.560  ; &A (I)
  %a.elt.562 = load i64, ptr %a.elt.addr.561  ; A (I)
  %t565 = sext i32 0 to i64
  %t566 = sext i32 2147483647 to i64
  %t567 = icmp sge i64 %a.elt.562, %t565
  %t568 = icmp sle i64 %a.elt.562, %t566
  %t569 = and i1 %t567, %t568
  br i1 %t569, label %L214, label %L213, !prof !1
L213:
  br label %L114  ; bound check
L214:
  %t570 = trunc i64 %a.elt.562 to i32
  %t572 = sext i32 %t556 to i64
  %t573 = sext i32 %t570 to i64
  %t574 = icmp slt i64 %t573, 0
  br i1 %t574, label %L216, label %L215, !prof !0
L216:
  br label %L114  ; negative exponent
L215:
  %t575 = icmp sgt i64 %t573, 62
  br i1 %t575, label %L217, label %L218, !prof !0
L217:
  br label %L114  ; exponentiation overflow
L218:
  %t576 = icmp ult i64 %t573, 64
  %t577 = shl i64 1, %t573  ; 2 ** N
  %t578 = select i1 %t576, i64 %t577, i64 0
  %t580 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %a.elt.555, i64 %t578)
  %t581 = extractvalue {i64, i1} %t580, 0
  %t582 = extractvalue {i64, i1} %t580, 1
  br i1 %t582, label %L219, label %L220, !prof !0
L219:
  br label %L114  ; arithmetic overflow
L220:
  %t583 = add i32 0, 8
  %t585 = sext i32 %t583 to i64
  %t584 = sdiv i64 %t581, %t585
  ; apply Long (type conversion)
  ; bound check omitted: the operands confine the value to Long
  %t587 = sext i32 1048576 to i64
  %t588 = icmp sgt i64 %t584, %t587
  %t589 = zext i1 %t588 to i8
  %t590 = icmp ne i8 %t589, 0
  br label %Lorelse_merge221
Lorelse_merge221:
  br label %Lorelse_done211
Lorelse_done211:
  %t591 = phi i1 [ true, %Lorelse_check212 ], [ %t590, %Lorelse_merge221 ]
  %t592 = zext i1 %t591 to i8
  %t593 = icmp ne i8 %t592, 0
  br i1 %t593, label %L222, label %L223  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L222:
  ; [sparrow-crypto-passwords.adb:149:16]
  ; RETURN from Parse
  %t594 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t595 = getelementptr i8, ptr %t594, i64 0  ; field
  store i8 0, ptr %t595
  ret ptr %t594
L223:
  br label %L201
  ; -- END IF
L201:
  br label %L181
  ; -- END CASE (L181)
L181:
  ; [sparrow-crypto-passwords.adb:153:7]
  ; FOR Dollar IN  ... LOOP
  ; -- storage for loop parameter Dollar
  ; -- compute range bounds
  %t597 = load i32, ptr %next_s11982
  %t599 = load {ptr, ptr}, ptr %stored_s11980
  %a.bounds.600 = extractvalue {ptr, ptr} %t599, 1
  %a1.last.addr.601 = getelementptr inbounds i32, ptr %a.bounds.600, i32 1
  %a1.last.602 = load i32, ptr %a1.last.addr.601
  ; -- loop.entry: no iteration at all if the range is null
  %Dollar.range.null = icmp sgt i32 %t597, %a1.last.602
  br i1 %Dollar.range.null, label %L227, label %L224, !prof !5  ; -> loop.exit / loop.init
L224:
  store i32 %t597, ptr %dollar_s11988
  %iteration.mark.604 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L225
L225:
  %t605 = load i32, ptr %dollar_s11988
  ; [sparrow-crypto-passwords.adb:154:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Stored (symbol)
  %t606 = load {ptr, ptr}, ptr %stored_s11980
  %a.data.607 = extractvalue {ptr, ptr} %t606, 0
  %a.bounds.608 = extractvalue {ptr, ptr} %t606, 1
  %a1.first.addr.609 = getelementptr inbounds i32, ptr %a.bounds.608, i32 0
  %a1.first.610 = load i32, ptr %a1.first.addr.609
  %a1.last.addr.611 = getelementptr inbounds i32, ptr %a.bounds.608, i32 1
  %a1.last.612 = load i32, ptr %a1.last.addr.611
  %t613 = load i32, ptr %dollar_s11988
  %a.last.614 = sext i32 %t613 to i64
  %t615 = sext i32 %a1.first.610 to i64
  %t616 = sext i32 %a1.last.612 to i64
  %index.offset.617 = sub i64 %a.last.614, %t615  ; index - first
  %t618 = sub i64 %t616, %t615
  %t619 = add i64 %t618, 1
  %t620 = icmp slt i64 %t619, 1
  %index.room.621 = select i1 %t620, i64 0, i64 %t619  ; the elements
  %index.outside.622 = icmp uge i64 %index.offset.617, %index.room.621
  br i1 %index.outside.622, label %L229, label %L230, !prof !0
L229:
  br label %L114  ; index check failed
L230:
  %t623 = sext i32 %t613 to i64
  %t624 = sext i32 %a1.first.610 to i64
  %elt.offset.625 = sub nsw i64 %t623, %t624  ; index - A'FIRST
  %a.elt.addr.626 = getelementptr inbounds i8, ptr %a.data.607, i64 %elt.offset.625  ; &A (I)
  %a.elt.627 = load i8, ptr %a.elt.addr.626  ; A (I)
  %t628 = add i8 0, 36
  %t629 = icmp eq i8 %a.elt.627, %t628
  %t630 = zext i1 %t629 to i8
  %t631 = icmp ne i8 %t630, 0
  br i1 %t631, label %L231, label %L232  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L231:
  ; [sparrow-crypto-passwords.adb:155:13]
  ; RETURN from Parse
  %t632 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t633 = getelementptr i8, ptr %t632, i64 0  ; field
  store i8 1, ptr %t633
  %t635 = getelementptr i8, ptr %t632, i64 1  ; field
  %t636 = load i8, ptr %kind_s11981
  store i8 %t636, ptr %t635
  %t637 = getelementptr i8, ptr %t632, i64 2  ; field
  ; [sparrow-crypto-passwords.adb:157:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t638 = load i8, ptr %kind_s11981
  %t640 = icmp eq i8 %t638, 0
  %t641 = zext i1 %t640 to i8
  %t642 = icmp ne i8 %t641, 0
  br i1 %t642, label %L234, label %L235  ; IF expression condition
L234:
  %t643 = getelementptr i8, ptr %t637, i64 0  ; field
  ; apply Argon2_Memory (type conversion)
  ; apply Values (symbol)
  %t645 = add i32 0, 1
  %t646 = zext i32 %t645 to i64
  %elt.offset.647 = sub nsw i64 %t646, 1  ; index - A'FIRST
  %a.elt.addr.648 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.647  ; &A (I)
  %a.elt.649 = load i64, ptr %a.elt.addr.648  ; A (I)
  %t652 = sext i32 8 to i64
  %t653 = sext i32 4194304 to i64
  %t654 = icmp sge i64 %a.elt.649, %t652
  %t655 = icmp sle i64 %a.elt.649, %t653
  %t656 = and i1 %t654, %t655
  br i1 %t656, label %L237, label %L236, !prof !1
L236:
  br label %L114  ; bound check
L237:
  %t657 = trunc i64 %a.elt.649 to i32
  store i32 %t657, ptr %t643
  %t658 = getelementptr i8, ptr %t637, i64 4  ; field
  ; apply Argon2_Iterations (type conversion)
  ; apply Values (symbol)
  %t660 = add i32 0, 2
  %t661 = zext i32 %t660 to i64
  %elt.offset.662 = sub nsw i64 %t661, 1  ; index - A'FIRST
  %a.elt.addr.663 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.662  ; &A (I)
  %a.elt.664 = load i64, ptr %a.elt.addr.663  ; A (I)
  %t667 = sext i32 1 to i64
  %t668 = sext i32 1000 to i64
  %t669 = icmp sge i64 %a.elt.664, %t667
  %t670 = icmp sle i64 %a.elt.664, %t668
  %t671 = and i1 %t669, %t670
  br i1 %t671, label %L239, label %L238, !prof !1
L238:
  br label %L114  ; bound check
L239:
  %t672 = trunc i64 %a.elt.664 to i32
  store i32 %t672, ptr %t658
  %t673 = getelementptr i8, ptr %t637, i64 8  ; field
  ; apply Argon2_Lanes (type conversion)
  ; apply Values (symbol)
  %t675 = add i32 0, 3
  %t676 = zext i32 %t675 to i64
  %elt.offset.677 = sub nsw i64 %t676, 1  ; index - A'FIRST
  %a.elt.addr.678 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.677  ; &A (I)
  %a.elt.679 = load i64, ptr %a.elt.addr.678  ; A (I)
  %t682 = sext i32 1 to i64
  %t683 = sext i32 64 to i64
  %t684 = icmp sge i64 %a.elt.679, %t682
  %t685 = icmp sle i64 %a.elt.679, %t683
  %t686 = and i1 %t684, %t685
  br i1 %t686, label %L241, label %L240, !prof !1
L240:
  br label %L114  ; bound check
L241:
  %t687 = trunc i64 %a.elt.679 to i32
  store i32 %t687, ptr %t673
  br label %L242
L242:
  br label %L233
L235:
  call void @llvm.memmove.p0.p0.i64(ptr %t637, ptr @sparrow__crypto__passwords__default_cost, i64 12, i1 false)
  br label %L243
L243:
  br label %L233
L233:
  %t690 = phi ptr [ %t637, %L242 ], [ %t637, %L243 ]
  %t691 = getelementptr i8, ptr %t632, i64 14  ; field
  ; [sparrow-crypto-passwords.adb:162:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t692 = load i8, ptr %kind_s11981
  %t694 = icmp eq i8 %t692, 1
  %t695 = zext i1 %t694 to i8
  %t696 = icmp ne i8 %t695, 0
  br i1 %t696, label %L245, label %L246  ; IF expression condition
L245:
  %t697 = getelementptr i8, ptr %t691, i64 0  ; field
  ; apply Scrypt_Cost (type conversion)
  ; apply Values (symbol)
  %t699 = add i32 0, 1
  %t700 = zext i32 %t699 to i64
  %elt.offset.701 = sub nsw i64 %t700, 1  ; index - A'FIRST
  %a.elt.addr.702 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.701  ; &A (I)
  %a.elt.703 = load i64, ptr %a.elt.addr.702  ; A (I)
  %t706 = sext i32 1 to i64
  %t707 = sext i32 24 to i64
  %t708 = icmp sge i64 %a.elt.703, %t706
  %t709 = icmp sle i64 %a.elt.703, %t707
  %t710 = and i1 %t708, %t709
  br i1 %t710, label %L248, label %L247, !prof !1
L247:
  br label %L114  ; bound check
L248:
  %t711 = trunc i64 %a.elt.703 to i32
  store i32 %t711, ptr %t697
  %t712 = getelementptr i8, ptr %t691, i64 4  ; field
  ; apply Scrypt_Block_Size (type conversion)
  ; apply Values (symbol)
  %t714 = add i32 0, 2
  %t715 = zext i32 %t714 to i64
  %elt.offset.716 = sub nsw i64 %t715, 1  ; index - A'FIRST
  %a.elt.addr.717 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.716  ; &A (I)
  %a.elt.718 = load i64, ptr %a.elt.addr.717  ; A (I)
  %t721 = sext i32 1 to i64
  %t722 = sext i32 64 to i64
  %t723 = icmp sge i64 %a.elt.718, %t721
  %t724 = icmp sle i64 %a.elt.718, %t722
  %t725 = and i1 %t723, %t724
  br i1 %t725, label %L250, label %L249, !prof !1
L249:
  br label %L114  ; bound check
L250:
  %t726 = trunc i64 %a.elt.718 to i32
  store i32 %t726, ptr %t712
  %t727 = getelementptr i8, ptr %t691, i64 8  ; field
  ; apply Scrypt_Parallelism (type conversion)
  ; apply Values (symbol)
  %t729 = add i32 0, 3
  %t730 = zext i32 %t729 to i64
  %elt.offset.731 = sub nsw i64 %t730, 1  ; index - A'FIRST
  %a.elt.addr.732 = getelementptr inbounds i64, ptr %values_s11983, i64 %elt.offset.731  ; &A (I)
  %a.elt.733 = load i64, ptr %a.elt.addr.732  ; A (I)
  %t736 = sext i32 1 to i64
  %t737 = sext i32 16 to i64
  %t738 = icmp sge i64 %a.elt.733, %t736
  %t739 = icmp sle i64 %a.elt.733, %t737
  %t740 = and i1 %t738, %t739
  br i1 %t740, label %L252, label %L251, !prof !1
L251:
  br label %L114  ; bound check
L252:
  %t741 = trunc i64 %a.elt.733 to i32
  store i32 %t741, ptr %t727
  br label %L253
L253:
  br label %L244
L246:
  call void @llvm.memmove.p0.p0.i64(ptr %t691, ptr @sparrow__crypto__passwords__default_fallback, i64 12, i1 false)
  br label %L254
L254:
  br label %L244
L244:
  %t744 = phi ptr [ %t691, %L253 ], [ %t691, %L254 ]
  %t745 = getelementptr i8, ptr %t632, i64 26  ; field
  %t746 = load i32, ptr %next_s11982
  %t749 = icmp sge i32 %t746, 1
  %t750 = icmp sle i32 %t746, 2147483647
  %t751 = and i1 %t749, %t750
  br i1 %t751, label %L256, label %L255, !prof !1
L255:
  br label %L114  ; bound check
L256:
  store i32 %t746, ptr %t745
  %t752 = getelementptr i8, ptr %t632, i64 30  ; field
  %t753 = load i32, ptr %dollar_s11988
  %t754 = add i32 0, 1
  %t756 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t753, i32 %t754)
  %t757 = extractvalue {i32, i1} %t756, 0
  %t758 = extractvalue {i32, i1} %t756, 1
  br i1 %t758, label %L257, label %L258, !prof !0
L257:
  br label %L114  ; arithmetic overflow
L258:
  %t761 = icmp sge i32 %t757, 0
  %t762 = icmp sle i32 %t757, 2147483647
  %t763 = and i1 %t761, %t762
  br i1 %t763, label %L260, label %L259, !prof !1
L259:
  br label %L114  ; bound check
L260:
  store i32 %t757, ptr %t752
  %t764 = getelementptr i8, ptr %t632, i64 34  ; field
  %t765 = load i32, ptr %dollar_s11988
  %t766 = add i32 0, 1
  %t768 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t765, i32 %t766)
  %t769 = extractvalue {i32, i1} %t768, 0
  %t770 = extractvalue {i32, i1} %t768, 1
  br i1 %t770, label %L261, label %L262, !prof !0
L261:
  br label %L114  ; arithmetic overflow
L262:
  %t773 = icmp sge i32 %t769, 1
  %t774 = icmp sle i32 %t769, 2147483647
  %t775 = and i1 %t773, %t774
  br i1 %t775, label %L264, label %L263, !prof !1
L263:
  br label %L114  ; bound check
L264:
  store i32 %t769, ptr %t764
  ret ptr %t632
L232:
  br label %L228
  ; -- END IF
L228:
  br label %L226
L226:
  %Dollar.at.last = icmp eq i32 %t605, %a1.last.602
  br i1 %Dollar.at.last, label %L227, label %L265  ; -> loop.exit / loop.inc
L265:
  %t777 = add nsw i32 %t605, 1
  store i32 %t777, ptr %dollar_s11988
  br label %L225
L227:
  ; [sparrow-crypto-passwords.adb:172:7]
  ; RETURN from Parse
  %t778 = call ptr @__ada_sec_stack_alloc(i64 38)  ; the result, built where it is returned
  %t779 = getelementptr i8, ptr %t778, i64 0  ; field
  store i8 0, ptr %t779
  ret ptr %t778
}


; ============================================================
; FUNCTION Verify
  ; [sparrow-crypto-passwords.adb:175:4]
; ============================================================
define i8 @sparrow__crypto__passwords__verify_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %password_s11989 = alloca {ptr, ptr}
  %stored_s11990 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %parts_s11991 = alloca [38 x i8], align 8  ; record type
  %ss.mark.41 = alloca { ptr, i64, i64 }
  %salt_text__renamed_addr_s11992 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t81 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %hash_text__renamed_addr_s11994 = alloca ptr  ; renamed address slot
  %a.bounds.slot.112 = alloca [2 x i32]  ; bounds for 1 dims
  %t117 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %salt_s11996 = alloca {ptr, ptr}
  %a.bounds.slot.165 = alloca [2 x i32]  ; bounds for 1 dims
  %expected_s11997 = alloca {ptr, ptr}
  %a.bounds.slot.216 = alloca [2 x i32]  ; bounds for 1 dims
  %salt_last_s11998 = alloca i32
  %hash_last_s11999 = alloca i32
  %salt_valid_s12000 = alloca i8, align 4
  %hash_valid_s12001 = alloca i8, align 4
  %t225 = alloca i32  ; copy-in/copy-out temp
  %t228 = alloca i8  ; copy-in/copy-out temp
  %t248 = alloca i32  ; copy-in/copy-out temp
  %t251 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.330 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.374 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L267, label %L266, !prof !1  ; stack extent probe
L266:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L267
L267:
  store {ptr, ptr} %p0, ptr %password_s11989
  store {ptr, ptr} %p1, ptr %stored_s11990
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-passwords.adb:176:7]
  ; CONST Parts : ptr
  ; apply Parse (function)
  %t8 = load {ptr, ptr}, ptr %stored_s11990
  %t9 = call ptr @sparrow__crypto__passwords__parse_s2942108026({ptr, ptr} %t8)
  call void @llvm.memmove.p0.p0.i64(ptr %parts_s11991, ptr %t9, i64 38, i1 false)
  ; [sparrow-crypto-passwords.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t13 = load i8, ptr %t12  ; .Valid
  %t15 = icmp ne i8 %t13, 0
  %t16 = xor i1 %t15, 1
  %t14 = zext i1 %t16 to i8
  %t17 = icmp ne i8 %t14, 0
  br label %Lorelse_check271
Lorelse_check271:
  br i1 %t17, label %Lorelse_done270, label %Lorelse_right269
Lorelse_right269:
  %t19 = load {ptr, ptr}, ptr %password_s11989
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t33 = sext i32 4096 to i64
  %t32 = icmp sgt i64 %t30, %t33
  %t34 = zext i1 %t32 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge272
Lorelse_merge272:
  br label %Lorelse_done270
Lorelse_done270:
  %t36 = phi i1 [ true, %Lorelse_check271 ], [ %t35, %Lorelse_merge272 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L273, label %L274  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L273:
  ; [sparrow-crypto-passwords.adb:179:10]
  ; RETURN from Verify
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0
L274:
  br label %L268
  ; -- END IF
L268:
  ; [sparrow-crypto-passwords.adb:181:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.42 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.42, ptr %ss.mark.41
  ; apply Stored (symbol)
  %t43 = load {ptr, ptr}, ptr %stored_s11990
  %a.data = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t51 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t52 = load i8, ptr %t51  ; .Valid
  %t54 = icmp eq i8 %t52, 1
  br i1 %t54, label %L276, label %L275, !prof !1
L275:
  br label %L277
L277:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t55)  ; discriminant check failed
  unreachable
L276:
  %t56 = getelementptr i8, ptr %parts_s11991, i64 26  ; field
  %t57 = load i32, ptr %t56  ; .Salt_First
  %t59 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Valid
  %t62 = icmp eq i8 %t60, 1
  br i1 %t62, label %L279, label %L278, !prof !1
L278:
  br label %L277  ; discriminant check failed
L279:
  %t63 = getelementptr i8, ptr %parts_s11991, i64 30  ; field
  %t64 = load i32, ptr %t63  ; .Salt_Last
  %t65 = icmp slt i32 %t57, %a1.first.47
  %t66 = icmp sgt i32 %t57, %a1.last.49
  %t67 = or i1 %t65, %t66
  %t68 = icmp slt i32 %t64, %a1.first.47
  %t69 = or i1 %t67, %t68
  %t70 = icmp sgt i32 %t64, %a1.last.49
  %t71 = or i1 %t69, %t70
  %t72 = icmp sle i32 %t57, %t64
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L280, label %L281, !prof !0
L280:
  br label %L277  ; slice bound outside array
L281:
  %t74 = sub i32 %t57, %a1.first.47
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t74  ; &A (slice'FIRST)
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t57, ptr %a1.first.addr.77
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t64, ptr %a1.last.addr.78
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t81
  store ptr %t81, ptr %salt_text__renamed_addr_s11992
  ; apply Stored (symbol)
  %t82 = load {ptr, ptr}, ptr %stored_s11990
  %a.data.83 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t90 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t91 = load i8, ptr %t90  ; .Valid
  %t93 = icmp eq i8 %t91, 1
  br i1 %t93, label %L283, label %L282, !prof !1
L282:
  br label %L277  ; discriminant check failed
L283:
  %t94 = getelementptr i8, ptr %parts_s11991, i64 34  ; field
  %t95 = load i32, ptr %t94  ; .Hash_First
  %t97 = load {ptr, ptr}, ptr %stored_s11990
  %a.bounds.98 = extractvalue {ptr, ptr} %t97, 1
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %t101 = icmp slt i32 %t95, %a1.first.86
  %t102 = icmp sgt i32 %t95, %a1.last.88
  %t103 = or i1 %t101, %t102
  %t104 = icmp slt i32 %a1.last.100, %a1.first.86
  %t105 = or i1 %t103, %t104
  %t106 = icmp sgt i32 %a1.last.100, %a1.last.88
  %t107 = or i1 %t105, %t106
  %t108 = icmp sle i32 %t95, %a1.last.100
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L284, label %L285, !prof !0
L284:
  br label %L277  ; slice bound outside array
L285:
  %t110 = sub i32 %t95, %a1.first.86
  %slice.data.111 = getelementptr inbounds [1 x i8], ptr %a.data.83, i32 %t110  ; &A (slice'FIRST)
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.slot.112, i32 0
  store i32 %t95, ptr %a1.first.addr.113
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.slot.112, i32 1
  store i32 %a1.last.100, ptr %a1.last.addr.114
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %slice.data.111, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr %a.bounds.slot.112, 1
  store {ptr, ptr} %fat.116, ptr %t117
  store ptr %t117, ptr %hash_text__renamed_addr_s11994
  ; [sparrow-crypto-passwords.adb:184:10]
  ; VAR Salt : {ptr, ptr}
  ; apply Decoded_Length (function)
  %t119 = load ptr, ptr %salt_text__renamed_addr_s11992  ; renamed address
  %fat.120 = load {ptr, ptr}, ptr %t119
  %a.bounds.121 = extractvalue {ptr, ptr} %fat.120, 1
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  %a1.first.123 = load i32, ptr %a1.first.addr.122
  %a1.last.addr.124 = getelementptr inbounds i32, ptr %a.bounds.121, i32 1
  %a1.last.125 = load i32, ptr %a1.last.addr.124
  %t126 = sext i32 %a1.first.123 to i64
  %t127 = sext i32 %a1.last.125 to i64
  %t128 = sub i64 %t127, %t126
  %t129 = add i64 %t128, 1
  %t130 = icmp sgt i64 %t126, %t127
  %t131 = select i1 %t130, i64 0, i64 %t129
  %t134 = sext i32 0 to i64
  %t135 = sext i32 2147483647 to i64
  %t136 = icmp sge i64 %t131, %t134
  %t137 = icmp sle i64 %t131, %t135
  %t138 = and i1 %t136, %t137
  br i1 %t138, label %L287, label %L286, !prof !1
L286:
  br label %L277  ; bound check
L287:
  %t139 = trunc i64 %t131 to i32
  %t140 = call i32 @sparrow__base64__decoded_length_s2598070833(i32 %t139)
  %t144 = icmp slt i32 1, 1
  %t145 = icmp sgt i32 %t140, 2147483647
  %t146 = or i1 %t144, %t145
  %t147 = icmp sle i32 1, %t140
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L288, label %L289, !prof !0
L288:
  br label %L277  ; index range not compatible with index subtype
L289:
  %t150 = sext i32 1 to i64
  %t151 = sext i32 %t140 to i64
  %t152 = sub i64 %t151, %t150
  %t153 = add i64 %t152, 1
  %t154 = icmp sgt i64 %t150, %t151
  %t155 = select i1 %t154, i64 0, i64 %t153
  %t156 = mul i64 %t155, 1
  %t157 = icmp ugt i64 %t156, 2147483647
  br i1 %t157, label %L290, label %L291, !prof !0
L290:
  br label %L292
L292:
  %t158 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t158)  ; array object size exceeds INTEGER range
  unreachable
L291:
  %stack.now.159 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.160 = ptrtoint ptr %stack.now.159 to i64
  %frame.reaches = sub i64 %stack.now.addr.160, %t156  ; where this frame reaches
  %stack.floor.162 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.163 = icmp ugt i64 %frame.reaches, %stack.floor.162
  br i1 %stack.fits.163, label %L294, label %L293, !prof !1  ; stack extent probe
L293:
  call void @__ada_stack_check(i64 %t156)  ; storage exhaustion check
  br label %L294
L294:
  %t164 = alloca i8, i64 %t156, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t164)
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.slot.165, i32 0
  store i32 1, ptr %a1.first.addr.166
  %a1.last.addr.167 = getelementptr inbounds i32, ptr %a.bounds.slot.165, i32 1
  store i32 %t140, ptr %a1.last.addr.167
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr %a.bounds.slot.165, 1
  store {ptr, ptr} %fat.169, ptr %salt_s11996
  ; [sparrow-crypto-passwords.adb:185:10]
  ; VAR Expected : {ptr, ptr}
  ; apply Decoded_Length (function)
  %t171 = load ptr, ptr %hash_text__renamed_addr_s11994  ; renamed address
  %fat.172 = load {ptr, ptr}, ptr %t171
  %a.bounds.173 = extractvalue {ptr, ptr} %fat.172, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t178 = sext i32 %a1.first.175 to i64
  %t179 = sext i32 %a1.last.177 to i64
  %t180 = sub i64 %t179, %t178
  %t181 = add i64 %t180, 1
  %t182 = icmp sgt i64 %t178, %t179
  %t183 = select i1 %t182, i64 0, i64 %t181
  %t186 = sext i32 0 to i64
  %t187 = sext i32 2147483647 to i64
  %t188 = icmp sge i64 %t183, %t186
  %t189 = icmp sle i64 %t183, %t187
  %t190 = and i1 %t188, %t189
  br i1 %t190, label %L296, label %L295, !prof !1
L295:
  br label %L277  ; bound check
L296:
  %t191 = trunc i64 %t183 to i32
  %t192 = call i32 @sparrow__base64__decoded_length_s2598070833(i32 %t191)
  %t196 = icmp slt i32 1, 1
  %t197 = icmp sgt i32 %t192, 2147483647
  %t198 = or i1 %t196, %t197
  %t199 = icmp sle i32 1, %t192
  %t200 = and i1 %t198, %t199
  br i1 %t200, label %L297, label %L298, !prof !0
L297:
  br label %L277  ; index range not compatible with index subtype
L298:
  %t202 = sext i32 1 to i64
  %t203 = sext i32 %t192 to i64
  %t204 = sub i64 %t203, %t202
  %t205 = add i64 %t204, 1
  %t206 = icmp sgt i64 %t202, %t203
  %t207 = select i1 %t206, i64 0, i64 %t205
  %t208 = mul i64 %t207, 1
  %t209 = icmp ugt i64 %t208, 2147483647
  br i1 %t209, label %L299, label %L300, !prof !0
L299:
  br label %L292  ; array object size exceeds INTEGER range
L300:
  %stack.now.210 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.211 = ptrtoint ptr %stack.now.210 to i64
  %frame.reaches.212 = sub i64 %stack.now.addr.211, %t208  ; where this frame reaches
  %stack.floor.213 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.214 = icmp ugt i64 %frame.reaches.212, %stack.floor.213
  br i1 %stack.fits.214, label %L302, label %L301, !prof !1  ; stack extent probe
L301:
  call void @__ada_stack_check(i64 %t208)  ; storage exhaustion check
  br label %L302
L302:
  %t215 = alloca i8, i64 %t208, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t215)
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 0
  store i32 1, ptr %a1.first.addr.217
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 1
  store i32 %t192, ptr %a1.last.addr.218
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %t215, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr %a.bounds.slot.216, 1
  store {ptr, ptr} %fat.220, ptr %expected_s11997
  ; [sparrow-crypto-passwords.adb:186:10]
  ; VAR Salt_Last : i32
  ; [sparrow-crypto-passwords.adb:187:10]
  ; VAR Hash_Last : i32
  ; [sparrow-crypto-passwords.adb:188:10]
  ; VAR Salt_Valid : i8
  ; [sparrow-crypto-passwords.adb:189:10]
  ; VAR Hash_Valid : i8
  ; [sparrow-crypto-passwords.adb:191:10]
  ; CALL Decode
  ; apply Decode (procedure)
  %t221 = load ptr, ptr %salt_text__renamed_addr_s11992  ; renamed address
  %fat.222 = load {ptr, ptr}, ptr %t221
  %t226 = load i32, ptr %salt_last_s11998
  store i32 %t226, ptr %t225  ; copy-in
  %t229 = load i8, ptr %salt_valid_s12000
  store i8 %t229, ptr %t228  ; copy-in
  call void @sparrow__base64__decode_s4034653504({ptr, ptr} %fat.222, ptr %salt_s11996, ptr %t225, ptr %t228, i8 0)
  %t231 = load i32, ptr %t225  ; copy-out
  %t234 = icmp sge i32 %t231, 0
  %t235 = icmp sle i32 %t231, 2147483647
  %t236 = and i1 %t234, %t235
  br i1 %t236, label %L304, label %L303, !prof !1
L303:
  br label %L277  ; bound check
L304:
  store i32 %t231, ptr %salt_last_s11998  ; OUT param copy-back
  %t237 = load i8, ptr %t228  ; copy-out
  %t240 = sext i8 %t237 to i32
  %t241 = icmp sge i32 %t240, 0
  %t242 = icmp sle i32 %t240, 1
  %t243 = and i1 %t241, %t242
  br i1 %t243, label %L306, label %L305, !prof !1
L305:
  br label %L277  ; bound check
L306:
  store i8 %t237, ptr %salt_valid_s12000  ; OUT param copy-back
  ; [sparrow-crypto-passwords.adb:192:10]
  ; CALL Decode
  ; apply Decode (procedure)
  %t244 = load ptr, ptr %hash_text__renamed_addr_s11994  ; renamed address
  %fat.245 = load {ptr, ptr}, ptr %t244
  %t249 = load i32, ptr %hash_last_s11999
  store i32 %t249, ptr %t248  ; copy-in
  %t252 = load i8, ptr %hash_valid_s12001
  store i8 %t252, ptr %t251  ; copy-in
  call void @sparrow__base64__decode_s4034653504({ptr, ptr} %fat.245, ptr %expected_s11997, ptr %t248, ptr %t251, i8 0)
  %t254 = load i32, ptr %t248  ; copy-out
  %t257 = icmp sge i32 %t254, 0
  %t258 = icmp sle i32 %t254, 2147483647
  %t259 = and i1 %t257, %t258
  br i1 %t259, label %L308, label %L307, !prof !1
L307:
  br label %L277  ; bound check
L308:
  store i32 %t254, ptr %hash_last_s11999  ; OUT param copy-back
  %t260 = load i8, ptr %t251  ; copy-out
  %t263 = sext i8 %t260 to i32
  %t264 = icmp sge i32 %t263, 0
  %t265 = icmp sle i32 %t263, 1
  %t266 = and i1 %t264, %t265
  br i1 %t266, label %L310, label %L309, !prof !1
L309:
  br label %L277  ; bound check
L310:
  store i8 %t260, ptr %hash_valid_s12001  ; OUT param copy-back
  ; [sparrow-crypto-passwords.adb:193:10]
  ; IF statement
  ; -- evaluate condition
  %t267 = load i8, ptr %salt_valid_s12000
  %t269 = icmp ne i8 %t267, 0
  %t270 = xor i1 %t269, 1
  %t268 = zext i1 %t270 to i8
  %t271 = icmp ne i8 %t268, 0
  br label %Lorelse_check314
Lorelse_check314:
  br i1 %t271, label %Lorelse_done313, label %Lorelse_right312
Lorelse_right312:
  %t272 = load i8, ptr %hash_valid_s12001
  %t274 = icmp ne i8 %t272, 0
  %t275 = xor i1 %t274, 1
  %t273 = zext i1 %t275 to i8
  %t276 = icmp ne i8 %t273, 0
  br label %Lorelse_merge315
Lorelse_merge315:
  br label %Lorelse_done313
Lorelse_done313:
  %t277 = phi i1 [ true, %Lorelse_check314 ], [ %t276, %Lorelse_merge315 ]
  %t278 = zext i1 %t277 to i8
  %t279 = icmp ne i8 %t278, 0
  br label %Lorelse_check318
Lorelse_check318:
  br i1 %t279, label %Lorelse_done317, label %Lorelse_right316
Lorelse_right316:
  %t280 = load i32, ptr %salt_last_s11998
  %t281 = add i32 0, 8
  %t282 = icmp slt i32 %t280, %t281
  %t283 = zext i1 %t282 to i8
  %t284 = icmp ne i8 %t283, 0
  br label %Lorelse_merge319
Lorelse_merge319:
  br label %Lorelse_done317
Lorelse_done317:
  %t285 = phi i1 [ true, %Lorelse_check318 ], [ %t284, %Lorelse_merge319 ]
  %t286 = zext i1 %t285 to i8
  %t287 = icmp ne i8 %t286, 0
  br label %Lorelse_check322
Lorelse_check322:
  br i1 %t287, label %Lorelse_done321, label %Lorelse_right320
Lorelse_right320:
  %t288 = load i32, ptr %hash_last_s11999
  %t289 = add i32 0, 4
  %t290 = add i32 0, 1024
  %t291 = icmp sge i32 %t288, %t289
  %t292 = icmp sle i32 %t288, %t290
  %t293 = and i1 %t291, %t292
  %t294 = xor i1 %t293, 1
  %t295 = zext i1 %t294 to i8
  %t296 = icmp ne i8 %t295, 0
  br label %Lorelse_merge323
Lorelse_merge323:
  br label %Lorelse_done321
Lorelse_done321:
  %t297 = phi i1 [ true, %Lorelse_check322 ], [ %t296, %Lorelse_merge323 ]
  %t298 = zext i1 %t297 to i8
  %t299 = icmp ne i8 %t298, 0
  br i1 %t299, label %L324, label %L325  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L324:
  ; [sparrow-crypto-passwords.adb:194:13]
  ; RETURN from Verify
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.301 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.301)  ; leaving every secondary stack master
  ret i8 0
L325:
  br label %L311
  ; -- END IF
L311:
  ; [sparrow-crypto-passwords.adb:196:10]
  ; RETURN from Verify
  ; apply Constant_Time_Equal (function)
  ; apply Derive (function)
  %t303 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t304 = load i8, ptr %t303  ; .Valid
  %t306 = icmp eq i8 %t304, 1
  br i1 %t306, label %L327, label %L326, !prof !1
L326:
  br label %L277  ; discriminant check failed
L327:
  %t307 = getelementptr i8, ptr %parts_s11991, i64 1  ; field
  %t308 = load i8, ptr %t307  ; .Kind
  %t309 = load {ptr, ptr}, ptr %password_s11989
  ; apply Salt (symbol)
  %t310 = load {ptr, ptr}, ptr %salt_s11996
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = add i32 0, 1
  %t318 = load i32, ptr %salt_last_s11998
  %t319 = icmp slt i32 %t317, %a1.first.314
  %t320 = icmp sgt i32 %t317, %a1.last.316
  %t321 = or i1 %t319, %t320
  %t322 = icmp slt i32 %t318, %a1.first.314
  %t323 = or i1 %t321, %t322
  %t324 = icmp sgt i32 %t318, %a1.last.316
  %t325 = or i1 %t323, %t324
  %t326 = icmp sle i32 %t317, %t318
  %t327 = and i1 %t325, %t326
  br i1 %t327, label %L328, label %L329, !prof !0
L328:
  br label %L277  ; slice bound outside array
L329:
  %t328 = sub i32 %t317, %a1.first.314
  %slice.data.329 = getelementptr inbounds [1 x i8], ptr %a.data.311, i32 %t328  ; &A (slice'FIRST)
  %a1.first.addr.331 = getelementptr inbounds i32, ptr %a.bounds.slot.330, i32 0
  store i32 %t317, ptr %a1.first.addr.331
  %a1.last.addr.332 = getelementptr inbounds i32, ptr %a.bounds.slot.330, i32 1
  store i32 %t318, ptr %a1.last.addr.332
  %fat.data.333 = insertvalue {ptr, ptr} undef, ptr %slice.data.329, 0
  %fat.334 = insertvalue {ptr, ptr} %fat.data.333, ptr %a.bounds.slot.330, 1
  %t335 = load i32, ptr %hash_last_s11999
  %t338 = icmp sge i32 %t335, 1
  %t339 = icmp sle i32 %t335, 2147483647
  %t340 = and i1 %t338, %t339
  br i1 %t340, label %L331, label %L330, !prof !1
L330:
  br label %L277  ; bound check
L331:
  %t342 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t343 = load i8, ptr %t342  ; .Valid
  %t345 = icmp eq i8 %t343, 1
  br i1 %t345, label %L333, label %L332, !prof !1
L332:
  br label %L277  ; discriminant check failed
L333:
  %t346 = getelementptr i8, ptr %parts_s11991, i64 2  ; field
  %t348 = getelementptr i8, ptr %parts_s11991, i64 0  ; field
  %t349 = load i8, ptr %t348  ; .Valid
  %t351 = icmp eq i8 %t349, 1
  br i1 %t351, label %L335, label %L334, !prof !1
L334:
  br label %L277  ; discriminant check failed
L335:
  %t352 = getelementptr i8, ptr %parts_s11991, i64 14  ; field
  %t353 = call {ptr, ptr} @sparrow__crypto__passwords__derive_s3398183452(i8 %t308, {ptr, ptr} %t309, {ptr, ptr} %fat.334, i32 %t335, ptr %t346, ptr %t352)
  ; apply Expected (symbol)
  %t354 = load {ptr, ptr}, ptr %expected_s11997
  %a.data.355 = extractvalue {ptr, ptr} %t354, 0
  %a.bounds.356 = extractvalue {ptr, ptr} %t354, 1
  %a1.first.addr.357 = getelementptr inbounds i32, ptr %a.bounds.356, i32 0
  %a1.first.358 = load i32, ptr %a1.first.addr.357
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.356, i32 1
  %a1.last.360 = load i32, ptr %a1.last.addr.359
  %t361 = add i32 0, 1
  %t362 = load i32, ptr %hash_last_s11999
  %t363 = icmp slt i32 %t361, %a1.first.358
  %t364 = icmp sgt i32 %t361, %a1.last.360
  %t365 = or i1 %t363, %t364
  %t366 = icmp slt i32 %t362, %a1.first.358
  %t367 = or i1 %t365, %t366
  %t368 = icmp sgt i32 %t362, %a1.last.360
  %t369 = or i1 %t367, %t368
  %t370 = icmp sle i32 %t361, %t362
  %t371 = and i1 %t369, %t370
  br i1 %t371, label %L336, label %L337, !prof !0
L336:
  br label %L277  ; slice bound outside array
L337:
  %t372 = sub i32 %t361, %a1.first.358
  %slice.data.373 = getelementptr inbounds [1 x i8], ptr %a.data.355, i32 %t372  ; &A (slice'FIRST)
  %a1.first.addr.375 = getelementptr inbounds i32, ptr %a.bounds.slot.374, i32 0
  store i32 %t361, ptr %a1.first.addr.375
  %a1.last.addr.376 = getelementptr inbounds i32, ptr %a.bounds.slot.374, i32 1
  store i32 %t362, ptr %a1.last.addr.376
  %fat.data.377 = insertvalue {ptr, ptr} undef, ptr %slice.data.373, 0
  %fat.378 = insertvalue {ptr, ptr} %fat.data.377, ptr %a.bounds.slot.374, 1
  %t379 = call i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr} %t353, {ptr, ptr} %fat.378)
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.380 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.380)  ; leaving every secondary stack master
  ret i8 %t379
}


; ============================================================
; FUNCTION Needs_Rehash
  ; [sparrow-crypto-passwords.adb:202:4]
; ============================================================
define i8 @sparrow__crypto__passwords__needs_rehash_s2552087171({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(12) %p1, ptr nonnull readonly nocapture dereferenceable(12) %p2) {
entry:
  %stored_s12002 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %parts_s12005 = alloca [38 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L339, label %L338, !prof !1  ; stack extent probe
L338:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L339
L339:
  store {ptr, ptr} %p0, ptr %stored_s12002
  %using_s12003 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %fallback_s12004 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-passwords.adb:207:7]
  ; CONST Parts : ptr
  ; apply Parse (function)
  %t8 = load {ptr, ptr}, ptr %stored_s12002
  %t9 = call ptr @sparrow__crypto__passwords__parse_s2942108026({ptr, ptr} %t8)
  call void @llvm.memmove.p0.p0.i64(ptr %parts_s12005, ptr %t9, i64 38, i1 false)
  ; [sparrow-crypto-passwords.adb:209:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = getelementptr i8, ptr %parts_s12005, i64 0  ; field
  %t13 = load i8, ptr %t12  ; .Valid
  %t15 = icmp ne i8 %t13, 0
  %t16 = xor i1 %t15, 1
  %t14 = zext i1 %t16 to i8
  %t17 = icmp ne i8 %t14, 0
  br label %Lorelse_check343
Lorelse_check343:
  br i1 %t17, label %Lorelse_done342, label %Lorelse_right341
Lorelse_right341:
  %t19 = getelementptr i8, ptr %parts_s12005, i64 0  ; field
  %t20 = load i8, ptr %t19  ; .Valid
  %t22 = icmp eq i8 %t20, 1
  br i1 %t22, label %L345, label %L344, !prof !1
L344:
  br label %L346
L346:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; discriminant check failed
  unreachable
L345:
  %t24 = getelementptr i8, ptr %parts_s12005, i64 1  ; field
  %t25 = load i8, ptr %t24  ; .Kind
  %t26 = call i8 @sparrow__crypto__passwords__preferred_s2239471012()
  %t27 = icmp ne i8 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge347
Lorelse_merge347:
  br label %Lorelse_done342
Lorelse_done342:
  %t30 = phi i1 [ true, %Lorelse_check343 ], [ %t29, %Lorelse_merge347 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L348, label %L349  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L348:
  ; [sparrow-crypto-passwords.adb:210:10]
  ; RETURN from Needs_Rehash
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 1
L349:
  br label %L340
  ; -- END IF
L340:
  ; [sparrow-crypto-passwords.adb:212:7]
  ; RETURN from Needs_Rehash
  ; [sparrow-crypto-passwords.adb:212:15]
  ; CASE expression
  ; -- evaluate selecting expression
  %t36 = getelementptr i8, ptr %parts_s12005, i64 0  ; field
  %t37 = load i8, ptr %t36  ; .Valid
  %t39 = icmp eq i8 %t37, 1
  br i1 %t39, label %L352, label %L351, !prof !1
L351:
  br label %L346  ; discriminant check failed
L352:
  %t40 = getelementptr i8, ptr %parts_s12005, i64 1  ; field
  %t41 = load i8, ptr %t40  ; .Kind
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t41, label %L353 [ i8 0, label %L354 i8 1, label %L355 ]
  ; -- CASE expression alternatives
L354:
  %t43 = getelementptr i8, ptr %parts_s12005, i64 2  ; field
  %t45 = call i1 @_ada_eq_Cost_457(ptr %t43, ptr %using_s12003)
  %t46 = xor i1 %t45, 1
  %t47 = zext i1 %t46 to i8
  br label %L356
L356:
  br label %L350
L355:
  %t49 = getelementptr i8, ptr %parts_s12005, i64 14  ; field
  %t51 = call i1 @_ada_eq_Fallback_Cost_458(ptr %t49, ptr %fallback_s12004)
  %t52 = xor i1 %t51, 1
  %t53 = zext i1 %t52 to i8
  br label %L357
L357:
  br label %L350
L353:
  br label %L346  ; case expression: no alternative covers the selecting expression
L350:
  %t54 = phi i8 [ %t47, %L356 ], [ %t53, %L357 ]
  %ss.mark.held.55 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.55)  ; leaving every secondary stack master
  ret i8 %t54
}


; Package body elaboration
define void @sparrow__crypto__passwords___elab() {
entry:
  ; elaborate Default_Cost
  %t6 = getelementptr i8, ptr @sparrow__crypto__passwords__default_cost, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 19456
  %t11 = icmp sge i32 %t8, 8
  %t12 = icmp sle i32 %t8, 4194304
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L361, label %L360, !prof !1
L360:
  br label %L362
L362:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L361:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %t6, i64 4  ; field
  %t16 = add i32 0, 2
  %t19 = icmp sge i32 %t16, 1
  %t20 = icmp sle i32 %t16, 1000
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L364, label %L363, !prof !1
L363:
  br label %L362  ; bound check
L364:
  store i32 %t16, ptr %t15
  %t22 = getelementptr i8, ptr %t6, i64 8  ; field
  %t23 = add i32 0, 1
  %t26 = icmp sge i32 %t23, 1
  %t27 = icmp sle i32 %t23, 64
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L366, label %L365, !prof !1
L365:
  br label %L362  ; bound check
L366:
  store i32 %t23, ptr %t22
  ; elaborate Default_Fallback
  %t30 = getelementptr i8, ptr @sparrow__crypto__passwords__default_fallback, i64 0
  %t31 = getelementptr i8, ptr %t30, i64 0  ; field
  %t32 = add i32 0, 15
  %t35 = icmp sge i32 %t32, 1
  %t36 = icmp sle i32 %t32, 24
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L368, label %L367, !prof !1
L367:
  br label %L362  ; bound check
L368:
  store i32 %t32, ptr %t31
  %t38 = getelementptr i8, ptr %t30, i64 4  ; field
  %t39 = add i32 0, 8
  %t42 = icmp sge i32 %t39, 1
  %t43 = icmp sle i32 %t39, 64
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L370, label %L369, !prof !1
L369:
  br label %L362  ; bound check
L370:
  store i32 %t39, ptr %t38
  %t45 = getelementptr i8, ptr %t30, i64 8  ; field
  %t46 = add i32 0, 3
  %t49 = icmp sge i32 %t46, 1
  %t50 = icmp sle i32 %t46, 16
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L372, label %L371, !prof !1
L371:
  br label %L362  ; bound check
L372:
  store i32 %t46, ptr %t45
  store i1 true, ptr @sparrow__crypto__passwords__hash_s3321507655.elab  ; Hash body elaborated
  store i1 true, ptr @sparrow__crypto__passwords__verify_s3429916118.elab  ; Verify body elaborated
  store i1 true, ptr @sparrow__crypto__passwords__needs_rehash_s2552087171.elab  ; Needs_Rehash body elaborated
  store i1 true, ptr @sparrow__crypto__passwords.elab  ; Passwords body elaborated
  ret void
}


; String constants
@sparrow__crypto__passwords.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__preferred_s2239471012.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__memory_of_s4247392432.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__hash_s3321507655.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__verify_s3429916118.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__needs_rehash_s2552087171.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__prefix_of_s3432012194.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__separators_of_s2973329932.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__unpadded_s2511072277.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__image_s4000210170.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__derive_s3398183452.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [70 x i8] c"this password hash is Argon2id, which needs OpenSSL 3.2 or later; the ", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 70]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [43 x i8] c"OpenSSL this program loaded only has scrypt", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 43]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [3 x i8] c",t=", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [3 x i8] c",p=", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [3 x i8] c",r=", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [3 x i8] c",p=", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [1 x i8] c"$", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c"$", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@sparrow__crypto__passwords__starts_with_s3429916118.elab = linkonce_odr global i1 false
@sparrow__crypto__passwords__parse_s2942108026.elab = linkonce_odr global i1 false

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
  br i1 %stack.fits, label %L764, label %L763, !prof !1  ; stack extent probe
L763:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L764
L764:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L766, label %L765, !prof !1
L765:
  br label %L767
L767:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L766:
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
; Implicit equality for type Cost
define internal i1 @_ada_eq_Cost_457(ptr %0, ptr %1) {
entry:
  %t2 = getelementptr i8, ptr %0, i64 0
  %t3 = getelementptr i8, ptr %1, i64 0
  %t4 = call i32 @memcmp (ptr %t2, ptr %t3, i64 12)
  %t5 = icmp eq i32 %t4, 0
  ret i1 %t5
}

; Implicit equality for type Fallback_Cost
define internal i1 @_ada_eq_Fallback_Cost_458(ptr %0, ptr %1) {
entry:
  %t2 = getelementptr i8, ptr %0, i64 0
  %t3 = getelementptr i8, ptr %1, i64 0
  %t4 = call i32 @memcmp (ptr %t2, ptr %t3, i64 12)
  %t5 = icmp eq i32 %t4, 0
  ret i1 %t5
}

declare i8 @sparrow__crypto__key_derivation__argon2_available_s2215151940()  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__crypto__key_derivation__argon2id_s2251599003({ptr, ptr}, {ptr, ptr}, i32, i32, i32, i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__crypto__key_derivation__scrypt_s2251599003({ptr, ptr}, {ptr, ptr}, i32, i32, i32, i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__base64__decoded_length_s2598070833(i32)  ; SEPARATE-boundary callee
declare i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 2}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 3}
