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
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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

  ; [sparrow-http-requests.ads:87:4]
  ; CONST Max_Parameters : i32

; ============================================================
; FUNCTION Client_Address
  ; [sparrow-http-requests.ads:135:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12269 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:135:72]
  ; RETURN from Client_Address
  %t6 = getelementptr i8, ptr %this_s12269, i64 1602  ; field
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %this_s12269, i64 1647  ; field
  %t10 = load i32, ptr %t9  ; .Client_Length
  %t13 = icmp slt i32 %t7, 1
  %t14 = icmp sgt i32 %t7, 45
  %t15 = or i1 %t13, %t14
  %t16 = icmp slt i32 %t10, 1
  %t17 = or i1 %t15, %t16
  %t18 = icmp sgt i32 %t10, 45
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
; FUNCTION Body_Streamed
  ; [sparrow-http-requests.ads:136:4]
; ============================================================
define i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12270 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:136:67]
  ; RETURN from Body_Streamed
  %t6 = getelementptr i8, ptr %this_s12270, i64 1601  ; field
  %t7 = load i8, ptr %t6  ; .Streamed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Context
  ; [sparrow-http-requests.ads:138:4]
; ============================================================
define ptr @sparrow__http__requests__context_s4248556584(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  %this_s12271 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:138:66]
  ; RETURN from Context
  %t5 = call ptr @__ada_sec_stack_alloc(i64 159)  ; the result, built where it is returned
  %t7 = getelementptr i8, ptr %this_s12271, i64 1442  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t7, i64 159, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; FUNCTION Worker
  ; [sparrow-http-requests.ads:139:4]
; ============================================================
define i16 @sparrow__http__requests__worker_s3755308694(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12272 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:139:72]
  ; RETURN from Worker
  %t6 = getelementptr i8, ptr %this_s12272, i64 1442  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load i16, ptr %t7  ; .Worker
  ; bound check omitted: the operands confine the value to Worker_Count
  ret i16 %t8
}


; ============================================================
; FUNCTION Now
  ; [sparrow-http-requests.ads:140:4]
; ============================================================
define i64 @sparrow__http__requests__now_s2724145426(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12273 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:140:83]
  ; RETURN from Now
  %t6 = getelementptr i8, ptr %this_s12273, i64 1442  ; field
  %t7 = getelementptr i8, ptr %t6, i64 2  ; field
  %t8 = load i64, ptr %t7  ; .Now
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ret i64 %t8
}


; ============================================================
; FUNCTION Connection
  ; [sparrow-http-requests.ads:141:4]
; ============================================================
define i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12274 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:141:77]
  ; RETURN from Connection
  %t6 = getelementptr i8, ptr %this_s12274, i64 1442  ; field
  %t7 = getelementptr i8, ptr %t6, i64 10  ; field
  %t8 = load i128, ptr %t7, align 1  ; the result travels in registers
  ret i128 %t8
}


; ============================================================
; FUNCTION Trace
  ; [sparrow-http-requests.ads:142:4]
; ============================================================
define ptr @sparrow__http__requests__trace_s2548968521(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  %this_s12275 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:142:72]
  ; RETURN from Trace
  %t5 = call ptr @__ada_sec_stack_alloc(i64 133)  ; the result, built where it is returned
  %t7 = getelementptr i8, ptr %this_s12275, i64 1442  ; field
  %t8 = getelementptr i8, ptr %t7, i64 26  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t8, i64 133, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; FUNCTION Is_Empty
  ; [sparrow-http-requests.ads:144:4]
; ============================================================
define i8 @sparrow__http__requests__is_empty_s3092824268(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12276 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.ads:144:74]
  ; RETURN from Is_Empty
  %t6 = getelementptr i8, ptr %this_s12276, i64 0  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t7  ; .Data
  %t9 = inttoptr i64 0 to ptr
  %t11 = extractvalue {ptr, ptr} %t8, 0
  %t10 = icmp eq ptr %t11, %t9
  %t12 = zext i1 %t10 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t12
}


; ============================================================
; FUNCTION Bytes
  ; [sparrow-http-requests.adb:7:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L21, label %L20, !prof !1  ; stack extent probe
L20:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L21
L21:
  %this_s12278 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:8:7]
  ; RETURN from Bytes
  ; [sparrow-http-requests.adb:8:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Valid (function)
  %t6 = getelementptr i8, ptr %this_s12278, i64 0  ; field
  %t7 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L23, label %L24  ; IF expression condition
L23:
  ; apply Content (function)
  %t10 = getelementptr i8, ptr %this_s12278, i64 0  ; field
  %t11 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t10)
  br label %L25
L25:
  br label %L22
L24:
  %t12 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  br label %L26
L26:
  br label %L22
L22:
  %t15 = phi {ptr, ptr} [ %t11, %L25 ], [ %fat, %L26 ]
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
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
  %t28 = mul i64 %t27, 1
  %a.block.bytes = add i64 %t28, 8  ; bounds and elements together
  %a.bounds.30 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.31 = getelementptr i8, ptr %a.bounds.30, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.30, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.31, ptr %a.data, i64 %t28, i1 false)
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %a.data.31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr %a.bounds.30, 1
  ret {ptr, ptr} %fat.33
}


; ============================================================
; FUNCTION Loaded
  ; [sparrow-http-requests.adb:10:4]
; ============================================================
define i8 @sparrow__http__requests__loaded_s3092824268(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L28, label %L27, !prof !1  ; stack extent probe
L27:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L28
L28:
  %this_s12280 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:11:43]
  ; RETURN from Loaded
  %t8 = getelementptr i8, ptr %this_s12280, i64 21  ; field
  %t9 = getelementptr i8, ptr %t8, i64 0  ; field
  %t10 = load i8, ptr %t9  ; .Outcome
  %t12 = icmp eq i8 %t10, 0
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_check31
Landthen_check31:
  br i1 %t14, label %Landthen_right29, label %Landthen_done30
Landthen_right29:
  ; apply Consistent (function)
  %t16 = getelementptr i8, ptr %this_s12280, i64 21  ; field
  ; apply Bytes (function)
  %t18 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12280)
  %t19 = call i8 @sparrow__http__parser__consistent_s3528442904(ptr %t16, {ptr, ptr} %t18)
  %t20 = icmp ne i8 %t19, 0
  br label %Landthen_merge32
Landthen_merge32:
  br label %Landthen_done30
Landthen_done30:
  %t21 = phi i1 [ false, %Landthen_check31 ], [ %t20, %Landthen_merge32 ]
  %t22 = zext i1 %t21 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t22
}


; ============================================================
; FUNCTION Decoded
  ; [sparrow-http-requests.adb:14:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__decoded_s2591680588({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1, i8 %p2) {
entry:
  %source_s12282 = alloca {ptr, ptr}
  %plus_is_space_s12284 = alloca i8
  %into_s12285 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12286 = alloca i32
  %valid_s12287 = alloca i8, align 4
  %t79 = alloca i32  ; copy-in/copy-out temp
  %t82 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.120 = alloca [2 x i32]  ; bounds for 1 dims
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
  store {ptr, ptr} %p0, ptr %source_s12282
  %item_s12283 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %plus_is_space_s12284
  ; [sparrow-http-requests.adb:15:7]
  ; VAR Into : {ptr, ptr}
  ; apply Length (function)
  %t6 = call i32 @sparrow__encoding__length_s3860430708(ptr %item_s12283)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L35, label %L36, !prof !0
L35:
  br label %L37
L37:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L36:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L38, label %L39, !prof !0
L38:
  br label %L40
L40:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L39:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L42, label %L41, !prof !1  ; stack extent probe
L41:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L42
L42:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %into_s12285
  ; [sparrow-http-requests.adb:16:7]
  ; VAR Last : i32
  ; [sparrow-http-requests.adb:17:7]
  ; VAR Valid : i8
  ; [sparrow-http-requests.adb:19:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t38 = call i32 @sparrow__encoding__length_s3860430708(ptr %item_s12283)
  %t39 = add i32 0, 0
  %t40 = icmp eq i32 %t38, %t39
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br label %Lorelse_check46
Lorelse_check46:
  br i1 %t42, label %Lorelse_done45, label %Lorelse_right44
Lorelse_right44:
  ; apply Within (function)
  %t44 = load {ptr, ptr}, ptr %source_s12282
  %t45 = call i8 @sparrow__encoding__within_s3296041068(ptr %item_s12283, {ptr, ptr} %t44)
  %t47 = icmp ne i8 %t45, 0
  %t48 = xor i1 %t47, 1
  %t46 = zext i1 %t48 to i8
  %t49 = icmp ne i8 %t46, 0
  br label %Lorelse_merge47
Lorelse_merge47:
  br label %Lorelse_done45
Lorelse_done45:
  %t50 = phi i1 [ true, %Lorelse_check46 ], [ %t49, %Lorelse_merge47 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L48, label %L49  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L48:
  ; [sparrow-http-requests.adb:20:10]
  ; RETURN from Decoded
  %t53 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.54 = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat.55 = insertvalue {ptr, ptr} %fat.data.54, ptr @.bnd2, 1
  %a.data = extractvalue {ptr, ptr} %fat.55, 0
  %a.bounds = extractvalue {ptr, ptr} %fat.55, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.60
  %t62 = sext i32 %a1.first to i64
  %t63 = sext i32 %a1.last to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t68 = mul i64 %t67, 1
  %a.block.bytes = add i64 %t68, 8  ; bounds and elements together
  %a.bounds.70 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.71 = getelementptr i8, ptr %a.bounds.70, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.70, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.71, ptr %a.data, i64 %t68, i1 false)
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %a.data.71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr %a.bounds.70, 1
  ret {ptr, ptr} %fat.73
L49:
  br label %L43
  ; -- END IF
L43:
  ; [sparrow-http-requests.adb:22:7]
  ; CALL Percent_Decode
  ; apply Percent_Decode (procedure)
  ; apply Slice (function)
  %t74 = load {ptr, ptr}, ptr %source_s12282
  %t76 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t74, ptr %item_s12283)
  %t80 = load i32, ptr %last_s12286
  store i32 %t80, ptr %t79  ; copy-in
  %t83 = load i8, ptr %valid_s12287
  store i8 %t83, ptr %t82  ; copy-in
  %t84 = load i8, ptr %plus_is_space_s12284, !range !7
  call void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr} %t76, ptr %into_s12285, ptr %t79, ptr %t82, i8 %t84)
  %t85 = load i32, ptr %t79  ; copy-out
  %t88 = icmp sge i32 %t85, 0
  %t89 = icmp sle i32 %t85, 2147483647
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L51, label %L50, !prof !1
L50:
  br label %L37  ; bound check
L51:
  store i32 %t85, ptr %last_s12286  ; OUT param copy-back
  %t91 = load i8, ptr %t82  ; copy-out
  %t94 = sext i8 %t91 to i32
  %t95 = icmp sge i32 %t94, 0
  %t96 = icmp sle i32 %t94, 1
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L53, label %L52, !prof !1
L52:
  br label %L37  ; bound check
L53:
  store i8 %t91, ptr %valid_s12287  ; OUT param copy-back
  ; [sparrow-http-requests.adb:23:7]
  ; RETURN from Decoded
  ; [sparrow-http-requests.adb:23:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t98 = load i8, ptr %valid_s12287
  %t99 = icmp ne i8 %t98, 0
  br i1 %t99, label %L55, label %L56  ; IF expression condition
L55:
  ; apply Into (symbol)
  %t100 = load {ptr, ptr}, ptr %into_s12285
  %a.data.101 = extractvalue {ptr, ptr} %t100, 0
  %a.bounds.102 = extractvalue {ptr, ptr} %t100, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = add i32 0, 1
  %t108 = load i32, ptr %last_s12286
  %t109 = icmp slt i32 %t107, %a1.first.104
  %t110 = icmp sgt i32 %t107, %a1.last.106
  %t111 = or i1 %t109, %t110
  %t112 = icmp slt i32 %t108, %a1.first.104
  %t113 = or i1 %t111, %t112
  %t114 = icmp sgt i32 %t108, %a1.last.106
  %t115 = or i1 %t113, %t114
  %t116 = icmp sle i32 %t107, %t108
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L57, label %L58, !prof !0
L57:
  br label %L37  ; slice bound outside array
L58:
  %t118 = sub i32 %t107, %a1.first.104
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.101, i32 %t118  ; &A (slice'FIRST)
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.slot.120, i32 0
  store i32 %t107, ptr %a1.first.addr.121
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.slot.120, i32 1
  store i32 %t108, ptr %a1.last.addr.122
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr %a.bounds.slot.120, 1
  br label %L59
L59:
  br label %L54
L56:
  %t125 = getelementptr [0 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.126 = insertvalue {ptr, ptr} undef, ptr %t125, 0
  %fat.127 = insertvalue {ptr, ptr} %fat.data.126, ptr @.bnd3, 1
  br label %L60
L60:
  br label %L54
L54:
  %t128 = phi {ptr, ptr} [ %fat.124, %L59 ], [ %fat.127, %L60 ]
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %a.bounds.130 = extractvalue {ptr, ptr} %t128, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = sext i32 %a1.first.132 to i64
  %t136 = sext i32 %a1.last.134 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = mul i64 %t140, 1
  %a.block.bytes.142 = add i64 %t141, 8  ; bounds and elements together
  %a.bounds.143 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.142)
  %a.data.144 = getelementptr i8, ptr %a.bounds.143, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.143, ptr %a.bounds.130, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.144, ptr %a.data.129, i64 %t141, i1 false)
  %fat.data.145 = insertvalue {ptr, ptr} undef, ptr %a.data.144, 0
  %fat.146 = insertvalue {ptr, ptr} %fat.data.145, ptr %a.bounds.143, 1
  ret {ptr, ptr} %fat.146
}


; ============================================================
; FUNCTION Verb
  ; [sparrow-http-requests.adb:26:4]
; ============================================================
define i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L62, label %L61, !prof !1  ; stack extent probe
L61:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L62
L62:
  %this_s12288 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:26:53]
  ; RETURN from Verb
  ; [sparrow-http-requests.adb:26:53]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Loaded (function)
  %t6 = call i8 @sparrow__http__requests__loaded_s3092824268(ptr %this_s12288)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L64, label %L65  ; IF expression condition
L64:
  %t9 = getelementptr i8, ptr %this_s12288, i64 21  ; field
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = load i8, ptr %t10  ; .Outcome
  %t13 = icmp eq i8 %t11, 0
  br i1 %t13, label %L67, label %L66, !prof !1
L66:
  br label %L68
L68:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; discriminant check failed
  unreachable
L67:
  %t15 = getelementptr i8, ptr %t9, i64 1  ; field
  %t16 = load i8, ptr %t15  ; .Verb
  br label %L69
L69:
  br label %L63
L65:
  br label %L70
L70:
  br label %L63
L63:
  %t18 = phi i8 [ %t16, %L69 ], [ 7, %L70 ]
  ret i8 %t18
}


; ============================================================
; FUNCTION Path
  ; [sparrow-http-requests.adb:28:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L72, label %L71, !prof !1  ; stack extent probe
L71:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L72
L72:
  %this_s12289 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:28:50]
  ; RETURN from Path
  ; [sparrow-http-requests.adb:28:50]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Loaded (function)
  %t6 = call i8 @sparrow__http__requests__loaded_s3092824268(ptr %this_s12289)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L74, label %L75  ; IF expression condition
L74:
  ; apply Slice (function)
  ; apply Bytes (function)
  %t9 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12289)
  %t11 = getelementptr i8, ptr %this_s12289, i64 21  ; field
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  %t13 = load i8, ptr %t12  ; .Outcome
  %t15 = icmp eq i8 %t13, 0
  br i1 %t15, label %L77, label %L76, !prof !1
L76:
  br label %L78
L78:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; discriminant check failed
  unreachable
L77:
  %t17 = getelementptr i8, ptr %t11, i64 10  ; field
  %t18 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t9, ptr %t17)
  br label %L79
L79:
  br label %L73
L75:
  %t19 = getelementptr [0 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  br label %L80
L80:
  br label %L73
L73:
  %t22 = phi {ptr, ptr} [ %t18, %L79 ], [ %fat, %L80 ]
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %a.bounds = extractvalue {ptr, ptr} %t22, 1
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
  %t35 = mul i64 %t34, 1
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %a.bounds.37 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.38 = getelementptr i8, ptr %a.bounds.37, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.37, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.38, ptr %a.data, i64 %t35, i1 false)
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %a.data.38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr %a.bounds.37, 1
  ret {ptr, ptr} %fat.40
}


; ============================================================
; FUNCTION Query
  ; [sparrow-http-requests.adb:30:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L82, label %L81, !prof !1  ; stack extent probe
L81:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L82
L82:
  %this_s12290 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:31:7]
  ; RETURN from Query
  ; [sparrow-http-requests.adb:31:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Loaded (function)
  %t6 = call i8 @sparrow__http__requests__loaded_s3092824268(ptr %this_s12290)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L84, label %L85  ; IF expression condition
L84:
  ; apply Slice (function)
  ; apply Bytes (function)
  %t9 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12290)
  %t11 = getelementptr i8, ptr %this_s12290, i64 21  ; field
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  %t13 = load i8, ptr %t12  ; .Outcome
  %t15 = icmp eq i8 %t13, 0
  br i1 %t15, label %L87, label %L86, !prof !1
L86:
  br label %L88
L88:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; discriminant check failed
  unreachable
L87:
  %t17 = getelementptr i8, ptr %t11, i64 18  ; field
  %t18 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t9, ptr %t17)
  br label %L89
L89:
  br label %L83
L85:
  %t19 = getelementptr [0 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  br label %L90
L90:
  br label %L83
L83:
  %t22 = phi {ptr, ptr} [ %t18, %L89 ], [ %fat, %L90 ]
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %a.bounds = extractvalue {ptr, ptr} %t22, 1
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
  %t35 = mul i64 %t34, 1
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %a.bounds.37 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.38 = getelementptr i8, ptr %a.bounds.37, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.37, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.38, ptr %a.data, i64 %t35, i1 false)
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %a.data.38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr %a.bounds.37, 1
  ret {ptr, ptr} %fat.40
}


; ============================================================
; FUNCTION Header
  ; [sparrow-http-requests.adb:33:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12292 = alloca {ptr, ptr}
  %t16 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L92, label %L91, !prof !1  ; stack extent probe
L91:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L92
L92:
  %this_s12291 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12292
  ; [sparrow-http-requests.adb:34:7]
  ; RETURN from Header
  ; [sparrow-http-requests.adb:34:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Loaded (function)
  %t6 = call i8 @sparrow__http__requests__loaded_s3092824268(ptr %this_s12291)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L94, label %L95  ; IF expression condition
L94:
  ; apply Slice (function)
  ; apply Bytes (function)
  %t9 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12291)
  ; apply Header_Value (function)
  ; apply Bytes (function)
  %t11 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12291)
  %t13 = getelementptr i8, ptr %this_s12291, i64 21  ; field
  %t14 = load {ptr, ptr}, ptr %name_s12292
  %t15 = call i64 @sparrow__http__parser__header_value_s2194119923({ptr, ptr} %t11, ptr %t13, {ptr, ptr} %t14)
  store i64 %t15, ptr %t16, align 8
  %t17 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t9, ptr %t16)
  br label %L96
