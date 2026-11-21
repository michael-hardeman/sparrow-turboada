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
declare i32 @snprintf (ptr noalias nocapture writeonly, i64, ptr nocapture readonly, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare ptr @dlopen (ptr, i32)
declare ptr @dlsym (ptr, ptr)
declare i64 @readlink (ptr, ptr, i64)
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

define linkonce_odr void @__ada_cpu_relax() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory}"()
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

@__ada_dynamic_self = linkonce_odr constant [15 x i8] c"/proc/self/exe\00"
@__ada_dynamic_join = linkonce_odr constant [5 x i8] c"%s%s\00"
@__ada_dynamic_missing = linkonce_odr constant [34 x i8] c"%s is in none of the libraries %s\00"

define linkonce_odr void @__ada_dynamic_directory(ptr %buffer) nounwind {
entry:
  store i8 0, ptr %buffer
  %length = call i64 @readlink(ptr @__ada_dynamic_self, ptr %buffer, i64 4096)
  %some = icmp sgt i64 %length, 0
  %fits = icmp slt i64 %length, 4096
  %usable = and i1 %some, %fits
  br i1 %usable, label %ended, label %none
ended:
  %end = getelementptr i8, ptr %buffer, i64 %length
  store i8 0, ptr %end
  br label %back
back:
  %at = phi i64 [ %length, %ended ], [ %before, %next ]
  %exhausted = icmp eq i64 %at, 0
  br i1 %exhausted, label %none, label %test
test:
  %before = sub i64 %at, 1
  %byte_at = getelementptr i8, ptr %buffer, i64 %before
  %byte = load i8, ptr %byte_at
  %separates = icmp eq i8 %byte, 47
  br i1 %separates, label %cut, label %next
next:
  br label %back
cut:
  %after = getelementptr i8, ptr %buffer, i64 %at
  store i8 0, ptr %after
  ret void
none:
  store i8 0, ptr %buffer
  ret void
}

define linkonce_odr void @__ada_dynamic_open(ptr %library) nounwind {
entry:
  %directory = alloca [4096 x i8], align 1
  %path = alloca [4096 x i8], align 1
  call void @__ada_dynamic_directory(ptr %directory)
  %files_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 0
  %files = load ptr, ptr %files_at
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %lead = load i8, ptr %directory
  %has_directory = icmp ne i8 %lead, 0
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i_next, %stored ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %one, label %done
one:
  %file_at = getelementptr ptr, ptr %files, i64 %i
  %file = load ptr, ptr %file_at
  %first = load i8, ptr %file
  %absolute = icmp eq i8 %first, 47
  %relative = xor i1 %absolute, true
  %beside = and i1 %relative, %has_directory
  br i1 %beside, label %local, label %system
local:
  %joined = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %path, i64 4096, ptr @__ada_dynamic_join, ptr %directory, ptr %file)
  %near = call ptr @dlopen(ptr %path, i32 2)
  %found_near = icmp ne ptr %near, null
  br i1 %found_near, label %stored, label %system
system:
  %far = call ptr @dlopen(ptr %file, i32 2)
  br label %stored
stored:
  %handle = phi ptr [ %near, %local ], [ %far, %system ]
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  store atomic ptr %handle, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  br label %loop
done:
  ret void
}

define linkonce_odr ptr @__ada_dynamic_find(ptr %library, ptr %name) nounwind {
entry:
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %resolvers_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 2
  %resolvers = load ptr, ptr %resolvers_at
  %resolver_count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 5
  %resolver_count = load i64, ptr %resolver_count_at
  br label %plain
plain:
  %i = phi i64 [ 0, %entry ], [ %i_next, %plain_next ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %plain_one, label %resolve
plain_one:
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  %handle = load atomic ptr, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  %opened = icmp ne ptr %handle, null
  br i1 %opened, label %plain_look, label %plain_next
plain_look:
  %plain_found = call ptr @dlsym(ptr %handle, ptr %name)
  %plain_hit = icmp ne ptr %plain_found, null
  br i1 %plain_hit, label %plain_done, label %plain_next
plain_next:
  br label %plain
plain_done:
  ret ptr %plain_found
resolve:
  br label %resolver
resolver:
  %j = phi i64 [ 0, %resolve ], [ %j_next, %resolver_next ]
  %more_resolvers = icmp slt i64 %j, %resolver_count
  br i1 %more_resolvers, label %resolver_one, label %missing
resolver_one:
  %resolver_name_at = getelementptr ptr, ptr %resolvers, i64 %j
  %resolver_name = load ptr, ptr %resolver_name_at
  %j_next = add i64 %j, 1
  br label %holder
holder:
  %k = phi i64 [ 0, %resolver_one ], [ %k_next, %holder_next ]
  %more_holders = icmp slt i64 %k, %count
  br i1 %more_holders, label %holder_one, label %resolver_next
holder_one:
  %holder_at = getelementptr ptr, ptr %handles, i64 %k
  %holding = load atomic ptr, ptr %holder_at monotonic, align 8
  %k_next = add i64 %k, 1
  %holder_open = icmp ne ptr %holding, null
  br i1 %holder_open, label %holder_look, label %holder_next
holder_look:
  %resolver_function = call ptr @dlsym(ptr %holding, ptr %resolver_name)
  %has_resolver = icmp ne ptr %resolver_function, null
  br i1 %has_resolver, label %ask, label %holder_next
ask:
  %resolved = call ptr %resolver_function(ptr %name)
  %resolved_word = ptrtoint ptr %resolved to i64
  %above_codes = icmp ugt i64 %resolved_word, 3
  %not_all_ones = icmp ne i64 %resolved_word, -1
  %plausible = and i1 %above_codes, %not_all_ones
  br i1 %plausible, label %resolved_done, label %holder_next
resolved_done:
  ret ptr %resolved
holder_next:
  br label %holder
resolver_next:
  br label %resolver
missing:
  ret ptr null
}

define linkonce_odr ptr @__ada_dynamic_bind(ptr %library, ptr %name, ptr %slot) uwtable {
entry:
  %message = alloca [256 x i8], align 1
  %opened_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 6
  %state = load atomic i32, ptr %opened_at acquire, align 4
  %ready = icmp eq i32 %state, 1
  br i1 %ready, label %look, label %claim
claim:
  %swap = cmpxchg ptr %opened_at, i32 0, i32 2 acquire acquire
  %won = extractvalue { i32, i1 } %swap, 1
  br i1 %won, label %open, label %wait
open:
  call void @__ada_dynamic_open(ptr %library)
  store atomic i32 1, ptr %opened_at release, align 4
  br label %look
wait:
  %seen = load atomic i32, ptr %opened_at acquire, align 4
  %settled = icmp eq i32 %seen, 1
  br i1 %settled, label %look, label %pause
pause:
  call void @__ada_cpu_relax()
  br label %wait
look:
  %found = call ptr @__ada_dynamic_find(ptr %library, ptr %name)
  %absent = icmp eq ptr %found, null
  br i1 %absent, label %refuse, label %keep
keep:
  store atomic ptr %found, ptr %slot release, align 8
  ret ptr %found
refuse:
  %spelled_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 3
  %spelled = load ptr, ptr %spelled_at
  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %message, i64 256, ptr @__ada_dynamic_missing, ptr %name, ptr %spelled)
  %length = call i64 @strlen(ptr %message)
  call void @__ada_pend_text(ptr %message, i64 %length)
  %program_error = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %program_error)
  unreachable
}

