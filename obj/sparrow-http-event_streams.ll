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
declare void @sparrow__buffers__free_s2370060905(ptr nonnull)
declare void @sparrow__buffers__free_s3262354864(ptr nonnull)
declare void @sparrow__buffers__allocate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__truncate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)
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
; PROCEDURE Begin_Events
  ; [sparrow-http-event_streams.adb:7:4]
; ============================================================
define void @sparrow__http__event_streams__begin_events_s2792967428(ptr nonnull noalias dereferenceable(51) %p0, i32 %p1) {
entry:
  %retry_s12150 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %t56 = alloca i8
  %t65 = alloca i8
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
  %response_s12149 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %retry_s12150
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-event_streams.adb:8:7]
  ; CALL Begin_Stream
  ; apply Begin_Stream (procedure)
  %t8 = getelementptr [32 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__http__responses__begin_stream_s2174453284(ptr %response_s12149, {ptr, ptr} %fat, i16 200)
  ; [sparrow-http-event_streams.adb:9:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t13 = getelementptr [13 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd2, 1
  %t16 = getelementptr [8 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd3, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12149, {ptr, ptr} %fat.15, {ptr, ptr} %fat.18)
  ; [sparrow-http-event_streams.adb:10:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t20 = getelementptr [17 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.21 = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat.22 = insertvalue {ptr, ptr} %fat.data.21, ptr @.bnd4, 1
  %t23 = getelementptr [2 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.24 = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat.25 = insertvalue {ptr, ptr} %fat.data.24, ptr @.bnd5, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12149, {ptr, ptr} %fat.22, {ptr, ptr} %fat.25)
  ; [sparrow-http-event_streams.adb:11:7]
  ; ASSIGN .Heartbeat :=
  %t27 = getelementptr i8, ptr %response_s12149, i64 46  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t27  ; assignment
  ; [sparrow-http-event_streams.adb:12:7]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i32, ptr %retry_s12150, !range !7
  %t30 = add i32 0, 0
  %t31 = icmp sgt i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-event_streams.adb:13:10]
  ; CALL Append
  ; apply Append (procedure)
  %t35 = getelementptr i8, ptr %response_s12149, i64 23  ; field
  %t36 = getelementptr [7 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr @.bnd6, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t39 = load i32, ptr %retry_s12150, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t40 = sext i32 %t39 to i64
  %t41 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t40)
  %a.bounds = extractvalue {ptr, ptr} %fat.38, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.38, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %a.data.55 = extractvalue {ptr, ptr} %t41, 0
  store i8 10, ptr %t56
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr @.bnd7, 1
  %a.bounds.59 = extractvalue {ptr, ptr} %fat.58, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %a.data.64 = extractvalue {ptr, ptr} %fat.58, 0
  store i8 10, ptr %t65
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr @.bnd8, 1
  %a.bounds.68 = extractvalue {ptr, ptr} %fat.67, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %a.data.73 = extractvalue {ptr, ptr} %fat.67, 0
  %t74 = sext i32 %a1.first to i64
  %t75 = sext i32 %a1.last to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = sext i32 %a1.first.52 to i64
  %t81 = sext i32 %a1.last.54 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %t86 = add i64 %t79, %t85
  %t87 = sext i32 %a1.first.61 to i64
  %t88 = sext i32 %a1.last.63 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %t93 = add i64 %t86, %t92
  %t94 = sext i32 %a1.first.70 to i64
  %t95 = sext i32 %a1.last.72 to i64
  %t96 = sub i64 %t95, %t94
  %t97 = add i64 %t96, 1
  %t98 = icmp sgt i64 %t94, %t95
  %t99 = select i1 %t98, i64 0, i64 %t97
  %t100 = add i64 %t93, %t99
  %t101 = icmp eq i64 %t79, 0
  %t102 = select i1 %t101, i32 %a1.first.52, i32 %a1.first  ; result low (null-left → right's low)
  %t103 = icmp eq i64 %t86, 0
  %t104 = select i1 %t103, i32 %a1.first.61, i32 %t102  ; result low (null-left → right's low)
  %t105 = icmp eq i64 %t93, 0
  %t106 = select i1 %t105, i32 %a1.first.70, i32 %t104  ; result low (null-left → right's low)
  %t107 = sext i32 %t106 to i64
  %t108 = add i64 %t107, %t100
  %t109 = sub i64 %t108, 1  ; low + total_len - 1
  %t110 = sext i32 %a1.last.72 to i64
  %t111 = select i1 %t105, i64 %t110, i64 %t109  ; result high (null-left → right's high)
  %t112 = icmp ne i64 %t100, 0
  %t114 = sext i32 2147483647 to i64
  %t115 = icmp sgt i64 %t111, %t114
  %t116 = and i1 %t115, %t112  ; upper-bound check (non-null result)
  br i1 %t116, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t117)  ; catenation result upper bound exceeds index subtype
  unreachable
L7:
  %a.block.bytes = add i64 %t100, 8  ; bounds and elements together
  %a.bounds.119 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.120 = getelementptr i8, ptr %a.bounds.119, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.120, ptr %a.data, i64 %t79, i1 false)
  %t121 = getelementptr i8, ptr %a.data.120, i64 %t79
  call void @llvm.memcpy.p0.p0.i64(ptr %t121, ptr %a.data.55, i64 %t85, i1 false)
  %t122 = add i64 %t79, %t85  ; past operand 2
  %t123 = getelementptr i8, ptr %a.data.120, i64 %t122
  call void @llvm.memcpy.p0.p0.i64(ptr %t123, ptr %a.data.64, i64 %t92, i1 false)
  %t124 = add i64 %t122, %t92  ; past operand 3
  %t125 = getelementptr i8, ptr %a.data.120, i64 %t124
  call void @llvm.memcpy.p0.p0.i64(ptr %t125, ptr %a.data.73, i64 %t99, i1 false)
  %t126 = trunc i64 %t111 to i32
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  store i32 %t106, ptr %a1.first.addr.127
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  store i32 %t126, ptr %a1.last.addr.128
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %a.data.120, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr %a.bounds.119, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t35, {ptr, ptr} %fat.130)
  br label %L3
L5:
  br label %L3
  ; -- END IF
L3:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Single_Line
  ; [sparrow-http-event_streams.adb:18:4]
; ============================================================
define {ptr, ptr} @sparrow__http__event_streams__single_line_s2511072277({ptr, ptr} %p0) {
entry:
  %text_s12152 = alloca {ptr, ptr}
  %result_s12153 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12154 = alloca i32
  %symbol__component_s12155 = alloca ptr  ; the component this iteration names
  %t51 = alloca i64  ; which component the iteration is at
  %t73 = alloca i1  ; membership choices
  %a.bounds.slot.147 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12152
  ; [sparrow-http-event_streams.adb:19:7]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %text_s12152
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
  br i1 %t26, label %L11, label %L12, !prof !0
L11:
  br label %L13
L13:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L12:
  %t29 = trunc i64 %t17 to i32
  %t30 = sext i32 1 to i64
  %t31 = sext i32 %t29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %t37 = icmp ugt i64 %t36, 2147483647
  br i1 %t37, label %L14, label %L15, !prof !0
L14:
  br label %L16
L16:
  %t38 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t38)  ; array object size exceeds INTEGER range
  unreachable
L15:
  %stack.now.39 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.40 = ptrtoint ptr %stack.now.39 to i64
  %frame.reaches = sub i64 %stack.now.addr.40, %t36  ; where this frame reaches
  %stack.floor.42 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.43 = icmp ugt i64 %frame.reaches, %stack.floor.42
  br i1 %stack.fits.43, label %L18, label %L17, !prof !1  ; stack extent probe
L17:
  call void @__ada_stack_check(i64 %t36)  ; storage exhaustion check
  br label %L18
L18:
  %t44 = alloca i8, i64 %t36, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t44)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12153
  ; [sparrow-http-event_streams.adb:20:7]
  ; VAR Last : i32
  %t50 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t50, ptr %last_s12154
  ; [sparrow-http-event_streams.adb:22:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t52 = load {ptr, ptr}, ptr %text_s12152
  %a.data = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = sext i32 %a1.first.56 to i64
  %t60 = sext i32 %a1.last.58 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %Symbol.last = sub i64 %t64, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t64, 0
  br i1 %Symbol.none, label %L22, label %L19, !prof !5  ; -> loop.exit / loop.init
L19:
  store i64 0, ptr %t51
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L20
L20:
  %t69 = load i64, ptr %t51
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t69  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12155  ; the component this iteration names
  ; [sparrow-http-event_streams.adb:23:10]
  ; IF statement
  ; -- evaluate condition
  %t72 = load ptr, ptr %symbol__component_s12155  ; renamed address
  %t71 = load i8, ptr %t72
  store i1 true, ptr %t73
  %t75 = icmp eq i8 %t71, 10
  %t76 = xor i1 %t75, 1
  %t77 = load i1, ptr %t73
  %t78 = and i1 %t77, %t76
  store i1 %t78, ptr %t73
  %t79 = load i1, ptr %t73
  br i1 %t79, label %L25, label %L24  ; try the next choice while none has matched
L25:
  %t81 = icmp eq i8 %t71, 13
  %t82 = xor i1 %t81, 1
  %t83 = load i1, ptr %t73
  %t84 = and i1 %t83, %t82
  store i1 %t84, ptr %t73
  br label %L24
L24:
  %t85 = load i1, ptr %t73
  %t86 = xor i1 %t85, 1
  %t87 = xor i1 %t86, 1
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L26, label %L27  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L26:
  ; [sparrow-http-event_streams.adb:24:13]
  ; ASSIGN Last :=
  %t90 = load i32, ptr %last_s12154, !range !7
  %t91 = add i32 0, 1
  %t93 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t90, i32 %t91)
  %t94 = extractvalue {i32, i1} %t93, 0
  %t95 = extractvalue {i32, i1} %t93, 1
  br i1 %t95, label %L28, label %L29, !prof !0
L28:
  br label %L13  ; arithmetic overflow
L29:
  %t99 = icmp sge i32 %t94, 0
  %t100 = icmp sle i32 %t94, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L31, label %L30, !prof !1
L30:
  br label %L13  ; bound check
L31:
  store i32 %t94, ptr %last_s12154  ; assignment
  ; [sparrow-http-event_streams.adb:25:13]
  ; ASSIGN indexed/slice :=
  %t102 = load {ptr, ptr}, ptr %result_s12153
  %a.data.103 = extractvalue {ptr, ptr} %t102, 0
  %a.bounds.104 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = load i32, ptr %last_s12154, !range !7
  %a.last = sext i32 %t109 to i64
  %t111 = sext i32 %a1.first.106 to i64
  %t112 = sext i32 %a1.last.108 to i64
  %index.offset = sub i64 %a.last, %t111  ; index - first
  %t114 = sub i64 %t112, %t111
  %t115 = add i64 %t114, 1
  %t116 = icmp slt i64 %t115, 1
  %index.room = select i1 %t116, i64 0, i64 %t115  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L32, label %L33, !prof !0
L32:
  br label %L13  ; index check failed
L33:
  %t119 = sext i32 %t109 to i64
  %t120 = sext i32 %a1.first.106 to i64
  %elt.offset = sub nsw i64 %t119, %t120  ; index - A'FIRST
  %a.elt.addr.122 = getelementptr inbounds i8, ptr %a.data.103, i64 %elt.offset  ; &A (I)
  %t124 = load ptr, ptr %symbol__component_s12155  ; renamed address
  %t123 = load i8, ptr %t124
  ; bound check omitted: the operands confine the value to Char
  store i8 %t123, ptr %a.elt.addr.122  ; assignment
  br label %L23
L27:
  br label %L23
  ; -- END IF
L23:
  br label %L21
L21:
  %t125 = icmp eq i64 %t69, %Symbol.last
  br i1 %t125, label %L22, label %L34  ; -> loop.exit / loop.inc
L34:
  %t126 = add nsw i64 %t69, 1
  store i64 %t126, ptr %t51
  br label %L20
L22:
  ; [sparrow-http-event_streams.adb:28:7]
  ; RETURN from Single_Line
  ; apply Result (symbol)
  %t127 = load {ptr, ptr}, ptr %result_s12153
  %a.data.128 = extractvalue {ptr, ptr} %t127, 0
  %a.bounds.129 = extractvalue {ptr, ptr} %t127, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %t134 = add i32 0, 1
  %t135 = load i32, ptr %last_s12154, !range !7
  %t136 = icmp slt i32 %t134, %a1.first.131
  %t137 = icmp sgt i32 %t134, %a1.last.133
  %t138 = or i1 %t136, %t137
  %t139 = icmp slt i32 %t135, %a1.first.131
  %t140 = or i1 %t138, %t139
  %t141 = icmp sgt i32 %t135, %a1.last.133
  %t142 = or i1 %t140, %t141
  %t143 = icmp sle i32 %t134, %t135
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L35, label %L36, !prof !0
L35:
  br label %L13  ; slice bound outside array
L36:
  %t145 = sub i32 %t134, %a1.first.131
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.128, i32 %t145  ; &A (slice'FIRST)
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.slot.147, i32 0
  store i32 %t134, ptr %a1.first.addr.148
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.slot.147, i32 1
  store i32 %t135, ptr %a1.last.addr.149
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr %a.bounds.slot.147, 1
  %a.data.152 = extractvalue {ptr, ptr} %fat.151, 0
  %a.bounds.153 = extractvalue {ptr, ptr} %fat.151, 1
  %a1.first.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 0
  %a1.first.155 = load i32, ptr %a1.first.addr.154
  %a1.last.addr.156 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  %a1.last.157 = load i32, ptr %a1.last.addr.156
  %t158 = sext i32 %a1.first.155 to i64
  %t159 = sext i32 %a1.last.157 to i64
  %t160 = sub i64 %t159, %t158
  %t161 = add i64 %t160, 1
  %t162 = icmp sgt i64 %t158, %t159
  %t163 = select i1 %t162, i64 0, i64 %t161
  %t164 = mul i64 %t163, 1
  %a.block.bytes = add i64 %t164, 8  ; bounds and elements together
  %a.bounds.166 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.167 = getelementptr i8, ptr %a.bounds.166, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.166, ptr %a.bounds.153, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.167, ptr %a.data.152, i64 %t164, i1 false)
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %a.data.167, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr %a.bounds.166, 1
  ret {ptr, ptr} %fat.169
}


; ============================================================
; FUNCTION Event
  ; [sparrow-http-event_streams.adb:31:4]
; ============================================================
define {ptr, ptr} @sparrow__http__event_streams__event_s3418022677({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %data_s12157 = alloca {ptr, ptr}
  %name_s12158 = alloca {ptr, ptr}
  %id_s12159 = alloca {ptr, ptr}
  %into_s12160 = alloca [21 x i8], align 8  ; record type
  %start_s12161 = alloca i32
  %t60 = alloca i8
  %t151 = alloca i8
  %index_s12162 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %t229 = alloca i1  ; membership choices
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t370 = alloca i8
  %a.bounds.slot.467 = alloca [2 x i32]  ; bounds for 1 dims
  %t502 = alloca i8
  %t511 = alloca i8
  %ss.mark.576 = alloca { ptr, i64, i64 }
  %result_s12163 = alloca {ptr, ptr}
  %a.bounds.slot.614 = alloca [2 x i32]  ; bounds for 1 dims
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
  store {ptr, ptr} %p0, ptr %data_s12157
  store {ptr, ptr} %p1, ptr %name_s12158
  store {ptr, ptr} %p2, ptr %id_s12159
  ; [sparrow-http-event_streams.adb:32:7]
  ; VAR Into : ptr
  %t5 = getelementptr i8, ptr %into_s12160, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 21, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %into_s12160, i64 0
  %t7 = add i32 0, 0
  %t10 = icmp sge i32 %t7, 0
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L40, label %L39, !prof !1
L39:
  br label %L41
L41:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L40:
  %t14 = getelementptr i8, ptr %t6, i64 16  ; Length default
  store i32 %t7, ptr %t14
  %t16 = getelementptr i8, ptr %t6, i64 20  ; Overflowed default
  store i8 0, ptr %t16
  %t17 = getelementptr i8, ptr %t6, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t17  ; access default = null
  ; [sparrow-http-event_streams.adb:33:7]
  ; VAR Start : i32
  %t19 = load {ptr, ptr}, ptr %data_s12157
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12161
  ; [sparrow-http-event_streams.adb:35:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load {ptr, ptr}, ptr %name_s12158
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = add i32 0, 0
  %t38 = sext i32 %t36 to i64
  %t37 = icmp sgt i64 %t35, %t38
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L43, label %L44  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L43:
  ; [sparrow-http-event_streams.adb:36:10]
  ; CALL Append
  ; apply Append (procedure)
  %t42 = getelementptr [7 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
  ; apply Single_Line (function)
  %t45 = load {ptr, ptr}, ptr %name_s12158
  %t46 = call {ptr, ptr} @sparrow__http__event_streams__single_line_s2511072277({ptr, ptr} %t45)
  %a.bounds.48 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %a.data.59 = extractvalue {ptr, ptr} %t46, 0
  store i8 10, ptr %t60
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr @.bnd10, 1
  %a.bounds.63 = extractvalue {ptr, ptr} %fat.62, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %a.data.68 = extractvalue {ptr, ptr} %fat.62, 0
  %t69 = sext i32 %a1.first.50 to i64
  %t70 = sext i32 %a1.last.52 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = sext i32 %a1.first.56 to i64
  %t76 = sext i32 %a1.last.58 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = add i64 %t74, %t80
  %t82 = sext i32 %a1.first.65 to i64
  %t83 = sext i32 %a1.last.67 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %t88 = add i64 %t81, %t87
  %t89 = icmp eq i64 %t74, 0
  %t90 = select i1 %t89, i32 %a1.first.56, i32 %a1.first.50  ; result low (null-left → right's low)
  %t91 = icmp eq i64 %t81, 0
  %t92 = select i1 %t91, i32 %a1.first.65, i32 %t90  ; result low (null-left → right's low)
  %t93 = sext i32 %t92 to i64
  %t94 = add i64 %t93, %t88
  %t95 = sub i64 %t94, 1  ; low + total_len - 1
  %t96 = sext i32 %a1.last.67 to i64
  %t97 = select i1 %t91, i64 %t96, i64 %t95  ; result high (null-left → right's high)
  %t98 = icmp ne i64 %t88, 0
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sgt i64 %t97, %t100
  %t102 = and i1 %t101, %t98  ; upper-bound check (non-null result)
  br i1 %t102, label %L45, label %L46, !prof !0
L45:
  br label %L41  ; catenation result upper bound exceeds index subtype
L46:
  %a.block.bytes = add i64 %t88, 8  ; bounds and elements together
  %a.bounds.104 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.105 = getelementptr i8, ptr %a.bounds.104, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.105, ptr %a.data, i64 %t74, i1 false)
  %t106 = getelementptr i8, ptr %a.data.105, i64 %t74
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.59, i64 %t80, i1 false)
  %t107 = add i64 %t74, %t80  ; past operand 2
  %t108 = getelementptr i8, ptr %a.data.105, i64 %t107
  call void @llvm.memcpy.p0.p0.i64(ptr %t108, ptr %a.data.68, i64 %t87, i1 false)
  %t109 = trunc i64 %t97 to i32
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  store i32 %t92, ptr %a1.first.addr.110
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  store i32 %t109, ptr %a1.last.addr.111
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %a.data.105, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr %a.bounds.104, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12160, {ptr, ptr} %fat.113)
  br label %L42
L44:
  br label %L42
  ; -- END IF
L42:
  ; [sparrow-http-event_streams.adb:38:7]
  ; IF statement
  ; -- evaluate condition
  %t115 = load {ptr, ptr}, ptr %id_s12159
  %a.bounds.116 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t121 = sext i32 %a1.first.118 to i64
  %t122 = sext i32 %a1.last.120 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %t127 = add i32 0, 0
  %t129 = sext i32 %t127 to i64
  %t128 = icmp sgt i64 %t126, %t129
  %t130 = zext i1 %t128 to i8
  %t131 = icmp ne i8 %t130, 0
  br i1 %t131, label %L48, label %L49  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L48:
  ; [sparrow-http-event_streams.adb:39:10]
  ; CALL Append
  ; apply Append (procedure)
  %t133 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %t133, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr @.bnd11, 1
  ; apply Single_Line (function)
  %t136 = load {ptr, ptr}, ptr %id_s12159
  %t137 = call {ptr, ptr} @sparrow__http__event_streams__single_line_s2511072277({ptr, ptr} %t136)
  %a.bounds.139 = extractvalue {ptr, ptr} %fat.135, 1
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %a.data.144 = extractvalue {ptr, ptr} %fat.135, 0
  %a.bounds.145 = extractvalue {ptr, ptr} %t137, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %a.data.150 = extractvalue {ptr, ptr} %t137, 0
  store i8 10, ptr %t151
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd12, 1
  %a.bounds.154 = extractvalue {ptr, ptr} %fat.153, 1
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  %a1.first.156 = load i32, ptr %a1.first.addr.155
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  %a1.last.158 = load i32, ptr %a1.last.addr.157
  %a.data.159 = extractvalue {ptr, ptr} %fat.153, 0
  %t160 = sext i32 %a1.first.141 to i64
  %t161 = sext i32 %a1.last.143 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = sext i32 %a1.first.147 to i64
  %t167 = sext i32 %a1.last.149 to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %t172 = add i64 %t165, %t171
  %t173 = sext i32 %a1.first.156 to i64
  %t174 = sext i32 %a1.last.158 to i64
  %t175 = sub i64 %t174, %t173
  %t176 = add i64 %t175, 1
  %t177 = icmp sgt i64 %t173, %t174
  %t178 = select i1 %t177, i64 0, i64 %t176
  %t179 = add i64 %t172, %t178
  %t180 = icmp eq i64 %t165, 0
  %t181 = select i1 %t180, i32 %a1.first.147, i32 %a1.first.141  ; result low (null-left → right's low)
  %t182 = icmp eq i64 %t172, 0
  %t183 = select i1 %t182, i32 %a1.first.156, i32 %t181  ; result low (null-left → right's low)
  %t184 = sext i32 %t183 to i64
  %t185 = add i64 %t184, %t179
  %t186 = sub i64 %t185, 1  ; low + total_len - 1
  %t187 = sext i32 %a1.last.158 to i64
  %t188 = select i1 %t182, i64 %t187, i64 %t186  ; result high (null-left → right's high)
  %t189 = icmp ne i64 %t179, 0
  %t191 = sext i32 2147483647 to i64
  %t192 = icmp sgt i64 %t188, %t191
  %t193 = and i1 %t192, %t189  ; upper-bound check (non-null result)
  br i1 %t193, label %L50, label %L51, !prof !0
L50:
  br label %L41  ; catenation result upper bound exceeds index subtype
L51:
  %a.block.bytes.194 = add i64 %t179, 8  ; bounds and elements together
  %a.bounds.195 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.194)
  %a.data.196 = getelementptr i8, ptr %a.bounds.195, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.196, ptr %a.data.144, i64 %t165, i1 false)
  %t197 = getelementptr i8, ptr %a.data.196, i64 %t165
  call void @llvm.memcpy.p0.p0.i64(ptr %t197, ptr %a.data.150, i64 %t171, i1 false)
  %t198 = add i64 %t165, %t171  ; past operand 2
  %t199 = getelementptr i8, ptr %a.data.196, i64 %t198
  call void @llvm.memcpy.p0.p0.i64(ptr %t199, ptr %a.data.159, i64 %t178, i1 false)
  %t200 = trunc i64 %t188 to i32
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  store i32 %t183, ptr %a1.first.addr.201
  %a1.last.addr.202 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  store i32 %t200, ptr %a1.last.addr.202
  %fat.data.203 = insertvalue {ptr, ptr} undef, ptr %a.data.196, 0
  %fat.204 = insertvalue {ptr, ptr} %fat.data.203, ptr %a.bounds.195, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12160, {ptr, ptr} %fat.204)
  br label %L47
L49:
  br label %L47
  ; -- END IF
L47:
  ; [sparrow-http-event_streams.adb:42:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t205 = load {ptr, ptr}, ptr %data_s12157
  %a.bounds.206 = extractvalue {ptr, ptr} %t205, 1
  %a1.first.addr.207 = getelementptr inbounds i32, ptr %a.bounds.206, i32 0
  %a1.first.208 = load i32, ptr %a1.first.addr.207
  %a1.last.addr.209 = getelementptr inbounds i32, ptr %a.bounds.206, i32 1
  %a1.last.210 = load i32, ptr %a1.last.addr.209
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.208, %a1.last.210
  br i1 %Index.range.null, label %L55, label %L52, !prof !5  ; -> loop.exit / loop.init
L52:
  store i32 %a1.first.208, ptr %index_s12162
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L53
L53:
  %t213 = load i32, ptr %index_s12162
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-event_streams.adb:43:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t216 = load {ptr, ptr}, ptr %data_s12157
  %a.data.217 = extractvalue {ptr, ptr} %t216, 0
  %a.bounds.218 = extractvalue {ptr, ptr} %t216, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = load i32, ptr %index_s12162, !range !8
  %t224 = sext i32 %t223 to i64
  %t225 = sext i32 %a1.first.220 to i64
  %elt.offset = sub nsw i64 %t224, %t225  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.217, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t229
  %t231 = icmp eq i8 %a.elt, 10
  %t232 = xor i1 %t231, 1
  %t233 = load i1, ptr %t229
  %t234 = and i1 %t233, %t232
  store i1 %t234, ptr %t229
  %t235 = load i1, ptr %t229
  br i1 %t235, label %L58, label %L57  ; try the next choice while none has matched
L58:
  %t237 = icmp eq i8 %a.elt, 13
  %t238 = xor i1 %t237, 1
  %t239 = load i1, ptr %t229
  %t240 = and i1 %t239, %t238
  store i1 %t240, ptr %t229
  br label %L57
L57:
  %t241 = load i1, ptr %t229
  %t242 = xor i1 %t241, 1
  %t243 = zext i1 %t242 to i8
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L59, label %L60  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L59:
  ; [sparrow-http-event_streams.adb:44:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t245 = load {ptr, ptr}, ptr %data_s12157
  %a.data.246 = extractvalue {ptr, ptr} %t245, 0
  %a.bounds.247 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.247, i32 0
  %a1.first.249 = load i32, ptr %a1.first.addr.248
  %a1.last.addr.250 = getelementptr inbounds i32, ptr %a.bounds.247, i32 1
  %a1.last.251 = load i32, ptr %a1.last.addr.250
  %t252 = load i32, ptr %index_s12162, !range !8
  %t253 = sext i32 %t252 to i64
  %t254 = sext i32 %a1.first.249 to i64
  %elt.offset.255 = sub nsw i64 %t253, %t254  ; index - A'FIRST
  %a.elt.addr.256 = getelementptr inbounds i8, ptr %a.data.246, i64 %elt.offset.255  ; &A (I)
  %a.elt.257 = load i8, ptr %a.elt.addr.256  ; A (I)
  %t259 = icmp eq i8 %a.elt.257, 10
  %t260 = zext i1 %t259 to i8
  %t261 = icmp ne i8 %t260, 0
  br label %Landthen_check64
Landthen_check64:
  br i1 %t261, label %Landthen_right62, label %Landthen_done63
Landthen_right62:
  %t262 = load i32, ptr %index_s12162, !range !8
  %t264 = load {ptr, ptr}, ptr %data_s12157
  %a.bounds.265 = extractvalue {ptr, ptr} %t264, 1
  %a1.first.addr.266 = getelementptr inbounds i32, ptr %a.bounds.265, i32 0
  %a1.first.267 = load i32, ptr %a1.first.addr.266
  %t268 = icmp sgt i32 %t262, %a1.first.267
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br label %Landthen_merge65
Landthen_merge65:
  br label %Landthen_done63
Landthen_done63:
  %t271 = phi i1 [ false, %Landthen_check64 ], [ %t270, %Landthen_merge65 ]
  %t272 = zext i1 %t271 to i8
  %t273 = icmp ne i8 %t272, 0
  br label %Landthen_check68
Landthen_check68:
  br i1 %t273, label %Landthen_right66, label %Landthen_done67
Landthen_right66:
  ; apply Data (symbol)
  %t274 = load {ptr, ptr}, ptr %data_s12157
  %a.data.275 = extractvalue {ptr, ptr} %t274, 0
  %a.bounds.276 = extractvalue {ptr, ptr} %t274, 1
  %a1.first.addr.277 = getelementptr inbounds i32, ptr %a.bounds.276, i32 0
  %a1.first.278 = load i32, ptr %a1.first.addr.277
  %a1.last.addr.279 = getelementptr inbounds i32, ptr %a.bounds.276, i32 1
  %a1.last.280 = load i32, ptr %a1.last.addr.279
  %t281 = load i32, ptr %index_s12162, !range !8
  %t282 = add i32 0, 1
  %t284 = sub nsw i32 %t281, %t282  ; wrapping here is erroneous or impossible
  %a.last = sext i32 %t284 to i64
  %t286 = sext i32 %a1.first.278 to i64
  %t287 = sext i32 %a1.last.280 to i64
  %index.offset = sub i64 %a.last, %t286  ; index - first
  %t289 = sub i64 %t287, %t286
  %t290 = add i64 %t289, 1
  %t291 = icmp slt i64 %t290, 1
  %index.room = select i1 %t291, i64 0, i64 %t290  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L69, label %L70, !prof !0
L69:
  br label %L41  ; index check failed
L70:
  %t294 = sext i32 %t284 to i64
  %t295 = sext i32 %a1.first.278 to i64
  %elt.offset.296 = sub nsw i64 %t294, %t295  ; index - A'FIRST
  %a.elt.addr.297 = getelementptr inbounds i8, ptr %a.data.275, i64 %elt.offset.296  ; &A (I)
  %a.elt.298 = load i8, ptr %a.elt.addr.297  ; A (I)
  %t300 = icmp eq i8 %a.elt.298, 13
  %t301 = zext i1 %t300 to i8
  %t302 = icmp ne i8 %t301, 0
  br label %Landthen_merge71
Landthen_merge71:
  br label %Landthen_done67
Landthen_done67:
  %t303 = phi i1 [ false, %Landthen_check68 ], [ %t302, %Landthen_merge71 ]
  %t304 = zext i1 %t303 to i8
  %t306 = icmp ne i8 %t304, 0
  %t307 = xor i1 %t306, 1
  %t305 = zext i1 %t307 to i8
  %t308 = icmp ne i8 %t305, 0
  br i1 %t308, label %L72, label %L73  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L72:
  ; [sparrow-http-event_streams.adb:45:16]
  ; CALL Append
  ; apply Append (procedure)
  %t310 = getelementptr [6 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.311 = insertvalue {ptr, ptr} undef, ptr %t310, 0
  %fat.312 = insertvalue {ptr, ptr} %fat.data.311, ptr @.bnd13, 1
  ; apply Str (type conversion)
  ; apply Data (symbol)
  %t313 = load {ptr, ptr}, ptr %data_s12157
  %a.data.314 = extractvalue {ptr, ptr} %t313, 0
  %a.bounds.315 = extractvalue {ptr, ptr} %t313, 1
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.315, i32 0
  %a1.first.317 = load i32, ptr %a1.first.addr.316
  %a1.last.addr.318 = getelementptr inbounds i32, ptr %a.bounds.315, i32 1
  %a1.last.319 = load i32, ptr %a1.last.addr.318
  %t320 = load i32, ptr %start_s12161, !range !8
  %t321 = load i32, ptr %index_s12162, !range !8
  %t322 = add i32 0, 1
  %t324 = sub nsw i32 %t321, %t322  ; wrapping here is erroneous or impossible
  %t325 = icmp slt i32 %t320, %a1.first.317
  %t326 = icmp sgt i32 %t320, %a1.last.319
  %t327 = or i1 %t325, %t326
  %t328 = icmp slt i32 %t324, %a1.first.317
  %t329 = or i1 %t327, %t328
  %t330 = icmp sgt i32 %t324, %a1.last.319
  %t331 = or i1 %t329, %t330
  %t332 = icmp sle i32 %t320, %t324
  %t333 = and i1 %t331, %t332
  br i1 %t333, label %L74, label %L75, !prof !0
L74:
  br label %L41  ; slice bound outside array
L75:
  %t334 = sub i32 %t320, %a1.first.317
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.314, i32 %t334  ; &A (slice'FIRST)
  %a1.first.addr.337 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t320, ptr %a1.first.addr.337
  %a1.last.addr.338 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t324, ptr %a1.last.addr.338
  %fat.data.339 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.340 = insertvalue {ptr, ptr} %fat.data.339, ptr %a.bounds.slot, 1
  %a.bounds.341 = extractvalue {ptr, ptr} %fat.340, 1
  %a1.first.addr.342 = getelementptr inbounds i32, ptr %a.bounds.341, i32 0
  %a1.first.343 = load i32, ptr %a1.first.addr.342
  %a1.last.addr.344 = getelementptr inbounds i32, ptr %a.bounds.341, i32 1
  %a1.last.345 = load i32, ptr %a1.last.addr.344
  %t348 = icmp sle i32 %a1.first.343, %a1.last.345
  %t349 = icmp slt i32 %a1.first.343, 1
  %t350 = icmp sgt i32 %a1.first.343, 2147483647
  %t351 = or i1 %t349, %t350  ; low bound outside index subtype
  %t352 = icmp slt i32 %a1.last.345, 1
  %t353 = icmp sgt i32 %a1.last.345, 2147483647
  %t354 = or i1 %t352, %t353  ; high bound outside index subtype
  %t355 = or i1 %t351, %t354
  %t356 = and i1 %t348, %t355  ; non-null dim bound outside index subtype
  br i1 %t356, label %L76, label %L77, !prof !0
L76:
  br label %L41  ; array bound outside target index subtype
L77:
  %a.bounds.358 = extractvalue {ptr, ptr} %fat.312, 1
  %a1.first.addr.359 = getelementptr inbounds i32, ptr %a.bounds.358, i32 0
  %a1.first.360 = load i32, ptr %a1.first.addr.359
  %a1.last.addr.361 = getelementptr inbounds i32, ptr %a.bounds.358, i32 1
  %a1.last.362 = load i32, ptr %a1.last.addr.361
  %a.data.363 = extractvalue {ptr, ptr} %fat.312, 0
  %a.bounds.364 = extractvalue {ptr, ptr} %fat.340, 1
  %a1.first.addr.365 = getelementptr inbounds i32, ptr %a.bounds.364, i32 0
  %a1.first.366 = load i32, ptr %a1.first.addr.365
  %a1.last.addr.367 = getelementptr inbounds i32, ptr %a.bounds.364, i32 1
  %a1.last.368 = load i32, ptr %a1.last.addr.367
  %a.data.369 = extractvalue {ptr, ptr} %fat.340, 0
  store i8 10, ptr %t370
  %fat.data.371 = insertvalue {ptr, ptr} undef, ptr %t370, 0
  %fat.372 = insertvalue {ptr, ptr} %fat.data.371, ptr @.bnd14, 1
  %a.bounds.373 = extractvalue {ptr, ptr} %fat.372, 1
  %a1.first.addr.374 = getelementptr inbounds i32, ptr %a.bounds.373, i32 0
  %a1.first.375 = load i32, ptr %a1.first.addr.374
  %a1.last.addr.376 = getelementptr inbounds i32, ptr %a.bounds.373, i32 1
  %a1.last.377 = load i32, ptr %a1.last.addr.376
  %a.data.378 = extractvalue {ptr, ptr} %fat.372, 0
  %t379 = sext i32 %a1.first.360 to i64
  %t380 = sext i32 %a1.last.362 to i64
  %t381 = sub i64 %t380, %t379
  %t382 = add i64 %t381, 1
  %t383 = icmp sgt i64 %t379, %t380
  %t384 = select i1 %t383, i64 0, i64 %t382
  %t385 = sext i32 %a1.first.366 to i64
  %t386 = sext i32 %a1.last.368 to i64
  %t387 = sub i64 %t386, %t385
  %t388 = add i64 %t387, 1
  %t389 = icmp sgt i64 %t385, %t386
  %t390 = select i1 %t389, i64 0, i64 %t388
  %t391 = add i64 %t384, %t390
  %t392 = sext i32 %a1.first.375 to i64
  %t393 = sext i32 %a1.last.377 to i64
  %t394 = sub i64 %t393, %t392
  %t395 = add i64 %t394, 1
  %t396 = icmp sgt i64 %t392, %t393
  %t397 = select i1 %t396, i64 0, i64 %t395
  %t398 = add i64 %t391, %t397
  %t399 = icmp eq i64 %t384, 0
  %t400 = select i1 %t399, i32 %a1.first.366, i32 %a1.first.360  ; result low (null-left → right's low)
  %t401 = icmp eq i64 %t391, 0
  %t402 = select i1 %t401, i32 %a1.first.375, i32 %t400  ; result low (null-left → right's low)
  %t403 = sext i32 %t402 to i64
  %t404 = add i64 %t403, %t398
  %t405 = sub i64 %t404, 1  ; low + total_len - 1
  %t406 = sext i32 %a1.last.377 to i64
  %t407 = select i1 %t401, i64 %t406, i64 %t405  ; result high (null-left → right's high)
  %t408 = icmp ne i64 %t398, 0
  %t410 = sext i32 2147483647 to i64
  %t411 = icmp sgt i64 %t407, %t410
  %t412 = and i1 %t411, %t408  ; upper-bound check (non-null result)
  br i1 %t412, label %L78, label %L79, !prof !0
L78:
  br label %L41  ; catenation result upper bound exceeds index subtype
L79:
  %a.block.bytes.413 = add i64 %t398, 8  ; bounds and elements together
  %a.bounds.414 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.413)
  %a.data.415 = getelementptr i8, ptr %a.bounds.414, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.415, ptr %a.data.363, i64 %t384, i1 false)
  %t416 = getelementptr i8, ptr %a.data.415, i64 %t384
  call void @llvm.memcpy.p0.p0.i64(ptr %t416, ptr %a.data.369, i64 %t390, i1 false)
  %t417 = add i64 %t384, %t390  ; past operand 2
  %t418 = getelementptr i8, ptr %a.data.415, i64 %t417
  call void @llvm.memcpy.p0.p0.i64(ptr %t418, ptr %a.data.378, i64 %t397, i1 false)
  %t419 = trunc i64 %t407 to i32
  %a1.first.addr.420 = getelementptr inbounds i32, ptr %a.bounds.414, i32 0
  store i32 %t402, ptr %a1.first.addr.420
  %a1.last.addr.421 = getelementptr inbounds i32, ptr %a.bounds.414, i32 1
  store i32 %t419, ptr %a1.last.addr.421
  %fat.data.422 = insertvalue {ptr, ptr} undef, ptr %a.data.415, 0
  %fat.423 = insertvalue {ptr, ptr} %fat.data.422, ptr %a.bounds.414, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12160, {ptr, ptr} %fat.423)
  br label %L61
L73:
  br label %L61
  ; -- END IF
L61:
  ; [sparrow-http-event_streams.adb:47:13]
  ; ASSIGN Start :=
  %t424 = load i32, ptr %index_s12162, !range !8
  %t425 = add i32 0, 1
  %t427 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t424, i32 %t425)
  %t428 = extractvalue {i32, i1} %t427, 0
  %t429 = extractvalue {i32, i1} %t427, 1
  br i1 %t429, label %L80, label %L81, !prof !0
L80:
  br label %L41  ; arithmetic overflow
L81:
  %t433 = icmp sge i32 %t428, 1
  %t434 = icmp sle i32 %t428, 2147483647
  %t435 = and i1 %t433, %t434
  br i1 %t435, label %L83, label %L82, !prof !1
L82:
  br label %L41  ; bound check
L83:
  store i32 %t428, ptr %start_s12161  ; assignment
  br label %L56
L60:
  br label %L56
  ; -- END IF
L56:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L54
L54:
  %Index.at.last = icmp eq i32 %t213, %a1.last.210
  br i1 %Index.at.last, label %L55, label %L84  ; -> loop.exit / loop.inc
L84:
  %t438 = add nsw i32 %t213, 1
  store i32 %t438, ptr %index_s12162
  br label %L53
L55:
  ; [sparrow-http-event_streams.adb:50:7]
  ; CALL Append
  ; apply Append (procedure)
  %t440 = getelementptr [6 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.441 = insertvalue {ptr, ptr} undef, ptr %t440, 0
  %fat.442 = insertvalue {ptr, ptr} %fat.data.441, ptr @.bnd15, 1
  ; apply Str (type conversion)
  ; apply Data (symbol)
  %t443 = load {ptr, ptr}, ptr %data_s12157
  %a.data.444 = extractvalue {ptr, ptr} %t443, 0
  %a.bounds.445 = extractvalue {ptr, ptr} %t443, 1
  %a1.first.addr.446 = getelementptr inbounds i32, ptr %a.bounds.445, i32 0
  %a1.first.447 = load i32, ptr %a1.first.addr.446
  %a1.last.addr.448 = getelementptr inbounds i32, ptr %a.bounds.445, i32 1
  %a1.last.449 = load i32, ptr %a1.last.addr.448
  %t450 = load i32, ptr %start_s12161, !range !8
  %t452 = load {ptr, ptr}, ptr %data_s12157
  %a.bounds.453 = extractvalue {ptr, ptr} %t452, 1
  %a1.last.addr.454 = getelementptr inbounds i32, ptr %a.bounds.453, i32 1
  %a1.last.455 = load i32, ptr %a1.last.addr.454
  %t456 = icmp slt i32 %t450, %a1.first.447
  %t457 = icmp sgt i32 %t450, %a1.last.449
  %t458 = or i1 %t456, %t457
  %t459 = icmp slt i32 %a1.last.455, %a1.first.447
  %t460 = or i1 %t458, %t459
  %t461 = icmp sgt i32 %a1.last.455, %a1.last.449
  %t462 = or i1 %t460, %t461
  %t463 = icmp sle i32 %t450, %a1.last.455
  %t464 = and i1 %t462, %t463
  br i1 %t464, label %L85, label %L86, !prof !0
L85:
  br label %L41  ; slice bound outside array
L86:
  %t465 = sub i32 %t450, %a1.first.447
  %slice.data.466 = getelementptr inbounds [1 x i8], ptr %a.data.444, i32 %t465  ; &A (slice'FIRST)
  %a1.first.addr.468 = getelementptr inbounds i32, ptr %a.bounds.slot.467, i32 0
  store i32 %t450, ptr %a1.first.addr.468
  %a1.last.addr.469 = getelementptr inbounds i32, ptr %a.bounds.slot.467, i32 1
  store i32 %a1.last.455, ptr %a1.last.addr.469
  %fat.data.470 = insertvalue {ptr, ptr} undef, ptr %slice.data.466, 0
  %fat.471 = insertvalue {ptr, ptr} %fat.data.470, ptr %a.bounds.slot.467, 1
  %a.bounds.472 = extractvalue {ptr, ptr} %fat.471, 1
  %a1.first.addr.473 = getelementptr inbounds i32, ptr %a.bounds.472, i32 0
  %a1.first.474 = load i32, ptr %a1.first.addr.473
  %a1.last.addr.475 = getelementptr inbounds i32, ptr %a.bounds.472, i32 1
  %a1.last.476 = load i32, ptr %a1.last.addr.475
  %t479 = icmp sle i32 %a1.first.474, %a1.last.476
  %t480 = icmp slt i32 %a1.first.474, 1
  %t481 = icmp sgt i32 %a1.first.474, 2147483647
  %t482 = or i1 %t480, %t481  ; low bound outside index subtype
  %t483 = icmp slt i32 %a1.last.476, 1
  %t484 = icmp sgt i32 %a1.last.476, 2147483647
  %t485 = or i1 %t483, %t484  ; high bound outside index subtype
  %t486 = or i1 %t482, %t485
  %t487 = and i1 %t479, %t486  ; non-null dim bound outside index subtype
  br i1 %t487, label %L87, label %L88, !prof !0
L87:
  br label %L41  ; array bound outside target index subtype
L88:
  %a.bounds.490 = extractvalue {ptr, ptr} %fat.442, 1
  %a1.first.addr.491 = getelementptr inbounds i32, ptr %a.bounds.490, i32 0
  %a1.first.492 = load i32, ptr %a1.first.addr.491
  %a1.last.addr.493 = getelementptr inbounds i32, ptr %a.bounds.490, i32 1
  %a1.last.494 = load i32, ptr %a1.last.addr.493
  %a.data.495 = extractvalue {ptr, ptr} %fat.442, 0
  %a.bounds.496 = extractvalue {ptr, ptr} %fat.471, 1
  %a1.first.addr.497 = getelementptr inbounds i32, ptr %a.bounds.496, i32 0
  %a1.first.498 = load i32, ptr %a1.first.addr.497
  %a1.last.addr.499 = getelementptr inbounds i32, ptr %a.bounds.496, i32 1
  %a1.last.500 = load i32, ptr %a1.last.addr.499
  %a.data.501 = extractvalue {ptr, ptr} %fat.471, 0
  store i8 10, ptr %t502
  %fat.data.503 = insertvalue {ptr, ptr} undef, ptr %t502, 0
  %fat.504 = insertvalue {ptr, ptr} %fat.data.503, ptr @.bnd16, 1
  %a.bounds.505 = extractvalue {ptr, ptr} %fat.504, 1
  %a1.first.addr.506 = getelementptr inbounds i32, ptr %a.bounds.505, i32 0
  %a1.first.507 = load i32, ptr %a1.first.addr.506
  %a1.last.addr.508 = getelementptr inbounds i32, ptr %a.bounds.505, i32 1
  %a1.last.509 = load i32, ptr %a1.last.addr.508
  %a.data.510 = extractvalue {ptr, ptr} %fat.504, 0
  store i8 10, ptr %t511
  %fat.data.512 = insertvalue {ptr, ptr} undef, ptr %t511, 0
  %fat.513 = insertvalue {ptr, ptr} %fat.data.512, ptr @.bnd17, 1
  %a.bounds.514 = extractvalue {ptr, ptr} %fat.513, 1
  %a1.first.addr.515 = getelementptr inbounds i32, ptr %a.bounds.514, i32 0
  %a1.first.516 = load i32, ptr %a1.first.addr.515
  %a1.last.addr.517 = getelementptr inbounds i32, ptr %a.bounds.514, i32 1
  %a1.last.518 = load i32, ptr %a1.last.addr.517
  %a.data.519 = extractvalue {ptr, ptr} %fat.513, 0
  %t520 = sext i32 %a1.first.492 to i64
  %t521 = sext i32 %a1.last.494 to i64
  %t522 = sub i64 %t521, %t520
  %t523 = add i64 %t522, 1
  %t524 = icmp sgt i64 %t520, %t521
  %t525 = select i1 %t524, i64 0, i64 %t523
  %t526 = sext i32 %a1.first.498 to i64
  %t527 = sext i32 %a1.last.500 to i64
  %t528 = sub i64 %t527, %t526
  %t529 = add i64 %t528, 1
  %t530 = icmp sgt i64 %t526, %t527
  %t531 = select i1 %t530, i64 0, i64 %t529
  %t532 = add i64 %t525, %t531
  %t533 = sext i32 %a1.first.507 to i64
  %t534 = sext i32 %a1.last.509 to i64
  %t535 = sub i64 %t534, %t533
  %t536 = add i64 %t535, 1
  %t537 = icmp sgt i64 %t533, %t534
  %t538 = select i1 %t537, i64 0, i64 %t536
  %t539 = add i64 %t532, %t538
  %t540 = sext i32 %a1.first.516 to i64
  %t541 = sext i32 %a1.last.518 to i64
  %t542 = sub i64 %t541, %t540
  %t543 = add i64 %t542, 1
  %t544 = icmp sgt i64 %t540, %t541
  %t545 = select i1 %t544, i64 0, i64 %t543
  %t546 = add i64 %t539, %t545
  %t547 = icmp eq i64 %t525, 0
  %t548 = select i1 %t547, i32 %a1.first.498, i32 %a1.first.492  ; result low (null-left → right's low)
  %t549 = icmp eq i64 %t532, 0
  %t550 = select i1 %t549, i32 %a1.first.507, i32 %t548  ; result low (null-left → right's low)
  %t551 = icmp eq i64 %t539, 0
  %t552 = select i1 %t551, i32 %a1.first.516, i32 %t550  ; result low (null-left → right's low)
  %t553 = sext i32 %t552 to i64
  %t554 = add i64 %t553, %t546
  %t555 = sub i64 %t554, 1  ; low + total_len - 1
  %t556 = sext i32 %a1.last.518 to i64
  %t557 = select i1 %t551, i64 %t556, i64 %t555  ; result high (null-left → right's high)
  %t558 = icmp ne i64 %t546, 0
  %t560 = sext i32 2147483647 to i64
  %t561 = icmp sgt i64 %t557, %t560
  %t562 = and i1 %t561, %t558  ; upper-bound check (non-null result)
  br i1 %t562, label %L89, label %L90, !prof !0
L89:
  br label %L41  ; catenation result upper bound exceeds index subtype
L90:
  %a.block.bytes.563 = add i64 %t546, 8  ; bounds and elements together
  %a.bounds.564 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.563)
  %a.data.565 = getelementptr i8, ptr %a.bounds.564, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.565, ptr %a.data.495, i64 %t525, i1 false)
  %t566 = getelementptr i8, ptr %a.data.565, i64 %t525
  call void @llvm.memcpy.p0.p0.i64(ptr %t566, ptr %a.data.501, i64 %t531, i1 false)
  %t567 = add i64 %t525, %t531  ; past operand 2
  %t568 = getelementptr i8, ptr %a.data.565, i64 %t567
  call void @llvm.memcpy.p0.p0.i64(ptr %t568, ptr %a.data.510, i64 %t538, i1 false)
  %t569 = add i64 %t567, %t538  ; past operand 3
  %t570 = getelementptr i8, ptr %a.data.565, i64 %t569
  call void @llvm.memcpy.p0.p0.i64(ptr %t570, ptr %a.data.519, i64 %t545, i1 false)
  %t571 = trunc i64 %t557 to i32
  %a1.first.addr.572 = getelementptr inbounds i32, ptr %a.bounds.564, i32 0
  store i32 %t552, ptr %a1.first.addr.572
  %a1.last.addr.573 = getelementptr inbounds i32, ptr %a.bounds.564, i32 1
  store i32 %t571, ptr %a1.last.addr.573
  %fat.data.574 = insertvalue {ptr, ptr} undef, ptr %a.data.565, 0
  %fat.575 = insertvalue {ptr, ptr} %fat.data.574, ptr %a.bounds.564, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12160, {ptr, ptr} %fat.575)
  ; [sparrow-http-event_streams.adb:51:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.577 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.577, ptr %ss.mark.576
  ; [sparrow-http-event_streams.adb:51:14]
  ; CONST Result : {ptr, ptr}
  ; apply Str_UTF8 (type conversion)
  ; apply Content (function)
  %t579 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %into_s12160)
  %a.bounds.580 = extractvalue {ptr, ptr} %t579, 1
  %a1.first.addr.581 = getelementptr inbounds i32, ptr %a.bounds.580, i32 0
  %a1.first.582 = load i32, ptr %a1.first.addr.581
  %a1.last.addr.583 = getelementptr inbounds i32, ptr %a.bounds.580, i32 1
  %a1.last.584 = load i32, ptr %a1.last.addr.583
  %t587 = icmp sle i32 %a1.first.582, %a1.last.584
  %t588 = icmp slt i32 %a1.first.582, 1
  %t589 = icmp sgt i32 %a1.first.582, 2147483647
  %t590 = or i1 %t588, %t589  ; low bound outside index subtype
  %t591 = icmp slt i32 %a1.last.584, 1
  %t592 = icmp sgt i32 %a1.last.584, 2147483647
  %t593 = or i1 %t591, %t592  ; high bound outside index subtype
  %t594 = or i1 %t590, %t593
  %t595 = and i1 %t587, %t594  ; non-null dim bound outside index subtype
  br i1 %t595, label %L91, label %L92, !prof !0
L91:
  br label %L41  ; array bound outside target index subtype
L92:
  %a.data.596 = extractvalue {ptr, ptr} %t579, 0
  %a.bounds.597 = extractvalue {ptr, ptr} %t579, 1
  %a1.first.addr.598 = getelementptr inbounds i32, ptr %a.bounds.597, i32 0
  %a1.first.599 = load i32, ptr %a1.first.addr.598
  %a1.last.addr.600 = getelementptr inbounds i32, ptr %a.bounds.597, i32 1
  %a1.last.601 = load i32, ptr %a1.last.addr.600
  %t602 = sext i32 %a1.first.599 to i64
  %t603 = sext i32 %a1.last.601 to i64
  %t604 = sub i64 %t603, %t602
  %t605 = add i64 %t604, 1
  %t606 = icmp sgt i64 %t602, %t603
  %t607 = select i1 %t606, i64 0, i64 %t605
  %stack.now.608 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.609 = ptrtoint ptr %stack.now.608 to i64
  %frame.reaches = sub i64 %stack.now.addr.609, %t607  ; where this frame reaches
  %stack.floor.611 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.612 = icmp ugt i64 %frame.reaches, %stack.floor.611
  br i1 %stack.fits.612, label %L94, label %L93, !prof !1  ; stack extent probe
L93:
  call void @__ada_stack_check(i64 %t607)  ; storage exhaustion check
  br label %L94
L94:
  %t613 = alloca i8, i64 %t607, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t613)
  call void @llvm.memcpy.p0.p0.i64(ptr %t613, ptr %a.data.596, i64 %t607, i1 false)
  %a1.first.addr.615 = getelementptr inbounds i32, ptr %a.bounds.slot.614, i32 0
  store i32 %a1.first.599, ptr %a1.first.addr.615
  %a1.last.addr.616 = getelementptr inbounds i32, ptr %a.bounds.slot.614, i32 1
  store i32 %a1.last.601, ptr %a1.last.addr.616
  %fat.data.617 = insertvalue {ptr, ptr} undef, ptr %t613, 0
  %fat.618 = insertvalue {ptr, ptr} %fat.data.617, ptr %a.bounds.slot.614, 1
  store {ptr, ptr} %fat.618, ptr %result_s12163
  ; [sparrow-http-event_streams.adb:52:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %into_s12160)
  ; [sparrow-http-event_streams.adb:51:7]
  ; RETURN from Event
  %t620 = load {ptr, ptr}, ptr %result_s12163
  %a.data.621 = extractvalue {ptr, ptr} %t620, 0
  %a.bounds.622 = extractvalue {ptr, ptr} %t620, 1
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
  %a.block.bytes.634 = add i64 %t633, 8  ; bounds and elements together
  %a.bounds.635 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.634)
  %a.data.636 = getelementptr i8, ptr %a.bounds.635, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.635, ptr %a.bounds.622, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.636, ptr %a.data.621, i64 %t633, i1 false)
  %fat.data.637 = insertvalue {ptr, ptr} undef, ptr %a.data.636, 0
  %fat.638 = insertvalue {ptr, ptr} %fat.data.637, ptr %a.bounds.635, 1
  ret {ptr, ptr} %fat.638
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-http-event_streams.adb:56:4]
; ============================================================
define void @sparrow__http__event_streams__send_s3381516012(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %data_s12165 = alloca {ptr, ptr}
  %name_s12166 = alloca {ptr, ptr}
  %id_s12167 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L96, label %L95, !prof !1  ; stack extent probe
L95:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L96
L96:
  %target_s12164 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12165
  store {ptr, ptr} %p2, ptr %name_s12166
  store {ptr, ptr} %p3, ptr %id_s12167
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-event_streams.adb:57:7]
  ; CALL Send
  ; apply Send (procedure)
  ; apply Event (function)
  %t8 = load {ptr, ptr}, ptr %data_s12165
  %t9 = load {ptr, ptr}, ptr %name_s12166
  %t10 = load {ptr, ptr}, ptr %id_s12167
  %t11 = call {ptr, ptr} @sparrow__http__event_streams__event_s3418022677({ptr, ptr} %t8, {ptr, ptr} %t9, {ptr, ptr} %t10)
  call void @sparrow__http__streams__send_s4037670866(ptr %target_s12164, {ptr, ptr} %t11)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-http-event_streams.adb:60:4]
; ============================================================
define void @sparrow__http__event_streams__send_s3630108024(ptr nonnull noalias %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %data_s12169 = alloca {ptr, ptr}
  %name_s12170 = alloca {ptr, ptr}
  %id_s12171 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L98, label %L97, !prof !1  ; stack extent probe
L97:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L98
L98:
  %audience_s12168 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12169
  store {ptr, ptr} %p2, ptr %name_s12170
  store {ptr, ptr} %p3, ptr %id_s12171
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-event_streams.adb:62:7]
  ; CALL Send
  ; apply Send (procedure)
  ; apply Event (function)
  %t8 = load {ptr, ptr}, ptr %data_s12169
  %t9 = load {ptr, ptr}, ptr %name_s12170
  %t10 = load {ptr, ptr}, ptr %id_s12171
  %t11 = call {ptr, ptr} @sparrow__http__event_streams__event_s3418022677({ptr, ptr} %t8, {ptr, ptr} %t9, {ptr, ptr} %t10)
  call void @sparrow__http__streams__send_s3371722426(ptr %audience_s12168, {ptr, ptr} %t11)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__http__event_streams___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__event_streams__begin_events_s2792967428.elab  ; Begin_Events body elaborated
  store i1 true, ptr @sparrow__http__event_streams__event_s3418022677.elab  ; Event body elaborated
  store i1 true, ptr @sparrow__http__event_streams__send_s3381516012.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__http__event_streams__send_s3630108024.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__http__event_streams.elab  ; Event_Streams body elaborated
  ret void
}


; String constants
@sparrow__http__event_streams.elab = linkonce_odr global i1 false
@sparrow__http__event_streams__begin_events_s2792967428.elab = linkonce_odr global i1 false
@sparrow__http__event_streams__event_s3418022677.elab = linkonce_odr global i1 false
@sparrow__http__event_streams__send_s3381516012.elab = linkonce_odr global i1 false
@sparrow__http__event_streams__send_s3630108024.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [32 x i8] c"text/event-stream; charset=utf-8", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [13 x i8] c"Cache-Control", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [8 x i8] c"no-store", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [17 x i8] c"X-Accel-Buffering", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [2 x i8] c"no", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [7 x i8] c"retry: ", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__http__event_streams__single_line_s2511072277.elab = linkonce_odr global i1 false
@.str7 = private unnamed_addr constant [7 x i8] c"event: ", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c"id: ", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [6 x i8] c"data: ", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [6 x i8] c"data: ", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L638, label %L637, !prof !1  ; stack extent probe
L637:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L638
L638:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L640, label %L639, !prof !1
L639:
  br label %L641
L641:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L640:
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
declare void @sparrow__http__responses__begin_stream_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__http__streams__send_s4037670866(ptr nonnull readonly dereferenceable(16), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__streams__send_s3371722426(ptr nonnull, {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