L96:
  br label %L93
L95:
  %t18 = getelementptr [0 x i8], ptr @.str6, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd6, 1
  br label %L97
L97:
  br label %L93
L93:
  %t21 = phi {ptr, ptr} [ %t17, %L96 ], [ %fat, %L97 ]
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = mul i64 %t33, 1
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %a.bounds.36 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.37 = getelementptr i8, ptr %a.bounds.36, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.36, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.37, ptr %a.data, i64 %t34, i1 false)
  %fat.data.38 = insertvalue {ptr, ptr} undef, ptr %a.data.37, 0
  %fat.39 = insertvalue {ptr, ptr} %fat.data.38, ptr %a.bounds.36, 1
  ret {ptr, ptr} %fat.39
}


; ============================================================
; FUNCTION Has_Header
  ; [sparrow-http-requests.adb:36:4]
; ============================================================
define i8 @sparrow__http__requests__has_header_s3153714850(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12294 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = alloca i8
  %index_s12378 = alloca i8  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L99, label %L98, !prof !1  ; stack extent probe
L98:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L99
L99:
  %this_s12293 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12294
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:38:7]
  ; RETURN from Has_Header
  ; apply Loaded (function)
  %t8 = call i8 @sparrow__http__requests__loaded_s3092824268(ptr %this_s12293)
  %t9 = icmp ne i8 %t8, 0
  br label %Landthen_check102
Landthen_check102:
  br i1 %t9, label %Landthen_right100, label %Landthen_done101
Landthen_right100:
  ; [sparrow-http-requests.adb:38:17]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t11
  ; [sparrow-http-requests.adb:38:17]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t12 = add i32 0, 1
  %t14 = getelementptr i8, ptr %this_s12293, i64 21  ; field
  %t15 = getelementptr i8, ptr %t14, i64 0  ; field
  %t16 = load i8, ptr %t15  ; .Outcome
  %t18 = icmp eq i8 %t16, 0
  br i1 %t18, label %L106, label %L105, !prof !1
L105:
  br label %L107
L107:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; discriminant check failed
  unreachable
L106:
  %t20 = getelementptr i8, ptr %t14, i64 1050  ; field
  %t21 = load i8, ptr %t20  ; .Header_Total
  %t22 = sext i8 %t21 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = trunc i32 %t12 to i8
  %t24 = trunc i32 %t22 to i8
  %t25 = icmp sgt i32 %t12, %t22
  br i1 %t25, label %L111, label %L108, !prof !5  ; -> loop.exit / loop.init
L108:
  store i8 %Index.range.null, ptr %index_s12378
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L109
L109:
  %t27 = load i8, ptr %index_s12378
  ; -- the predicate, for this value of the loop parameter
  ; apply Equal_Ignoring_Case (function)
  ; apply Slice (function)
  ; apply Bytes (function)
  %t29 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12293)
  %t31 = getelementptr i8, ptr %this_s12293, i64 21  ; field
  %t32 = getelementptr i8, ptr %t31, i64 0  ; field
  %t33 = load i8, ptr %t32  ; .Outcome
  %t35 = icmp eq i8 %t33, 0
  br i1 %t35, label %L113, label %L112, !prof !1
L112:
  br label %L107  ; discriminant check failed
L113:
  %t36 = getelementptr i8, ptr %t31, i64 26  ; field
  %t37 = load i8, ptr %index_s12378, !range !8
  %t38 = sext i8 %t37 to i32
  %index.below.first = icmp slt i32 %t38, 1
  %index.above.last = icmp sgt i32 %t38, 64
  %t41 = or i1 %index.below.first, %index.above.last
  br i1 %t41, label %L114, label %L115, !prof !0
L114:
  br label %L107  ; index check failed
L115:
  %t42 = zext i32 %t38 to i64
  %elt.offset = sub nsw i64 %t42, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %t36, i64 %elt.offset  ; &A (I) (composite component)
  %t45 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t46 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t29, ptr %t45)
  %t47 = load {ptr, ptr}, ptr %name_s12294
  %t48 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t46, {ptr, ptr} %t47)
  %t49 = icmp ne i8 %t48, 0
  br i1 %t49, label %L117, label %L116  ; the predicate decides / the domain goes on
L117:
  br label %L104
L116:
  br label %L110
L110:
  %Index.at.last = icmp eq i8 %t27, %t24
  br i1 %Index.at.last, label %L111, label %L118  ; -> loop.exit / loop.inc
L118:
  %t51 = add nsw i8 %t27, 1
  store i8 %t51, ptr %index_s12378
  br label %L109
L111:
  br label %L103
  ; -- the predicate decided the value before the domain ran out
L104:
  store i8 1, ptr %t11
  br label %L103
L103:
  %t52 = load i8, ptr %t11
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge119
Landthen_merge119:
  br label %Landthen_done101
Landthen_done101:
  %t54 = phi i1 [ false, %Landthen_check102 ], [ %t53, %Landthen_merge119 ]
  %t55 = zext i1 %t54 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t55
}


; ============================================================
; FUNCTION Content
  ; [sparrow-http-requests.adb:41:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L121, label %L120, !prof !1  ; stack extent probe
L120:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L121
L121:
  %this_s12296 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:42:7]
  ; RETURN from Content
  ; [sparrow-http-requests.adb:42:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Loaded (function)
  %t6 = call i8 @sparrow__http__requests__loaded_s3092824268(ptr %this_s12296)
  %t7 = icmp ne i8 %t6, 0
  br label %Landthen_check125
Landthen_check125:
  br i1 %t7, label %Landthen_right123, label %Landthen_done124
Landthen_right123:
  ; apply Valid (function)
  %t9 = getelementptr i8, ptr %this_s12296, i64 0  ; field
  %t10 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t9)
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_merge126
Landthen_merge126:
  br label %Landthen_done124
Landthen_done124:
  %t12 = phi i1 [ false, %Landthen_check125 ], [ %t11, %Landthen_merge126 ]
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_check129
Landthen_check129:
  br i1 %t14, label %Landthen_right127, label %Landthen_done128
Landthen_right127:
  %t16 = getelementptr i8, ptr %this_s12296, i64 0  ; field
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Data
  %t19 = inttoptr i64 0 to ptr
  %t21 = extractvalue {ptr, ptr} %t18, 0
  %t20 = icmp ne ptr %t21, %t19
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_merge130
Landthen_merge130:
  br label %Landthen_done128
Landthen_done128:
  %t24 = phi i1 [ false, %Landthen_check129 ], [ %t23, %Landthen_merge130 ]
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check133
Landthen_check133:
  br i1 %t26, label %Landthen_right131, label %Landthen_done132
Landthen_right131:
  %t28 = getelementptr i8, ptr %this_s12296, i64 21  ; field
  %t29 = getelementptr i8, ptr %t28, i64 0  ; field
  %t30 = load i8, ptr %t29  ; .Outcome
  %t32 = icmp eq i8 %t30, 0
  br i1 %t32, label %L135, label %L134, !prof !1
L134:
  br label %L136
L136:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; discriminant check failed
  unreachable
L135:
  %t34 = getelementptr i8, ptr %t28, i64 1051  ; field
  %t35 = load i32, ptr %t34  ; .Head_Length
  %t37 = getelementptr i8, ptr %this_s12296, i64 0  ; field
  %t38 = getelementptr i8, ptr %t37, i64 16  ; field
  %t39 = load i32, ptr %t38  ; .Length
  %t40 = icmp slt i32 %t35, %t39
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br label %Landthen_merge137
Landthen_merge137:
  br label %Landthen_done132
Landthen_done132:
  %t43 = phi i1 [ false, %Landthen_check133 ], [ %t42, %Landthen_merge137 ]
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L138, label %L139  ; IF expression condition
L138:
  %t47 = getelementptr i8, ptr %this_s12296, i64 0  ; field
  %t48 = getelementptr i8, ptr %t47, i64 0  ; field
  %t49 = load {ptr, ptr}, ptr %t48  ; .Data
  %a.data = extractvalue {ptr, ptr} %t49, 0
  %a.bounds = extractvalue {ptr, ptr} %t49, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t56 = icmp eq ptr %a.data, null
  br i1 %t56, label %L140, label %L141, !prof !0
L140:
  br label %L136  ; access check (null dereference)
L141:
  %t58 = getelementptr i8, ptr %this_s12296, i64 21  ; field
  %t59 = getelementptr i8, ptr %t58, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Outcome
  %t62 = icmp eq i8 %t60, 0
  br i1 %t62, label %L143, label %L142, !prof !1
L142:
  br label %L136  ; discriminant check failed
L143:
  %t63 = getelementptr i8, ptr %t58, i64 1051  ; field
  %t64 = load i32, ptr %t63  ; .Head_Length
  %t65 = add i32 0, 1
  %t67 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t64, i32 %t65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L144, label %L145, !prof !0
L144:
  br label %L136  ; arithmetic overflow
L145:
  %t71 = getelementptr i8, ptr %this_s12296, i64 0  ; field
  %t72 = getelementptr i8, ptr %t71, i64 16  ; field
  %t73 = load i32, ptr %t72  ; .Length
  %t74 = icmp slt i32 %t68, %a1.first
  %t75 = icmp sgt i32 %t68, %a1.last
  %t76 = or i1 %t74, %t75
  %t77 = icmp slt i32 %t73, %a1.first
  %t78 = or i1 %t76, %t77
  %t79 = icmp sgt i32 %t73, %a1.last
  %t80 = or i1 %t78, %t79
  %t81 = icmp sle i32 %t68, %t73
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L146, label %L147, !prof !0
L146:
  br label %L136  ; slice bound outside array
L147:
  %t83 = sub i32 %t68, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t83  ; &A (slice'FIRST)
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t68, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t73, ptr %a1.last.addr.87
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L148
L148:
  br label %L122
L139:
  %t90 = getelementptr [0 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr @.bnd7, 1
  br label %L149
L149:
  br label %L122
L122:
  %t93 = phi {ptr, ptr} [ %fat, %L148 ], [ %fat.92, %L149 ]
  %a.data.94 = extractvalue {ptr, ptr} %t93, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = sext i32 %a1.first.97 to i64
  %t101 = sext i32 %a1.last.99 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = mul i64 %t105, 1
  %a.block.bytes = add i64 %t106, 8  ; bounds and elements together
  %a.bounds.108 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.109 = getelementptr i8, ptr %a.bounds.108, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.108, ptr %a.bounds.95, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.109, ptr %a.data.94, i64 %t106, i1 false)
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %a.data.109, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr %a.bounds.108, 1
  ret {ptr, ptr} %fat.111
}


; ============================================================
; FUNCTION Parameter
  ; [sparrow-http-requests.adb:47:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12298 = alloca {ptr, ptr}
  %index_s12299 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.14 = alloca { ptr, i64, i64 }
  %item_s12300 = alloca [44 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t81 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L151, label %L150, !prof !1  ; stack extent probe
L150:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L151
L151:
  %this_s12297 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12298
  ; [sparrow-http-requests.adb:48:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = add i32 0, 1
  %t7 = getelementptr i8, ptr %this_s12297, i64 1438  ; field
  %t8 = load i32, ptr %t7  ; .Parameter_Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t8
  br i1 %Index.range.null, label %L155, label %L152, !prof !5  ; -> loop.exit / loop.init
L152:
  store i32 %t5, ptr %index_s12299
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L153
L153:
  %t11 = load i32, ptr %index_s12299
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:49:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.15 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.15, ptr %ss.mark.14
  ; [sparrow-http-requests.adb:50:13]
  ; CONST Item : ptr
  %t18 = getelementptr i8, ptr %this_s12297, i64 1086  ; field
  %t19 = load i32, ptr %index_s12299, !range !9
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 8
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L156, label %L157, !prof !0
L156:
  br label %L158
L158:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L157:
  %t24 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [44 x i8], ptr %t18, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12300, ptr %a.elt.addr, i64 44, i1 false)
  ; [sparrow-http-requests.adb:52:13]
  ; IF statement
  ; -- evaluate condition
  %t29 = getelementptr i8, ptr %item_s12300, i64 0  ; field
  %t30 = add i32 0, 1
  %t32 = getelementptr i8, ptr %item_s12300, i64 32  ; field
  %t33 = load i32, ptr %t32  ; .Name_Length
  %t36 = icmp slt i32 %t30, 1
  %t37 = icmp sgt i32 %t30, 32
  %t38 = or i1 %t36, %t37
  %t39 = icmp slt i32 %t33, 1
  %t40 = or i1 %t38, %t39
  %t41 = icmp sgt i32 %t33, 32
  %t42 = or i1 %t40, %t41
  %t43 = icmp sle i32 %t30, %t33
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L160, label %L161, !prof !0
L160:
  br label %L158  ; slice bound outside array
L161:
  %t45 = sub i32 %t30, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t29, i32 %t45  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t30, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t33, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t52 = load {ptr, ptr}, ptr %name_s12298
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.56
  %t58 = sext i32 %a1.first to i64
  %t59 = sext i32 %a1.last to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %a.bounds.64 = extractvalue {ptr, ptr} %t52, 1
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
  %t75 = icmp eq i64 %t63, %t74
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.data.77 = extractvalue {ptr, ptr} %t52, 0
  %t78 = icmp eq i64 %t63, 0
  %t79 = icmp eq i64 %t74, 0
  %t80 = and i1 %t78, %t79
  store i1 %t75, ptr %t81
  br i1 %t75, label %L162, label %L163
L162:
  %t82 = call i32 @memcmp (ptr %a.data, ptr %a.data.77, i64 %t63)
  %t83 = icmp eq i32 %t82, 0
  store i1 %t83, ptr %t81
  br label %L163
L163:
  %t84 = load i1, ptr %t81
  %t85 = or i1 %t80, %t84
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br i1 %t87, label %L164, label %L165  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L164:
  ; [sparrow-http-requests.adb:53:16]
  ; RETURN from Parameter
  ; apply Decoded (function)
  ; apply Bytes (function)
  %t89 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12297)
  %t91 = getelementptr i8, ptr %item_s12300, i64 36  ; field
  %t93 = call {ptr, ptr} @sparrow__http__requests__decoded_s2591680588({ptr, ptr} %t89, ptr %t91, i8 0)
  %a.data.94 = extractvalue {ptr, ptr} %t93, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = sext i32 %a1.first.97 to i64
  %t101 = sext i32 %a1.last.99 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = mul i64 %t105, 1
  %a.block.bytes = add i64 %t106, 8  ; bounds and elements together
  %a.bounds.108 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.109 = getelementptr i8, ptr %a.bounds.108, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.108, ptr %a.bounds.95, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.109, ptr %a.data.94, i64 %t106, i1 false)
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %a.data.109, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr %a.bounds.108, 1
  ret {ptr, ptr} %fat.111
L165:
  br label %L159
  ; -- END IF
L159:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.14
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.113 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.113)  ; secondary stack master left
  br label %L154
L154:
  %Index.at.last = icmp eq i32 %t11, %t8
  br i1 %Index.at.last, label %L155, label %L166  ; -> loop.exit / loop.inc
L166:
  %t115 = add nsw i32 %t11, 1
  store i32 %t115, ptr %index_s12299
  br label %L153
L155:
  ; [sparrow-http-requests.adb:57:7]
  ; RETURN from Parameter
  %t116 = getelementptr [0 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.117 = insertvalue {ptr, ptr} undef, ptr %t116, 0
  %fat.118 = insertvalue {ptr, ptr} %fat.data.117, ptr @.bnd8, 1
  %a.data.119 = extractvalue {ptr, ptr} %fat.118, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %fat.118, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %t125 = sext i32 %a1.first.122 to i64
  %t126 = sext i32 %a1.last.124 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = mul i64 %t130, 1
  %a.block.bytes.132 = add i64 %t131, 8  ; bounds and elements together
  %a.bounds.133 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.132)
  %a.data.134 = getelementptr i8, ptr %a.bounds.133, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.133, ptr %a.bounds.120, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.134, ptr %a.data.119, i64 %t131, i1 false)
  %fat.data.135 = insertvalue {ptr, ptr} undef, ptr %a.data.134, 0
  %fat.136 = insertvalue {ptr, ptr} %fat.data.135, ptr %a.bounds.133, 1
  ret {ptr, ptr} %fat.136
}


; ============================================================
; FUNCTION Query_Value
  ; [sparrow-http-requests.adb:60:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12302 = alloca {ptr, ptr}
  %source_s12303 = alloca {ptr, ptr}
  %t11 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L168, label %L167, !prof !1  ; stack extent probe
L167:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L168
L168:
  %this_s12301 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12302
  ; [sparrow-http-requests.adb:61:7]
  ; CONST Source : {ptr, ptr}
  ; apply Query (function)
  %t6 = call {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr %this_s12301)
  store {ptr, ptr} %t6, ptr %source_s12303  ; the object IS the result
  ; [sparrow-http-requests.adb:63:7]
  ; RETURN from Query_Value
  ; apply Decoded (function)
  %t7 = load {ptr, ptr}, ptr %source_s12303
  ; apply Query_Value (function)
  %t8 = load {ptr, ptr}, ptr %source_s12303
  %t9 = load {ptr, ptr}, ptr %name_s12302
  %t10 = call i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr} %t8, {ptr, ptr} %t9)
  store i64 %t10, ptr %t11, align 8
  %t13 = call {ptr, ptr} @sparrow__http__requests__decoded_s2591680588({ptr, ptr} %t7, ptr %t11, i8 1)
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
  %t26 = mul i64 %t25, 1
  %a.block.bytes = add i64 %t26, 8  ; bounds and elements together
  %a.bounds.28 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.29 = getelementptr i8, ptr %a.bounds.28, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.28, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.29, ptr %a.data, i64 %t26, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.28, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Names
  ; [sparrow-http-requests.adb:67:4]
; ============================================================
define i8 @sparrow__http__requests__names_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %source_s12305 = alloca {ptr, ptr}
  %name_s12306 = alloca {ptr, ptr}
  %first_s12307 = alloca i32
  %last_s12308 = alloca i32
  %equals_s12309 = alloca i32
  %position_s12310 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t215 = alloca i1  ; whether the elements agree
  %a.bounds.slot.244 = alloca [2 x i32]  ; bounds for 1 dims
  %t278 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L170, label %L169, !prof !1  ; stack extent probe