@sparrow__crypto.dl.file.0 = linkonce_odr constant [15 x i8] c"libcrypto.so.3\00"
@sparrow__crypto.dl.file.1 = linkonce_odr constant [13 x i8] c"libcrypto.so\00"
@sparrow__crypto.dl.file.2 = linkonce_odr constant [20 x i8] c"libcrypto-3-x64.dll\00"
@sparrow__crypto.dl.file.3 = linkonce_odr constant [18 x i8] c"libcrypto.3.dylib\00"
@sparrow__crypto.dl.spelled = linkonce_odr constant [69 x i8] c"libcrypto.so.3, libcrypto.so, libcrypto-3-x64.dll, libcrypto.3.dylib\00"
@sparrow__crypto.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__crypto.dl.file.0, ptr @sparrow__crypto.dl.file.1, ptr @sparrow__crypto.dl.file.2, ptr @sparrow__crypto.dl.file.3]
@sparrow__crypto.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__crypto.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__crypto.dl.files, ptr @sparrow__crypto.dl.handles, ptr null, ptr @sparrow__crypto.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603.name = linkonce_odr constant [16 x i8] c"EVP_aes_256_gcm\00"
@sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603.name, ptr @sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603.name = linkonce_odr constant [22 x i8] c"EVP_chacha20_poly1305\00"
@sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603.name, ptr @sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603.name = linkonce_odr constant [19 x i8] c"EVP_CIPHER_CTX_new\00"
@sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603.name, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709.name = linkonce_odr constant [18 x i8] c"EVP_CipherInit_ex\00"
@sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4, i32 %p5) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709.name, ptr @sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4, i32 %p5)
  ret i32 %result
}

@sparrow__crypto__ciphers__evp_cipherupdate_s4159504105.name = linkonce_odr constant [17 x i8] c"EVP_CipherUpdate\00"
@sparrow__crypto__ciphers__evp_cipherupdate_s4159504105.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105(i64 %p0, i64 %p1, ptr %p2, i64 %p3, i32 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105.name, ptr @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, ptr %p2, i64 %p3, i32 %p4)
  ret i32 %result
}

@sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171.name = linkonce_odr constant [20 x i8] c"EVP_CIPHER_CTX_free\00"
@sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171.name, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560.name = linkonce_odr constant [19 x i8] c"EVP_CipherFinal_ex\00"
@sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560(i64 %p0, i64 %p1, ptr %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560.name, ptr @sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, ptr %p2)
  ret i32 %result
}

@sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082.name = linkonce_odr constant [20 x i8] c"EVP_CIPHER_CTX_ctrl\00"
@sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082(i64 %p0, i32 %p1, i32 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082.name, ptr @sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i32 %p2, i64 %p3)
  ret i32 %result
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"



; External Ada subprogram declarations
declare i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr})
declare void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr})
declare void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
declare i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8)
declare {ptr, ptr} @sparrow__crypto__libcrypto__name_of_s2201832625(i8)
declare i8 @sparrow__crypto__libcrypto__has_kdf_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__libcrypto__derive_s3889367366({ptr, ptr}, {ptr, ptr}, i32)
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

  ; [sparrow-crypto-ciphers.ads:13:4]
  ; CONST Tag_Length : i32
  ; [sparrow-crypto-ciphers.ads:14:4]
  ; CONST Max_Length : i32
  ; [sparrow-crypto-ciphers.adb:28:4]
  ; CONST EVP_CTRL_AEAD_GET_TAG : i32
  ; [sparrow-crypto-ciphers.adb:29:4]
  ; CONST EVP_CTRL_AEAD_SET_TAG : i32

; ============================================================
; FUNCTION Cipher_Of
  ; [sparrow-crypto-ciphers.adb:31:4]