L169:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L170
L170:
  store {ptr, ptr} %p0, ptr %source_s12305
  store {ptr, ptr} %p1, ptr %name_s12306
  ; [sparrow-http-requests.adb:68:7]
  ; VAR First : i32
  %t6 = load {ptr, ptr}, ptr %source_s12305
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12307
  ; [sparrow-http-requests.adb:70:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load {ptr, ptr}, ptr %name_s12306
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.13 = getelementptr inbounds i32, ptr %a.bounds.12, i32 0
  %a1.first.14 = load i32, ptr %a1.first.addr.13
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first.14 to i64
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
  br label %Lorelse_check174
Lorelse_check174:
  br i1 %t27, label %Lorelse_done173, label %Lorelse_right172
Lorelse_right172:
  %t29 = load {ptr, ptr}, ptr %source_s12305
  %a.bounds.30 = extractvalue {ptr, ptr} %t29, 1
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = add i32 0, 2147483647  ; Last'LAST
  %t34 = icmp eq i32 %a1.last.32, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Lorelse_merge175
Lorelse_merge175:
  br label %Lorelse_done173
Lorelse_done173:
  %t37 = phi i1 [ true, %Lorelse_check174 ], [ %t36, %Lorelse_merge175 ]
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L176, label %L177  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L176:
  ; [sparrow-http-requests.adb:71:10]
  ; RETURN from Names
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L177:
  br label %L171
  ; -- END IF
L171:
  ; [sparrow-http-requests.adb:73:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L178
  ; -- loop header (L178)
L178:
  ; -- WHILE condition
  %t42 = load i32, ptr %first_s12307
  %t44 = load {ptr, ptr}, ptr %source_s12305
  %a.bounds.45 = extractvalue {ptr, ptr} %t44, 1
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = icmp sle i32 %t42, %a1.last.47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L179, label %L180  ; WHILE cond -> body/exit
  ; -- loop body (L179)
L179:
  ; [sparrow-http-requests.adb:74:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-requests.adb:75:13]
  ; VAR Last : i32
  %t51 = load i32, ptr %first_s12307
  %t54 = icmp sge i32 %t51, 0
  %t55 = icmp sle i32 %t51, 2147483647
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L182, label %L181, !prof !1
L181:
  br label %L183
L183:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t57)  ; bound check
  unreachable
L182:
  store i32 %t51, ptr %last_s12308
  ; [sparrow-http-requests.adb:77:13]
  ; LOOP (anonymous)
  %iteration.mark.58 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L184
  ; -- loop header (L184)
L184:
  ; -- WHILE condition
  %t59 = load i32, ptr %last_s12308, !range !10
  %t61 = load {ptr, ptr}, ptr %source_s12305
  %a.bounds.62 = extractvalue {ptr, ptr} %t61, 1
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %t65 = icmp sle i32 %t59, %a1.last.64
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br label %Landthen_check189
Landthen_check189:
  br i1 %t67, label %Landthen_right187, label %Landthen_done188
Landthen_right187:
  ; apply Source (symbol)
  %t68 = load {ptr, ptr}, ptr %source_s12305
  %a.data = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t75 = load i32, ptr %last_s12308, !range !10
  %a.last = sext i32 %t75 to i64
  %t77 = sext i32 %a1.first.72 to i64
  %t78 = sext i32 %a1.last.74 to i64
  %index.offset = sub i64 %a.last, %t77  ; index - first
  %t80 = sub i64 %t78, %t77
  %t81 = add i64 %t80, 1
  %t82 = icmp slt i64 %t81, 1
  %index.room = select i1 %t82, i64 0, i64 %t81  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L190, label %L191, !prof !0
L190:
  br label %L183  ; index check failed
L191:
  %t85 = sext i32 %t75 to i64
  %t86 = sext i32 %a1.first.72 to i64
  %elt.offset = sub nsw i64 %t85, %t86  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t90 = add i8 0, 38
  %t91 = icmp ne i8 %a.elt, %t90
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br label %Landthen_merge192
Landthen_merge192:
  br label %Landthen_done188
Landthen_done188:
  %t94 = phi i1 [ false, %Landthen_check189 ], [ %t93, %Landthen_merge192 ]
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L185, label %L186  ; WHILE cond -> body/exit
  ; -- loop body (L185)
L185:
  ; [sparrow-http-requests.adb:78:16]
  ; ASSIGN Last :=
  %t97 = load i32, ptr %last_s12308, !range !10
  %t98 = add i32 0, 1
  %t100 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t97, i32 %t98)
  %t101 = extractvalue {i32, i1} %t100, 0
  %t102 = extractvalue {i32, i1} %t100, 1
  br i1 %t102, label %L193, label %L194, !prof !0
L193:
  br label %L183  ; arithmetic overflow
L194:
  %t106 = icmp sge i32 %t101, 0
  %t107 = icmp sle i32 %t101, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L196, label %L195, !prof !1
L195:
  br label %L183  ; bound check
L196:
  store i32 %t101, ptr %last_s12308  ; assignment
  ; -- back to loop header
  br label %L184
  ; -- END LOOP (L186)
L186:
  ; [sparrow-http-requests.adb:80:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-requests.adb:81:16]
  ; VAR Equals : i32
  %t109 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t109, ptr %equals_s12309
  ; [sparrow-http-requests.adb:83:16]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t110 = load i32, ptr %first_s12307
  %t111 = load i32, ptr %last_s12308, !range !10
  %t112 = add i32 0, 1
  %t114 = sub nsw i32 %t111, %t112  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %t110, %t114
  br i1 %Position.range.null, label %L200, label %L197, !prof !5  ; -> loop.exit / loop.init
L197:
  store i32 %t110, ptr %position_s12310
  %iteration.mark.116 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L198
L198:
  %t117 = load i32, ptr %position_s12310
  ; [sparrow-http-requests.adb:84:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t118 = load {ptr, ptr}, ptr %source_s12305
  %a.data.119 = extractvalue {ptr, ptr} %t118, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %t118, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %t125 = load i32, ptr %position_s12310
  %a.last.126 = sext i32 %t125 to i64
  %t127 = sext i32 %a1.first.122 to i64
  %t128 = sext i32 %a1.last.124 to i64
  %index.offset.129 = sub i64 %a.last.126, %t127  ; index - first
  %t130 = sub i64 %t128, %t127
  %t131 = add i64 %t130, 1
  %t132 = icmp slt i64 %t131, 1
  %index.room.133 = select i1 %t132, i64 0, i64 %t131  ; the elements
  %index.outside.134 = icmp uge i64 %index.offset.129, %index.room.133
  br i1 %index.outside.134, label %L202, label %L203, !prof !0
L202:
  br label %L183  ; index check failed
L203:
  %t135 = sext i32 %t125 to i64
  %t136 = sext i32 %a1.first.122 to i64
  %elt.offset.137 = sub nsw i64 %t135, %t136  ; index - A'FIRST
  %a.elt.addr.138 = getelementptr inbounds i8, ptr %a.data.119, i64 %elt.offset.137  ; &A (I)
  %a.elt.139 = load i8, ptr %a.elt.addr.138  ; A (I)
  %t140 = add i8 0, 61
  %t141 = icmp eq i8 %a.elt.139, %t140
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br i1 %t143, label %L204, label %L205  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L204:
  ; [sparrow-http-requests.adb:85:22]
  ; ASSIGN Equals :=
  %t144 = load i32, ptr %position_s12310
  %t148 = icmp sge i32 %t144, 0
  %t149 = icmp sle i32 %t144, 2147483647
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L207, label %L206, !prof !1
L206:
  br label %L183  ; bound check
L207:
  store i32 %t144, ptr %equals_s12309  ; assignment
  ; [sparrow-http-requests.adb:86:22]
  ; EXIT (innermost loop)
  br label %L200  ; unconditional exit
L205:
  br label %L201
  ; -- END IF
L201:
  br label %L199
L199:
  %Position.at.last = icmp eq i32 %t117, %t114
  br i1 %Position.at.last, label %L200, label %L208  ; -> loop.exit / loop.inc
L208:
  %t152 = add nsw i32 %t117, 1
  store i32 %t152, ptr %position_s12310
  br label %L198
L200:
  ; [sparrow-http-requests.adb:89:16]
  ; IF statement
  ; -- evaluate condition
  ; [sparrow-http-requests.adb:89:20]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t153 = load i32, ptr %equals_s12309, !range !10
  %t154 = add i32 0, 0
  %t155 = icmp eq i32 %t153, %t154
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L211, label %L212  ; IF expression condition
L211:
  ; apply Source (symbol)
  %t158 = load {ptr, ptr}, ptr %source_s12305
  %a.data.159 = extractvalue {ptr, ptr} %t158, 0
  %a.bounds.160 = extractvalue {ptr, ptr} %t158, 1
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.160, i32 0
  %a1.first.162 = load i32, ptr %a1.first.addr.161
  %a1.last.addr.163 = getelementptr inbounds i32, ptr %a.bounds.160, i32 1
  %a1.last.164 = load i32, ptr %a1.last.addr.163
  %t165 = load i32, ptr %first_s12307
  %t166 = load i32, ptr %last_s12308, !range !10
  %t167 = add i32 0, 1
  %t169 = sub nsw i32 %t166, %t167  ; wrapping here is erroneous or impossible
  %t170 = icmp slt i32 %t165, %a1.first.162
  %t171 = icmp sgt i32 %t165, %a1.last.164
  %t172 = or i1 %t170, %t171
  %t173 = icmp slt i32 %t169, %a1.first.162
  %t174 = or i1 %t172, %t173
  %t175 = icmp sgt i32 %t169, %a1.last.164
  %t176 = or i1 %t174, %t175
  %t177 = icmp sle i32 %t165, %t169
  %t178 = and i1 %t176, %t177
  br i1 %t178, label %L213, label %L214, !prof !0
L213:
  br label %L183  ; slice bound outside array
L214:
  %t179 = sub i32 %t165, %a1.first.162
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.159, i32 %t179  ; &A (slice'FIRST)
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t165, ptr %a1.first.addr.182
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t169, ptr %a1.last.addr.183
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t186 = load {ptr, ptr}, ptr %name_s12306
  %a.bounds.187 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.187, i32 0
  %a1.first.189 = load i32, ptr %a1.first.addr.188
  %a1.last.addr.190 = getelementptr inbounds i32, ptr %a.bounds.187, i32 1
  %a1.last.191 = load i32, ptr %a1.last.addr.190
  %t192 = sext i32 %a1.first.189 to i64
  %t193 = sext i32 %a1.last.191 to i64
  %t194 = sub i64 %t193, %t192
  %t195 = add i64 %t194, 1
  %t196 = icmp sgt i64 %t192, %t193
  %t197 = select i1 %t196, i64 0, i64 %t195
  %a.bounds.198 = extractvalue {ptr, ptr} %t186, 1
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
  %t209 = icmp eq i64 %t197, %t208
  %a.data.210 = extractvalue {ptr, ptr} %fat, 0
  %a.data.211 = extractvalue {ptr, ptr} %t186, 0
  %t212 = icmp eq i64 %t197, 0
  %t213 = icmp eq i64 %t208, 0
  %t214 = and i1 %t212, %t213
  store i1 %t209, ptr %t215
  br i1 %t209, label %L215, label %L216
L215:
  %t216 = call i32 @memcmp (ptr %a.data.210, ptr %a.data.211, i64 %t197)
  %t217 = icmp eq i32 %t216, 0
  store i1 %t217, ptr %t215
  br label %L216
L216:
  %t218 = load i1, ptr %t215
  %t219 = or i1 %t214, %t218
  %t220 = zext i1 %t219 to i8
  br label %L217
L217:
  br label %L210
L212:
  ; apply Source (symbol)
  %t221 = load {ptr, ptr}, ptr %source_s12305
  %a.data.222 = extractvalue {ptr, ptr} %t221, 0
  %a.bounds.223 = extractvalue {ptr, ptr} %t221, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  %a1.last.227 = load i32, ptr %a1.last.addr.226
  %t228 = load i32, ptr %first_s12307
  %t229 = load i32, ptr %equals_s12309, !range !10
  %t230 = add i32 0, 1
  %t232 = sub nsw i32 %t229, %t230  ; wrapping here is erroneous or impossible
  %t233 = icmp slt i32 %t228, %a1.first.225
  %t234 = icmp sgt i32 %t228, %a1.last.227
  %t235 = or i1 %t233, %t234
  %t236 = icmp slt i32 %t232, %a1.first.225
  %t237 = or i1 %t235, %t236
  %t238 = icmp sgt i32 %t232, %a1.last.227
  %t239 = or i1 %t237, %t238
  %t240 = icmp sle i32 %t228, %t232
  %t241 = and i1 %t239, %t240
  br i1 %t241, label %L218, label %L219, !prof !0
L218:
  br label %L183  ; slice bound outside array
L219:
  %t242 = sub i32 %t228, %a1.first.225
  %slice.data.243 = getelementptr inbounds [1 x i8], ptr %a.data.222, i32 %t242  ; &A (slice'FIRST)
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.slot.244, i32 0
  store i32 %t228, ptr %a1.first.addr.245
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.slot.244, i32 1
  store i32 %t232, ptr %a1.last.addr.246
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %slice.data.243, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr %a.bounds.slot.244, 1
  %t249 = load {ptr, ptr}, ptr %name_s12306
  %a.bounds.250 = extractvalue {ptr, ptr} %fat.248, 1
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
  %a.bounds.261 = extractvalue {ptr, ptr} %t249, 1
  %a1.first.addr.262 = getelementptr inbounds i32, ptr %a.bounds.261, i32 0
  %a1.first.263 = load i32, ptr %a1.first.addr.262
  %a1.last.addr.264 = getelementptr inbounds i32, ptr %a.bounds.261, i32 1
  %a1.last.265 = load i32, ptr %a1.last.addr.264
  %t266 = sext i32 %a1.first.263 to i64
  %t267 = sext i32 %a1.last.265 to i64
  %t268 = sub i64 %t267, %t266
  %t269 = add i64 %t268, 1
  %t270 = icmp sgt i64 %t266, %t267
  %t271 = select i1 %t270, i64 0, i64 %t269
  %t272 = icmp eq i64 %t260, %t271
  %a.data.273 = extractvalue {ptr, ptr} %fat.248, 0
  %a.data.274 = extractvalue {ptr, ptr} %t249, 0
  %t275 = icmp eq i64 %t260, 0
  %t276 = icmp eq i64 %t271, 0
  %t277 = and i1 %t275, %t276
  store i1 %t272, ptr %t278
  br i1 %t272, label %L220, label %L221
L220:
  %t279 = call i32 @memcmp (ptr %a.data.273, ptr %a.data.274, i64 %t260)
  %t280 = icmp eq i32 %t279, 0
  store i1 %t280, ptr %t278
  br label %L221
L221:
  %t281 = load i1, ptr %t278
  %t282 = or i1 %t277, %t281
  %t283 = zext i1 %t282 to i8
  br label %L222
L222:
  br label %L210
L210:
  %t284 = phi i8 [ %t220, %L217 ], [ %t283, %L222 ]
  %t285 = icmp ne i8 %t284, 0
  br i1 %t285, label %L223, label %L224  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L223:
  ; [sparrow-http-requests.adb:90:19]
  ; RETURN from Names
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L224:
  br label %L209
  ; -- END IF
L209:
  ; [sparrow-http-requests.adb:93:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t287 = load i32, ptr %last_s12308, !range !10
  %t289 = load {ptr, ptr}, ptr %source_s12305
  %a.bounds.290 = extractvalue {ptr, ptr} %t289, 1
  %a1.last.addr.291 = getelementptr inbounds i32, ptr %a.bounds.290, i32 1
  %a1.last.292 = load i32, ptr %a1.last.addr.291
  %t293 = icmp sgt i32 %t287, %a1.last.292
  %t294 = zext i1 %t293 to i8
  %t295 = icmp ne i8 %t294, 0
  br i1 %t295, label %L226, label %L225
L226:
  br label %L180
L225:
  ; [sparrow-http-requests.adb:94:13]
  ; ASSIGN First :=
  %t296 = load i32, ptr %last_s12308, !range !10
  %t297 = add i32 0, 1
  %t299 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t296, i32 %t297)
  %t300 = extractvalue {i32, i1} %t299, 0
  %t301 = extractvalue {i32, i1} %t299, 1
  br i1 %t301, label %L227, label %L228, !prof !0
L227:
  br label %L183  ; arithmetic overflow
L228:
  store i32 %t300, ptr %first_s12307  ; assignment
  ; -- back to loop header
  br label %L178
  ; -- END LOOP (L180)
L180:
  ; [sparrow-http-requests.adb:97:7]
  ; RETURN from Names
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; FUNCTION Has_Query_Value
  ; [sparrow-http-requests.adb:100:4]
; ============================================================
define i8 @sparrow__http__requests__has_query_value_s3153714850(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12312 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L230, label %L229, !prof !1  ; stack extent probe
L229:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L230
L230:
  %this_s12311 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12312
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:100:83]
  ; RETURN from Has_Query_Value
  ; apply Names (function)
  ; apply Query (function)
  %t8 = call {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr %this_s12311)
  %t9 = load {ptr, ptr}, ptr %name_s12312
  %t10 = call i8 @sparrow__http__requests__names_s3429916118({ptr, ptr} %t8, {ptr, ptr} %t9)
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t10
}


; ============================================================
; FUNCTION Form_Value
  ; [sparrow-http-requests.adb:102:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12314 = alloca {ptr, ptr}
  %source_s12315 = alloca {ptr, ptr}
  %t11 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L232, label %L231, !prof !1  ; stack extent probe
L231:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L232
L232:
  %this_s12313 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12314
  ; [sparrow-http-requests.adb:103:7]
  ; CONST Source : {ptr, ptr}
  ; apply Content (function)
  %t6 = call {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr %this_s12313)
  store {ptr, ptr} %t6, ptr %source_s12315  ; the object IS the result
  ; [sparrow-http-requests.adb:105:7]
  ; RETURN from Form_Value
  ; apply Decoded (function)
  %t7 = load {ptr, ptr}, ptr %source_s12315
  ; apply Query_Value (function)
  %t8 = load {ptr, ptr}, ptr %source_s12315
  %t9 = load {ptr, ptr}, ptr %name_s12314
  %t10 = call i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr} %t8, {ptr, ptr} %t9)
  store i64 %t10, ptr %t11, align 8
  %t13 = call {ptr, ptr} @sparrow__http__requests__decoded_s2591680588({ptr, ptr} %t7, ptr %t11, i8 1)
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
  %t26 = mul i64 %t25, 1
  %a.block.bytes = add i64 %t26, 8  ; bounds and elements together
  %a.bounds.28 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.29 = getelementptr i8, ptr %a.bounds.28, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.28, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.29, ptr %a.data, i64 %t26, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.28, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Has_Content_Type
  ; [sparrow-http-requests.adb:108:4]
; ============================================================
define i8 @sparrow__http__requests__has_content_type_s3153714850(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %media_type_s12317 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %value_s12318 = alloca {ptr, ptr}
  %index_s12319 = alloca i32  ; loop parameter
  %t34 = alloca i1  ; membership choices
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L234, label %L233, !prof !1  ; stack extent probe
L233:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L234
L234:
  %this_s12316 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %media_type_s12317
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:109:7]
  ; CONST Value : {ptr, ptr}
  ; apply Header (function)
  %t8 = getelementptr [12 x i8], ptr @.str9, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
  %t11 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %this_s12316, {ptr, ptr} %fat)
  store {ptr, ptr} %t11, ptr %value_s12318  ; the object IS the result
  ; [sparrow-http-requests.adb:111:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t12 = load {ptr, ptr}, ptr %value_s12318
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L238, label %L235, !prof !5  ; -> loop.exit / loop.init
L235:
  store i32 %a1.first, ptr %index_s12319
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L236
L236:
  %t20 = load i32, ptr %index_s12319
  ; [sparrow-http-requests.adb:112:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Value (symbol)
  %t21 = load {ptr, ptr}, ptr %value_s12318
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.23 = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr.24 = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first.25 = load i32, ptr %a1.first.addr.24
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = load i32, ptr %index_s12319, !range !11
  %t29 = sext i32 %t28 to i64
  %t30 = sext i32 %a1.first.25 to i64
  %elt.offset = sub nsw i64 %t29, %t30  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t34
  %t35 = add i8 0, 59
  %t36 = icmp eq i8 %a.elt, %t35
  %t37 = xor i1 %t36, 1
  %t38 = load i1, ptr %t34
  %t39 = and i1 %t38, %t37
  store i1 %t39, ptr %t34
  %t40 = load i1, ptr %t34
  br i1 %t40, label %L241, label %L240  ; try the next choice while none has matched
L241:
  %t41 = add i8 0, 32
  %t42 = icmp eq i8 %a.elt, %t41
  %t43 = xor i1 %t42, 1
  %t44 = load i1, ptr %t34
  %t45 = and i1 %t44, %t43
  store i1 %t45, ptr %t34
  %t46 = load i1, ptr %t34
  br i1 %t46, label %L242, label %L240  ; try the next choice while none has matched
L242:
  %t48 = icmp eq i8 %a.elt, 9
  %t49 = xor i1 %t48, 1
  %t50 = load i1, ptr %t34
  %t51 = and i1 %t50, %t49
  store i1 %t51, ptr %t34
  br label %L240
L240:
  %t52 = load i1, ptr %t34
  %t53 = xor i1 %t52, 1
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L243, label %L244  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L243:
  ; [sparrow-http-requests.adb:113:13]
  ; RETURN from Has_Content_Type
  ; apply Equal_Ignoring_Case (function)
  ; apply Value (symbol)
  %t56 = load {ptr, ptr}, ptr %value_s12318
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t64 = load {ptr, ptr}, ptr %value_s12318
  %a.bounds.65 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %t68 = load i32, ptr %index_s12319, !range !11
  %t69 = add i32 0, 1
  %t71 = sub nsw i32 %t68, %t69  ; wrapping here is erroneous or impossible
  %t72 = icmp slt i32 %a1.first.67, %a1.first.60
  %t73 = icmp sgt i32 %a1.first.67, %a1.last.62
  %t74 = or i1 %t72, %t73
  %t75 = icmp slt i32 %t71, %a1.first.60
  %t76 = or i1 %t74, %t75
  %t77 = icmp sgt i32 %t71, %a1.last.62
  %t78 = or i1 %t76, %t77
  %t79 = icmp sle i32 %a1.first.67, %t71
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L245, label %L246, !prof !0
L245:
  br label %L247
L247:
  %t81 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t81)  ; slice bound outside array
  unreachable
L246:
  %t82 = sub i32 %a1.first.67, %a1.first.60
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.57, i32 %t82  ; &A (slice'FIRST)
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.67, ptr %a1.first.addr.85
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t71, ptr %a1.last.addr.86
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.slot, 1
  %t89 = load {ptr, ptr}, ptr %media_type_s12317
  %t90 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat.88, {ptr, ptr} %t89)
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t90
L244:
  br label %L239
  ; -- END IF
L239:
  br label %L237
L237:
  %Index.at.last = icmp eq i32 %t20, %a1.last
  br i1 %Index.at.last, label %L238, label %L248  ; -> loop.exit / loop.inc
L248:
  %t93 = add nsw i32 %t20, 1
  store i32 %t93, ptr %index_s12319
  br label %L236
L238:
  ; [sparrow-http-requests.adb:116:7]
  ; RETURN from Has_Content_Type
  ; apply Equal_Ignoring_Case (function)
  %t94 = load {ptr, ptr}, ptr %value_s12318
  %t95 = load {ptr, ptr}, ptr %media_type_s12317
  %t96 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t94, {ptr, ptr} %t95)
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.97 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.97)  ; leaving every secondary stack master
  ret i8 %t96
}


; ============================================================
; FUNCTION Checked
  ; [sparrow-http-requests.adb:119:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__checked_s3091745049({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %value_s12321 = alloca {ptr, ptr}
  %default_s12322 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %value_s12321
  store {ptr, ptr} %p1, ptr %default_s12322
  ; [sparrow-http-requests.adb:120:7]
  ; RETURN from Checked
  ; [sparrow-http-requests.adb:120:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Valid_Utf8 (function)
  %t5 = load {ptr, ptr}, ptr %value_s12321
  %t6 = call i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %t5)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L252, label %L253  ; IF expression condition
L252:
  ; apply To_UTF8 (function)
  %t8 = load {ptr, ptr}, ptr %value_s12321
  %t9 = call {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr} %t8)
  br label %L254
L254:
  br label %L251
L253:
  %t10 = load {ptr, ptr}, ptr %default_s12322
  br label %L255
L255:
  br label %L251
L251:
  %t11 = phi {ptr, ptr} [ %t9, %L254 ], [ %t10, %L255 ]
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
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
  %t24 = mul i64 %t23, 1
  %a.block.bytes = add i64 %t24, 8  ; bounds and elements together
  %a.bounds.26 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.27 = getelementptr i8, ptr %a.bounds.26, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.26, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.27, ptr %a.data, i64 %t24, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.27, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.26, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Parameter_Text
  ; [sparrow-http-requests.adb:122:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__parameter_text_s3093971737(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12324 = alloca {ptr, ptr}
  %default_s12325 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L257, label %L256, !prof !1  ; stack extent probe
L256:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L257
L257:
  %this_s12323 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12324
  store {ptr, ptr} %p2, ptr %default_s12325
  ; [sparrow-http-requests.adb:123:15]
  ; RETURN from Parameter_Text
  ; apply Checked (function)
  ; apply Parameter (function)
  %t6 = load {ptr, ptr}, ptr %name_s12324
  %t7 = call {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr %this_s12323, {ptr, ptr} %t6)
  %t8 = load {ptr, ptr}, ptr %default_s12325
  %t9 = call {ptr, ptr} @sparrow__http__requests__checked_s3091745049({ptr, ptr} %t7, {ptr, ptr} %t8)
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
; FUNCTION Query_Text
  ; [sparrow-http-requests.adb:125:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12327 = alloca {ptr, ptr}
  %default_s12328 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L259, label %L258, !prof !1  ; stack extent probe
L258:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L259
L259:
  %this_s12326 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12327
  store {ptr, ptr} %p2, ptr %default_s12328
  ; [sparrow-http-requests.adb:126:15]
  ; RETURN from Query_Text
  ; apply Checked (function)
  ; apply Query_Value (function)
  %t6 = load {ptr, ptr}, ptr %name_s12327
  %t7 = call {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr %this_s12326, {ptr, ptr} %t6)
  %t8 = load {ptr, ptr}, ptr %default_s12328
  %t9 = call {ptr, ptr} @sparrow__http__requests__checked_s3091745049({ptr, ptr} %t7, {ptr, ptr} %t8)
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
; FUNCTION Form_Text
  ; [sparrow-http-requests.adb:128:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12330 = alloca {ptr, ptr}
  %default_s12331 = alloca {ptr, ptr}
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
  %this_s12329 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12330
  store {ptr, ptr} %p2, ptr %default_s12331
  ; [sparrow-http-requests.adb:129:15]
  ; RETURN from Form_Text
  ; apply Checked (function)
  ; apply Form_Value (function)
  %t6 = load {ptr, ptr}, ptr %name_s12330
  %t7 = call {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr %this_s12329, {ptr, ptr} %t6)
  %t8 = load {ptr, ptr}, ptr %default_s12331
  %t9 = call {ptr, ptr} @sparrow__http__requests__checked_s3091745049({ptr, ptr} %t7, {ptr, ptr} %t8)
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
; FUNCTION Integer_Of
  ; [sparrow-http-requests.adb:131:4]
; ============================================================
define i64 @sparrow__http__requests__integer_of_s2180781835({ptr, ptr} %p0, i64 %p1) {
entry:
  %value_s12333 = alloca {ptr, ptr}
  %default_s12334 = alloca i64
  %result_s12335 = alloca i64
  %valid_s12336 = alloca i8, align 4
  %t7 = alloca i64  ; copy-in/copy-out temp
  %t10 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L263, label %L262, !prof !1  ; stack extent probe
L262:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L263
L263:
  store {ptr, ptr} %p0, ptr %value_s12333
  store i64 %p1, ptr %default_s12334
  ; [sparrow-http-requests.adb:132:7]
  ; VAR Result : i64
  ; [sparrow-http-requests.adb:133:7]
  ; VAR Valid : i8
  ; [sparrow-http-requests.adb:135:7]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  %t5 = load {ptr, ptr}, ptr %value_s12333
  %t8 = load i64, ptr %result_s12335
  store i64 %t8, ptr %t7  ; copy-in
  %t11 = load i8, ptr %valid_s12336
  store i8 %t11, ptr %t10  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t5, ptr %t7, ptr %t10)
  %t12 = load i64, ptr %t7  ; copy-out
  store i64 %t12, ptr %result_s12335  ; OUT param copy-back
  %t13 = load i8, ptr %t10  ; copy-out
  %t16 = sext i8 %t13 to i32
  %t17 = icmp sge i32 %t16, 0
  %t18 = icmp sle i32 %t16, 1
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L265, label %L264, !prof !1
L264:
  br label %L266
L266:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L265:
  store i8 %t13, ptr %valid_s12336  ; OUT param copy-back
  ; [sparrow-http-requests.adb:136:7]
  ; RETURN from Integer_Of
  ; [sparrow-http-requests.adb:136:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t21 = load i8, ptr %valid_s12336
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L268, label %L269  ; IF expression condition
L268:
  %t23 = load i64, ptr %result_s12335
  br label %L270
L270:
  br label %L267
L269:
  %t24 = load i64, ptr %default_s12334
  br label %L271
L271:
  br label %L267
L267:
  %t25 = phi i64 [ %t23, %L270 ], [ %t24, %L271 ]
  ret i64 %t25
}


; ============================================================
; FUNCTION Integer_Parameter
  ; [sparrow-http-requests.adb:139:4]
; ============================================================
define i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, i64 %p2) inlinehint {
entry:
  %name_s12338 = alloca {ptr, ptr}
  %default_s12339 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L273, label %L272, !prof !1  ; stack extent probe
L272:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L273
L273:
  %this_s12337 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12338
  store i64 %p2, ptr %default_s12339
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:140:34]
  ; RETURN from Integer_Parameter
  ; apply Integer_Of (function)
  ; apply Parameter (function)
  %t8 = load {ptr, ptr}, ptr %name_s12338
  %t9 = call {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr %this_s12337, {ptr, ptr} %t8)
  %t10 = load i64, ptr %default_s12339
  %t11 = call i64 @sparrow__http__requests__integer_of_s2180781835({ptr, ptr} %t9, i64 %t10)
  ; bound check omitted: the operands confine the value to Long
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t11
}


; ============================================================
; FUNCTION Integer_Query
  ; [sparrow-http-requests.adb:142:4]
; ============================================================
define i64 @sparrow__http__requests__integer_query_s3061895435(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, i64 %p2) inlinehint {
entry:
  %name_s12341 = alloca {ptr, ptr}
  %default_s12342 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L275, label %L274, !prof !1  ; stack extent probe
L274:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L275
L275:
  %this_s12340 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12341
  store i64 %p2, ptr %default_s12342
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:143:34]
  ; RETURN from Integer_Query
  ; apply Integer_Of (function)
  ; apply Query_Value (function)
  %t8 = load {ptr, ptr}, ptr %name_s12341
  %t9 = call {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr %this_s12340, {ptr, ptr} %t8)
  %t10 = load i64, ptr %default_s12342
  %t11 = call i64 @sparrow__http__requests__integer_of_s2180781835({ptr, ptr} %t9, i64 %t10)
  ; bound check omitted: the operands confine the value to Long
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t11
}


; ============================================================
; FUNCTION Cookie
  ; [sparrow-http-requests.adb:146:4]
; ============================================================
define {ptr, ptr} @sparrow__http__requests__cookie_s3369096171(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12344 = alloca {ptr, ptr}
  %source_s12345 = alloca {ptr, ptr}
  %first_s12346 = alloca i32
  %last_s12347 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t291 = alloca i1  ; whether the elements agree
  %value_s12348 = alloca {ptr, ptr}
  %a.bounds.slot.397 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.420 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.547 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L277, label %L276, !prof !1  ; stack extent probe
L276:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L277
L277:
  %this_s12343 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12344
  ; [sparrow-http-requests.adb:147:7]
  ; CONST Source : {ptr, ptr}
  ; apply Header (function)
  %t6 = getelementptr [6 x i8], ptr @.str10, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd10, 1
  %t9 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %this_s12343, {ptr, ptr} %fat)
  store {ptr, ptr} %t9, ptr %source_s12345  ; the object IS the result
  ; [sparrow-http-requests.adb:148:7]
  ; VAR First : i32
  %t11 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12346
  ; [sparrow-http-requests.adb:150:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load {ptr, ptr}, ptr %name_s12344
  %a.bounds.17 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = sext i32 %a1.first.19 to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = add i32 0, 0
  %t30 = sext i32 %t28 to i64
  %t29 = icmp eq i64 %t27, %t30
  %t31 = zext i1 %t29 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Lorelse_check281
Lorelse_check281:
  br i1 %t32, label %Lorelse_done280, label %Lorelse_right279
Lorelse_right279:
  %t34 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds.35 = extractvalue {ptr, ptr} %t34, 1
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = add i32 0, 2147483647  ; Last'LAST
  %t39 = icmp eq i32 %a1.last.37, %t38
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Lorelse_merge282
Lorelse_merge282:
  br label %Lorelse_done280
Lorelse_done280:
  %t42 = phi i1 [ true, %Lorelse_check281 ], [ %t41, %Lorelse_merge282 ]
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L283, label %L284  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L283:
  ; [sparrow-http-requests.adb:151:10]
  ; RETURN from Cookie
  %t45 = getelementptr [0 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd11, 1
  %a.data = extractvalue {ptr, ptr} %fat.47, 0
  %a.bounds.49 = extractvalue {ptr, ptr} %fat.47, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = sext i32 %a1.first.51 to i64
  %t55 = sext i32 %a1.last.53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = mul i64 %t59, 1
  %a.block.bytes = add i64 %t60, 8  ; bounds and elements together
  %a.bounds.62 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.63 = getelementptr i8, ptr %a.bounds.62, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.62, ptr %a.bounds.49, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.63, ptr %a.data, i64 %t60, i1 false)
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %a.data.63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.62, 1
  ret {ptr, ptr} %fat.65
L284:
  br label %L278
  ; -- END IF
L278:
  ; [sparrow-http-requests.adb:153:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L285
  ; -- loop header (L285)
L285:
  ; -- WHILE condition
  %t67 = load i32, ptr %first_s12346
  %t69 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t73 = icmp sle i32 %t67, %a1.last.72
  %t74 = zext i1 %t73 to i8
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L286, label %L287  ; WHILE cond -> body/exit
  ; -- loop body (L286)
L286:
  ; [sparrow-http-requests.adb:154:10]
  ; LOOP (anonymous)
  %iteration.mark.76 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L288
  ; -- loop header (L288)
L288:
  ; -- WHILE condition
  %t77 = load i32, ptr %first_s12346
  %t79 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds.80 = extractvalue {ptr, ptr} %t79, 1
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = icmp sle i32 %t77, %a1.last.82
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br label %Landthen_check293
Landthen_check293:
  br i1 %t85, label %Landthen_right291, label %Landthen_done292
Landthen_right291:
  ; apply Source (symbol)
  %t86 = load {ptr, ptr}, ptr %source_s12345
  %a.data.87 = extractvalue {ptr, ptr} %t86, 0
  %a.bounds.88 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = load i32, ptr %first_s12346
  %a.last = sext i32 %t93 to i64
  %t95 = sext i32 %a1.first.90 to i64
  %t96 = sext i32 %a1.last.92 to i64
  %index.offset = sub i64 %a.last, %t95  ; index - first
  %t98 = sub i64 %t96, %t95
  %t99 = add i64 %t98, 1
  %t100 = icmp slt i64 %t99, 1
  %index.room = select i1 %t100, i64 0, i64 %t99  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L294, label %L295, !prof !0
L294:
  br label %L296
L296:
  %t103 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t103)  ; index check failed
  unreachable
L295:
  %t104 = sext i32 %t93 to i64
  %t105 = sext i32 %a1.first.90 to i64
  %elt.offset = sub nsw i64 %t104, %t105  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.87, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t109 = add i8 0, 32
  %t110 = icmp eq i8 %a.elt, %t109
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br label %Landthen_merge297
Landthen_merge297:
  br label %Landthen_done292
Landthen_done292:
  %t113 = phi i1 [ false, %Landthen_check293 ], [ %t112, %Landthen_merge297 ]
  %t114 = zext i1 %t113 to i8
  %t115 = icmp ne i8 %t114, 0
  br i1 %t115, label %L289, label %L290  ; WHILE cond -> body/exit
  ; -- loop body (L289)
L289:
  ; [sparrow-http-requests.adb:155:13]
  ; ASSIGN First :=
  %t116 = load i32, ptr %first_s12346
  %t117 = add i32 0, 1
  %t119 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t116, i32 %t117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L298, label %L299, !prof !0
L298:
  br label %L296  ; arithmetic overflow
L299:
  store i32 %t120, ptr %first_s12346  ; assignment
  ; -- back to loop header
  br label %L288
  ; -- END LOOP (L290)
L290:
  ; [sparrow-http-requests.adb:157:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t123 = load i32, ptr %first_s12346
  %t125 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds.126 = extractvalue {ptr, ptr} %t125, 1
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.128 = load i32, ptr %a1.last.addr.127
  %t129 = icmp sgt i32 %t123, %a1.last.128
  %t130 = zext i1 %t129 to i8
  %t131 = icmp ne i8 %t130, 0
  br i1 %t131, label %L287, label %L300
L300:
  ; [sparrow-http-requests.adb:158:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-requests.adb:159:13]
  ; VAR Last : i32
  %t132 = load i32, ptr %first_s12346
  %t135 = icmp sge i32 %t132, 0
  %t136 = icmp sle i32 %t132, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L302, label %L301, !prof !1
L301:
  br label %L296  ; bound check
L302:
  store i32 %t132, ptr %last_s12347
  ; [sparrow-http-requests.adb:161:13]
  ; LOOP (anonymous)
  %iteration.mark.138 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L303
  ; -- loop header (L303)
L303:
  ; -- WHILE condition
  %t139 = load i32, ptr %last_s12347, !range !10
  %t141 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds.142 = extractvalue {ptr, ptr} %t141, 1
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = icmp sle i32 %t139, %a1.last.144
  %t146 = zext i1 %t145 to i8
  %t147 = icmp ne i8 %t146, 0
  br label %Landthen_check308
Landthen_check308:
  br i1 %t147, label %Landthen_right306, label %Landthen_done307
Landthen_right306:
  ; apply Source (symbol)
  %t148 = load {ptr, ptr}, ptr %source_s12345
  %a.data.149 = extractvalue {ptr, ptr} %t148, 0
  %a.bounds.150 = extractvalue {ptr, ptr} %t148, 1
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.150, i32 0
  %a1.first.152 = load i32, ptr %a1.first.addr.151
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.150, i32 1
  %a1.last.154 = load i32, ptr %a1.last.addr.153
  %t155 = load i32, ptr %last_s12347, !range !10
  %a.last.156 = sext i32 %t155 to i64
  %t157 = sext i32 %a1.first.152 to i64
  %t158 = sext i32 %a1.last.154 to i64
  %index.offset.159 = sub i64 %a.last.156, %t157  ; index - first
  %t160 = sub i64 %t158, %t157
  %t161 = add i64 %t160, 1
  %t162 = icmp slt i64 %t161, 1
  %index.room.163 = select i1 %t162, i64 0, i64 %t161  ; the elements
  %index.outside.164 = icmp uge i64 %index.offset.159, %index.room.163
  br i1 %index.outside.164, label %L309, label %L310, !prof !0
L309:
  br label %L296  ; index check failed
L310:
  %t165 = sext i32 %t155 to i64
  %t166 = sext i32 %a1.first.152 to i64
  %elt.offset.167 = sub nsw i64 %t165, %t166  ; index - A'FIRST
  %a.elt.addr.168 = getelementptr inbounds i8, ptr %a.data.149, i64 %elt.offset.167  ; &A (I)
  %a.elt.169 = load i8, ptr %a.elt.addr.168  ; A (I)
  %t170 = add i8 0, 59
  %t171 = icmp ne i8 %a.elt.169, %t170
  %t172 = zext i1 %t171 to i8
  %t173 = icmp ne i8 %t172, 0
  br label %Landthen_merge311
Landthen_merge311:
  br label %Landthen_done307
Landthen_done307:
  %t174 = phi i1 [ false, %Landthen_check308 ], [ %t173, %Landthen_merge311 ]
  %t175 = zext i1 %t174 to i8
  %t176 = icmp ne i8 %t175, 0
  br i1 %t176, label %L304, label %L305  ; WHILE cond -> body/exit
  ; -- loop body (L304)
L304:
  ; [sparrow-http-requests.adb:162:16]
  ; ASSIGN Last :=
  %t177 = load i32, ptr %last_s12347, !range !10
  %t178 = add i32 0, 1
  %t180 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t177, i32 %t178)
  %t181 = extractvalue {i32, i1} %t180, 0
  %t182 = extractvalue {i32, i1} %t180, 1
  br i1 %t182, label %L312, label %L313, !prof !0
L312:
  br label %L296  ; arithmetic overflow
L313:
  %t186 = icmp sge i32 %t181, 0
  %t187 = icmp sle i32 %t181, 2147483647
  %t188 = and i1 %t186, %t187
  br i1 %t188, label %L315, label %L314, !prof !1
L314:
  br label %L296  ; bound check
L315:
  store i32 %t181, ptr %last_s12347  ; assignment
  ; -- back to loop header
  br label %L303
  ; -- END LOOP (L305)
L305:
  ; [sparrow-http-requests.adb:164:13]
  ; IF statement
  ; -- evaluate condition
  %t189 = load i32, ptr %last_s12347, !range !10
  %t190 = load i32, ptr %first_s12346
  %t192 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t189, i32 %t190)
  %t193 = extractvalue {i32, i1} %t192, 0
  %t194 = extractvalue {i32, i1} %t192, 1
  br i1 %t194, label %L317, label %L318, !prof !0
L317:
  br label %L296  ; arithmetic overflow
L318:
  %t196 = load {ptr, ptr}, ptr %name_s12344
  %a.bounds.197 = extractvalue {ptr, ptr} %t196, 1
  %a1.first.addr.198 = getelementptr inbounds i32, ptr %a.bounds.197, i32 0
  %a1.first.199 = load i32, ptr %a1.first.addr.198
  %a1.last.addr.200 = getelementptr inbounds i32, ptr %a.bounds.197, i32 1
  %a1.last.201 = load i32, ptr %a1.last.addr.200
  %t202 = sext i32 %a1.first.199 to i64
  %t203 = sext i32 %a1.last.201 to i64
  %t204 = sub i64 %t203, %t202
  %t205 = add i64 %t204, 1
  %t206 = icmp sgt i64 %t202, %t203
  %t207 = select i1 %t206, i64 0, i64 %t205
  %t209 = sext i32 %t193 to i64
  %t208 = icmp sgt i64 %t209, %t207
  %t210 = zext i1 %t208 to i8
  %t211 = icmp ne i8 %t210, 0
  br label %Landthen_check321
Landthen_check321:
  br i1 %t211, label %Landthen_right319, label %Landthen_done320
Landthen_right319:
  ; apply Source (symbol)
  %t212 = load {ptr, ptr}, ptr %source_s12345
  %a.data.213 = extractvalue {ptr, ptr} %t212, 0
  %a.bounds.214 = extractvalue {ptr, ptr} %t212, 1
  %a1.first.addr.215 = getelementptr inbounds i32, ptr %a.bounds.214, i32 0
  %a1.first.216 = load i32, ptr %a1.first.addr.215
  %a1.last.addr.217 = getelementptr inbounds i32, ptr %a.bounds.214, i32 1
  %a1.last.218 = load i32, ptr %a1.last.addr.217
  %t219 = load i32, ptr %first_s12346
  %t220 = load i32, ptr %first_s12346
  %t222 = load {ptr, ptr}, ptr %name_s12344
  %a.bounds.223 = extractvalue {ptr, ptr} %t222, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  %a1.last.227 = load i32, ptr %a1.last.addr.226
  %t228 = sext i32 %a1.first.225 to i64
  %t229 = sext i32 %a1.last.227 to i64
  %t230 = sub i64 %t229, %t228
  %t231 = add i64 %t230, 1
  %t232 = icmp sgt i64 %t228, %t229
  %t233 = select i1 %t232, i64 0, i64 %t231
  %t235 = sext i32 %t220 to i64
  %t236 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t235, i64 %t233)
  %t237 = extractvalue {i64, i1} %t236, 0
  %t238 = extractvalue {i64, i1} %t236, 1
  br i1 %t238, label %L322, label %L323, !prof !0
L322:
  br label %L296  ; arithmetic overflow
L323:
  %t239 = add i32 0, 1
  %t241 = sext i32 %t239 to i64
  %t242 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t237, i64 %t241)
  %t243 = extractvalue {i64, i1} %t242, 0
  %t244 = extractvalue {i64, i1} %t242, 1
  br i1 %t244, label %L324, label %L325, !prof !0
L324:
  br label %L296  ; arithmetic overflow
L325:
  %t245 = trunc i64 %t243 to i32
  %t246 = icmp slt i32 %t219, %a1.first.216
  %t247 = icmp sgt i32 %t219, %a1.last.218
  %t248 = or i1 %t246, %t247
  %t249 = icmp slt i32 %t245, %a1.first.216
  %t250 = or i1 %t248, %t249
  %t251 = icmp sgt i32 %t245, %a1.last.218
  %t252 = or i1 %t250, %t251
  %t253 = icmp sle i32 %t219, %t245
  %t254 = and i1 %t252, %t253
  br i1 %t254, label %L326, label %L327, !prof !0
L326:
  br label %L296  ; slice bound outside array
L327:
  %t255 = sub i32 %t219, %a1.first.216
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.213, i32 %t255  ; &A (slice'FIRST)
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t219, ptr %a1.first.addr.258
  %a1.last.addr.259 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t245, ptr %a1.last.addr.259
  %fat.data.260 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.261 = insertvalue {ptr, ptr} %fat.data.260, ptr %a.bounds.slot, 1
  %t262 = load {ptr, ptr}, ptr %name_s12344
  %a.bounds.263 = extractvalue {ptr, ptr} %fat.261, 1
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
  %a.bounds.274 = extractvalue {ptr, ptr} %t262, 1
  %a1.first.addr.275 = getelementptr inbounds i32, ptr %a.bounds.274, i32 0
  %a1.first.276 = load i32, ptr %a1.first.addr.275
  %a1.last.addr.277 = getelementptr inbounds i32, ptr %a.bounds.274, i32 1
  %a1.last.278 = load i32, ptr %a1.last.addr.277
  %t279 = sext i32 %a1.first.276 to i64
  %t280 = sext i32 %a1.last.278 to i64
  %t281 = sub i64 %t280, %t279
  %t282 = add i64 %t281, 1
  %t283 = icmp sgt i64 %t279, %t280
  %t284 = select i1 %t283, i64 0, i64 %t282
  %t285 = icmp eq i64 %t273, %t284
  %a.data.286 = extractvalue {ptr, ptr} %fat.261, 0
  %a.data.287 = extractvalue {ptr, ptr} %t262, 0
  %t288 = icmp eq i64 %t273, 0
  %t289 = icmp eq i64 %t284, 0
  %t290 = and i1 %t288, %t289
  store i1 %t285, ptr %t291
  br i1 %t285, label %L328, label %L329
L328:
  %t292 = call i32 @memcmp (ptr %a.data.286, ptr %a.data.287, i64 %t273)
  %t293 = icmp eq i32 %t292, 0
  store i1 %t293, ptr %t291
  br label %L329
L329:
  %t294 = load i1, ptr %t291
  %t295 = or i1 %t290, %t294
  %t296 = zext i1 %t295 to i8
  %t297 = icmp ne i8 %t296, 0
  br label %Landthen_merge330
Landthen_merge330:
  br label %Landthen_done320
Landthen_done320:
  %t298 = phi i1 [ false, %Landthen_check321 ], [ %t297, %Landthen_merge330 ]
  %t299 = zext i1 %t298 to i8
  %t300 = icmp ne i8 %t299, 0
  br label %Landthen_check333
Landthen_check333:
  br i1 %t300, label %Landthen_right331, label %Landthen_done332
Landthen_right331:
  ; apply Source (symbol)
  %t301 = load {ptr, ptr}, ptr %source_s12345
  %a.data.302 = extractvalue {ptr, ptr} %t301, 0
  %a.bounds.303 = extractvalue {ptr, ptr} %t301, 1
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.303, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.303, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %t308 = load i32, ptr %first_s12346
  %t310 = load {ptr, ptr}, ptr %name_s12344
  %a.bounds.311 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.312 = getelementptr inbounds i32, ptr %a.bounds.311, i32 0
  %a1.first.313 = load i32, ptr %a1.first.addr.312
  %a1.last.addr.314 = getelementptr inbounds i32, ptr %a.bounds.311, i32 1
  %a1.last.315 = load i32, ptr %a1.last.addr.314
  %t316 = sext i32 %a1.first.313 to i64
  %t317 = sext i32 %a1.last.315 to i64
  %t318 = sub i64 %t317, %t316
  %t319 = add i64 %t318, 1
  %t320 = icmp sgt i64 %t316, %t317
  %t321 = select i1 %t320, i64 0, i64 %t319
  %t323 = sext i32 %t308 to i64
  %t324 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t323, i64 %t321)
  %t325 = extractvalue {i64, i1} %t324, 0
  %t326 = extractvalue {i64, i1} %t324, 1
  br i1 %t326, label %L334, label %L335, !prof !0
L334:
  br label %L296  ; arithmetic overflow
L335:
  %t327 = trunc i64 %t325 to i32
  %a.last.328 = sext i32 %t327 to i64
  %t329 = sext i32 %a1.first.305 to i64
  %t330 = sext i32 %a1.last.307 to i64
  %index.offset.331 = sub i64 %a.last.328, %t329  ; index - first
  %t332 = sub i64 %t330, %t329
  %t333 = add i64 %t332, 1
  %t334 = icmp slt i64 %t333, 1
  %index.room.335 = select i1 %t334, i64 0, i64 %t333  ; the elements
  %index.outside.336 = icmp uge i64 %index.offset.331, %index.room.335
  br i1 %index.outside.336, label %L336, label %L337, !prof !0
L336:
  br label %L296  ; index check failed
L337:
  %t337 = sext i32 %t327 to i64
  %t338 = sext i32 %a1.first.305 to i64
  %elt.offset.339 = sub nsw i64 %t337, %t338  ; index - A'FIRST
  %a.elt.addr.340 = getelementptr inbounds i8, ptr %a.data.302, i64 %elt.offset.339  ; &A (I)
  %a.elt.341 = load i8, ptr %a.elt.addr.340  ; A (I)
  %t342 = add i8 0, 61
  %t343 = icmp eq i8 %a.elt.341, %t342
  %t344 = zext i1 %t343 to i8
  %t345 = icmp ne i8 %t344, 0
  br label %Landthen_merge338
Landthen_merge338:
  br label %Landthen_done332
Landthen_done332:
  %t346 = phi i1 [ false, %Landthen_check333 ], [ %t345, %Landthen_merge338 ]
  %t347 = zext i1 %t346 to i8
  %t348 = icmp ne i8 %t347, 0
  br i1 %t348, label %L339, label %L340  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L339:
  ; [sparrow-http-requests.adb:167:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-requests.adb:168:19]
  ; CONST Value : {ptr, ptr}
  ; apply Source (symbol)
  %t349 = load {ptr, ptr}, ptr %source_s12345
  %a.data.350 = extractvalue {ptr, ptr} %t349, 0
  %a.bounds.351 = extractvalue {ptr, ptr} %t349, 1
  %a1.first.addr.352 = getelementptr inbounds i32, ptr %a.bounds.351, i32 0
  %a1.first.353 = load i32, ptr %a1.first.addr.352
  %a1.last.addr.354 = getelementptr inbounds i32, ptr %a.bounds.351, i32 1
  %a1.last.355 = load i32, ptr %a1.last.addr.354
  %t356 = load i32, ptr %first_s12346
  %t358 = load {ptr, ptr}, ptr %name_s12344
  %a.bounds.359 = extractvalue {ptr, ptr} %t358, 1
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
  %t371 = sext i32 %t356 to i64
  %t372 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t371, i64 %t369)
  %t373 = extractvalue {i64, i1} %t372, 0
  %t374 = extractvalue {i64, i1} %t372, 1
  br i1 %t374, label %L341, label %L342, !prof !0