; ============================================================
define i64 @sparrow__crypto__ciphers__cipher_of_s4175587896(i8 %p0) inlinehint {
entry:
  %algorithm_s12168 = alloca i8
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
  store i8 %p0, ptr %algorithm_s12168
  ; [sparrow-crypto-ciphers.adb:32:7]
  ; RETURN from Cipher_Of
  ; [sparrow-crypto-ciphers.adb:32:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %algorithm_s12168, !range !7
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L4 [ i8 0, label %L5 i8 1, label %L6 ]
  ; -- CASE expression alternatives
L5:
  %t6 = call i64 @sparrow__crypto__ciphers__evp_aes_256_gcm_s2588993603()
  br label %L7
L7:
  br label %L3
L6:
  %t7 = call i64 @sparrow__crypto__ciphers__evp_chacha20_poly1305_s2588993603()
  br label %L8
L8:
  br label %L3
L4:
  br label %L9
L9:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; case expression: no alternative covers the selecting expression
  unreachable
L3:
  %t9 = phi i64 [ %t6, %L7 ], [ %t7, %L8 ]
  ret i64 %t9
}


; ============================================================
; FUNCTION Start
  ; [sparrow-crypto-ciphers.adb:35:4]
; ============================================================
define i64 @sparrow__crypto__ciphers__start_s2901783819(i8 %p0, ptr nonnull readonly dereferenceable(32) %p1, ptr nonnull readonly dereferenceable(12) %p2, {ptr, ptr} %p3, i8 %p4) {
entry:
  %algorithm_s12170 = alloca i8
  %associated_s12173 = alloca {ptr, ptr}
  %encrypt_s12174 = alloca i8
  %context_s12175 = alloca i64
  %written_s12176 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L11, label %L10, !prof !1  ; stack extent probe
L10:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L11
L11:
  store i8 %p0, ptr %algorithm_s12170
  %key_s12171 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %nonce_s12172 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %associated_s12173
  store i8 %p4, ptr %encrypt_s12174
  ; [sparrow-crypto-ciphers.adb:39:7]
  ; CONST Context : i64
  %t5 = call i64 @sparrow__crypto__ciphers__evp_cipher_ctx_new_s2588993603()
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t5, ptr %context_s12175
  ; [sparrow-crypto-ciphers.adb:40:7]
  ; VAR Written : i32
  %t6 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t6, ptr %written_s12176
  ; [sparrow-crypto-ciphers.adb:42:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i64, ptr %context_s12175
  %t9 = icmp eq i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L13, label %L14  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L13:
  ; [sparrow-crypto-ciphers.adb:43:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t12 = getelementptr [18 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat)
  br label %L12
L14:
  br label %L12
  ; -- END IF
L12:
  ; [sparrow-crypto-ciphers.adb:45:7]
  ; IF statement
  ; -- evaluate condition
  ; apply EVP_CipherInit_ex (function)
  %t15 = load i64, ptr %context_s12175
  ; apply Cipher_Of (function)
  %t16 = load i8, ptr %algorithm_s12170, !range !7
  %t17 = call i64 @sparrow__crypto__ciphers__cipher_of_s4175587896(i8 %t16)
  %t19 = ptrtoint ptr %key_s12171 to i64  ; 'ADDRESS
  %t20 = ptrtoint ptr %nonce_s12172 to i64  ; 'ADDRESS
  ; [sparrow-crypto-ciphers.adb:46:30]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t21 = load i8, ptr %encrypt_s12174, !range !7
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L17, label %L18  ; IF expression condition
L17:
  %t23 = add i32 0, 1
  br label %L19
L19:
  br label %L16
L18:
  %t24 = add i32 0, 0
  br label %L20
L20:
  br label %L16
L16:
  %t25 = phi i32 [ %t23, %L19 ], [ %t24, %L20 ]
  %t26 = call i32 @sparrow__crypto__ciphers__evp_cipherinit_ex_s3112110709(i64 %t15, i64 %t17, i64 0, i64 %t19, i64 %t20, i32 %t25)
  %t27 = add i32 0, 1
  %t28 = icmp ne i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t30, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t32 = load {ptr, ptr}, ptr %associated_s12173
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
  %t44 = add i32 0, 0
  %t46 = sext i32 %t44 to i64
  %t45 = icmp sgt i64 %t43, %t46
  %t47 = zext i1 %t45 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_check26
Landthen_check26:
  br i1 %t48, label %Landthen_right24, label %Landthen_done25
Landthen_right24:
  ; apply EVP_CipherUpdate (function)
  %t49 = load i64, ptr %context_s12175
  %t51 = getelementptr i8, ptr %written_s12176, i64 0  ; 'Access
  %t54 = load {ptr, ptr}, ptr %associated_s12173
  %a.data = extractvalue {ptr, ptr} %t54, 0
  %t53 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  ; apply int (type conversion)
  %t57 = load {ptr, ptr}, ptr %associated_s12173
  %a.bounds.58 = extractvalue {ptr, ptr} %t57, 1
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
  %t71 = sext i32 -2147483648 to i64
  %t72 = sext i32 2147483647 to i64
  %t73 = icmp sge i64 %t68, %t71
  %t74 = icmp sle i64 %t68, %t72
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L28, label %L27, !prof !1
L27:
  br label %L29
L29:
  %t76 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t76)  ; bound check
  unreachable
L28:
  %t77 = trunc i64 %t68 to i32
  %t78 = call i32 @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105(i64 %t49, i64 0, ptr %t51, i64 %t53, i32 %t77)
  %t79 = add i32 0, 1
  %t80 = icmp ne i32 %t78, %t79
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br label %Landthen_merge30
Landthen_merge30:
  br label %Landthen_done25
Landthen_done25:
  %t83 = phi i1 [ false, %Landthen_check26 ], [ %t82, %Landthen_merge30 ]
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br label %Lorelse_merge31
Lorelse_merge31:
  br label %Lorelse_done22
Lorelse_done22:
  %t86 = phi i1 [ true, %Lorelse_check23 ], [ %t85, %Lorelse_merge31 ]
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L32, label %L33  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L32:
  ; [sparrow-crypto-ciphers.adb:51:10]
  ; CALL EVP_CIPHER_CTX_free
  ; apply EVP_CIPHER_CTX_free (procedure)
  %t89 = load i64, ptr %context_s12175
  call void @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171(i64 %t89)
  ; [sparrow-crypto-ciphers.adb:52:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t90 = getelementptr [17 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr @.bnd2, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.92)
  br label %L15
L33:
  br label %L15
  ; -- END IF
L15:
  ; [sparrow-crypto-ciphers.adb:54:7]
  ; RETURN from Start
  %t93 = load i64, ptr %context_s12175
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 %t93
}


; ============================================================
; FUNCTION Seal
  ; [sparrow-crypto-ciphers.adb:57:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__ciphers__seal_s3248793280(i8 %p0, ptr nonnull readonly dereferenceable(32) %p1, ptr nonnull readonly dereferenceable(12) %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) {
entry:
  %algorithm_s12177 = alloca i8
  %plain_s12180 = alloca {ptr, ptr}
  %associated_s12181 = alloca {ptr, ptr}
  %context_s12182 = alloca i64
  %result_s12183 = alloca {ptr, ptr}
  %t59 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.82 = alloca [2 x i32]  ; bounds for 1 dims
  %written_s12184 = alloca i32
  %final_s12185 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L35, label %L34, !prof !1  ; stack extent probe
L34:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L35
L35:
  store i8 %p0, ptr %algorithm_s12177
  %key_s12178 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %nonce_s12179 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %plain_s12180
  store {ptr, ptr} %p4, ptr %associated_s12181
  ; [sparrow-crypto-ciphers.adb:64:7]
  ; CONST Context : i64
  ; apply Start (function)
  %t5 = load i8, ptr %algorithm_s12177, !range !7
  %t8 = load {ptr, ptr}, ptr %associated_s12181
  %t10 = call i64 @sparrow__crypto__ciphers__start_s2901783819(i8 %t5, ptr %key_s12178, ptr %nonce_s12179, {ptr, ptr} %t8, i8 1)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t10, ptr %context_s12182
  ; [sparrow-crypto-ciphers.adb:65:7]
  ; VAR Result : {ptr, ptr}
  %t12 = load {ptr, ptr}, ptr %plain_s12180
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
  %t26 = sext i32 16 to i64
  %t27 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t23, i64 %t26)
  %t28 = extractvalue {i64, i1} %t27, 0
  %t29 = extractvalue {i64, i1} %t27, 1
  br i1 %t29, label %L36, label %L37, !prof !0
L36:
  br label %L38
L38:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; arithmetic overflow
  unreachable
L37:
  %t32 = trunc i64 %t28 to i32
  %t35 = icmp slt i32 1, 1
  %t36 = icmp sgt i32 %t32, 2147483647
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 1, %t32
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L39, label %L40, !prof !0
L39:
  br label %L38  ; index range not compatible with index subtype
L40:
  %t41 = trunc i64 %t28 to i32
  %t42 = sext i32 1 to i64
  %t43 = sext i32 %t41 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = mul i64 %t47, 1
  %t49 = icmp slt i64 %t48, 0
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = icmp ugt i64 %t50, 2147483647
  br i1 %t51, label %L41, label %L42, !prof !0
L41:
  br label %L43
L43:
  %t52 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t52)  ; aggregate size exceeds INTEGER range
  unreachable
L42:
  %stack.now.53 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.54 = ptrtoint ptr %stack.now.53 to i64
  %frame.reaches = sub i64 %stack.now.addr.54, %t50  ; where this frame reaches
  %stack.floor.56 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.57 = icmp ugt i64 %frame.reaches, %stack.floor.56
  br i1 %stack.fits.57, label %L45, label %L44, !prof !1  ; stack extent probe
L44:
  call void @__ada_stack_check(i64 %t50)  ; storage exhaustion check
  br label %L45
L45:
  %t58 = alloca i8, i64 %t50, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t58)
  %t60 = icmp sgt i32 1, %t41
  br i1 %t60, label %L49, label %L46, !prof !5  ; -> loop.exit / loop.init
L46:
  store i32 1, ptr %t59
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L47
L47:
  %t62 = load i32, ptr %t59
  %t63 = sub i32 %t62, 1
  %t67 = zext i8 0 to i32
  %t68 = icmp sge i32 %t67, 0
  %t69 = icmp sle i32 %t67, 255
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L51, label %L50, !prof !1
L50:
  br label %L38  ; bound check
L51:
  %t71 = getelementptr i8, ptr %t58, i32 %t63
  store i8 0, ptr %t71
  br label %L48
L48:
  %t72 = icmp eq i32 %t62, %t41
  br i1 %t72, label %L49, label %L52  ; -> loop.exit / loop.inc
L52:
  %t73 = add nsw i32 %t62, 1
  store i32 %t73, ptr %t59
  br label %L47
L49:
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.75
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t41, ptr %a1.last.addr.76
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t81 = trunc i64 %t28 to i32
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.slot.82, i32 0
  store i32 1, ptr %a1.first.addr.83
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot.82, i32 1
  store i32 %t81, ptr %a1.last.addr.84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %a.data, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr %a.bounds.slot.82, 1
  store {ptr, ptr} %fat.86, ptr %result_s12183
  ; [sparrow-crypto-ciphers.adb:66:7]
  ; VAR Written : i32
  %t87 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t87, ptr %written_s12184
  ; [sparrow-crypto-ciphers.adb:67:7]
  ; VAR Final : i32
  %t88 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t88, ptr %final_s12185
  ; [sparrow-crypto-ciphers.adb:69:7]
  ; IF statement
  ; -- evaluate condition
  %t90 = load {ptr, ptr}, ptr %plain_s12180
  %a.bounds.91 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 0
  %a1.first.93 = load i32, ptr %a1.first.addr.92
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %t96 = sext i32 %a1.first.93 to i64
  %t97 = sext i32 %a1.last.95 to i64
  %t98 = sub i64 %t97, %t96
  %t99 = add i64 %t98, 1
  %t100 = icmp sgt i64 %t96, %t97
  %t101 = select i1 %t100, i64 0, i64 %t99
  %t102 = add i32 0, 0
  %t104 = sext i32 %t102 to i64
  %t103 = icmp sgt i64 %t101, %t104
  %t105 = zext i1 %t103 to i8
  %t106 = icmp ne i8 %t105, 0
  br label %Landthen_check56
Landthen_check56:
  br i1 %t106, label %Landthen_right54, label %Landthen_done55
Landthen_right54:
  ; apply EVP_CipherUpdate (function)
  %t107 = load i64, ptr %context_s12182
  %t109 = load {ptr, ptr}, ptr %result_s12183
  %a.data.110 = extractvalue {ptr, ptr} %t109, 0
  %t108 = ptrtoint ptr %a.data.110 to i64  ; 'ADDRESS (array data)
  %t111 = getelementptr i8, ptr %written_s12184, i64 0  ; 'Access
  %t114 = load {ptr, ptr}, ptr %plain_s12180
  %a.data.115 = extractvalue {ptr, ptr} %t114, 0
  %t113 = ptrtoint ptr %a.data.115 to i64  ; 'ADDRESS (array data)
  ; apply int (type conversion)
  %t117 = load {ptr, ptr}, ptr %plain_s12180
  %a.bounds.118 = extractvalue {ptr, ptr} %t117, 1
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  %t123 = sext i32 %a1.first.120 to i64
  %t124 = sext i32 %a1.last.122 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t131 = sext i32 -2147483648 to i64
  %t132 = sext i32 2147483647 to i64
  %t133 = icmp sge i64 %t128, %t131
  %t134 = icmp sle i64 %t128, %t132
  %t135 = and i1 %t133, %t134
  br i1 %t135, label %L58, label %L57, !prof !1
L57:
  br label %L38  ; bound check
L58:
  %t136 = trunc i64 %t128 to i32
  %t137 = call i32 @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105(i64 %t107, i64 %t108, ptr %t111, i64 %t113, i32 %t136)
  %t138 = add i32 0, 1
  %t139 = icmp ne i32 %t137, %t138
  %t140 = zext i1 %t139 to i8
  %t141 = icmp ne i8 %t140, 0
  br label %Landthen_merge59
Landthen_merge59:
  br label %Landthen_done55
Landthen_done55:
  %t142 = phi i1 [ false, %Landthen_check56 ], [ %t141, %Landthen_merge59 ]
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br label %Lorelse_check62
Lorelse_check62:
  br i1 %t144, label %Lorelse_done61, label %Lorelse_right60
Lorelse_right60:
  ; apply EVP_CipherFinal_ex (function)
  %t145 = load i64, ptr %context_s12182
  %t147 = load {ptr, ptr}, ptr %result_s12183
  %a.data.148 = extractvalue {ptr, ptr} %t147, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  ; apply NATURAL (type conversion)
  %t154 = load i32, ptr %written_s12184
  %t157 = icmp sge i32 %t154, 0
  %t158 = icmp sle i32 %t154, 2147483647
  %t159 = and i1 %t157, %t158
  br i1 %t159, label %L64, label %L63, !prof !1
L63:
  br label %L38  ; bound check
L64:
  %t160 = add i32 0, 1
  %t162 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t154, i32 %t160)
  %t163 = extractvalue {i32, i1} %t162, 0
  %t164 = extractvalue {i32, i1} %t162, 1
  br i1 %t164, label %L65, label %L66, !prof !0
L65:
  br label %L38  ; arithmetic overflow
L66:
  %a.last = sext i32 %t163 to i64
  %t166 = sext i32 %a1.first.151 to i64
  %t167 = sext i32 %a1.last.153 to i64
  %index.offset = sub i64 %a.last, %t166  ; index - first
  %t169 = sub i64 %t167, %t166
  %t170 = add i64 %t169, 1
  %t171 = icmp slt i64 %t170, 1
  %index.room = select i1 %t171, i64 0, i64 %t170  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L67, label %L68, !prof !0
L67:
  br label %L38  ; index check failed
L68:
  %t174 = sext i32 %t163 to i64
  %t175 = sext i32 %a1.first.151 to i64
  %elt.offset = sub nsw i64 %t174, %t175  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.148, i64 %elt.offset  ; &A (I)
  %t146 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  %t178 = getelementptr i8, ptr %final_s12185, i64 0  ; 'Access
  %t180 = call i32 @sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560(i64 %t145, i64 %t146, ptr %t178)
  %t181 = add i32 0, 1
  %t182 = icmp ne i32 %t180, %t181
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br label %Lorelse_merge69
Lorelse_merge69:
  br label %Lorelse_done61
Lorelse_done61:
  %t185 = phi i1 [ true, %Lorelse_check62 ], [ %t184, %Lorelse_merge69 ]
  %t186 = zext i1 %t185 to i8
  %t187 = icmp ne i8 %t186, 0
  br label %Lorelse_check72
Lorelse_check72:
  br i1 %t187, label %Lorelse_done71, label %Lorelse_right70
Lorelse_right70:
  ; apply NATURAL (type conversion)
  %t188 = load i32, ptr %written_s12184
  %t189 = load i32, ptr %final_s12185
  %t191 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t188, i32 %t189)
  %t192 = extractvalue {i32, i1} %t191, 0
  %t193 = extractvalue {i32, i1} %t191, 1
  br i1 %t193, label %L73, label %L74, !prof !0
L73:
  br label %L38  ; arithmetic overflow
L74:
  %t196 = icmp sge i32 %t192, 0
  %t197 = icmp sle i32 %t192, 2147483647
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L76, label %L75, !prof !1
L75:
  br label %L38  ; bound check
L76:
  %t200 = load {ptr, ptr}, ptr %plain_s12180
  %a.bounds.201 = extractvalue {ptr, ptr} %t200, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = sext i32 %a1.first.203 to i64
  %t207 = sext i32 %a1.last.205 to i64
  %t208 = sub i64 %t207, %t206
  %t209 = add i64 %t208, 1
  %t210 = icmp sgt i64 %t206, %t207
  %t211 = select i1 %t210, i64 0, i64 %t209
  %t213 = sext i32 %t192 to i64
  %t212 = icmp ne i64 %t213, %t211
  %t214 = zext i1 %t212 to i8
  %t215 = icmp ne i8 %t214, 0
  br label %Lorelse_merge77
Lorelse_merge77:
  br label %Lorelse_done71
Lorelse_done71:
  %t216 = phi i1 [ true, %Lorelse_check72 ], [ %t215, %Lorelse_merge77 ]
  %t217 = zext i1 %t216 to i8
  %t218 = icmp ne i8 %t217, 0
  br label %Lorelse_check80
Lorelse_check80:
  br i1 %t218, label %Lorelse_done79, label %Lorelse_right78