L341:
  br label %L296  ; arithmetic overflow
L342:
  %t375 = add i32 0, 1
  %t377 = sext i32 %t375 to i64
  %t378 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t373, i64 %t377)
  %t379 = extractvalue {i64, i1} %t378, 0
  %t380 = extractvalue {i64, i1} %t378, 1
  br i1 %t380, label %L343, label %L344, !prof !0
L343:
  br label %L296  ; arithmetic overflow
L344:
  %t381 = load i32, ptr %last_s12347, !range !10
  %t382 = add i32 0, 1
  %t384 = sub nsw i32 %t381, %t382  ; wrapping here is erroneous or impossible
  %t385 = trunc i64 %t379 to i32
  %t386 = icmp slt i32 %t385, %a1.first.353
  %t387 = icmp sgt i32 %t385, %a1.last.355
  %t388 = or i1 %t386, %t387
  %t389 = icmp slt i32 %t384, %a1.first.353
  %t390 = or i1 %t388, %t389
  %t391 = icmp sgt i32 %t384, %a1.last.355
  %t392 = or i1 %t390, %t391
  %t393 = icmp sle i32 %t385, %t384
  %t394 = and i1 %t392, %t393
  br i1 %t394, label %L345, label %L346, !prof !0
L345:
  br label %L296  ; slice bound outside array
L346:
  %t395 = sub i32 %t385, %a1.first.353
  %slice.data.396 = getelementptr inbounds [1 x i8], ptr %a.data.350, i32 %t395  ; &A (slice'FIRST)
  %a1.first.addr.398 = getelementptr inbounds i32, ptr %a.bounds.slot.397, i32 0
  store i32 %t385, ptr %a1.first.addr.398
  %a1.last.addr.399 = getelementptr inbounds i32, ptr %a.bounds.slot.397, i32 1
  store i32 %t384, ptr %a1.last.addr.399
  %fat.data.400 = insertvalue {ptr, ptr} undef, ptr %slice.data.396, 0
  %fat.401 = insertvalue {ptr, ptr} %fat.data.400, ptr %a.bounds.slot.397, 1
  %a.data.402 = extractvalue {ptr, ptr} %fat.401, 0
  %a.bounds.403 = extractvalue {ptr, ptr} %fat.401, 1
  %a1.first.addr.404 = getelementptr inbounds i32, ptr %a.bounds.403, i32 0
  %a1.first.405 = load i32, ptr %a1.first.addr.404
  %a1.last.addr.406 = getelementptr inbounds i32, ptr %a.bounds.403, i32 1
  %a1.last.407 = load i32, ptr %a1.last.addr.406
  %t408 = sext i32 %a1.first.405 to i64
  %t409 = sext i32 %a1.last.407 to i64
  %t410 = sub i64 %t409, %t408
  %t411 = add i64 %t410, 1
  %t412 = icmp sgt i64 %t408, %t409
  %t413 = select i1 %t412, i64 0, i64 %t411
  %stack.now.414 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.415 = ptrtoint ptr %stack.now.414 to i64
  %frame.reaches = sub i64 %stack.now.addr.415, %t413  ; where this frame reaches
  %stack.floor.417 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.418 = icmp ugt i64 %frame.reaches, %stack.floor.417
  br i1 %stack.fits.418, label %L348, label %L347, !prof !1  ; stack extent probe
L347:
  call void @__ada_stack_check(i64 %t413)  ; storage exhaustion check
  br label %L348
L348:
  %t419 = alloca i8, i64 %t413, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t419)
  call void @llvm.memcpy.p0.p0.i64(ptr %t419, ptr %a.data.402, i64 %t413, i1 false)
  %a1.first.addr.421 = getelementptr inbounds i32, ptr %a.bounds.slot.420, i32 0
  store i32 %a1.first.405, ptr %a1.first.addr.421
  %a1.last.addr.422 = getelementptr inbounds i32, ptr %a.bounds.slot.420, i32 1
  store i32 %a1.last.407, ptr %a1.last.addr.422
  %fat.data.423 = insertvalue {ptr, ptr} undef, ptr %t419, 0
  %fat.424 = insertvalue {ptr, ptr} %fat.data.423, ptr %a.bounds.slot.420, 1
  store {ptr, ptr} %fat.424, ptr %value_s12348
  ; [sparrow-http-requests.adb:171:19]
  ; IF statement
  ; -- evaluate condition
  %t426 = load {ptr, ptr}, ptr %value_s12348
  %a.bounds.427 = extractvalue {ptr, ptr} %t426, 1
  %a1.first.addr.428 = getelementptr inbounds i32, ptr %a.bounds.427, i32 0
  %a1.first.429 = load i32, ptr %a1.first.addr.428
  %a1.last.addr.430 = getelementptr inbounds i32, ptr %a.bounds.427, i32 1
  %a1.last.431 = load i32, ptr %a1.last.addr.430
  %t432 = sext i32 %a1.first.429 to i64
  %t433 = sext i32 %a1.last.431 to i64
  %t434 = sub i64 %t433, %t432
  %t435 = add i64 %t434, 1
  %t436 = icmp sgt i64 %t432, %t433
  %t437 = select i1 %t436, i64 0, i64 %t435
  %t438 = add i32 0, 2
  %t440 = sext i32 %t438 to i64
  %t439 = icmp sge i64 %t437, %t440
  %t441 = zext i1 %t439 to i8
  %t442 = icmp ne i8 %t441, 0
  br label %Landthen_check352