Lorelse_right78:
  ; apply EVP_CIPHER_CTX_ctrl (function)
  %t219 = load i64, ptr %context_s12182
  %t223 = load {ptr, ptr}, ptr %result_s12183
  %a.data.224 = extractvalue {ptr, ptr} %t223, 0
  %a.bounds.225 = extractvalue {ptr, ptr} %t223, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.225, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %t231 = load {ptr, ptr}, ptr %plain_s12180
  %a.bounds.232 = extractvalue {ptr, ptr} %t231, 1
  %a1.first.addr.233 = getelementptr inbounds i32, ptr %a.bounds.232, i32 0
  %a1.first.234 = load i32, ptr %a1.first.addr.233
  %a1.last.addr.235 = getelementptr inbounds i32, ptr %a.bounds.232, i32 1
  %a1.last.236 = load i32, ptr %a1.last.addr.235
  %t237 = sext i32 %a1.first.234 to i64
  %t238 = sext i32 %a1.last.236 to i64
  %t239 = sub i64 %t238, %t237
  %t240 = add i64 %t239, 1
  %t241 = icmp sgt i64 %t237, %t238
  %t242 = select i1 %t241, i64 0, i64 %t240
  %t243 = add i32 0, 1
  %t245 = sext i32 %t243 to i64
  %t246 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t242, i64 %t245)
  %t247 = extractvalue {i64, i1} %t246, 0
  %t248 = extractvalue {i64, i1} %t246, 1
  br i1 %t248, label %L81, label %L82, !prof !0
L81:
  br label %L38  ; arithmetic overflow
L82:
  %t249 = trunc i64 %t247 to i32
  %a.last.250 = sext i32 %t249 to i64
  %t251 = sext i32 %a1.first.227 to i64
  %t252 = sext i32 %a1.last.229 to i64
  %index.offset.253 = sub i64 %a.last.250, %t251  ; index - first
  %t254 = sub i64 %t252, %t251
  %t255 = add i64 %t254, 1
  %t256 = icmp slt i64 %t255, 1
  %index.room.257 = select i1 %t256, i64 0, i64 %t255  ; the elements
  %index.outside.258 = icmp uge i64 %index.offset.253, %index.room.257
  br i1 %index.outside.258, label %L83, label %L84, !prof !0
L83:
  br label %L38  ; index check failed
L84:
  %t259 = sext i32 %t249 to i64
  %t260 = sext i32 %a1.first.227 to i64
  %elt.offset.261 = sub nsw i64 %t259, %t260  ; index - A'FIRST
  %a.elt.addr.262 = getelementptr inbounds i8, ptr %a.data.224, i64 %elt.offset.261  ; &A (I)
  %t222 = ptrtoint ptr %a.elt.addr.262 to i64  ; 'ADDRESS (component)
  %t263 = call i32 @sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082(i64 %t219, i32 16, i32 16, i64 %t222)
  %t264 = add i32 0, 1
  %t265 = icmp ne i32 %t263, %t264
  %t266 = zext i1 %t265 to i8
  %t267 = icmp ne i8 %t266, 0
  br label %Lorelse_merge85
Lorelse_merge85:
  br label %Lorelse_done79
Lorelse_done79:
  %t268 = phi i1 [ true, %Lorelse_check80 ], [ %t267, %Lorelse_merge85 ]
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br i1 %t270, label %L86, label %L87  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L86:
  ; [sparrow-crypto-ciphers.adb:76:10]
  ; CALL EVP_CIPHER_CTX_free
  ; apply EVP_CIPHER_CTX_free (procedure)
  %t271 = load i64, ptr %context_s12182
  call void @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171(i64 %t271)
  ; [sparrow-crypto-ciphers.adb:77:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t272 = getelementptr [9 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.273 = insertvalue {ptr, ptr} undef, ptr %t272, 0
  %fat.274 = insertvalue {ptr, ptr} %fat.data.273, ptr @.bnd3, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.274)
  br label %L53
L87:
  br label %L53
  ; -- END IF
L53:
  ; [sparrow-crypto-ciphers.adb:79:7]
  ; CALL EVP_CIPHER_CTX_free
  ; apply EVP_CIPHER_CTX_free (procedure)
  %t275 = load i64, ptr %context_s12182
  call void @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171(i64 %t275)
  ; [sparrow-crypto-ciphers.adb:80:7]
  ; RETURN from Seal
  %t276 = load {ptr, ptr}, ptr %result_s12183
  %a.data.277 = extractvalue {ptr, ptr} %t276, 0
  %a.bounds.278 = extractvalue {ptr, ptr} %t276, 1
  %a1.first.addr.279 = getelementptr inbounds i32, ptr %a.bounds.278, i32 0
  %a1.first.280 = load i32, ptr %a1.first.addr.279
  %a1.last.addr.281 = getelementptr inbounds i32, ptr %a.bounds.278, i32 1
  %a1.last.282 = load i32, ptr %a1.last.addr.281
  %t283 = sext i32 %a1.first.280 to i64
  %t284 = sext i32 %a1.last.282 to i64
  %t285 = sub i64 %t284, %t283
  %t286 = add i64 %t285, 1
  %t287 = icmp sgt i64 %t283, %t284
  %t288 = select i1 %t287, i64 0, i64 %t286
  %t289 = mul i64 %t288, 1
  %a.block.bytes = add i64 %t289, 8  ; bounds and elements together
  %a.bounds.291 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.292 = getelementptr i8, ptr %a.bounds.291, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.291, ptr %a.bounds.278, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.292, ptr %a.data.277, i64 %t289, i1 false)
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %a.data.292, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr %a.bounds.291, 1
  ret {ptr, ptr} %fat.294
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-crypto-ciphers.adb:83:4]
; ============================================================
define void @sparrow__crypto__ciphers__open_s2947352662(i8 %p0, ptr nonnull readonly dereferenceable(32) %p1, ptr nonnull readonly dereferenceable(12) %p2, {ptr, ptr} %p3, ptr nonnull noalias %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5, ptr nonnull noalias nocapture dereferenceable(1) %p6, {ptr, ptr} %p7) {
entry:
  %algorithm_s12186 = alloca i8
  %sealed_s12189 = alloca {ptr, ptr}
  %associated_s12193 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %context_s12194 = alloca i64
  %length_s12195 = alloca i32
  %tag_s12196 = alloca [16 x i8], align 4
  %written_s12197 = alloca i32
  %final_s12198 = alloca i32
  %spare_s12199 = alloca [16 x i8], align 4
  %t55 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.184 = alloca [2 x i32]  ; bounds for 1 dims
  %t326 = alloca i32
  %a.bounds.slot.341 = alloca [2 x i32]  ; bounds for 1 dims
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
  store i8 %p0, ptr %algorithm_s12186
  %key_s12187 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %nonce_s12188 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %sealed_s12189
  %plain_s12190 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %last_s12191 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %valid_s12192 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  store {ptr, ptr} %p7, ptr %associated_s12193
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-ciphers.adb:93:7]
  ; VAR Context : i64
  ; [sparrow-crypto-ciphers.adb:94:7]
  ; CONST Length : i32
  %t8 = load {ptr, ptr}, ptr %sealed_s12189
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
  %t22 = sext i32 16 to i64
  %t23 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t19, i64 %t22)
  %t24 = extractvalue {i64, i1} %t23, 0
  %t25 = extractvalue {i64, i1} %t23, 1
  br i1 %t25, label %L90, label %L91, !prof !0
L90:
  br label %L92
L92:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L91:
  %t29 = sext i32 -2147483648 to i64
  %t30 = sext i32 2147483647 to i64
  %t31 = icmp sge i64 %t24, %t29
  %t32 = icmp sle i64 %t24, %t30
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L94, label %L93, !prof !1
L93:
  br label %L92  ; bound check
L94:
  %t34 = trunc i64 %t24 to i32
  store i32 %t34, ptr %length_s12195
  ; [sparrow-crypto-ciphers.adb:95:7]
  ; VAR Tag : ptr
  ; [sparrow-crypto-ciphers.adb:96:7]
  ; VAR Written : i32
  %t35 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t35, ptr %written_s12197
  ; [sparrow-crypto-ciphers.adb:97:7]
  ; VAR Final : i32
  %t36 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t36, ptr %final_s12198
  ; [sparrow-crypto-ciphers.adb:98:7]
  ; VAR Spare : ptr
  ; [sparrow-crypto-ciphers.adb:100:7]
  ; ASSIGN Plain :=
  %t37 = load {ptr, ptr}, ptr %plain_s12190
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
  %t49 = mul i64 %t48, 1
  %t50 = icmp slt i64 %t49, 0
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = icmp ugt i64 %t51, 2147483647
  br i1 %t52, label %L95, label %L96, !prof !0
L95:
  br label %L97
L97:
  %t53 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t53)  ; aggregate size exceeds INTEGER range
  unreachable
L96:
  %t54 = call ptr @__ada_sec_stack_alloc(i64 %t51)  ; an actual too large to trust to the stack
  %t56 = icmp sgt i32 %a1.first.40, %a1.last.42
  br i1 %t56, label %L101, label %L98, !prof !5  ; -> loop.exit / loop.init
L98:
  store i32 %a1.first.40, ptr %t55
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L99
L99:
  %t58 = load i32, ptr %t55
  %t59 = sub i32 %t58, %a1.first.40
  %t63 = zext i8 0 to i32
  %t64 = icmp sge i32 %t63, 0
  %t65 = icmp sle i32 %t63, 255
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L103, label %L102, !prof !1
L102:
  br label %L92  ; bound check
L103:
  %t67 = getelementptr i8, ptr %t54, i32 %t59
  store i8 0, ptr %t67
  br label %L100
L100:
  %t68 = icmp eq i32 %t58, %a1.last.42
  br i1 %t68, label %L101, label %L104  ; -> loop.exit / loop.inc
L104:
  %t69 = add nsw i32 %t58, 1
  store i32 %t69, ptr %t55
  br label %L99
L101:
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.40, ptr %a1.first.addr.71
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.42, ptr %a1.last.addr.72
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t37, 0
  %a.bounds.76 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.80 = load i32, ptr %a1.last.addr.79
  %t81 = sext i32 %a1.first.78 to i64
  %t82 = sext i32 %a1.last.80 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp slt i64 %t86, 0
  %t88 = select i1 %t87, i64 0, i64 %t86
  %a.bounds.89 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %t94 = sext i32 %a1.first.91 to i64
  %t95 = sext i32 %a1.last.93 to i64
  %t96 = sub i64 %t95, %t94
  %t97 = add i64 %t96, 1
  %t98 = icmp sgt i64 %t94, %t95
  %t99 = select i1 %t98, i64 0, i64 %t97
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = sext i32 %a1.first.101 to i64
  %t105 = sext i32 %a1.last.103 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = sext i32 %a1.first.121 to i64
  %t125 = sext i32 %a1.last.123 to i64
  %t126 = sub i64 %t125, %t124
  %t127 = add i64 %t126, 1
  %t128 = icmp sgt i64 %t124, %t125
  %t129 = select i1 %t128, i64 0, i64 %t127
  %t130 = icmp ne i64 %t109, 0
  %t131 = icmp ne i64 %t129, 0
  %t132 = or i1 %t130, %t131
  %t133 = icmp ne i64 %t99, %t119
  %t134 = and i1 %t133, %t132
  br i1 %t134, label %L105, label %L106, !prof !0
L105:
  br label %L92  ; length check failed
L106:
  %a.data.135 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.135, i64 %t88, i1 false)
  ; [sparrow-crypto-ciphers.adb:101:7]
  ; ASSIGN Last :=
  %t136 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t136, ptr %last_s12191  ; assignment
  ; [sparrow-crypto-ciphers.adb:102:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12192  ; assignment
  ; [sparrow-crypto-ciphers.adb:103:7]
  ; IF statement
  ; -- evaluate condition
  %t140 = load i32, ptr %length_s12195
  %t141 = add i32 0, 0
  %t142 = icmp slt i32 %t140, %t141
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L108, label %L109  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L108:
  ; [sparrow-crypto-ciphers.adb:104:10]
  ; RETURN from Open
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L109:
  br label %L107
  ; -- END IF
L107:
  ; [sparrow-crypto-ciphers.adb:106:7]
  ; ASSIGN Tag :=
  ; apply Sealed (symbol)
  %t146 = load {ptr, ptr}, ptr %sealed_s12189
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %a.bounds.148 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t154 = load {ptr, ptr}, ptr %sealed_s12189
  %a.bounds.155 = extractvalue {ptr, ptr} %t154, 1
  %a1.last.addr.156 = getelementptr inbounds i32, ptr %a.bounds.155, i32 1
  %a1.last.157 = load i32, ptr %a1.last.addr.156
  %t160 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.157, i32 16)
  %t161 = extractvalue {i32, i1} %t160, 0
  %t162 = extractvalue {i32, i1} %t160, 1
  br i1 %t162, label %L110, label %L111, !prof !0
L110:
  br label %L92  ; arithmetic overflow
L111:
  %t163 = add i32 0, 1
  %t165 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t161, i32 %t163)
  %t166 = extractvalue {i32, i1} %t165, 0
  %t167 = extractvalue {i32, i1} %t165, 1
  br i1 %t167, label %L112, label %L113, !prof !0
L112:
  br label %L92  ; arithmetic overflow
L113:
  %t169 = load {ptr, ptr}, ptr %sealed_s12189
  %a.bounds.170 = extractvalue {ptr, ptr} %t169, 1
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.170, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t173 = icmp slt i32 %t166, %a1.first.150
  %t174 = icmp sgt i32 %t166, %a1.last.152
  %t175 = or i1 %t173, %t174
  %t176 = icmp slt i32 %a1.last.172, %a1.first.150
  %t177 = or i1 %t175, %t176
  %t178 = icmp sgt i32 %a1.last.172, %a1.last.152
  %t179 = or i1 %t177, %t178
  %t180 = icmp sle i32 %t166, %a1.last.172
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L114, label %L115, !prof !0
L114:
  br label %L92  ; slice bound outside array