Landthen_check352:
  br i1 %t442, label %Landthen_right350, label %Landthen_done351
Landthen_right350:
  ; apply Value (symbol)
  %t443 = load {ptr, ptr}, ptr %value_s12348
  %a.data.444 = extractvalue {ptr, ptr} %t443, 0
  %a.bounds.445 = extractvalue {ptr, ptr} %t443, 1
  %a1.first.addr.446 = getelementptr inbounds i32, ptr %a.bounds.445, i32 0
  %a1.first.447 = load i32, ptr %a1.first.addr.446
  %a1.last.addr.448 = getelementptr inbounds i32, ptr %a.bounds.445, i32 1
  %a1.last.449 = load i32, ptr %a1.last.addr.448
  %t451 = load {ptr, ptr}, ptr %value_s12348
  %a.bounds.452 = extractvalue {ptr, ptr} %t451, 1
  %a1.first.addr.453 = getelementptr inbounds i32, ptr %a.bounds.452, i32 0
  %a1.first.454 = load i32, ptr %a1.first.addr.453
  %a.last.455 = sext i32 %a1.first.454 to i64
  %t456 = sext i32 %a1.first.447 to i64
  %t457 = sext i32 %a1.last.449 to i64
  %index.offset.458 = sub i64 %a.last.455, %t456  ; index - first
  %t459 = sub i64 %t457, %t456
  %t460 = add i64 %t459, 1
  %t461 = icmp slt i64 %t460, 1
  %index.room.462 = select i1 %t461, i64 0, i64 %t460  ; the elements
  %index.outside.463 = icmp uge i64 %index.offset.458, %index.room.462
  br i1 %index.outside.463, label %L353, label %L354, !prof !0
L353:
  br label %L296  ; index check failed
L354:
  %t464 = sext i32 %a1.first.454 to i64
  %t465 = sext i32 %a1.first.447 to i64
  %elt.offset.466 = sub nsw i64 %t464, %t465  ; index - A'FIRST
  %a.elt.addr.467 = getelementptr inbounds i8, ptr %a.data.444, i64 %elt.offset.466  ; &A (I)
  %a.elt.468 = load i8, ptr %a.elt.addr.467  ; A (I)
  %t469 = add i8 0, 34
  %t470 = icmp eq i8 %a.elt.468, %t469
  %t471 = zext i1 %t470 to i8
  %t472 = icmp ne i8 %t471, 0
  br label %Landthen_merge355
Landthen_merge355:
  br label %Landthen_done351
Landthen_done351:
  %t473 = phi i1 [ false, %Landthen_check352 ], [ %t472, %Landthen_merge355 ]
  %t474 = zext i1 %t473 to i8
  %t475 = icmp ne i8 %t474, 0
  br label %Landthen_check358
Landthen_check358:
  br i1 %t475, label %Landthen_right356, label %Landthen_done357
Landthen_right356:
  ; apply Value (symbol)
  %t476 = load {ptr, ptr}, ptr %value_s12348
  %a.data.477 = extractvalue {ptr, ptr} %t476, 0
  %a.bounds.478 = extractvalue {ptr, ptr} %t476, 1
  %a1.first.addr.479 = getelementptr inbounds i32, ptr %a.bounds.478, i32 0
  %a1.first.480 = load i32, ptr %a1.first.addr.479
  %a1.last.addr.481 = getelementptr inbounds i32, ptr %a.bounds.478, i32 1
  %a1.last.482 = load i32, ptr %a1.last.addr.481
  %t484 = load {ptr, ptr}, ptr %value_s12348
  %a.bounds.485 = extractvalue {ptr, ptr} %t484, 1
  %a1.last.addr.486 = getelementptr inbounds i32, ptr %a.bounds.485, i32 1
  %a1.last.487 = load i32, ptr %a1.last.addr.486
  %a.last.488 = sext i32 %a1.last.487 to i64
  %t489 = sext i32 %a1.first.480 to i64
  %t490 = sext i32 %a1.last.482 to i64
  %index.offset.491 = sub i64 %a.last.488, %t489  ; index - first
  %t492 = sub i64 %t490, %t489
  %t493 = add i64 %t492, 1
  %t494 = icmp slt i64 %t493, 1
  %index.room.495 = select i1 %t494, i64 0, i64 %t493  ; the elements
  %index.outside.496 = icmp uge i64 %index.offset.491, %index.room.495
  br i1 %index.outside.496, label %L359, label %L360, !prof !0
L359:
  br label %L296  ; index check failed
L360:
  %t497 = sext i32 %a1.last.487 to i64
  %t498 = sext i32 %a1.first.480 to i64
  %elt.offset.499 = sub nsw i64 %t497, %t498  ; index - A'FIRST
  %a.elt.addr.500 = getelementptr inbounds i8, ptr %a.data.477, i64 %elt.offset.499  ; &A (I)
  %a.elt.501 = load i8, ptr %a.elt.addr.500  ; A (I)
  %t502 = add i8 0, 34
  %t503 = icmp eq i8 %a.elt.501, %t502
  %t504 = zext i1 %t503 to i8
  %t505 = icmp ne i8 %t504, 0
  br label %Landthen_merge361
Landthen_merge361:
  br label %Landthen_done357
Landthen_done357:
  %t506 = phi i1 [ false, %Landthen_check358 ], [ %t505, %Landthen_merge361 ]
  %t507 = zext i1 %t506 to i8
  %t508 = icmp ne i8 %t507, 0
  br i1 %t508, label %L362, label %L363  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L362:
  ; [sparrow-http-requests.adb:172:22]
  ; RETURN from Cookie
  ; apply Value (symbol)
  %t509 = load {ptr, ptr}, ptr %value_s12348
  %a.data.510 = extractvalue {ptr, ptr} %t509, 0
  %a.bounds.511 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.512 = getelementptr inbounds i32, ptr %a.bounds.511, i32 0
  %a1.first.513 = load i32, ptr %a1.first.addr.512
  %a1.last.addr.514 = getelementptr inbounds i32, ptr %a.bounds.511, i32 1
  %a1.last.515 = load i32, ptr %a1.last.addr.514
  %t517 = load {ptr, ptr}, ptr %value_s12348
  %a.bounds.518 = extractvalue {ptr, ptr} %t517, 1
  %a1.first.addr.519 = getelementptr inbounds i32, ptr %a.bounds.518, i32 0
  %a1.first.520 = load i32, ptr %a1.first.addr.519
  %t521 = add i32 0, 1
  %t523 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.520, i32 %t521)
  %t524 = extractvalue {i32, i1} %t523, 0
  %t525 = extractvalue {i32, i1} %t523, 1
  br i1 %t525, label %L364, label %L365, !prof !0
L364:
  br label %L296  ; arithmetic overflow
L365:
  %t527 = load {ptr, ptr}, ptr %value_s12348
  %a.bounds.528 = extractvalue {ptr, ptr} %t527, 1
  %a1.last.addr.529 = getelementptr inbounds i32, ptr %a.bounds.528, i32 1
  %a1.last.530 = load i32, ptr %a1.last.addr.529
  %t531 = add i32 0, 1
  %t533 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.530, i32 %t531)
  %t534 = extractvalue {i32, i1} %t533, 0
  %t535 = extractvalue {i32, i1} %t533, 1
  br i1 %t535, label %L366, label %L367, !prof !0
L366:
  br label %L296  ; arithmetic overflow
L367:
  %t536 = icmp slt i32 %t524, %a1.first.513
  %t537 = icmp sgt i32 %t524, %a1.last.515
  %t538 = or i1 %t536, %t537
  %t539 = icmp slt i32 %t534, %a1.first.513
  %t540 = or i1 %t538, %t539
  %t541 = icmp sgt i32 %t534, %a1.last.515
  %t542 = or i1 %t540, %t541
  %t543 = icmp sle i32 %t524, %t534
  %t544 = and i1 %t542, %t543
  br i1 %t544, label %L368, label %L369, !prof !0
L368:
  br label %L296  ; slice bound outside array
L369:
  %t545 = sub i32 %t524, %a1.first.513
  %slice.data.546 = getelementptr inbounds [1 x i8], ptr %a.data.510, i32 %t545  ; &A (slice'FIRST)
  %a1.first.addr.548 = getelementptr inbounds i32, ptr %a.bounds.slot.547, i32 0
  store i32 %t524, ptr %a1.first.addr.548
  %a1.last.addr.549 = getelementptr inbounds i32, ptr %a.bounds.slot.547, i32 1
  store i32 %t534, ptr %a1.last.addr.549
  %fat.data.550 = insertvalue {ptr, ptr} undef, ptr %slice.data.546, 0
  %fat.551 = insertvalue {ptr, ptr} %fat.data.550, ptr %a.bounds.slot.547, 1
  %a.data.552 = extractvalue {ptr, ptr} %fat.551, 0
  %a.bounds.553 = extractvalue {ptr, ptr} %fat.551, 1
  %a1.first.addr.554 = getelementptr inbounds i32, ptr %a.bounds.553, i32 0
  %a1.first.555 = load i32, ptr %a1.first.addr.554
  %a1.last.addr.556 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  %a1.last.557 = load i32, ptr %a1.last.addr.556
  %t558 = sext i32 %a1.first.555 to i64
  %t559 = sext i32 %a1.last.557 to i64
  %t560 = sub i64 %t559, %t558
  %t561 = add i64 %t560, 1
  %t562 = icmp sgt i64 %t558, %t559
  %t563 = select i1 %t562, i64 0, i64 %t561
  %t564 = mul i64 %t563, 1
  %a.block.bytes.565 = add i64 %t564, 8  ; bounds and elements together
  %a.bounds.566 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.565)
  %a.data.567 = getelementptr i8, ptr %a.bounds.566, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.566, ptr %a.bounds.553, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.567, ptr %a.data.552, i64 %t564, i1 false)
  %fat.data.568 = insertvalue {ptr, ptr} undef, ptr %a.data.567, 0
  %fat.569 = insertvalue {ptr, ptr} %fat.data.568, ptr %a.bounds.566, 1
  ret {ptr, ptr} %fat.569
L363:
  br label %L349
  ; -- END IF
L349:
  ; [sparrow-http-requests.adb:174:19]
  ; RETURN from Cookie
  %t570 = load {ptr, ptr}, ptr %value_s12348
  %a.data.571 = extractvalue {ptr, ptr} %t570, 0
  %a.bounds.572 = extractvalue {ptr, ptr} %t570, 1
  %a1.first.addr.573 = getelementptr inbounds i32, ptr %a.bounds.572, i32 0
  %a1.first.574 = load i32, ptr %a1.first.addr.573
  %a1.last.addr.575 = getelementptr inbounds i32, ptr %a.bounds.572, i32 1
  %a1.last.576 = load i32, ptr %a1.last.addr.575
  %t577 = sext i32 %a1.first.574 to i64
  %t578 = sext i32 %a1.last.576 to i64
  %t579 = sub i64 %t578, %t577
  %t580 = add i64 %t579, 1
  %t581 = icmp sgt i64 %t577, %t578
  %t582 = select i1 %t581, i64 0, i64 %t580
  %t583 = mul i64 %t582, 1
  %a.block.bytes.584 = add i64 %t583, 8  ; bounds and elements together
  %a.bounds.585 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.584)
  %a.data.586 = getelementptr i8, ptr %a.bounds.585, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.585, ptr %a.bounds.572, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.586, ptr %a.data.571, i64 %t583, i1 false)
  %fat.data.587 = insertvalue {ptr, ptr} undef, ptr %a.data.586, 0
  %fat.588 = insertvalue {ptr, ptr} %fat.data.587, ptr %a.bounds.585, 1
  ret {ptr, ptr} %fat.588
L340:
  br label %L316
  ; -- END IF
L316:
  ; [sparrow-http-requests.adb:177:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t589 = load i32, ptr %last_s12347, !range !10
  %t591 = load {ptr, ptr}, ptr %source_s12345
  %a.bounds.592 = extractvalue {ptr, ptr} %t591, 1
  %a1.last.addr.593 = getelementptr inbounds i32, ptr %a.bounds.592, i32 1
  %a1.last.594 = load i32, ptr %a1.last.addr.593
  %t595 = icmp sgt i32 %t589, %a1.last.594
  %t596 = zext i1 %t595 to i8
  %t597 = icmp ne i8 %t596, 0
  br i1 %t597, label %L371, label %L370
L371:
  br label %L287
L370:
  ; [sparrow-http-requests.adb:178:13]
  ; ASSIGN First :=
  %t598 = load i32, ptr %last_s12347, !range !10
  %t599 = add i32 0, 1
  %t601 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t598, i32 %t599)
  %t602 = extractvalue {i32, i1} %t601, 0
  %t603 = extractvalue {i32, i1} %t601, 1
  br i1 %t603, label %L372, label %L373, !prof !0
L372:
  br label %L296  ; arithmetic overflow
L373:
  store i32 %t602, ptr %first_s12346  ; assignment
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L285
  ; -- END LOOP (L287)
L287:
  ; [sparrow-http-requests.adb:181:7]
  ; RETURN from Cookie
  %t605 = getelementptr [0 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.606 = insertvalue {ptr, ptr} undef, ptr %t605, 0
  %fat.607 = insertvalue {ptr, ptr} %fat.data.606, ptr @.bnd12, 1
  %a.data.608 = extractvalue {ptr, ptr} %fat.607, 0
  %a.bounds.609 = extractvalue {ptr, ptr} %fat.607, 1
  %a1.first.addr.610 = getelementptr inbounds i32, ptr %a.bounds.609, i32 0
  %a1.first.611 = load i32, ptr %a1.first.addr.610
  %a1.last.addr.612 = getelementptr inbounds i32, ptr %a.bounds.609, i32 1
  %a1.last.613 = load i32, ptr %a1.last.addr.612
  %t614 = sext i32 %a1.first.611 to i64
  %t615 = sext i32 %a1.last.613 to i64
  %t616 = sub i64 %t615, %t614
  %t617 = add i64 %t616, 1
  %t618 = icmp sgt i64 %t614, %t615
  %t619 = select i1 %t618, i64 0, i64 %t617
  %t620 = mul i64 %t619, 1
  %a.block.bytes.621 = add i64 %t620, 8  ; bounds and elements together
  %a.bounds.622 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.621)
  %a.data.623 = getelementptr i8, ptr %a.bounds.622, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.622, ptr %a.bounds.609, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.623, ptr %a.data.608, i64 %t620, i1 false)
  %fat.data.624 = insertvalue {ptr, ptr} undef, ptr %a.data.623, 0
  %fat.625 = insertvalue {ptr, ptr} %fat.data.624, ptr %a.bounds.622, 1
  ret {ptr, ptr} %fat.625
}


; ============================================================
; PROCEDURE Load
  ; [sparrow-http-requests.adb:188:4]
; ============================================================
define void @sparrow__http__requests__load_s3113256782(ptr nonnull noalias dereferenceable(1651) %p0, ptr nonnull noalias nocapture dereferenceable(21) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t13 = alloca [21 x i8]  ; record aggregate
  %ss.mark.27 = alloca { ptr, i64, i64 }
  %head_s12352 = alloca [1065 x i8], align 8  ; record type
  %t32 = alloca [16 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L375, label %L374, !prof !1  ; stack extent probe
L374:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L375
L375:
  %this_s12349 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %bytes_s12350 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12351 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:189:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__http__requests__free_s3796603901(ptr %this_s12349)
  ; [sparrow-http-requests.adb:190:7]
  ; ASSIGN .Bytes :=
  %t9 = getelementptr i8, ptr %this_s12349, i64 0  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t9, ptr %bytes_s12350, i64 21, i1 false)
  ; [sparrow-http-requests.adb:191:7]
  ; ASSIGN Bytes :=
  %t14 = getelementptr i8, ptr %t13, i64 0  ; field
  %t15 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t15, ptr %t14
  %t16 = getelementptr i8, ptr %t13, i64 16  ; field
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L377, label %L376, !prof !1
L376:
  br label %L378
L378:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L377:
  store i32 %t17, ptr %t16
  %t24 = getelementptr i8, ptr %t13, i64 20  ; field
  store i8 0, ptr %t24
  call void @llvm.memmove.p0.p0.i64(ptr %bytes_s12350, ptr %t13, i64 21, i1 false)
  ; [sparrow-http-requests.adb:193:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.28 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.28, ptr %ss.mark.27
  ; [sparrow-http-requests.adb:194:10]
  ; CONST Head : ptr
  ; apply Parse_Head (function)
  ; apply Bytes (function)
  %t31 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12349)
  %t33 = getelementptr i8, ptr %t32, i64 0  ; field
  %t34 = add i32 0, 2147483647  ; Last'LAST
  %t35 = add i32 0, 2
  %t36 = udiv i32 %t34, %t35
  store i32 %t36, ptr %t33
  %t37 = getelementptr i8, ptr %t32, i64 4  ; field
  %t38 = add i32 0, 2147483647  ; Last'LAST
  %t39 = add i32 0, 2
  %t40 = udiv i32 %t38, %t39
  store i32 %t40, ptr %t37
  %t41 = getelementptr i8, ptr %t32, i64 8  ; field
  %t42 = add i64 0, 0
  %t45 = sext i32 0 to i64
  %t46 = icmp sge i64 %t42, %t45
  %t47 = icmp sle i64 %t42, 4611686018427387904
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L380, label %L379, !prof !1
L379:
  br label %L378  ; bound check
L380:
  store i64 %t42, ptr %t41
  %t49 = call ptr @sparrow__http__parser__parse_head_s3343478225({ptr, ptr} %t31, ptr %t32)
  call void @llvm.memmove.p0.p0.i64(ptr %head_s12352, ptr %t49, i64 1065, i1 false)
  ; [sparrow-http-requests.adb:199:10]
  ; ASSIGN Valid :=
  %t52 = getelementptr i8, ptr %head_s12352, i64 0  ; field
  %t53 = load i8, ptr %t52  ; .Outcome
  %t55 = icmp eq i8 %t53, 0
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Landthen_check383
Landthen_check383:
  br i1 %t57, label %Landthen_right381, label %Landthen_done382
Landthen_right381:
  %t59 = getelementptr i8, ptr %head_s12352, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Outcome
  %t62 = icmp eq i8 %t60, 0
  br i1 %t62, label %L385, label %L384, !prof !1
L384:
  br label %L378  ; discriminant check failed
L385:
  %t63 = getelementptr i8, ptr %head_s12352, i64 1051  ; field
  %t64 = load i32, ptr %t63  ; .Head_Length
  %t66 = getelementptr i8, ptr %this_s12349, i64 0  ; field
  %t67 = getelementptr i8, ptr %t66, i64 16  ; field
  %t68 = load i32, ptr %t67  ; .Length
  %t69 = icmp sle i32 %t64, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Landthen_merge386
Landthen_merge386:
  br label %Landthen_done382
Landthen_done382:
  %t72 = phi i1 [ false, %Landthen_check383 ], [ %t71, %Landthen_merge386 ]
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br label %Landthen_check389
Landthen_check389:
  br i1 %t74, label %Landthen_right387, label %Landthen_done388
Landthen_right387:
  %t76 = getelementptr i8, ptr %head_s12352, i64 0  ; field
  %t77 = load i8, ptr %t76  ; .Outcome
  %t79 = icmp eq i8 %t77, 0
  br i1 %t79, label %L391, label %L390, !prof !1
L390:
  br label %L378  ; discriminant check failed
L391:
  %t80 = getelementptr i8, ptr %head_s12352, i64 1063  ; field
  %t81 = load i8, ptr %t80  ; .Chunked
  %t82 = icmp ne i8 %t81, 0
  br label %Lorelse_check394
Lorelse_check394:
  br i1 %t82, label %Lorelse_done393, label %Lorelse_right392
Lorelse_right392:
  %t84 = getelementptr i8, ptr %head_s12352, i64 0  ; field
  %t85 = load i8, ptr %t84  ; .Outcome
  %t87 = icmp eq i8 %t85, 0
  br i1 %t87, label %L396, label %L395, !prof !1
L395:
  br label %L378  ; discriminant check failed
L396:
  %t88 = getelementptr i8, ptr %head_s12352, i64 1055  ; field
  %t89 = load i64, ptr %t88  ; .Body_Length
  ; apply Body_Size (type conversion)
  %t91 = getelementptr i8, ptr %this_s12349, i64 0  ; field
  %t92 = getelementptr i8, ptr %t91, i64 16  ; field
  %t93 = load i32, ptr %t92  ; .Length
  %t95 = getelementptr i8, ptr %head_s12352, i64 0  ; field
  %t96 = load i8, ptr %t95  ; .Outcome
  %t98 = icmp eq i8 %t96, 0
  br i1 %t98, label %L398, label %L397, !prof !1
L397:
  br label %L378  ; discriminant check failed
L398:
  %t99 = getelementptr i8, ptr %head_s12352, i64 1051  ; field
  %t100 = load i32, ptr %t99  ; .Head_Length
  %t102 = sub nsw i32 %t93, %t100  ; wrapping here is erroneous or impossible
  %t105 = sext i32 %t102 to i64
  %t106 = sext i32 0 to i64
  %t107 = icmp sge i64 %t105, %t106
  %t108 = icmp sle i64 %t105, 4611686018427387904
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L400, label %L399, !prof !1
L399:
  br label %L378  ; bound check
L400:
  %t110 = sext i32 %t102 to i64
  %t111 = icmp eq i64 %t89, %t110
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Lorelse_merge401
Lorelse_merge401:
  br label %Lorelse_done393
Lorelse_done393:
  %t114 = phi i1 [ true, %Lorelse_check394 ], [ %t113, %Lorelse_merge401 ]
  %t115 = zext i1 %t114 to i8
  %t116 = icmp ne i8 %t115, 0
  br label %Landthen_merge402
Landthen_merge402:
  br label %Landthen_done388
Landthen_done388:
  %t117 = phi i1 [ false, %Landthen_check389 ], [ %t116, %Landthen_merge402 ]
  %t118 = zext i1 %t117 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t118, ptr %valid_s12351  ; assignment
  ; [sparrow-http-requests.adb:203:10]
  ; IF statement
  ; -- evaluate condition
  %t120 = load i8, ptr %valid_s12351, !range !7
  %t121 = icmp ne i8 %t120, 0
  br i1 %t121, label %L404, label %L405  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L404:
  ; [sparrow-http-requests.adb:204:13]
  ; ASSIGN .Head :=
  %t123 = getelementptr i8, ptr %this_s12349, i64 21  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t123, ptr %head_s12352, i64 1065, i1 false)
  br label %L403