L115:
  %t182 = sub i32 %t166, %a1.first.150
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.147, i32 %t182  ; &A (slice'FIRST)
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.slot.184, i32 0
  store i32 %t166, ptr %a1.first.addr.185
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.slot.184, i32 1
  store i32 %a1.last.172, ptr %a1.last.addr.186
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr %a.bounds.slot.184, 1
  %a.bounds.189 = extractvalue {ptr, ptr} %fat.188, 1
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
  %t212 = icmp ne i64 %t209, 0
  %t213 = icmp ne i64 16, 0
  %t214 = or i1 %t212, %t213
  %t215 = icmp ne i64 %t199, 16
  %t216 = and i1 %t215, %t214
  br i1 %t216, label %L116, label %L117, !prof !0
L116:
  br label %L92  ; length check failed
L117:
  %a.data.218 = extractvalue {ptr, ptr} %fat.188, 0
  %a.bounds.219 = extractvalue {ptr, ptr} %fat.188, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %t224 = sext i32 %a1.first.221 to i64
  %t225 = sext i32 %a1.last.223 to i64
  %t226 = sub i64 %t225, %t224
  %t227 = add i64 %t226, 1
  %t228 = icmp sgt i64 %t224, %t225
  %t229 = select i1 %t228, i64 0, i64 %t227
  %t230 = icmp slt i64 %t229, 0
  %t231 = select i1 %t230, i64 0, i64 %t229
  call void @llvm.memmove.p0.p0.i64(ptr %tag_s12196, ptr %a.data.218, i64 %t231, i1 false)
  ; [sparrow-crypto-ciphers.adb:107:7]
  ; ASSIGN Context :=
  ; apply Start (function)
  %t232 = load i8, ptr %algorithm_s12186, !range !7
  %t235 = load {ptr, ptr}, ptr %associated_s12193
  %t237 = call i64 @sparrow__crypto__ciphers__start_s2901783819(i8 %t232, ptr %key_s12187, ptr %nonce_s12188, {ptr, ptr} %t235, i8 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t237, ptr %context_s12194  ; assignment
  ; [sparrow-crypto-ciphers.adb:108:7]
  ; ASSIGN Valid :=
  %t239 = load i32, ptr %length_s12195
  %t240 = add i32 0, 0
  %t241 = icmp eq i32 %t239, %t240
  %t242 = zext i1 %t241 to i8
  %t243 = icmp ne i8 %t242, 0
  br label %Lorelse_check120
Lorelse_check120:
  br i1 %t243, label %Lorelse_done119, label %Lorelse_right118
Lorelse_right118:
  ; apply EVP_CipherUpdate (function)
  %t244 = load i64, ptr %context_s12194
  %t246 = load {ptr, ptr}, ptr %plain_s12190
  %a.data.247 = extractvalue {ptr, ptr} %t246, 0
  %t245 = ptrtoint ptr %a.data.247 to i64  ; 'ADDRESS (array data)
  %t248 = getelementptr i8, ptr %written_s12197, i64 0  ; 'Access
  %t251 = load {ptr, ptr}, ptr %sealed_s12189
  %a.data.252 = extractvalue {ptr, ptr} %t251, 0
  %t250 = ptrtoint ptr %a.data.252 to i64  ; 'ADDRESS (array data)
  ; apply int (type conversion)
  %t253 = load i32, ptr %length_s12195
  ; bound check omitted: the operands confine the value to int
  %t254 = call i32 @sparrow__crypto__ciphers__evp_cipherupdate_s4159504105(i64 %t244, i64 %t245, ptr %t248, i64 %t250, i32 %t253)
  %t255 = add i32 0, 1
  %t256 = icmp eq i32 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br label %Lorelse_merge121
Lorelse_merge121:
  br label %Lorelse_done119
Lorelse_done119:
  %t259 = phi i1 [ true, %Lorelse_check120 ], [ %t258, %Lorelse_merge121 ]
  %t260 = zext i1 %t259 to i8
  %t261 = icmp ne i8 %t260, 0
  br label %Landthen_check124
Landthen_check124:
  br i1 %t261, label %Landthen_right122, label %Landthen_done123
Landthen_right122:
  ; apply EVP_CIPHER_CTX_ctrl (function)
  %t262 = load i64, ptr %context_s12194
  %t265 = ptrtoint ptr %tag_s12196 to i64  ; 'ADDRESS
  %t266 = call i32 @sparrow__crypto__ciphers__evp_cipher_ctx_ctrl_s2527582082(i64 %t262, i32 17, i32 16, i64 %t265)
  %t267 = add i32 0, 1
  %t268 = icmp eq i32 %t266, %t267
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br label %Landthen_merge125
Landthen_merge125:
  br label %Landthen_done123
Landthen_done123:
  %t271 = phi i1 [ false, %Landthen_check124 ], [ %t270, %Landthen_merge125 ]
  %t272 = zext i1 %t271 to i8
  %t273 = icmp ne i8 %t272, 0
  br label %Landthen_check128
Landthen_check128:
  br i1 %t273, label %Landthen_right126, label %Landthen_done127
Landthen_right126:
  ; apply EVP_CipherFinal_ex (function)
  %t274 = load i64, ptr %context_s12194
  %t275 = ptrtoint ptr %spare_s12199 to i64  ; 'ADDRESS
  %t276 = getelementptr i8, ptr %final_s12198, i64 0  ; 'Access
  %t278 = call i32 @sparrow__crypto__ciphers__evp_cipherfinal_ex_s3428276560(i64 %t274, i64 %t275, ptr %t276)
  %t279 = add i32 0, 1
  %t280 = icmp eq i32 %t278, %t279
  %t281 = zext i1 %t280 to i8
  %t282 = icmp ne i8 %t281, 0
  br label %Landthen_merge129
Landthen_merge129:
  br label %Landthen_done127
Landthen_done127:
  %t283 = phi i1 [ false, %Landthen_check128 ], [ %t282, %Landthen_merge129 ]
  %t284 = zext i1 %t283 to i8
  %t285 = icmp ne i8 %t284, 0
  br label %Landthen_check132
Landthen_check132:
  br i1 %t285, label %Landthen_right130, label %Landthen_done131
Landthen_right130:
  ; apply NATURAL (type conversion)
  %t286 = load i32, ptr %written_s12197
  %t289 = icmp sge i32 %t286, 0
  %t290 = icmp sle i32 %t286, 2147483647
  %t291 = and i1 %t289, %t290
  br i1 %t291, label %L134, label %L133, !prof !1
L133:
  br label %L92  ; bound check
L134:
  %t292 = load i32, ptr %length_s12195
  %t293 = icmp eq i32 %t286, %t292
  %t294 = zext i1 %t293 to i8
  %t295 = icmp ne i8 %t294, 0
  br label %Landthen_merge135
Landthen_merge135:
  br label %Landthen_done131
Landthen_done131:
  %t296 = phi i1 [ false, %Landthen_check132 ], [ %t295, %Landthen_merge135 ]
  %t297 = zext i1 %t296 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t297, ptr %valid_s12192  ; assignment
  ; [sparrow-crypto-ciphers.adb:114:7]
  ; CALL EVP_CIPHER_CTX_free
  ; apply EVP_CIPHER_CTX_free (procedure)
  %t299 = load i64, ptr %context_s12194
  call void @sparrow__crypto__ciphers__evp_cipher_ctx_free_s3976579171(i64 %t299)
  ; [sparrow-crypto-ciphers.adb:115:7]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %valid_s12192, !range !7
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L137, label %L138  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L137:
  ; [sparrow-crypto-ciphers.adb:116:10]
  ; ASSIGN Last :=
  %t302 = load i32, ptr %length_s12195
  %t306 = icmp sge i32 %t302, 0
  %t307 = icmp sle i32 %t302, 2147483647
  %t308 = and i1 %t306, %t307
  br i1 %t308, label %L140, label %L139, !prof !1
L139:
  br label %L92  ; bound check
L140:
  store i32 %t302, ptr %last_s12191  ; assignment
  br label %L136
L138:
  ; -- ELSE branch
  ; [sparrow-crypto-ciphers.adb:118:10]
  ; ASSIGN Plain :=
  %t309 = load {ptr, ptr}, ptr %plain_s12190
  %a.bounds.310 = extractvalue {ptr, ptr} %t309, 1
  %a1.first.addr.311 = getelementptr inbounds i32, ptr %a.bounds.310, i32 0
  %a1.first.312 = load i32, ptr %a1.first.addr.311
  %a1.last.addr.313 = getelementptr inbounds i32, ptr %a.bounds.310, i32 1
  %a1.last.314 = load i32, ptr %a1.last.addr.313
  %t315 = sext i32 %a1.first.312 to i64
  %t316 = sext i32 %a1.last.314 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = mul i64 %t320, 1
  %t322 = icmp slt i64 %t321, 0
  %t323 = select i1 %t322, i64 0, i64 %t321
  %t324 = icmp ugt i64 %t323, 2147483647
  br i1 %t324, label %L141, label %L142, !prof !0
L141:
  br label %L97  ; aggregate size exceeds INTEGER range
L142:
  %t325 = call ptr @__ada_sec_stack_alloc(i64 %t323)  ; an actual too large to trust to the stack
  %t327 = icmp sgt i32 %a1.first.312, %a1.last.314
  br i1 %t327, label %L146, label %L143, !prof !5  ; -> loop.exit / loop.init
L143:
  store i32 %a1.first.312, ptr %t326
  %iteration.mark.328 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L144
L144:
  %t329 = load i32, ptr %t326
  %t330 = sub i32 %t329, %a1.first.312
  %t334 = zext i8 0 to i32
  %t335 = icmp sge i32 %t334, 0
  %t336 = icmp sle i32 %t334, 255
  %t337 = and i1 %t335, %t336
  br i1 %t337, label %L148, label %L147, !prof !1
L147:
  br label %L92  ; bound check
L148:
  %t338 = getelementptr i8, ptr %t325, i32 %t330
  store i8 0, ptr %t338
  br label %L145
L145:
  %t339 = icmp eq i32 %t329, %a1.last.314
  br i1 %t339, label %L146, label %L149  ; -> loop.exit / loop.inc
L149:
  %t340 = add nsw i32 %t329, 1
  store i32 %t340, ptr %t326
  br label %L144
L146:
  %a1.first.addr.342 = getelementptr inbounds i32, ptr %a.bounds.slot.341, i32 0
  store i32 %a1.first.312, ptr %a1.first.addr.342
  %a1.last.addr.343 = getelementptr inbounds i32, ptr %a.bounds.slot.341, i32 1
  store i32 %a1.last.314, ptr %a1.last.addr.343
  %fat.data.344 = insertvalue {ptr, ptr} undef, ptr %t325, 0
  %fat.345 = insertvalue {ptr, ptr} %fat.data.344, ptr %a.bounds.slot.341, 1
  %a.data.346 = extractvalue {ptr, ptr} %t309, 0
  %a.bounds.347 = extractvalue {ptr, ptr} %t309, 1
  %a1.first.addr.348 = getelementptr inbounds i32, ptr %a.bounds.347, i32 0
  %a1.first.349 = load i32, ptr %a1.first.addr.348
  %a1.last.addr.350 = getelementptr inbounds i32, ptr %a.bounds.347, i32 1
  %a1.last.351 = load i32, ptr %a1.last.addr.350
  %t352 = sext i32 %a1.first.349 to i64
  %t353 = sext i32 %a1.last.351 to i64
  %t354 = sub i64 %t353, %t352
  %t355 = add i64 %t354, 1
  %t356 = icmp sgt i64 %t352, %t353
  %t357 = select i1 %t356, i64 0, i64 %t355
  %t358 = icmp slt i64 %t357, 0
  %t359 = select i1 %t358, i64 0, i64 %t357
  %a.bounds.360 = extractvalue {ptr, ptr} %fat.345, 1
  %a1.first.addr.361 = getelementptr inbounds i32, ptr %a.bounds.360, i32 0
  %a1.first.362 = load i32, ptr %a1.first.addr.361
  %a1.last.addr.363 = getelementptr inbounds i32, ptr %a.bounds.360, i32 1
  %a1.last.364 = load i32, ptr %a1.last.addr.363
  %t365 = sext i32 %a1.first.362 to i64
  %t366 = sext i32 %a1.last.364 to i64
  %t367 = sub i64 %t366, %t365
  %t368 = add i64 %t367, 1
  %t369 = icmp sgt i64 %t365, %t366
  %t370 = select i1 %t369, i64 0, i64 %t368
  %a1.first.addr.371 = getelementptr inbounds i32, ptr %a.bounds.360, i32 0
  %a1.first.372 = load i32, ptr %a1.first.addr.371
  %a1.last.addr.373 = getelementptr inbounds i32, ptr %a.bounds.360, i32 1
  %a1.last.374 = load i32, ptr %a1.last.addr.373
  %t375 = sext i32 %a1.first.372 to i64
  %t376 = sext i32 %a1.last.374 to i64
  %t377 = sub i64 %t376, %t375
  %t378 = add i64 %t377, 1
  %t379 = icmp sgt i64 %t375, %t376
  %t380 = select i1 %t379, i64 0, i64 %t378
  %a1.first.addr.381 = getelementptr inbounds i32, ptr %a.bounds.347, i32 0
  %a1.first.382 = load i32, ptr %a1.first.addr.381
  %a1.last.addr.383 = getelementptr inbounds i32, ptr %a.bounds.347, i32 1
  %a1.last.384 = load i32, ptr %a1.last.addr.383
  %t385 = sext i32 %a1.first.382 to i64
  %t386 = sext i32 %a1.last.384 to i64
  %t387 = sub i64 %t386, %t385
  %t388 = add i64 %t387, 1
  %t389 = icmp sgt i64 %t385, %t386
  %t390 = select i1 %t389, i64 0, i64 %t388
  %a1.first.addr.391 = getelementptr inbounds i32, ptr %a.bounds.347, i32 0
  %a1.first.392 = load i32, ptr %a1.first.addr.391
  %a1.last.addr.393 = getelementptr inbounds i32, ptr %a.bounds.347, i32 1
  %a1.last.394 = load i32, ptr %a1.last.addr.393
  %t395 = sext i32 %a1.first.392 to i64
  %t396 = sext i32 %a1.last.394 to i64
  %t397 = sub i64 %t396, %t395
  %t398 = add i64 %t397, 1
  %t399 = icmp sgt i64 %t395, %t396
  %t400 = select i1 %t399, i64 0, i64 %t398
  %t401 = icmp ne i64 %t380, 0
  %t402 = icmp ne i64 %t400, 0
  %t403 = or i1 %t401, %t402
  %t404 = icmp ne i64 %t370, %t390
  %t405 = and i1 %t404, %t403
  br i1 %t405, label %L150, label %L151, !prof !0
L150:
  br label %L92  ; length check failed
L151:
  %a.data.406 = extractvalue {ptr, ptr} %fat.345, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data.346, ptr %a.data.406, i64 %t359, i1 false)
  ; [sparrow-crypto-ciphers.adb:119:10]
  ; CALL Clear_Errors
  ; apply Clear_Errors (procedure)
  call void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
  br label %L136
  ; -- END IF
L136:
  %ss.mark.held.407 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.407)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__crypto__ciphers___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__crypto__ciphers__seal_s3248793280.elab  ; Seal body elaborated
  store i1 true, ptr @sparrow__crypto__ciphers__open_s2947352662.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__crypto__ciphers.elab  ; Ciphers body elaborated
  ret void
}


; String constants
@sparrow__crypto__ciphers.elab = linkonce_odr global i1 false
@sparrow__crypto__ciphers__seal_s3248793280.elab = linkonce_odr global i1 false
@sparrow__crypto__ciphers__open_s2947352662.elab = linkonce_odr global i1 false
@sparrow__crypto__ciphers__cipher_of_s4175587896.elab = linkonce_odr global i1 false
@sparrow__crypto__ciphers__start_s2901783819.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [18 x i8] c"EVP_CIPHER_CTX_new", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [17 x i8] c"EVP_CipherInit_ex", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [9 x i8] c"AEAD seal", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L854, label %L853, !prof !1  ; stack extent probe
L853:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L854
L854:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L856, label %L855, !prof !1
L855:
  br label %L857
L857:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L856:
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
!7 = !{i8 0, i8 2}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 -128}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i8 0, i8 3}