L405:
  br label %L403
  ; -- END IF
L403:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.27
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.127 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.127)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Load_Head
  ; [sparrow-http-requests.adb:209:4]
; ============================================================
define void @sparrow__http__requests__load_head_s3113256782(ptr nonnull noalias dereferenceable(1651) %p0, ptr nonnull noalias nocapture dereferenceable(21) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t13 = alloca [21 x i8]  ; record aggregate
  %ss.mark.27 = alloca { ptr, i64, i64 }
  %head_s12356 = alloca [1065 x i8], align 8  ; record type
  %t32 = alloca [16 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L407, label %L406, !prof !1  ; stack extent probe
L406:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L407
L407:
  %this_s12353 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %bytes_s12354 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12355 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:210:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__http__requests__free_s3796603901(ptr %this_s12353)
  ; [sparrow-http-requests.adb:211:7]
  ; ASSIGN .Bytes :=
  %t9 = getelementptr i8, ptr %this_s12353, i64 0  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t9, ptr %bytes_s12354, i64 21, i1 false)
  ; [sparrow-http-requests.adb:212:7]
  ; ASSIGN Bytes :=
  %t14 = getelementptr i8, ptr %t13, i64 0  ; field
  %t15 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t15, ptr %t14
  %t16 = getelementptr i8, ptr %t13, i64 16  ; field
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L409, label %L408, !prof !1
L408:
  br label %L410
L410:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L409:
  store i32 %t17, ptr %t16
  %t24 = getelementptr i8, ptr %t13, i64 20  ; field
  store i8 0, ptr %t24
  call void @llvm.memmove.p0.p0.i64(ptr %bytes_s12354, ptr %t13, i64 21, i1 false)
  ; [sparrow-http-requests.adb:214:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.28 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.28, ptr %ss.mark.27
  ; [sparrow-http-requests.adb:215:10]
  ; CONST Head : ptr
  ; apply Parse_Head (function)
  ; apply Bytes (function)
  %t31 = call {ptr, ptr} @sparrow__http__requests__bytes_s3234271069(ptr %this_s12353)
  %t33 = getelementptr i8, ptr %t32, i64 0  ; field
  %t34 = add i32 0, 2147483647  ; Last'LAST
  %t35 = add i32 0, 2
  %t36 = udiv i32 %t34, %t35
  store i32 %t36, ptr %t33
  %t37 = getelementptr i8, ptr %t32, i64 4  ; field
  %t38 = add i32 0, 0
  %t41 = icmp sge i32 %t38, 0
  %t42 = icmp sle i32 %t38, 2147483647
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L412, label %L411, !prof !1
L411:
  br label %L410  ; bound check
L412:
  store i32 %t38, ptr %t37
  %t44 = getelementptr i8, ptr %t32, i64 8  ; field
  %t45 = add i64 0, 4611686018427387904  ; Last'LAST
  store i64 %t45, ptr %t44
  %t46 = call ptr @sparrow__http__parser__parse_head_s3343478225({ptr, ptr} %t31, ptr %t32)
  call void @llvm.memmove.p0.p0.i64(ptr %head_s12356, ptr %t46, i64 1065, i1 false)
  ; [sparrow-http-requests.adb:220:10]
  ; ASSIGN Valid :=
  %t49 = getelementptr i8, ptr %head_s12356, i64 0  ; field
  %t50 = load i8, ptr %t49  ; .Outcome
  %t52 = icmp eq i8 %t50, 0
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br label %Landthen_check415
Landthen_check415:
  br i1 %t54, label %Landthen_right413, label %Landthen_done414
Landthen_right413:
  %t56 = getelementptr i8, ptr %head_s12356, i64 0  ; field
  %t57 = load i8, ptr %t56  ; .Outcome
  %t59 = icmp eq i8 %t57, 0
  br i1 %t59, label %L417, label %L416, !prof !1
L416:
  br label %L410  ; discriminant check failed
L417:
  %t60 = getelementptr i8, ptr %head_s12356, i64 1051  ; field
  %t61 = load i32, ptr %t60  ; .Head_Length
  %t63 = getelementptr i8, ptr %this_s12353, i64 0  ; field
  %t64 = getelementptr i8, ptr %t63, i64 16  ; field
  %t65 = load i32, ptr %t64  ; .Length
  %t66 = icmp eq i32 %t61, %t65
  %t67 = zext i1 %t66 to i8
  %t68 = icmp ne i8 %t67, 0
  br label %Landthen_merge418
Landthen_merge418:
  br label %Landthen_done414
Landthen_done414:
  %t69 = phi i1 [ false, %Landthen_check415 ], [ %t68, %Landthen_merge418 ]
  %t70 = zext i1 %t69 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t70, ptr %valid_s12355  ; assignment
  ; [sparrow-http-requests.adb:221:10]
  ; IF statement
  ; -- evaluate condition
  %t72 = load i8, ptr %valid_s12355, !range !7
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L420, label %L421  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L420:
  ; [sparrow-http-requests.adb:222:13]
  ; ASSIGN .Head :=
  %t75 = getelementptr i8, ptr %this_s12353, i64 21  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t75, ptr %head_s12356, i64 1065, i1 false)
  ; [sparrow-http-requests.adb:223:13]
  ; ASSIGN .Streamed :=
  %t79 = getelementptr i8, ptr %this_s12353, i64 1601  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t79  ; assignment
  br label %L419
L421:
  br label %L419
  ; -- END IF
L419:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.27
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.82 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.82)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Set_Client_Address
  ; [sparrow-http-requests.adb:228:4]
; ============================================================
define void @sparrow__http__requests__set_client_address_s4140445691(ptr nonnull noalias nocapture dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %address_s12358 = alloca {ptr, ptr}
  %this_s12357 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %address_s12358
  ; [sparrow-http-requests.adb:229:7]
  ; ASSIGN .Client_Length :=
  %t6 = getelementptr i8, ptr %this_s12357, i64 1647  ; field
  %t8 = load {ptr, ptr}, ptr %address_s12358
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
  %t22 = sext i32 0 to i64
  %t23 = sext i32 45 to i64
  %t24 = icmp sge i64 %t19, %t22
  %t25 = icmp sle i64 %t19, %t23
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L425, label %L424, !prof !1
L424:
  br label %L426
L426:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; bound check
  unreachable
L425:
  %t28 = trunc i64 %t19 to i32
  store i32 %t28, ptr %t6  ; assignment
  ; [sparrow-http-requests.adb:230:7]
  ; ASSIGN indexed/slice :=
  %t30 = getelementptr i8, ptr %this_s12357, i64 1602  ; field
  %t31 = add i32 0, 1
  %t33 = load {ptr, ptr}, ptr %address_s12358
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = sext i32 %a1.first.36 to i64
  %t40 = sext i32 %a1.last.38 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = sext i32 %t31 to i64
  %t48 = icmp slt i64 %t45, 1
  %t49 = icmp sgt i64 %t45, 45
  %t50 = or i1 %t48, %t49
  %t51 = icmp slt i64 %t44, 1
  %t52 = or i1 %t50, %t51
  %t53 = icmp sgt i64 %t44, 45
  %t54 = or i1 %t52, %t53
  %t55 = icmp sle i64 %t45, %t44
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L427, label %L428, !prof !0
L427:
  br label %L426  ; slice bound outside array
L428:
  %t57 = sub i64 %t45, 1  ; slice start - array low
  %t58 = sext i64 %t45 to i128
  %t59 = sext i64 %t44 to i128
  %t60 = sub i128 %t59, %t58
  %t61 = add i128 %t60, 1
  %t62 = icmp sgt i128 %t58, %t59
  %t63 = select i1 %t62, i128 0, i128 %t61
  %t64 = trunc i128 %t63 to i64
  %t65 = load {ptr, ptr}, ptr %address_s12358
  %a.data = extractvalue {ptr, ptr} %t65, 0
  %a.bounds.69 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = sext i32 %a1.first.71 to i64
  %t75 = sext i32 %a1.last.73 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = icmp ne i64 %t79, %t64
  br i1 %t80, label %L429, label %L430, !prof !0
L429:
  br label %L426  ; length check failed
L430:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t30, i64 %t57  ; &A (component)
  %a.elt.addr.82 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.82, i64 %t64, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Set_Streamed
  ; [sparrow-http-requests.adb:233:4]
; ============================================================
define void @sparrow__http__requests__set_streamed_s3796603901(ptr nonnull noalias nocapture dereferenceable(1651) %p0) nounwind uwtable {
entry:
  %this_s12359 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:234:7]
  ; ASSIGN .Streamed :=
  %t6 = getelementptr i8, ptr %this_s12359, i64 1601  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t6  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-http-requests.adb:241:4]
; ============================================================
define void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull noalias nocapture dereferenceable(1651) %p0, {ptr, ptr} %p1, ptr nonnull readonly nocapture dereferenceable(8) %p2) {
entry:
  %name_s12361 = alloca {ptr, ptr}
  %t57 = alloca [44 x i8]  ; record aggregate
  %this_s12360 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12361
  %value_s12362 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:242:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12360, i64 1438  ; field
  %t7 = load i32, ptr %t6  ; .Parameter_Total
  %t9 = icmp slt i32 %t7, 8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check438
Landthen_check438:
  br i1 %t11, label %Landthen_right436, label %Landthen_done437
Landthen_right436:
  %t13 = load {ptr, ptr}, ptr %name_s12361
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = add i64 0, 32  ; 'LENGTH (1)
  %t26 = icmp sle i64 %t24, %t25
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Landthen_merge439
Landthen_merge439:
  br label %Landthen_done437
Landthen_done437:
  %t29 = phi i1 [ false, %Landthen_check438 ], [ %t28, %Landthen_merge439 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L440, label %L441  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L440:
  ; [sparrow-http-requests.adb:243:10]
  ; ASSIGN .Parameter_Total :=
  %t33 = getelementptr i8, ptr %this_s12360, i64 1438  ; field
  %t35 = getelementptr i8, ptr %this_s12360, i64 1438  ; field
  %t36 = load i32, ptr %t35  ; .Parameter_Total
  %t37 = add i32 0, 1
  %t39 = add nsw i32 %t36, %t37  ; wrapping here is erroneous or impossible
  %t42 = icmp sge i32 %t39, 0
  %t43 = icmp sle i32 %t39, 8
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L443, label %L442, !prof !1
L442:
  br label %L444
L444:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; bound check
  unreachable
L443:
  store i32 %t39, ptr %t33  ; assignment
  ; [sparrow-http-requests.adb:244:10]
  ; ASSIGN indexed/slice :=
  %t47 = getelementptr i8, ptr %this_s12360, i64 1086  ; field
  %t49 = getelementptr i8, ptr %this_s12360, i64 1438  ; field
  %t50 = load i32, ptr %t49  ; .Parameter_Total
  %index.below.first = icmp slt i32 %t50, 1
  %index.above.last = icmp sgt i32 %t50, 8
  %t53 = or i1 %index.below.first, %index.above.last
  br i1 %t53, label %L445, label %L446, !prof !0
L445:
  br label %L444  ; index check failed
L446:
  %t54 = zext i32 %t50 to i64
  %elt.offset = sub nsw i64 %t54, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [44 x i8], ptr %t47, i64 %elt.offset  ; &A (I) (composite component)
  %t58 = getelementptr i8, ptr %t57, i64 0  ; field
  call void @llvm.memset.p0.i64(ptr %t58, i8 32, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t63 = getelementptr i8, ptr %t57, i64 32  ; field
  %t65 = load {ptr, ptr}, ptr %name_s12361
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
  %t77 = trunc i64 %t76 to i32
  %t80 = icmp sge i32 %t77, 0
  %t81 = icmp sle i32 %t77, 32
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L448, label %L447, !prof !1
L447:
  br label %L444  ; bound check
L448:
  store i32 %t77, ptr %t63
  %t83 = getelementptr i8, ptr %t57, i64 36  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t83, ptr %value_s12362, i64 8, i1 false)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %t57, i64 44, i1 false)
  ; [sparrow-http-requests.adb:246:10]
  ; ASSIGN indexed/slice :=
  %t87 = getelementptr i8, ptr %this_s12360, i64 1086  ; field
  %t89 = getelementptr i8, ptr %this_s12360, i64 1438  ; field
  %t90 = load i32, ptr %t89  ; .Parameter_Total
  %index.below.first.91 = icmp slt i32 %t90, 1
  %index.above.last.92 = icmp sgt i32 %t90, 8
  %t93 = or i1 %index.below.first.91, %index.above.last.92
  br i1 %t93, label %L449, label %L450, !prof !0
L449:
  br label %L444  ; index check failed
L450:
  %t94 = zext i32 %t90 to i64
  %elt.offset.95 = sub nsw i64 %t94, 1  ; index - A'FIRST
  %a.elt.addr.96 = getelementptr inbounds [44 x i8], ptr %t87, i64 %elt.offset.95  ; &A (I) (composite component)
  %t97 = getelementptr i8, ptr %a.elt.addr.96, i64 0  ; field
  %t98 = add i32 0, 1
  %t100 = load {ptr, ptr}, ptr %name_s12361
  %a.bounds.101 = extractvalue {ptr, ptr} %t100, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %t106 = sext i32 %a1.first.103 to i64
  %t107 = sext i32 %a1.last.105 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = sext i32 %t98 to i64
  %t115 = icmp slt i64 %t112, 1
  %t116 = icmp sgt i64 %t112, 32
  %t117 = or i1 %t115, %t116
  %t118 = icmp slt i64 %t111, 1
  %t119 = or i1 %t117, %t118
  %t120 = icmp sgt i64 %t111, 32
  %t121 = or i1 %t119, %t120
  %t122 = icmp sle i64 %t112, %t111
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L451, label %L452, !prof !0
L451:
  br label %L444  ; slice bound outside array
L452:
  %t124 = sub i64 %t112, 1  ; slice start - array low
  %t125 = sext i64 %t112 to i128
  %t126 = sext i64 %t111 to i128
  %t127 = sub i128 %t126, %t125
  %t128 = add i128 %t127, 1
  %t129 = icmp sgt i128 %t125, %t126
  %t130 = select i1 %t129, i128 0, i128 %t128
  %t131 = trunc i128 %t130 to i64
  %t132 = load {ptr, ptr}, ptr %name_s12361
  %a.data = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.136 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %t141 = sext i32 %a1.first.138 to i64
  %t142 = sext i32 %a1.last.140 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = icmp ne i64 %t146, %t131
  br i1 %t147, label %L453, label %L454, !prof !0
L453:
  br label %L444  ; length check failed
L454:
  %a.elt.addr.148 = getelementptr inbounds [1 x i8], ptr %t97, i64 %t124  ; &A (component)
  %a.elt.addr.149 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.148, ptr %a.elt.addr.149, i64 %t131, i1 false)
  br label %L435
L441:
  br label %L435
  ; -- END IF
L435:
  ret void
}


; ============================================================
; FUNCTION Path_First
  ; [sparrow-http-requests.adb:250:4]
; ============================================================
define i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly nocapture dereferenceable(1651) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12363 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:251:7]
  ; RETURN from Path_First
  ; [sparrow-http-requests.adb:251:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s12363, i64 21  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load i8, ptr %t7  ; .Outcome
  %t10 = icmp eq i8 %t8, 0
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L458, label %L459  ; IF expression condition
L458:
  %t14 = getelementptr i8, ptr %this_s12363, i64 21  ; field
  %t15 = getelementptr i8, ptr %t14, i64 10  ; field
  %t16 = getelementptr i8, ptr %t15, i64 0  ; field
  %t17 = load i32, ptr %t16  ; .First
  br label %L460
L460:
  br label %L457
L459:
  %t18 = add i32 0, 1
  br label %L461
L461:
  br label %L457
L457:
  %t19 = phi i32 [ %t17, %L460 ], [ %t18, %L461 ]
  ret i32 %t19
}


; ============================================================
; PROCEDURE Set_Context
  ; [sparrow-http-requests.adb:257:4]
; ============================================================
define void @sparrow__http__requests__set_context_s2828936454(ptr nonnull noalias nocapture dereferenceable(1651) %p0, ptr nonnull readonly nocapture dereferenceable(159) %p1) nounwind uwtable {
entry:
  %this_s12364 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %to_s12365 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:258:7]
  ; ASSIGN .Called :=
  %t6 = getelementptr i8, ptr %this_s12364, i64 1442  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %to_s12365, i64 159, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-http-requests.adb:261:4]
; ============================================================
define void @sparrow__http__requests__free_s3796603901(ptr nonnull noalias dereferenceable(1651) %p0) {
entry:
  %t9 = alloca [1065 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L465, label %L464, !prof !1  ; stack extent probe
L464:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L465
L465:
  %this_s12366 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-requests.adb:262:7]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %this_s12366, i64 0  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t6)
  ; [sparrow-http-requests.adb:263:7]
  ; ASSIGN .Head :=
  %t8 = getelementptr i8, ptr %this_s12366, i64 21  ; field
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  store i8 1, ptr %t10
  call void @llvm.memmove.p0.p0.i64(ptr %t8, ptr %t9, i64 1065, i1 false)
  ; [sparrow-http-requests.adb:264:7]
  ; ASSIGN .Parameter_Total :=
  %t14 = getelementptr i8, ptr %this_s12366, i64 1438  ; field
  %t15 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t15, ptr %t14  ; assignment
  ; [sparrow-http-requests.adb:265:7]
  ; ASSIGN .Streamed :=
  %t17 = getelementptr i8, ptr %this_s12366, i64 1601  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t17  ; assignment
  ret void
}


; ============================================================
; FUNCTION Json_Nodes
  ; [sparrow-http-requests.adb:273:4]
; ============================================================
define i32 @sparrow__http__requests__json_nodes_s2351373030(ptr nonnull readonly dereferenceable(1651) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %source_s12368 = alloca {ptr, ptr}
  %nodes_s12369 = alloca i64
  %symbol__component_s12370 = alloca ptr  ; the component this iteration names
  %t11 = alloca i64  ; which component the iteration is at
  %t33 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L467, label %L466, !prof !1  ; stack extent probe
L466:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L467
L467:
  %this_s12367 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:274:7]
  ; CONST Source : {ptr, ptr}
  ; apply Content (function)
  %t8 = call {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr %this_s12367)
  store {ptr, ptr} %t8, ptr %source_s12368  ; the object IS the result
  ; [sparrow-http-requests.adb:275:7]
  ; VAR Nodes : i64
  %t9 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Long
  %t10 = sext i32 %t9 to i64
  store i64 %t10, ptr %nodes_s12369
  ; [sparrow-http-requests.adb:277:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t12 = load {ptr, ptr}, ptr %source_s12368
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %Symbol.last = sub i64 %t24, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t24, 0
  br i1 %Symbol.none, label %L471, label %L468, !prof !5  ; -> loop.exit / loop.init
L468:
  store i64 0, ptr %t11
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L469
L469:
  %t29 = load i64, ptr %t11
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t29  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12370  ; the component this iteration names
  ; [sparrow-http-requests.adb:278:10]
  ; IF statement
  ; -- evaluate condition
  %t32 = load ptr, ptr %symbol__component_s12370  ; renamed address
  %t31 = load i8, ptr %t32
  store i1 true, ptr %t33
  %t34 = add i8 0, 44
  %t35 = icmp eq i8 %t31, %t34
  %t36 = xor i1 %t35, 1
  %t37 = load i1, ptr %t33
  %t38 = and i1 %t37, %t36
  store i1 %t38, ptr %t33
  %t39 = load i1, ptr %t33
  br i1 %t39, label %L474, label %L473  ; try the next choice while none has matched
L474:
  %t40 = add i8 0, 91
  %t41 = icmp eq i8 %t31, %t40
  %t42 = xor i1 %t41, 1
  %t43 = load i1, ptr %t33
  %t44 = and i1 %t43, %t42
  store i1 %t44, ptr %t33
  %t45 = load i1, ptr %t33
  br i1 %t45, label %L475, label %L473  ; try the next choice while none has matched
L475:
  %t46 = add i8 0, 123
  %t47 = icmp eq i8 %t31, %t46
  %t48 = xor i1 %t47, 1
  %t49 = load i1, ptr %t33
  %t50 = and i1 %t49, %t48
  store i1 %t50, ptr %t33
  br label %L473
L473:
  %t51 = load i1, ptr %t33
  %t52 = xor i1 %t51, 1
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L476, label %L477  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L476:
  ; [sparrow-http-requests.adb:279:13]
  ; ASSIGN Nodes :=
  %t55 = load i64, ptr %nodes_s12369
  %t56 = add i32 0, 1
  %t58 = sext i32 %t56 to i64
  %t59 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t55, i64 %t58)
  %t60 = extractvalue {i64, i1} %t59, 0
  %t61 = extractvalue {i64, i1} %t59, 1
  br i1 %t61, label %L478, label %L479, !prof !0
L478:
  br label %L480
L480:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t62)  ; arithmetic overflow
  unreachable
L479:
  store i64 %t60, ptr %nodes_s12369  ; assignment
  br label %L472
L477:
  br label %L472
  ; -- END IF
L472:
  br label %L470
L470:
  %t64 = icmp eq i64 %t29, %Symbol.last
  br i1 %t64, label %L471, label %L481  ; -> loop.exit / loop.inc
L481:
  %t65 = add nsw i64 %t29, 1
  store i64 %t65, ptr %t11
  br label %L469
L471:
  ; [sparrow-http-requests.adb:282:7]
  ; RETURN from Json_Nodes
  ; apply Node_Index (type conversion)
  %t67 = load i64, ptr %nodes_s12369
  ; apply Long (type conversion)
  %t68 = add i32 0, 1048576  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t69 = sext i32 %t68 to i64
  %t70 = icmp slt i64 %t67, %t69
  %t66 = select i1 %t70, i64 %t67, i64 %t69  ; 'MIN
  %t73 = sext i32 1 to i64
  %t74 = sext i32 1048576 to i64
  %t75 = icmp sge i64 %t66, %t73
  %t76 = icmp sle i64 %t66, %t74
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L483, label %L482, !prof !1
L482:
  br label %L480  ; bound check
L483:
  %t78 = trunc i64 %t66 to i32
  ; bound check omitted: the operands confine the value to Node_Count
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t78
}


; ============================================================
; FUNCTION Json_Text
  ; [sparrow-http-requests.adb:286:4]
; ============================================================
define i32 @sparrow__http__requests__json_text_s4013837098(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L485, label %L484, !prof !1  ; stack extent probe
L484:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L485
L485:
  %this_s12372 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:286:68]
  ; RETURN from Json_Text
  %t8 = add i32 0, 1
  ; apply Content (function)
  %t11 = call {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr %this_s12372)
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
  %t23 = trunc i64 %t22 to i32
  %t24 = icmp sgt i32 %t8, %t23
  %t7 = select i1 %t24, i32 %t8, i32 %t23  ; 'MAX
  %t27 = icmp sge i32 %t7, 1
  %t28 = icmp sle i32 %t7, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L487, label %L486, !prof !1
L486:
  br label %L488
L488:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; bound check
  unreachable
L487:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t7
}


; ============================================================
; PROCEDURE Parse_Json
  ; [sparrow-http-requests.adb:288:4]
; ============================================================
define void @sparrow__http__requests__parse_json_s2794339464(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias %p1, ptr nonnull readonly dereferenceable(1) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %source_s12376 = alloca {ptr, ptr}
  %valid_s12377 = alloca i8, align 4
  %t43 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L490, label %L489, !prof !1  ; stack extent probe
L489:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L490
L490:
  %this_s12373 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12374 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %options_s12375 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-requests.adb:291:7]
  ; CONST Source : {ptr, ptr}
  ; apply Content (function)
  %t8 = call {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr %this_s12373)
  store {ptr, ptr} %t8, ptr %source_s12376  ; the object IS the result
  ; [sparrow-http-requests.adb:292:7]
  ; VAR Valid : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12377
  ; [sparrow-http-requests.adb:294:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load {ptr, ptr}, ptr %source_s12376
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
  %t24 = icmp sgt i64 %t22, %t25
  %t26 = zext i1 %t24 to i8
  %t27 = icmp ne i8 %t26, 0
  br label %Landthen_check494
Landthen_check494:
  br i1 %t27, label %Landthen_right492, label %Landthen_done493
Landthen_right492:
  %t29 = load {ptr, ptr}, ptr %source_s12376
  %a.bounds.30 = extractvalue {ptr, ptr} %t29, 1
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = add i32 0, 2147483647  ; Last'LAST
  %t34 = icmp slt i32 %a1.last.32, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Landthen_merge495
Landthen_merge495:
  br label %Landthen_done493
Landthen_done493:
  %t37 = phi i1 [ false, %Landthen_check494 ], [ %t36, %Landthen_merge495 ]
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L496, label %L497  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L496:
  ; [sparrow-http-requests.adb:295:10]
  ; CALL Parse
  ; apply Parse (procedure)
  %t41 = load {ptr, ptr}, ptr %source_s12376
  %t44 = load i8, ptr %valid_s12377
  store i8 %t44, ptr %t43  ; copy-in
  call void @sparrow__json__parse_s2921517333(ptr %into_s12374, {ptr, ptr} %t41, ptr %t43, ptr %options_s12375)
  %t46 = load i8, ptr %t43  ; copy-out
  %t49 = sext i8 %t46 to i32
  %t50 = icmp sge i32 %t49, 0
  %t51 = icmp sle i32 %t49, 1
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L499, label %L498, !prof !1
L498:
  br label %L500
L500:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; bound check
  unreachable
L499:
  store i8 %t46, ptr %valid_s12377  ; OUT param copy-back
  br label %L491
L497:
  br label %L491
  ; -- END IF
L491:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__http__requests___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__requests__client_address_s3234271069.elab  ; Client_Address body elaborated
  store i1 true, ptr @sparrow__http__requests__body_streamed_s3092824268.elab  ; Body_Streamed body elaborated
  store i1 true, ptr @sparrow__http__requests__context_s4248556584.elab  ; Context body elaborated
  store i1 true, ptr @sparrow__http__requests__worker_s3755308694.elab  ; Worker body elaborated
  store i1 true, ptr @sparrow__http__requests__now_s2724145426.elab  ; Now body elaborated
  store i1 true, ptr @sparrow__http__requests__connection_s3804695972.elab  ; Connection body elaborated
  store i1 true, ptr @sparrow__http__requests__trace_s2548968521.elab  ; Trace body elaborated
  store i1 true, ptr @sparrow__http__requests__is_empty_s3092824268.elab  ; Is_Empty body elaborated
  store i1 true, ptr @sparrow__http__requests__verb_s3552537293.elab  ; Verb body elaborated
  store i1 true, ptr @sparrow__http__requests__path_s3234271069.elab  ; Path body elaborated
  store i1 true, ptr @sparrow__http__requests__query_s3234271069.elab  ; Query body elaborated
  store i1 true, ptr @sparrow__http__requests__header_s3369096171.elab  ; Header body elaborated
  store i1 true, ptr @sparrow__http__requests__has_header_s3153714850.elab  ; Has_Header body elaborated
  store i1 true, ptr @sparrow__http__requests__content_s3234271069.elab  ; Content body elaborated
  store i1 true, ptr @sparrow__http__requests__parameter_s3369096171.elab  ; Parameter body elaborated
  store i1 true, ptr @sparrow__http__requests__query_value_s3369096171.elab  ; Query_Value body elaborated
  store i1 true, ptr @sparrow__http__requests__has_query_value_s3153714850.elab  ; Has_Query_Value body elaborated
  store i1 true, ptr @sparrow__http__requests__form_value_s3369096171.elab  ; Form_Value body elaborated
  store i1 true, ptr @sparrow__http__requests__has_content_type_s3153714850.elab  ; Has_Content_Type body elaborated
  store i1 true, ptr @sparrow__http__requests__parameter_text_s3093971737.elab  ; Parameter_Text body elaborated
  store i1 true, ptr @sparrow__http__requests__query_text_s3093971737.elab  ; Query_Text body elaborated
  store i1 true, ptr @sparrow__http__requests__form_text_s3093971737.elab  ; Form_Text body elaborated
  store i1 true, ptr @sparrow__http__requests__integer_parameter_s3061895435.elab  ; Integer_Parameter body elaborated
  store i1 true, ptr @sparrow__http__requests__integer_query_s3061895435.elab  ; Integer_Query body elaborated
  store i1 true, ptr @sparrow__http__requests__cookie_s3369096171.elab  ; Cookie body elaborated
  store i1 true, ptr @sparrow__http__requests__load_s3113256782.elab  ; Load body elaborated
  store i1 true, ptr @sparrow__http__requests__load_head_s3113256782.elab  ; Load_Head body elaborated
  store i1 true, ptr @sparrow__http__requests__set_client_address_s4140445691.elab  ; Set_Client_Address body elaborated
  store i1 true, ptr @sparrow__http__requests__set_streamed_s3796603901.elab  ; Set_Streamed body elaborated
  store i1 true, ptr @sparrow__http__requests__add_parameter_s3052421905.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__http__requests__path_first_s4013837098.elab  ; Path_First body elaborated
  store i1 true, ptr @sparrow__http__requests__set_context_s2828936454.elab  ; Set_Context body elaborated
  store i1 true, ptr @sparrow__http__requests__free_s3796603901.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__requests__json_nodes_s2351373030.elab  ; Json_Nodes body elaborated
  store i1 true, ptr @sparrow__http__requests__json_text_s4013837098.elab  ; Json_Text body elaborated
  store i1 true, ptr @sparrow__http__requests__parse_json_s2794339464.elab  ; Parse_Json body elaborated
  store i1 true, ptr @sparrow__http__requests.elab  ; Requests body elaborated
  ret void
}


; String constants
@sparrow__http__requests.elab = linkonce_odr global i1 false
@sparrow__http__requests__verb_s3552537293.elab = linkonce_odr global i1 false
@sparrow__http__requests__path_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__requests__query_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__requests__header_s3369096171.elab = linkonce_odr global i1 false
@sparrow__http__requests__has_header_s3153714850.elab = linkonce_odr global i1 false
@sparrow__http__requests__has_content_type_s3153714850.elab = linkonce_odr global i1 false
@sparrow__http__requests__content_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__requests__body_streamed_s3092824268.elab = linkonce_odr global i1 false
@sparrow__http__requests__json_nodes_s2351373030.elab = linkonce_odr global i1 false
@sparrow__http__requests__json_text_s4013837098.elab = linkonce_odr global i1 false
@sparrow__http__requests__parse_json_s2794339464.elab = linkonce_odr global i1 false
@sparrow__http__requests__parameter_s3369096171.elab = linkonce_odr global i1 false
@sparrow__http__requests__query_value_s3369096171.elab = linkonce_odr global i1 false
@sparrow__http__requests__has_query_value_s3153714850.elab = linkonce_odr global i1 false
@sparrow__http__requests__form_value_s3369096171.elab = linkonce_odr global i1 false
@sparrow__http__requests__cookie_s3369096171.elab = linkonce_odr global i1 false
@sparrow__http__requests__parameter_text_s3093971737.elab = linkonce_odr global i1 false
@sparrow__http__requests__query_text_s3093971737.elab = linkonce_odr global i1 false
@sparrow__http__requests__form_text_s3093971737.elab = linkonce_odr global i1 false
@sparrow__http__requests__integer_parameter_s3061895435.elab = linkonce_odr global i1 false
@sparrow__http__requests__integer_query_s3061895435.elab = linkonce_odr global i1 false
@sparrow__http__requests__context_s4248556584.elab = linkonce_odr global i1 false
@sparrow__http__requests__worker_s3755308694.elab = linkonce_odr global i1 false
@sparrow__http__requests__now_s2724145426.elab = linkonce_odr global i1 false
@sparrow__http__requests__connection_s3804695972.elab = linkonce_odr global i1 false
@sparrow__http__requests__trace_s2548968521.elab = linkonce_odr global i1 false
@sparrow__http__requests__client_address_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__requests__set_context_s2828936454.elab = linkonce_odr global i1 false
@sparrow__http__requests__load_s3113256782.elab = linkonce_odr global i1 false
@sparrow__http__requests__load_head_s3113256782.elab = linkonce_odr global i1 false
@sparrow__http__requests__set_client_address_s4140445691.elab = linkonce_odr global i1 false
@sparrow__http__requests__set_streamed_s3796603901.elab = linkonce_odr global i1 false
@sparrow__http__requests__add_parameter_s3052421905.elab = linkonce_odr global i1 false
@sparrow__http__requests__path_first_s4013837098.elab = linkonce_odr global i1 false
@sparrow__http__requests__is_empty_s3092824268.elab = linkonce_odr global i1 false
@sparrow__http__requests__free_s3796603901.elab = linkonce_odr global i1 false
@sparrow__http__requests__bytes_s3234271069.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__http__requests__loaded_s3092824268.elab = linkonce_odr global i1 false
@sparrow__http__requests__decoded_s2591680588.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__http__requests__names_s3429916118.elab = linkonce_odr global i1 false
@.str9 = private unnamed_addr constant [12 x i8] c"Content-Type", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@sparrow__http__requests__checked_s3091745049.elab = linkonce_odr global i1 false
@sparrow__http__requests__integer_of_s2180781835.elab = linkonce_odr global i1 false
@.str10 = private unnamed_addr constant [6 x i8] c"Cookie", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L896, label %L895, !prof !1  ; stack extent probe
L895:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L896
L896:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L898, label %L897, !prof !1
L897:
  br label %L899
L899:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L898:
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
declare i8 @sparrow__buffers__valid_s2718500060(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare i8 @sparrow__http__parser__consistent_s3528442904(ptr nonnull readonly dereferenceable(1065), {ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__encoding__length_s3860430708(ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i8 @sparrow__encoding__within_s3296041068(ptr nonnull readonly dereferenceable(8), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i64 @sparrow__http__parser__header_value_s2194119923({ptr, ptr}, ptr nonnull readonly dereferenceable(1065), {ptr, ptr})  ; SEPARATE-boundary callee
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare ptr @sparrow__http__parser__parse_head_s3343478225({ptr, ptr}, ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__json__parse_s2921517333(ptr nonnull, {ptr, ptr}, ptr nonnull dereferenceable(1), ptr nonnull readonly dereferenceable(1))  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 65}
!9 = !{i32 0, i32 9}
!10 = !{i32 0, i32 -2147483648}
!11 = !{i32 1, i32 -2147483648}
!12 = !{i8 0, i8 3}
