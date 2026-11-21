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
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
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

@sparrow__tls.dl.file.0 = linkonce_odr constant [12 x i8] c"libssl.so.3\00"
@sparrow__tls.dl.file.1 = linkonce_odr constant [10 x i8] c"libssl.so\00"
@sparrow__tls.dl.file.2 = linkonce_odr constant [17 x i8] c"libssl-3-x64.dll\00"
@sparrow__tls.dl.file.3 = linkonce_odr constant [15 x i8] c"libssl.3.dylib\00"
@sparrow__tls.dl.file.4 = linkonce_odr constant [15 x i8] c"libcrypto.so.3\00"
@sparrow__tls.dl.file.5 = linkonce_odr constant [13 x i8] c"libcrypto.so\00"
@sparrow__tls.dl.spelled = linkonce_odr constant [87 x i8] c"libssl.so.3, libssl.so, libssl-3-x64.dll, libssl.3.dylib, libcrypto.so.3, libcrypto.so\00"
@sparrow__tls.dl.files = linkonce_odr constant [6 x ptr] [ptr @sparrow__tls.dl.file.0, ptr @sparrow__tls.dl.file.1, ptr @sparrow__tls.dl.file.2, ptr @sparrow__tls.dl.file.3, ptr @sparrow__tls.dl.file.4, ptr @sparrow__tls.dl.file.5]
@sparrow__tls.dl.handles = linkonce_odr global [6 x ptr] zeroinitializer, align 8
@sparrow__tls.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__tls.dl.files, ptr @sparrow__tls.dl.handles, ptr null, ptr @sparrow__tls.dl.spelled, i64 6, i64 0, i32 0 }, align 8
@sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716.name = linkonce_odr constant [35 x i8] c"SSL_CTX_use_certificate_chain_file\00"
@sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716(i64 %p0, i64 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716.name, ptr @sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1)
  ret i32 %result
}

@sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245.name = linkonce_odr constant [28 x i8] c"SSL_CTX_use_PrivateKey_file\00"
@sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245(i64 %p0, i64 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245.name, ptr @sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636.name = linkonce_odr constant [30 x i8] c"SSL_CTX_load_verify_locations\00"
@sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636(i64 %p0, i64 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636.name, ptr @sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2)
  ret i32 %result
}

@sparrow__tls__ssl_set1_host_raw_s3520284716.name = linkonce_odr constant [14 x i8] c"SSL_set1_host\00"
@sparrow__tls__ssl_set1_host_raw_s3520284716.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_set1_host_raw_s3520284716(i64 %p0, i64 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_set1_host_raw_s3520284716.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_set1_host_raw_s3520284716.name, ptr @sparrow__tls__ssl_set1_host_raw_s3520284716.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1)
  ret i32 %result
}

@sparrow__tls__err_get_error_s3075975147.name = linkonce_odr constant [14 x i8] c"ERR_get_error\00"
@sparrow__tls__err_get_error_s3075975147.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__err_get_error_s3075975147() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__err_get_error_s3075975147.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__err_get_error_s3075975147.name, ptr @sparrow__tls__err_get_error_s3075975147.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__tls__err_error_string_n_s2826131649.name = linkonce_odr constant [19 x i8] c"ERR_error_string_n\00"
@sparrow__tls__err_error_string_n_s2826131649.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__err_error_string_n_s2826131649(i64 %p0, i64 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__err_error_string_n_s2826131649.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__err_error_string_n_s2826131649.name, ptr @sparrow__tls__err_error_string_n_s2826131649.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0, i64 %p1, i64 %p2)
  ret void
}

@sparrow__tls__err_clear_error_s3825267641.name = linkonce_odr constant [16 x i8] c"ERR_clear_error\00"
@sparrow__tls__err_clear_error_s3825267641.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__err_clear_error_s3825267641() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__err_clear_error_s3825267641.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__err_clear_error_s3825267641.name, ptr @sparrow__tls__err_clear_error_s3825267641.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target()
  ret void
}

@sparrow__tls__ssl_ctx_new_s2657558939.name = linkonce_odr constant [12 x i8] c"SSL_CTX_new\00"
@sparrow__tls__ssl_ctx_new_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__ssl_ctx_new_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_new_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_new_s2657558939.name, ptr @sparrow__tls__ssl_ctx_new_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__tls__ssl_ctx_ctrl_s3675068306.name = linkonce_odr constant [13 x i8] c"SSL_CTX_ctrl\00"
@sparrow__tls__ssl_ctx_ctrl_s3675068306.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__ssl_ctx_ctrl_s3675068306(i64 %p0, i32 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_ctrl_s3675068306.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_ctrl_s3675068306.name, ptr @sparrow__tls__ssl_ctx_ctrl_s3675068306.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1, i64 %p2, i64 %p3)
  ret i64 %result
}

@sparrow__tls__ssl_ctx_free_s3976579171.name = linkonce_odr constant [13 x i8] c"SSL_CTX_free\00"
@sparrow__tls__ssl_ctx_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_ctx_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_free_s3976579171.name, ptr @sparrow__tls__ssl_ctx_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__tls__ssl_ctx_set_options_s3275052373.name = linkonce_odr constant [20 x i8] c"SSL_CTX_set_options\00"
@sparrow__tls__ssl_ctx_set_options_s3275052373.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__ssl_ctx_set_options_s3275052373(i64 %p0, i64 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_set_options_s3275052373.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_set_options_s3275052373.name, ptr @sparrow__tls__ssl_ctx_set_options_s3275052373.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1)
  ret i64 %result
}

@sparrow__tls__ssl_select_next_proto_s2587621538.name = linkonce_odr constant [22 x i8] c"SSL_select_next_proto\00"
@sparrow__tls__ssl_select_next_proto_s2587621538.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_select_next_proto_s2587621538(ptr %p0, ptr %p1, i64 %p2, i32 %p3, i64 %p4, i32 %p5) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_select_next_proto_s2587621538.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_select_next_proto_s2587621538.name, ptr @sparrow__tls__ssl_select_next_proto_s2587621538.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(ptr %p0, ptr %p1, i64 %p2, i32 %p3, i64 %p4, i32 %p5)
  ret i32 %result
}

@sparrow__tls__tls_server_method_s2588993603.name = linkonce_odr constant [18 x i8] c"TLS_server_method\00"
@sparrow__tls__tls_server_method_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__tls_server_method_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__tls_server_method_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__tls_server_method_s2588993603.name, ptr @sparrow__tls__tls_server_method_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__tls__ssl_ctx_check_private_key_s2296585664.name = linkonce_odr constant [26 x i8] c"SSL_CTX_check_private_key\00"
@sparrow__tls__ssl_ctx_check_private_key_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_ctx_check_private_key_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_check_private_key_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_check_private_key_s2296585664.name, ptr @sparrow__tls__ssl_ctx_check_private_key_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490.name = linkonce_odr constant [27 x i8] c"SSL_CTX_set_alpn_select_cb\00"
@sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490(i64 %p0, ptr %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490.name, ptr @sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0, ptr %p1, i64 %p2)
  ret void
}

@sparrow__tls__tls_client_method_s2588993603.name = linkonce_odr constant [18 x i8] c"TLS_client_method\00"
@sparrow__tls__tls_client_method_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__tls_client_method_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__tls_client_method_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__tls_client_method_s2588993603.name, ptr @sparrow__tls__tls_client_method_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__tls__ssl_ctx_set_verify_s3645654934.name = linkonce_odr constant [19 x i8] c"SSL_CTX_set_verify\00"
@sparrow__tls__ssl_ctx_set_verify_s3645654934.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_ctx_set_verify_s3645654934(i64 %p0, i32 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_set_verify_s3645654934.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_set_verify_s3645654934.name, ptr @sparrow__tls__ssl_ctx_set_verify_s3645654934.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0, i32 %p1, i64 %p2)
  ret void
}

@sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664.name = linkonce_odr constant [33 x i8] c"SSL_CTX_set_default_verify_paths\00"
@sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664.name, ptr @sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__tls__ssl_new_s2657558939.name = linkonce_odr constant [8 x i8] c"SSL_new\00"
@sparrow__tls__ssl_new_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__ssl_new_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_new_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_new_s2657558939.name, ptr @sparrow__tls__ssl_new_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__tls__ssl_set_fd_s2227016965.name = linkonce_odr constant [11 x i8] c"SSL_set_fd\00"
@sparrow__tls__ssl_set_fd_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_set_fd_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_set_fd_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_set_fd_s2227016965.name, ptr @sparrow__tls__ssl_set_fd_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__tls__ssl_free_s3976579171.name = linkonce_odr constant [9 x i8] c"SSL_free\00"
@sparrow__tls__ssl_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_free_s3976579171.name, ptr @sparrow__tls__ssl_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__tls__ssl_set_accept_state_s3976579171.name = linkonce_odr constant [21 x i8] c"SSL_set_accept_state\00"
@sparrow__tls__ssl_set_accept_state_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_set_accept_state_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_set_accept_state_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_set_accept_state_s3976579171.name, ptr @sparrow__tls__ssl_set_accept_state_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__tls__ssl_ctrl_s3675068306.name = linkonce_odr constant [9 x i8] c"SSL_ctrl\00"
@sparrow__tls__ssl_ctrl_s3675068306.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__tls__ssl_ctrl_s3675068306(i64 %p0, i32 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_ctrl_s3675068306.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_ctrl_s3675068306.name, ptr @sparrow__tls__ssl_ctrl_s3675068306.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1, i64 %p2, i64 %p3)
  ret i64 %result
}

@sparrow__tls__ssl_set_connect_state_s3976579171.name = linkonce_odr constant [22 x i8] c"SSL_set_connect_state\00"
@sparrow__tls__ssl_set_connect_state_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_set_connect_state_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_set_connect_state_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_set_connect_state_s3976579171.name, ptr @sparrow__tls__ssl_set_connect_state_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__tls__ssl_get_error_s2227016965.name = linkonce_odr constant [14 x i8] c"SSL_get_error\00"
@sparrow__tls__ssl_get_error_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_get_error_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_get_error_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_get_error_s2227016965.name, ptr @sparrow__tls__ssl_get_error_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__tls__ssl_do_handshake_s2296585664.name = linkonce_odr constant [17 x i8] c"SSL_do_handshake\00"
@sparrow__tls__ssl_do_handshake_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_do_handshake_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_do_handshake_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_do_handshake_s2296585664.name, ptr @sparrow__tls__ssl_do_handshake_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__tls__ssl_read_s4115845245.name = linkonce_odr constant [9 x i8] c"SSL_read\00"
@sparrow__tls__ssl_read_s4115845245.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_read_s4115845245(i64 %p0, i64 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_read_s4115845245.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_read_s4115845245.name, ptr @sparrow__tls__ssl_read_s4115845245.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__tls__ssl_pending_s2296585664.name = linkonce_odr constant [12 x i8] c"SSL_pending\00"
@sparrow__tls__ssl_pending_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_pending_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_pending_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_pending_s2296585664.name, ptr @sparrow__tls__ssl_pending_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__tls__ssl_write_s4115845245.name = linkonce_odr constant [10 x i8] c"SSL_write\00"
@sparrow__tls__ssl_write_s4115845245.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_write_s4115845245(i64 %p0, i64 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_write_s4115845245.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_write_s4115845245.name, ptr @sparrow__tls__ssl_write_s4115845245.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__tls__ssl_shutdown_s2296585664.name = linkonce_odr constant [13 x i8] c"SSL_shutdown\00"
@sparrow__tls__ssl_shutdown_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_shutdown_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_shutdown_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_shutdown_s2296585664.name, ptr @sparrow__tls__ssl_shutdown_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__tls__ssl_version_s2296585664.name = linkonce_odr constant [12 x i8] c"SSL_version\00"
@sparrow__tls__ssl_version_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__tls__ssl_version_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_version_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_version_s2296585664.name, ptr @sparrow__tls__ssl_version_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__tls__ssl_get0_alpn_selected_s3066842412.name = linkonce_odr constant [23 x i8] c"SSL_get0_alpn_selected\00"
@sparrow__tls__ssl_get0_alpn_selected_s3066842412.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__tls__ssl_get0_alpn_selected_s3066842412(i64 %p0, ptr nonnull dereferenceable(8) %p1, ptr nonnull dereferenceable(4) %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__tls__ssl_get0_alpn_selected_s3066842412.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__tls.dl, ptr @sparrow__tls__ssl_get0_alpn_selected_s3066842412.name, ptr @sparrow__tls__ssl_get0_alpn_selected_s3066842412.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0, ptr nonnull dereferenceable(8) %p1, ptr nonnull dereferenceable(4) %p2)
  ret void
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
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
; FUNCTION Is_Open
  ; [sparrow-tls.ads:126:4]
; ============================================================
define i8 @sparrow__tls__is_open_s3542379335(ptr nonnull readonly dereferenceable(213) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12059 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.ads:126:69]
  ; RETURN from Is_Open
  %t6 = getelementptr i8, ptr %this_s12059, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Is_Active
  ; [sparrow-tls.ads:127:4]
; ============================================================
define i8 @sparrow__tls__is_active_s2251480440(ptr nonnull readonly dereferenceable(212) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12060 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.ads:127:71]
  ; RETURN from Is_Active
  %t6 = getelementptr i8, ptr %this_s12060, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}

  ; [sparrow-tls.adb:11:4]
  ; CONST SSL_FILETYPE_PEM : i32
  ; [sparrow-tls.adb:12:4]
  ; CONST SSL_VERIFY_NONE : i32
  ; [sparrow-tls.adb:13:4]
  ; CONST SSL_VERIFY_PEER : i32
  ; [sparrow-tls.adb:14:4]
  ; CONST SSL_CTRL_MODE : i32
  ; [sparrow-tls.adb:15:4]
  ; CONST SSL_CTRL_SET_TLSEXT_HOSTNAME : i32
  ; [sparrow-tls.adb:16:4]
  ; CONST SSL_CTRL_SET_MIN_PROTO_VERSION : i32
  ; [sparrow-tls.adb:17:4]
  ; CONST SSL_MODE_PARTIAL_WRITE : i32
  ; [sparrow-tls.adb:18:4]
  ; CONST SSL_MODE_MOVING_WRITE_BUFFER : i32
  ; [sparrow-tls.adb:19:4]
  ; CONST SSL_OP_IGNORE_UNEXPECTED_EOF : i32
  ; [sparrow-tls.adb:20:4]
  ; CONST TLS1_2_VERSION : i32
  ; [sparrow-tls.adb:21:4]
  ; CONST TLS1_3_VERSION : i32
  ; [sparrow-tls.adb:22:4]
  ; CONST SSL_ERROR_WANT_READ : i32
  ; [sparrow-tls.adb:23:4]
  ; CONST SSL_ERROR_WANT_WRITE : i32
  ; [sparrow-tls.adb:24:4]
  ; CONST SSL_ERROR_ZERO_RETURN : i32

; ============================================================
; FUNCTION SSL_CTX_Use_Certificate_Chain_File
  ; [sparrow-tls.adb:42:4]
; ============================================================
define i32 @sparrow__tls__ssl_ctx_use_certificate_chain_file_s4254534340(i64 %p0, {ptr, ptr} %p1) {
entry:
  %context_s12117 = alloca i64
  %file_s12118 = alloca {ptr, ptr}
  %file_bytes_s12119 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  store i64 %p0, ptr %context_s12117
  store {ptr, ptr} %p1, ptr %file_s12118
  ; [sparrow-tls.adb:43:7]
  ; CONST File_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %file_s12118
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L8, label %L7, !prof !1  ; stack extent probe
L7:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L8
L8:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %file_bytes_s12119
  ; [sparrow-tls.adb:45:7]
  ; RETURN from SSL_CTX_Use_Certificate_Chain_File
  ; apply SSL_CTX_Use_Certificate_Chain_File_Raw (function)
  %t29 = load i64, ptr %context_s12117
  %t31 = load {ptr, ptr}, ptr %file_bytes_s12119
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = call i32 @sparrow__tls__ssl_ctx_use_certificate_chain_file_raw_s3520284716(i64 %t29, i64 %t30)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t33
}


; ============================================================
; FUNCTION SSL_CTX_Use_Private_Key_File
  ; [sparrow-tls.adb:49:4]
; ============================================================
define i32 @sparrow__tls__ssl_ctx_use_private_key_file_s3437762323(i64 %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %context_s12122 = alloca i64
  %file_s12123 = alloca {ptr, ptr}
  %kind_s12124 = alloca i32
  %file_bytes_s12125 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  store i64 %p0, ptr %context_s12122
  store {ptr, ptr} %p1, ptr %file_s12123
  store i32 %p2, ptr %kind_s12124
  ; [sparrow-tls.adb:50:7]
  ; CONST File_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %file_s12123
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L12
L12:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %file_bytes_s12125
  ; [sparrow-tls.adb:52:7]
  ; RETURN from SSL_CTX_Use_Private_Key_File
  ; apply SSL_CTX_Use_Private_Key_File_Raw (function)
  %t29 = load i64, ptr %context_s12122
  %t31 = load {ptr, ptr}, ptr %file_bytes_s12125
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = load i32, ptr %kind_s12124
  %t34 = call i32 @sparrow__tls__ssl_ctx_use_private_key_file_raw_s4115845245(i64 %t29, i64 %t30, i32 %t33)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t34
}


; ============================================================
; FUNCTION SSL_CTX_Load_Verify_Locations
  ; [sparrow-tls.adb:62:4]
; ============================================================
define i32 @sparrow__tls__ssl_ctx_load_verify_locations_s2533466702(i64 %p0, {ptr, ptr} %p1, i64 %p2) {
entry:
  %context_s12131 = alloca i64
  %file_s12132 = alloca {ptr, ptr}
  %path_s12133 = alloca i64
  %file_bytes_s12134 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L14, label %L13, !prof !1  ; stack extent probe
L13:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L14
L14:
  store i64 %p0, ptr %context_s12131
  store {ptr, ptr} %p1, ptr %file_s12132
  store i64 %p2, ptr %path_s12133
  ; [sparrow-tls.adb:63:7]
  ; CONST File_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %file_s12132
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L16, label %L15, !prof !1  ; stack extent probe
L15:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L16
L16:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %file_bytes_s12134
  ; [sparrow-tls.adb:65:7]
  ; RETURN from SSL_CTX_Load_Verify_Locations
  ; apply SSL_CTX_Load_Verify_Locations_Raw (function)
  %t29 = load i64, ptr %context_s12131
  %t31 = load {ptr, ptr}, ptr %file_bytes_s12134
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = load i64, ptr %path_s12133
  %t34 = call i32 @sparrow__tls__ssl_ctx_load_verify_locations_raw_s2395515636(i64 %t29, i64 %t30, i64 %t33)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t34
}


; ============================================================
; FUNCTION SSL_Set1_Host
  ; [sparrow-tls.adb:82:4]
; ============================================================
define i32 @sparrow__tls__ssl_set1_host_s4254534340(i64 %p0, {ptr, ptr} %p1) {
entry:
  %session_s12143 = alloca i64
  %name_s12144 = alloca {ptr, ptr}
  %name_bytes_s12145 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L18, label %L17, !prof !1  ; stack extent probe
L17:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L18
L18:
  store i64 %p0, ptr %session_s12143
  store {ptr, ptr} %p1, ptr %name_s12144
  ; [sparrow-tls.adb:83:7]
  ; CONST Name_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %name_s12144
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L20, label %L19, !prof !1  ; stack extent probe
L19:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L20
L20:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %name_bytes_s12145
  ; [sparrow-tls.adb:85:7]
  ; RETURN from SSL_Set1_Host
  ; apply SSL_Set1_Host_Raw (function)
  %t29 = load i64, ptr %session_s12143
  %t31 = load {ptr, ptr}, ptr %name_bytes_s12145
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = call i32 @sparrow__tls__ssl_set1_host_raw_s3520284716(i64 %t29, i64 %t30)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t33
}


; ============================================================
; FUNCTION Version_Number
  ; [sparrow-tls.adb:109:4]
; ============================================================
define i64 @sparrow__tls__version_number_s3095271573(i8 %p0) inlinehint {
entry:
  %version_s12157 = alloca i8
  store i8 %p0, ptr %version_s12157
  ; [sparrow-tls.adb:110:7]
  ; RETURN from Version_Number
  ; [sparrow-tls.adb:110:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %version_s12157, !range !7
  ; -- dispatch 2 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L24 [ i8 0, label %L25 i8 1, label %L26 ]
  ; -- CASE expression alternatives
L25:
  %t7 = sext i32 771 to i64
  br label %L27
L27:
  br label %L23
L26:
  %t9 = sext i32 772 to i64
  br label %L28
L28:
  br label %L23
L24:
  br label %L29
L29:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; case expression: no alternative covers the selecting expression
  unreachable
L23:
  %t11 = phi i64 [ %t7, %L27 ], [ %t9, %L28 ]
  ret i64 %t11
}


; ============================================================
; FUNCTION Usable
  ; [sparrow-tls.adb:113:4]
; ============================================================
define i8 @sparrow__tls__usable_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %file_s12159 = alloca {ptr, ptr}
  %t28 = alloca i8
  %symbol__component_s12258 = alloca ptr  ; the component this iteration names
  %t29 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %file_s12159
  ; [sparrow-tls.adb:114:32]
  ; RETURN from Usable
  %t6 = load {ptr, ptr}, ptr %file_s12159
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
  %t18 = add i32 0, 1
  %t19 = add i32 0, 4096
  %t20 = sext i32 %t18 to i64
  %t21 = sext i32 %t19 to i64
  %t22 = icmp sge i64 %t17, %t20
  %t23 = icmp sle i64 %t17, %t21
  %t24 = and i1 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check34
Landthen_check34:
  br i1 %t26, label %Landthen_right32, label %Landthen_done33
Landthen_right32:
  ; [sparrow-tls.adb:114:42]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t28
  ; [sparrow-tls.adb:114:42]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t30 = load {ptr, ptr}, ptr %file_s12159
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first.34 to i64
  %t38 = sext i32 %a1.last.36 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %Symbol.last = sub i64 %t42, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t42, 0
  br i1 %Symbol.none, label %L40, label %L37, !prof !5  ; -> loop.exit / loop.init
L37:
  store i64 0, ptr %t29
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L38
L38:
  %t47 = load i64, ptr %t29
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t47  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12258  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t50 = load ptr, ptr %symbol__component_s12258  ; renamed address
  %t49 = load i8, ptr %t50
  %t52 = icmp ne i8 %t49, 0
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L41, label %L42  ; the predicate decides / the domain goes on
L42:
  br label %L36
L41:
  br label %L39
L39:
  %t55 = icmp eq i64 %t47, %Symbol.last
  br i1 %t55, label %L40, label %L43  ; -> loop.exit / loop.inc
L43:
  %t56 = add nsw i64 %t47, 1
  store i64 %t56, ptr %t29
  br label %L38
L40:
  br label %L35
  ; -- the predicate decided the value before the domain ran out
L36:
  store i8 0, ptr %t28
  br label %L35
L35:
  %t57 = load i8, ptr %t28
  %t58 = icmp ne i8 %t57, 0
  br label %Landthen_merge44
Landthen_merge44:
  br label %Landthen_done33
Landthen_done33:
  %t59 = phi i1 [ false, %Landthen_check34 ], [ %t58, %Landthen_merge44 ]
  %t60 = zext i1 %t59 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t60
}


; ============================================================
; PROCEDURE Describe
  ; [sparrow-tls.adb:117:4]
; ============================================================
define void @sparrow__tls__describe_s3716037368({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(200) %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2) {
entry:
  %what_s12163 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %code_s12166 = alloca i64
  %detail_s12167 = alloca [160 x i8], align 4
  %t9 = alloca [200 x i8]  ; array aggregate
  %ss.mark.45 = alloca { ptr, i64, i64 }
  %text_s12168 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %what_s12163
  %into_s12164 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %length_s12165 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-tls.adb:118:7]
  ; CONST Code : i64
  %t7 = call i64 @sparrow__tls__err_get_error_s3075975147()
  ; bound check omitted: the operands confine the value to unsigned_long
  store i64 %t7, ptr %code_s12166
  ; [sparrow-tls.adb:119:7]
  ; VAR Detail : ptr
  call void @llvm.memset.p0.i64(ptr %detail_s12167, i8 0, i64 160, i1 false)  ; aggregate components 0 .. 159
  ; [sparrow-tls.adb:121:7]
  ; ASSIGN Into :=
  call void @llvm.memset.p0.i64(ptr %t9, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t12 = sext i32 1 to i64
  %t13 = sext i32 200 to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t20 = sext i32 1 to i64
  %t21 = sext i32 200 to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = icmp ne i64 %t25, %t17
  br i1 %t26, label %L47, label %L48, !prof !0
L47:
  br label %L49
L49:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; length check failed
  unreachable
L48:
  call void @llvm.memmove.p0.p0.i64(ptr %into_s12164, ptr %t9, i64 200, i1 false)  ; array assignment
  ; [sparrow-tls.adb:122:7]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i64, ptr %code_s12166
  %t30 = add i32 0, 0
  %t32 = zext i32 %t30 to i64
  %t31 = icmp ne i64 %t29, %t32
  %t33 = zext i1 %t31 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L51, label %L52  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L51:
  ; [sparrow-tls.adb:123:10]
  ; CALL ERR_Error_String_N
  ; apply ERR_Error_String_N (procedure)
  %t35 = load i64, ptr %code_s12166
  %t36 = ptrtoint ptr %detail_s12167 to i64  ; 'ADDRESS
  %t37 = add i64 0, 160  ; 'LENGTH (1)
  %t40 = icmp uge i64 %t37, 0
  %t41 = icmp sge i64 %t37, 0
  %t42 = and i1 %t41, %t40
  %t43 = icmp ule i64 %t37, 18446744073709551615
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L54, label %L53, !prof !1
L53:
  br label %L49  ; bound check
L54:
  call void @sparrow__tls__err_error_string_n_s2826131649(i64 %t35, i64 %t36, i64 %t37)
  br label %L50
L52:
  br label %L50
  ; -- END IF
L50:
  ; [sparrow-tls.adb:125:7]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  ; [sparrow-tls.adb:127:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.46 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.46, ptr %ss.mark.45
  ; [sparrow-tls.adb:128:10]
  ; CONST Text : {ptr, ptr}
  %t47 = load {ptr, ptr}, ptr %what_s12163
  ; [sparrow-tls.adb:128:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t48 = load i64, ptr %code_s12166
  %t49 = add i32 0, 0
  %t51 = zext i32 %t49 to i64
  %t50 = icmp eq i64 %t48, %t51
  %t52 = zext i1 %t50 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L56, label %L57  ; IF expression condition
L56:
  %t54 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  br label %L58
L58:
  br label %L55
L57:
  %t57 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr @.bnd2, 1
  ; apply From_C (function)
  %t60 = ptrtoint ptr %detail_s12167 to i64  ; 'ADDRESS
  %t61 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t60)
  %a.bounds = extractvalue {ptr, ptr} %fat.59, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.59, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %a.data.73 = extractvalue {ptr, ptr} %t61, 0
  %t74 = sext i32 %a1.first to i64
  %t75 = sext i32 %a1.last to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = sext i32 %a1.first.70 to i64
  %t81 = sext i32 %a1.last.72 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %t86 = add i64 %t79, %t85
  %t87 = icmp eq i64 %t79, 0
  %t88 = select i1 %t87, i32 %a1.first.70, i32 %a1.first  ; result low (null-left → right's low)
  %t89 = sext i32 %t88 to i64
  %t90 = add i64 %t89, %t86
  %t91 = sub i64 %t90, 1  ; low + total_len - 1
  %t92 = sext i32 %a1.last.72 to i64
  %t93 = select i1 %t87, i64 %t92, i64 %t91  ; result high (null-left → right's high)
  %t94 = icmp ne i64 %t86, 0
  %t96 = sext i32 2147483647 to i64
  %t97 = icmp sgt i64 %t93, %t96
  %t98 = and i1 %t97, %t94  ; upper-bound check (non-null result)
  br i1 %t98, label %L59, label %L60, !prof !0
L59:
  br label %L49  ; catenation result upper bound exceeds index subtype
L60:
  %a.block.bytes = add i64 %t86, 8  ; bounds and elements together
  %a.bounds.100 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.101 = getelementptr i8, ptr %a.bounds.100, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.101, ptr %a.data, i64 %t79, i1 false)
  %t102 = getelementptr i8, ptr %a.data.101, i64 %t79
  call void @llvm.memcpy.p0.p0.i64(ptr %t102, ptr %a.data.73, i64 %t85, i1 false)
  %t103 = trunc i64 %t93 to i32
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  store i32 %t88, ptr %a1.first.addr.104
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  store i32 %t103, ptr %a1.last.addr.105
  %fat.data.106 = insertvalue {ptr, ptr} undef, ptr %a.data.101, 0
  %fat.107 = insertvalue {ptr, ptr} %fat.data.106, ptr %a.bounds.100, 1
  br label %L61
L61:
  br label %L55
L55:
  %t108 = phi {ptr, ptr} [ %fat, %L58 ], [ %fat.107, %L61 ]
  %a.bounds.109 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %a.data.114 = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.115 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %a.data.120 = extractvalue {ptr, ptr} %t108, 0
  %t121 = sext i32 %a1.first.111 to i64
  %t122 = sext i32 %a1.last.113 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %t127 = sext i32 %a1.first.117 to i64
  %t128 = sext i32 %a1.last.119 to i64
  %t129 = sub i64 %t128, %t127
  %t130 = add i64 %t129, 1
  %t131 = icmp sgt i64 %t127, %t128
  %t132 = select i1 %t131, i64 0, i64 %t130
  %t133 = add i64 %t126, %t132
  %t134 = icmp eq i64 %t126, 0
  %t135 = select i1 %t134, i32 %a1.first.117, i32 %a1.first.111  ; result low (null-left → right's low)
  %t136 = sext i32 %t135 to i64
  %t137 = add i64 %t136, %t133
  %t138 = sub i64 %t137, 1  ; low + total_len - 1
  %t139 = sext i32 %a1.last.119 to i64
  %t140 = select i1 %t134, i64 %t139, i64 %t138  ; result high (null-left → right's high)
  %t141 = icmp ne i64 %t133, 0
  %t143 = sext i32 2147483647 to i64
  %t144 = icmp sgt i64 %t140, %t143
  %t145 = and i1 %t144, %t141  ; upper-bound check (non-null result)
  br i1 %t145, label %L62, label %L63, !prof !0
L62:
  br label %L49  ; catenation result upper bound exceeds index subtype
L63:
  %a.block.bytes.146 = add i64 %t133, 8  ; bounds and elements together
  %stack.now.147 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.148 = ptrtoint ptr %stack.now.147 to i64
  %frame.reaches = sub i64 %stack.now.addr.148, %a.block.bytes.146  ; where this frame reaches
  %stack.floor.150 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.151 = icmp ugt i64 %frame.reaches, %stack.floor.150
  br i1 %stack.fits.151, label %L65, label %L64, !prof !1  ; stack extent probe
L64:
  call void @__ada_stack_check(i64 %a.block.bytes.146)  ; storage exhaustion check
  br label %L65
L65:
  %t152 = alloca i8, i64 %a.block.bytes.146, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t152)
  %a.data.153 = getelementptr i8, ptr %t152, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.153, ptr %a.data.114, i64 %t126, i1 false)
  %t154 = getelementptr i8, ptr %a.data.153, i64 %t126
  call void @llvm.memcpy.p0.p0.i64(ptr %t154, ptr %a.data.120, i64 %t132, i1 false)
  %t155 = trunc i64 %t140 to i32
  %a1.first.addr.156 = getelementptr inbounds i32, ptr %t152, i32 0
  store i32 %t135, ptr %a1.first.addr.156
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %t152, i32 1
  store i32 %t155, ptr %a1.last.addr.157
  %fat.data.158 = insertvalue {ptr, ptr} undef, ptr %a.data.153, 0
  %fat.159 = insertvalue {ptr, ptr} %fat.data.158, ptr %t152, 1
  store {ptr, ptr} %fat.159, ptr %text_s12168  ; the object IS the result
  ; [sparrow-tls.adb:130:10]
  ; ASSIGN Length :=
  %t162 = load {ptr, ptr}, ptr %text_s12168
  %a.bounds.163 = extractvalue {ptr, ptr} %t162, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = add i64 0, 200  ; 'LENGTH (1)
  %t175 = trunc i64 %t173 to i32
  %t176 = trunc i64 %t174 to i32
  %t177 = icmp slt i32 %t175, %t176
  %t160 = select i1 %t177, i32 %t175, i32 %t176  ; 'MIN
  %t181 = icmp sge i32 %t160, 0
  %t182 = icmp sle i32 %t160, 2147483647
  %t183 = and i1 %t181, %t182
  br i1 %t183, label %L67, label %L66, !prof !1
L66:
  br label %L49  ; bound check
L67:
  store i32 %t160, ptr %length_s12165  ; assignment
  ; [sparrow-tls.adb:131:10]
  ; ASSIGN indexed/slice :=
  %t185 = add i32 0, 1
  %t186 = load i32, ptr %length_s12165, !range !8
  %t187 = sext i32 %t185 to i64
  %t188 = sext i32 %t186 to i64
  %t191 = icmp slt i64 %t187, 1
  %t192 = icmp sgt i64 %t187, 200
  %t193 = or i1 %t191, %t192
  %t194 = icmp slt i64 %t188, 1
  %t195 = or i1 %t193, %t194
  %t196 = icmp sgt i64 %t188, 200
  %t197 = or i1 %t195, %t196
  %t198 = icmp sle i64 %t187, %t188
  %t199 = and i1 %t197, %t198
  br i1 %t199, label %L68, label %L69, !prof !0
L68:
  br label %L49  ; slice bound outside array
L69:
  %t200 = sub i64 %t187, 1  ; slice start - array low
  %t201 = sext i64 %t187 to i128
  %t202 = sext i64 %t188 to i128
  %t203 = sub i128 %t202, %t201
  %t204 = add i128 %t203, 1
  %t205 = icmp sgt i128 %t201, %t202
  %t206 = select i1 %t205, i128 0, i128 %t204
  %t207 = trunc i128 %t206 to i64
  %t208 = load {ptr, ptr}, ptr %text_s12168
  %a.data.209 = extractvalue {ptr, ptr} %t208, 0
  %a.bounds.210 = extractvalue {ptr, ptr} %t208, 1
  %a1.first.addr.211 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.212 = load i32, ptr %a1.first.addr.211
  %a1.last.addr.213 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.214 = load i32, ptr %a1.last.addr.213
  %t216 = load {ptr, ptr}, ptr %text_s12168
  %a.bounds.217 = extractvalue {ptr, ptr} %t216, 1
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.217, i32 0
  %a1.first.219 = load i32, ptr %a1.first.addr.218
  %t221 = load {ptr, ptr}, ptr %text_s12168
  %a.bounds.222 = extractvalue {ptr, ptr} %t221, 1
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  %a1.first.224 = load i32, ptr %a1.first.addr.223
  %t225 = load i32, ptr %length_s12165, !range !8
  %t227 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.224, i32 %t225)
  %t228 = extractvalue {i32, i1} %t227, 0
  %t229 = extractvalue {i32, i1} %t227, 1
  br i1 %t229, label %L70, label %L71, !prof !0
L70:
  br label %L49  ; arithmetic overflow
L71:
  %t230 = add i32 0, 1
  %t232 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t228, i32 %t230)
  %t233 = extractvalue {i32, i1} %t232, 0
  %t234 = extractvalue {i32, i1} %t232, 1
  br i1 %t234, label %L72, label %L73, !prof !0
L72:
  br label %L49  ; arithmetic overflow
L73:
  %t235 = sext i32 %a1.first.219 to i64
  %t236 = sext i32 %t233 to i64
  %t237 = sext i32 %a1.first.212 to i64
  %t238 = sext i32 %a1.last.214 to i64
  %t239 = icmp slt i64 %t235, %t237
  %t240 = icmp sgt i64 %t235, %t238
  %t241 = or i1 %t239, %t240
  %t242 = icmp slt i64 %t236, %t237
  %t243 = or i1 %t241, %t242
  %t244 = icmp sgt i64 %t236, %t238
  %t245 = or i1 %t243, %t244
  %t246 = icmp sle i64 %t235, %t236
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L74, label %L75, !prof !0
L74:
  br label %L49  ; slice bound outside array
L75:
  %t248 = sub i64 %t235, %t237  ; slice start - array low
  %t249 = sext i64 %t235 to i128
  %t250 = sext i64 %t236 to i128
  %t251 = sub i128 %t250, %t249
  %t252 = add i128 %t251, 1
  %t253 = icmp sgt i128 %t249, %t250
  %t254 = select i1 %t253, i128 0, i128 %t252
  %t255 = trunc i128 %t254 to i64
  %t256 = icmp ne i64 %t255, %t207
  br i1 %t256, label %L76, label %L77, !prof !0
L76:
  br label %L49  ; length check failed
L77:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %into_s12164, i64 %t200  ; &A (component)
  %a.elt.addr.258 = getelementptr inbounds [1 x i8], ptr %a.data.209, i64 %t248  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.258, i64 %t207, i1 false)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.45
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.260 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.260)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION New_Context
  ; [sparrow-tls.adb:136:4]
; ============================================================
define i64 @sparrow__tls__new_context_s4216611851(ptr nonnull noalias nocapture dereferenceable(213) %p0, i64 %p1, i8 %p2) {
entry:
  %method_s12171 = alloca i64
  %minimum_s12172 = alloca i8
  %handle_s12173 = alloca i64
  %ignored_s12174 = alloca i64
  %options_s12175 = alloca i64
  %t22 = alloca i32  ; copy-in/copy-out temp
  %t50 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L79, label %L78, !prof !1  ; stack extent probe
L78:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L79
L79:
  %this_s12170 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %method_s12171
  store i8 %p2, ptr %minimum_s12172
  ; [sparrow-tls.adb:139:7]
  ; CONST Handle : i64
  ; apply SSL_CTX_New (function)
  %t5 = load i64, ptr %method_s12171
  %t6 = call i64 @sparrow__tls__ssl_ctx_new_s2657558939(i64 %t5)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t6, ptr %handle_s12173
  ; [sparrow-tls.adb:140:7]
  ; VAR Ignored : i64
  ; [sparrow-tls.adb:141:7]
  ; VAR Options : i64
  ; [sparrow-tls.adb:143:7]
  ; ASSIGN .Failure_Length :=
  %t8 = getelementptr i8, ptr %this_s12170, i64 209  ; field
  %t9 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t9, ptr %t8  ; assignment
  ; [sparrow-tls.adb:144:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i64, ptr %handle_s12173
  %t12 = icmp eq i64 %t10, 0
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L81, label %L82  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L81:
  ; [sparrow-tls.adb:145:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t15 = getelementptr [27 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %t19 = getelementptr i8, ptr %this_s12170, i64 9  ; field
  %t21 = getelementptr i8, ptr %this_s12170, i64 209  ; field
  %t23 = load i32, ptr %t21
  store i32 %t23, ptr %t22  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat, ptr %t19, ptr %t22)
  %t24 = load i32, ptr %t22  ; copy-out
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 200
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L84, label %L83, !prof !1
L83:
  br label %L85
L85:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; bound check
  unreachable
L84:
  store i32 %t24, ptr %t21  ; OUT param copy-back
  ; [sparrow-tls.adb:146:10]
  ; RETURN from New_Context
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 0
L82:
  br label %L80
  ; -- END IF
L80:
  ; [sparrow-tls.adb:149:7]
  ; IF statement
  ; -- evaluate condition
  ; apply SSL_CTX_Ctrl (function)
  %t32 = load i64, ptr %handle_s12173
  ; apply Version_Number (function)
  %t34 = load i8, ptr %minimum_s12172, !range !7
  %t35 = call i64 @sparrow__tls__version_number_s3095271573(i8 %t34)
  %t37 = call i64 @sparrow__tls__ssl_ctx_ctrl_s3675068306(i64 %t32, i32 123, i64 %t35, i64 0)
  %t38 = add i32 0, 1
  %t40 = sext i32 %t38 to i64
  %t39 = icmp ne i64 %t37, %t40
  %t41 = zext i1 %t39 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L87, label %L88  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L87:
  ; [sparrow-tls.adb:151:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t43 = getelementptr [34 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.44 = insertvalue {ptr, ptr} undef, ptr %t43, 0
  %fat.45 = insertvalue {ptr, ptr} %fat.data.44, ptr @.bnd4, 1
  %t47 = getelementptr i8, ptr %this_s12170, i64 9  ; field
  %t49 = getelementptr i8, ptr %this_s12170, i64 209  ; field
  %t51 = load i32, ptr %t49
  store i32 %t51, ptr %t50  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.45, ptr %t47, ptr %t50)
  %t52 = load i32, ptr %t50  ; copy-out
  %t55 = icmp sge i32 %t52, 0
  %t56 = icmp sle i32 %t52, 200
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L90, label %L89, !prof !1
L89:
  br label %L85  ; bound check
L90:
  store i32 %t52, ptr %t49  ; OUT param copy-back
  ; [sparrow-tls.adb:152:10]
  ; CALL SSL_CTX_Free
  ; apply SSL_CTX_Free (procedure)
  %t58 = load i64, ptr %handle_s12173
  call void @sparrow__tls__ssl_ctx_free_s3976579171(i64 %t58)
  ; [sparrow-tls.adb:153:10]
  ; RETURN from New_Context
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 0
L88:
  br label %L86
  ; -- END IF
L86:
  ; [sparrow-tls.adb:156:7]
  ; ASSIGN Ignored :=
  ; apply SSL_CTX_Ctrl (function)
  %t60 = load i64, ptr %handle_s12173
  %t62 = add i32 0, 3
  %t63 = sext i32 %t62 to i64
  %t65 = call i64 @sparrow__tls__ssl_ctx_ctrl_s3675068306(i64 %t60, i32 33, i64 %t63, i64 0)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t65, ptr %ignored_s12174  ; assignment
  ; [sparrow-tls.adb:160:7]
  ; ASSIGN Options :=
  ; apply SSL_CTX_Set_Options (function)
  %t67 = load i64, ptr %handle_s12173
  %t71 = zext i32 128 to i64
  %t72 = icmp uge i64 %t71, 0
  %t73 = icmp sge i32 128, 0
  %t74 = and i1 %t73, %t72
  %t75 = icmp ule i64 %t71, 18446744073709551615
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L92, label %L91, !prof !1
L91:
  br label %L85  ; bound check
L92:
  %t77 = sext i32 128 to i64
  %t78 = call i64 @sparrow__tls__ssl_ctx_set_options_s3275052373(i64 %t67, i64 %t77)
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t78, ptr %options_s12175  ; assignment
  ; [sparrow-tls.adb:161:7]
  ; RETURN from New_Context
  %t80 = load i64, ptr %handle_s12173
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 %t80
}

  ; [sparrow-tls.adb:169:4]
  ; CONST Server_Protocols : {ptr, ptr}
@sparrow__tls__server_protocols.data = linkonce_odr global [12 x i8] zeroinitializer
@sparrow__tls__server_protocols.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 12 }
@sparrow__tls__server_protocols = linkonce_odr constant {ptr, ptr} { ptr @sparrow__tls__server_protocols.data, ptr @sparrow__tls__server_protocols.bounds }
  ; [sparrow-tls.adb:172:4]
  ; CONST SSL_TLSEXT_ERR_OK : i32
  ; [sparrow-tls.adb:173:4]
  ; CONST SSL_TLSEXT_ERR_NOACK : i32
  ; [sparrow-tls.adb:174:4]
  ; CONST OPENSSL_NPN_NEGOTIATED : i32

; ============================================================
; FUNCTION Select_Protocol
  ; [sparrow-tls.adb:210:4]
; ============================================================
define i32 @sparrow__tls__select_protocol_s4245862539(i64 %p0, ptr %p1, ptr %p2, i64 %p3, i32 %p4, i64 %p5) {
entry:
  %session_s12185 = alloca i64
  %chosen_s12186 = alloca ptr
  %chosen_length_s12187 = alloca ptr
  %offered_s12188 = alloca i64
  %offered_length_s12189 = alloca i32
  %argument_s12190 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L94, label %L93, !prof !1  ; stack extent probe
L93:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L94
L94:
  store i64 %p0, ptr %session_s12185
  store ptr %p1, ptr %chosen_s12186
  store ptr %p2, ptr %chosen_length_s12187
  store i64 %p3, ptr %offered_s12188
  store i32 %p4, ptr %offered_length_s12189
  store i64 %p5, ptr %argument_s12190
  ; [sparrow-tls.adb:219:7]
  ; IF statement
  ; -- evaluate condition
  ; apply SSL_Select_Next_Proto (function)
  %t5 = load ptr, ptr %chosen_s12186
  %t6 = load ptr, ptr %chosen_length_s12187
  %t8 = load {ptr, ptr}, ptr @sparrow__tls__server_protocols
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %t7 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t11 = load {ptr, ptr}, ptr @sparrow__tls__server_protocols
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
  %t25 = zext i32 0 to i64
  %t26 = zext i32 4294967295 to i64
  %t27 = icmp uge i64 %t22, %t25
  %t28 = icmp sge i64 %t22, 0
  %t29 = and i1 %t28, %t27
  %t30 = icmp ule i64 %t22, %t26
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L97, label %L96, !prof !1
L96:
  br label %L98
L98:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; bound check
  unreachable
L97:
  %t33 = trunc i64 %t22 to i32
  %t34 = load i64, ptr %offered_s12188
  %t35 = load i32, ptr %offered_length_s12189
  %t36 = call i32 @sparrow__tls__ssl_select_next_proto_s2587621538(ptr %t5, ptr %t6, i64 %t7, i32 %t33, i64 %t34, i32 %t35)
  %t38 = icmp eq i32 %t36, 1
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L99, label %L100  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L99:
  ; [sparrow-tls.adb:222:10]
  ; RETURN from Select_Protocol
  ; bound check omitted: the operands confine the value to int
  ret i32 0
L100:
  br label %L95
  ; -- END IF
L95:
  ; [sparrow-tls.adb:224:7]
  ; RETURN from Select_Protocol
  ; bound check omitted: the operands confine the value to int
  ret i32 3
}


; ============================================================
; PROCEDURE Open_Server
  ; [sparrow-tls.adb:227:4]
; ============================================================
define void @sparrow__tls__open_server_s4140012450(ptr nonnull noalias nocapture dereferenceable(213) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i8 %p3, i8 %p4) {
entry:
  %certificate_file_s12192 = alloca {ptr, ptr}
  %key_file_s12193 = alloca {ptr, ptr}
  %minimum_version_s12194 = alloca i8
  %offer_http_2_s12195 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %handle_s12196 = alloca i64
  %t29 = alloca i32  ; copy-in/copy-out temp
  %t112 = alloca i32  ; copy-in/copy-out temp
  %t183 = alloca i32  ; copy-in/copy-out temp
  %t204 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L102, label %L101, !prof !1  ; stack extent probe
L101:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L102
L102:
  %this_s12191 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %certificate_file_s12192
  store {ptr, ptr} %p2, ptr %key_file_s12193
  store i8 %p3, ptr %minimum_version_s12194
  store i8 %p4, ptr %offer_http_2_s12195
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-tls.adb:234:7]
  ; VAR Handle : i64
  ; [sparrow-tls.adb:236:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Usable (function)
  %t7 = load {ptr, ptr}, ptr %certificate_file_s12192
  %t8 = call i8 @sparrow__tls__usable_s3862502820({ptr, ptr} %t7)
  %t10 = icmp ne i8 %t8, 0
  %t11 = xor i1 %t10, 1
  %t9 = zext i1 %t11 to i8
  %t12 = icmp ne i8 %t9, 0
  br label %Lorelse_check106
Lorelse_check106:
  br i1 %t12, label %Lorelse_done105, label %Lorelse_right104
Lorelse_right104:
  ; apply Usable (function)
  %t13 = load {ptr, ptr}, ptr %key_file_s12193
  %t14 = call i8 @sparrow__tls__usable_s3862502820({ptr, ptr} %t13)
  %t16 = icmp ne i8 %t14, 0
  %t17 = xor i1 %t16, 1
  %t15 = zext i1 %t17 to i8
  %t18 = icmp ne i8 %t15, 0
  br label %Lorelse_merge107
Lorelse_merge107:
  br label %Lorelse_done105
Lorelse_done105:
  %t19 = phi i1 [ true, %Lorelse_check106 ], [ %t18, %Lorelse_merge107 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L108, label %L109  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L108:
  ; [sparrow-tls.adb:237:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t22 = getelementptr [49 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  %t26 = getelementptr i8, ptr %this_s12191, i64 9  ; field
  %t28 = getelementptr i8, ptr %this_s12191, i64 209  ; field
  %t30 = load i32, ptr %t28
  store i32 %t30, ptr %t29  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat, ptr %t26, ptr %t29)
  %t31 = load i32, ptr %t29  ; copy-out
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 200
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L111, label %L110, !prof !1
L110:
  br label %L112
L112:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; bound check
  unreachable
L111:
  store i32 %t31, ptr %t28  ; OUT param copy-back
  ; [sparrow-tls.adb:238:10]
  ; RETURN from Open_Server
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L109:
  br label %L103
  ; -- END IF
L103:
  ; [sparrow-tls.adb:241:7]
  ; ASSIGN Handle :=
  ; apply New_Context (function)
  %t40 = call i64 @sparrow__tls__tls_server_method_s2588993603()
  %t41 = load i8, ptr %minimum_version_s12194, !range !7
  %t42 = call i64 @sparrow__tls__new_context_s4216611851(ptr %this_s12191, i64 %t40, i8 %t41)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t42, ptr %handle_s12196  ; assignment
  ; [sparrow-tls.adb:242:7]
  ; IF statement
  ; -- evaluate condition
  %t44 = load i64, ptr %handle_s12196
  %t46 = icmp eq i64 %t44, 0
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L114, label %L115  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L114:
  ; [sparrow-tls.adb:243:10]
  ; RETURN from Open_Server
  %ss.mark.held.49 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.49)  ; leaving every secondary stack master
  ret void
L115:
  br label %L113
  ; -- END IF
L113:
  ; [sparrow-tls.adb:246:7]
  ; IF statement
  ; -- evaluate condition
  ; apply SSL_CTX_Use_Certificate_Chain_File (function)
  %t50 = load i64, ptr %handle_s12196
  ; apply To_C (function)
  %t51 = load {ptr, ptr}, ptr %certificate_file_s12192
  %t52 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t51)
  %t53 = call i32 @sparrow__tls__ssl_ctx_use_certificate_chain_file_s4254534340(i64 %t50, {ptr, ptr} %t52)
  %t54 = add i32 0, 1
  %t55 = icmp ne i32 %t53, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L117, label %L118  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L117:
  ; [sparrow-tls.adb:247:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t58 = getelementptr [28 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr @.bnd6, 1
  %t61 = load {ptr, ptr}, ptr %certificate_file_s12192
  %a.bounds = extractvalue {ptr, ptr} %fat.60, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.60, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %a.data.73 = extractvalue {ptr, ptr} %t61, 0
  %t74 = sext i32 %a1.first to i64
  %t75 = sext i32 %a1.last to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = sext i32 %a1.first.70 to i64
  %t81 = sext i32 %a1.last.72 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %t86 = add i64 %t79, %t85
  %t87 = icmp eq i64 %t79, 0
  %t88 = select i1 %t87, i32 %a1.first.70, i32 %a1.first  ; result low (null-left → right's low)
  %t89 = sext i32 %t88 to i64
  %t90 = add i64 %t89, %t86
  %t91 = sub i64 %t90, 1  ; low + total_len - 1
  %t92 = sext i32 %a1.last.72 to i64
  %t93 = select i1 %t87, i64 %t92, i64 %t91  ; result high (null-left → right's high)
  %t94 = icmp ne i64 %t86, 0
  %t96 = sext i32 2147483647 to i64
  %t97 = icmp sgt i64 %t93, %t96
  %t98 = and i1 %t97, %t94  ; upper-bound check (non-null result)
  br i1 %t98, label %L119, label %L120, !prof !0
L119:
  br label %L112  ; catenation result upper bound exceeds index subtype
L120:
  %a.block.bytes = add i64 %t86, 8  ; bounds and elements together
  %a.bounds.100 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.101 = getelementptr i8, ptr %a.bounds.100, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.101, ptr %a.data, i64 %t79, i1 false)
  %t102 = getelementptr i8, ptr %a.data.101, i64 %t79
  call void @llvm.memcpy.p0.p0.i64(ptr %t102, ptr %a.data.73, i64 %t85, i1 false)
  %t103 = trunc i64 %t93 to i32
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  store i32 %t88, ptr %a1.first.addr.104
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  store i32 %t103, ptr %a1.last.addr.105
  %fat.data.106 = insertvalue {ptr, ptr} undef, ptr %a.data.101, 0
  %fat.107 = insertvalue {ptr, ptr} %fat.data.106, ptr %a.bounds.100, 1
  %t109 = getelementptr i8, ptr %this_s12191, i64 9  ; field
  %t111 = getelementptr i8, ptr %this_s12191, i64 209  ; field
  %t113 = load i32, ptr %t111
  store i32 %t113, ptr %t112  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.107, ptr %t109, ptr %t112)
  %t114 = load i32, ptr %t112  ; copy-out
  %t117 = icmp sge i32 %t114, 0
  %t118 = icmp sle i32 %t114, 200
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L122, label %L121, !prof !1
L121:
  br label %L112  ; bound check
L122:
  store i32 %t114, ptr %t111  ; OUT param copy-back
  br label %L116

  ; -- ELSIF #1
  ; [sparrow-tls.adb:248:7]
L118:
  ; apply SSL_CTX_Use_Private_Key_File (function)
  %t120 = load i64, ptr %handle_s12196
  ; apply To_C (function)
  %t121 = load {ptr, ptr}, ptr %key_file_s12193
  %t122 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t121)
  %t124 = call i32 @sparrow__tls__ssl_ctx_use_private_key_file_s3437762323(i64 %t120, {ptr, ptr} %t122, i32 1)
  %t125 = add i32 0, 1
  %t126 = icmp ne i32 %t124, %t125
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br i1 %t128, label %L123, label %L124  ; ELSIF cond
L123:
  ; [sparrow-tls.adb:249:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t129 = getelementptr [28 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr @.bnd7, 1
  %t132 = load {ptr, ptr}, ptr %key_file_s12193
  %a.bounds.133 = extractvalue {ptr, ptr} %fat.131, 1
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.133, i32 0
  %a1.first.135 = load i32, ptr %a1.first.addr.134
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.133, i32 1
  %a1.last.137 = load i32, ptr %a1.last.addr.136
  %a.data.138 = extractvalue {ptr, ptr} %fat.131, 0
  %a.bounds.139 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %a.data.144 = extractvalue {ptr, ptr} %t132, 0
  %t145 = sext i32 %a1.first.135 to i64
  %t146 = sext i32 %a1.last.137 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t151 = sext i32 %a1.first.141 to i64
  %t152 = sext i32 %a1.last.143 to i64
  %t153 = sub i64 %t152, %t151
  %t154 = add i64 %t153, 1
  %t155 = icmp sgt i64 %t151, %t152
  %t156 = select i1 %t155, i64 0, i64 %t154
  %t157 = add i64 %t150, %t156
  %t158 = icmp eq i64 %t150, 0
  %t159 = select i1 %t158, i32 %a1.first.141, i32 %a1.first.135  ; result low (null-left → right's low)
  %t160 = sext i32 %t159 to i64
  %t161 = add i64 %t160, %t157
  %t162 = sub i64 %t161, 1  ; low + total_len - 1
  %t163 = sext i32 %a1.last.143 to i64
  %t164 = select i1 %t158, i64 %t163, i64 %t162  ; result high (null-left → right's high)
  %t165 = icmp ne i64 %t157, 0
  %t167 = sext i32 2147483647 to i64
  %t168 = icmp sgt i64 %t164, %t167
  %t169 = and i1 %t168, %t165  ; upper-bound check (non-null result)
  br i1 %t169, label %L125, label %L126, !prof !0
L125:
  br label %L112  ; catenation result upper bound exceeds index subtype
L126:
  %a.block.bytes.170 = add i64 %t157, 8  ; bounds and elements together
  %a.bounds.171 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.170)
  %a.data.172 = getelementptr i8, ptr %a.bounds.171, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.172, ptr %a.data.138, i64 %t150, i1 false)
  %t173 = getelementptr i8, ptr %a.data.172, i64 %t150
  call void @llvm.memcpy.p0.p0.i64(ptr %t173, ptr %a.data.144, i64 %t156, i1 false)
  %t174 = trunc i64 %t164 to i32
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.171, i32 0
  store i32 %t159, ptr %a1.first.addr.175
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  store i32 %t174, ptr %a1.last.addr.176
  %fat.data.177 = insertvalue {ptr, ptr} undef, ptr %a.data.172, 0
  %fat.178 = insertvalue {ptr, ptr} %fat.data.177, ptr %a.bounds.171, 1
  %t180 = getelementptr i8, ptr %this_s12191, i64 9  ; field
  %t182 = getelementptr i8, ptr %this_s12191, i64 209  ; field
  %t184 = load i32, ptr %t182
  store i32 %t184, ptr %t183  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.178, ptr %t180, ptr %t183)
  %t185 = load i32, ptr %t183  ; copy-out
  %t188 = icmp sge i32 %t185, 0
  %t189 = icmp sle i32 %t185, 200
  %t190 = and i1 %t188, %t189
  br i1 %t190, label %L128, label %L127, !prof !1
L127:
  br label %L112  ; bound check
L128:
  store i32 %t185, ptr %t182  ; OUT param copy-back
  br label %L116

  ; -- ELSIF #2
  ; [sparrow-tls.adb:250:7]
L124:
  ; apply SSL_CTX_Check_Private_Key (function)
  %t191 = load i64, ptr %handle_s12196
  %t192 = call i32 @sparrow__tls__ssl_ctx_check_private_key_s2296585664(i64 %t191)
  %t193 = add i32 0, 1
  %t194 = icmp ne i32 %t192, %t193
  %t195 = zext i1 %t194 to i8
  %t196 = icmp ne i8 %t195, 0
  br i1 %t196, label %L129, label %L130  ; ELSIF cond
L129:
  ; [sparrow-tls.adb:251:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t197 = getelementptr [46 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.198 = insertvalue {ptr, ptr} undef, ptr %t197, 0
  %fat.199 = insertvalue {ptr, ptr} %fat.data.198, ptr @.bnd8, 1
  %t201 = getelementptr i8, ptr %this_s12191, i64 9  ; field
  %t203 = getelementptr i8, ptr %this_s12191, i64 209  ; field
  %t205 = load i32, ptr %t203
  store i32 %t205, ptr %t204  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.199, ptr %t201, ptr %t204)
  %t206 = load i32, ptr %t204  ; copy-out
  %t209 = icmp sge i32 %t206, 0
  %t210 = icmp sle i32 %t206, 200
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L132, label %L131, !prof !1
L131:
  br label %L112  ; bound check
L132:
  store i32 %t206, ptr %t203  ; OUT param copy-back
  br label %L116
L130:
  ; -- ELSE branch
  ; [sparrow-tls.adb:253:10]
  ; IF statement
  ; -- evaluate condition
  %t212 = load i8, ptr %offer_http_2_s12195, !range !7
  %t213 = icmp ne i8 %t212, 0
  br i1 %t213, label %L134, label %L135  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L134:
  ; [sparrow-tls.adb:254:13]
  ; CALL SSL_CTX_Set_Alpn_Select_Cb
  ; apply SSL_CTX_Set_Alpn_Select_Cb (procedure)
  %t214 = load i64, ptr %handle_s12196
  %t215 = getelementptr i8, ptr @sparrow__tls__select_protocol_s4245862539, i64 0  ; 'Access
  call void @sparrow__tls__ssl_ctx_set_alpn_select_cb_s4199213490(i64 %t214, ptr %t215, i64 0)
  br label %L133
L135:
  br label %L133
  ; -- END IF
L133:
  ; [sparrow-tls.adb:256:10]
  ; ASSIGN .Handle :=
  %t218 = getelementptr i8, ptr %this_s12191, i64 0  ; field
  %t219 = load i64, ptr %handle_s12196
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t219, ptr %t218  ; assignment
  ; [sparrow-tls.adb:257:10]
  ; RETURN from Open_Server
  %ss.mark.held.220 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.220)  ; leaving every secondary stack master
  ret void
  ; -- END IF
L116:
  ; [sparrow-tls.adb:260:7]
  ; CALL SSL_CTX_Free
  ; apply SSL_CTX_Free (procedure)
  %t221 = load i64, ptr %handle_s12196
  call void @sparrow__tls__ssl_ctx_free_s3976579171(i64 %t221)
  %ss.mark.held.222 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.222)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Open_Client
  ; [sparrow-tls.adb:267:4]
; ============================================================
define void @sparrow__tls__open_client_s2706797692(ptr nonnull noalias nocapture dereferenceable(213) %p0, i8 %p1, {ptr, ptr} %p2, i8 %p3) {
entry:
  %verify_s12198 = alloca i8
  %trust_file_s12199 = alloca {ptr, ptr}
  %minimum_version_s12200 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %handle_s12201 = alloca i64
  %loaded_s12202 = alloca i8, align 4
  %t41 = alloca i32  ; copy-in/copy-out temp
  %t118 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L137, label %L136, !prof !1  ; stack extent probe
L136:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L137
L137:
  %this_s12197 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %verify_s12198
  store {ptr, ptr} %p2, ptr %trust_file_s12199
  store i8 %p3, ptr %minimum_version_s12200
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-tls.adb:273:7]
  ; VAR Handle : i64
  ; [sparrow-tls.adb:274:7]
  ; VAR Loaded : i8
  ; [sparrow-tls.adb:276:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load {ptr, ptr}, ptr %trust_file_s12199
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
  %t20 = add i32 0, 0
  %t22 = sext i32 %t20 to i64
  %t21 = icmp sgt i64 %t19, %t22
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Landthen_check141
Landthen_check141:
  br i1 %t24, label %Landthen_right139, label %Landthen_done140
Landthen_right139:
  ; apply Usable (function)
  %t25 = load {ptr, ptr}, ptr %trust_file_s12199
  %t26 = call i8 @sparrow__tls__usable_s3862502820({ptr, ptr} %t25)
  %t28 = icmp ne i8 %t26, 0
  %t29 = xor i1 %t28, 1
  %t27 = zext i1 %t29 to i8
  %t30 = icmp ne i8 %t27, 0
  br label %Landthen_merge142
Landthen_merge142:
  br label %Landthen_done140
Landthen_done140:
  %t31 = phi i1 [ false, %Landthen_check141 ], [ %t30, %Landthen_merge142 ]
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-tls.adb:277:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t34 = getelementptr [33 x i8], ptr @.str9, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t34, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
  %t38 = getelementptr i8, ptr %this_s12197, i64 9  ; field
  %t40 = getelementptr i8, ptr %this_s12197, i64 209  ; field
  %t42 = load i32, ptr %t40
  store i32 %t42, ptr %t41  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat, ptr %t38, ptr %t41)
  %t43 = load i32, ptr %t41  ; copy-out
  %t46 = icmp sge i32 %t43, 0
  %t47 = icmp sle i32 %t43, 200
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L146, label %L145, !prof !1
L145:
  br label %L147
L147:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; bound check
  unreachable
L146:
  store i32 %t43, ptr %t40  ; OUT param copy-back
  ; [sparrow-tls.adb:278:10]
  ; RETURN from Open_Client
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L144:
  br label %L138
  ; -- END IF
L138:
  ; [sparrow-tls.adb:281:7]
  ; ASSIGN Handle :=
  ; apply New_Context (function)
  %t52 = call i64 @sparrow__tls__tls_client_method_s2588993603()
  %t53 = load i8, ptr %minimum_version_s12200, !range !7
  %t54 = call i64 @sparrow__tls__new_context_s4216611851(ptr %this_s12197, i64 %t52, i8 %t53)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t54, ptr %handle_s12201  ; assignment
  ; [sparrow-tls.adb:282:7]
  ; IF statement
  ; -- evaluate condition
  %t56 = load i64, ptr %handle_s12201
  %t58 = icmp eq i64 %t56, 0
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L149, label %L150  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L149:
  ; [sparrow-tls.adb:283:10]
  ; RETURN from Open_Client
  %ss.mark.held.61 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.61)  ; leaving every secondary stack master
  ret void
L150:
  br label %L148
  ; -- END IF
L148:
  ; [sparrow-tls.adb:286:7]
  ; IF statement
  ; -- evaluate condition
  %t62 = load i8, ptr %verify_s12198, !range !9
  %t64 = icmp eq i8 %t62, 2
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L152, label %L153  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L152:
  ; [sparrow-tls.adb:287:10]
  ; CALL SSL_CTX_Set_Verify
  ; apply SSL_CTX_Set_Verify (procedure)
  %t67 = load i64, ptr %handle_s12201
  call void @sparrow__tls__ssl_ctx_set_verify_s3645654934(i64 %t67, i32 0, i64 0)
  br label %L151
L153:
  ; -- ELSE branch
  ; [sparrow-tls.adb:289:10]
  ; CALL SSL_CTX_Set_Verify
  ; apply SSL_CTX_Set_Verify (procedure)
  %t70 = load i64, ptr %handle_s12201
  call void @sparrow__tls__ssl_ctx_set_verify_s3645654934(i64 %t70, i32 1, i64 0)
  ; [sparrow-tls.adb:290:10]
  ; ASSIGN Loaded :=
  ; [sparrow-tls.adb:290:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t74 = load {ptr, ptr}, ptr %trust_file_s12199
  %a.bounds.75 = extractvalue {ptr, ptr} %t74, 1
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
  %t86 = add i32 0, 0
  %t88 = sext i32 %t86 to i64
  %t87 = icmp eq i64 %t85, %t88
  %t89 = zext i1 %t87 to i8
  %t90 = icmp ne i8 %t89, 0
  br i1 %t90, label %L155, label %L156  ; IF expression condition
L155:
  ; apply SSL_CTX_Set_Default_Verify_Paths (function)
  %t91 = load i64, ptr %handle_s12201
  %t92 = call i32 @sparrow__tls__ssl_ctx_set_default_verify_paths_s2296585664(i64 %t91)
  %t93 = add i32 0, 1
  %t94 = icmp eq i32 %t92, %t93
  %t95 = zext i1 %t94 to i8
  br label %L157
L157:
  br label %L154
L156:
  ; apply SSL_CTX_Load_Verify_Locations (function)
  %t96 = load i64, ptr %handle_s12201
  ; apply To_C (function)
  %t97 = load {ptr, ptr}, ptr %trust_file_s12199
  %t98 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t97)
  %t100 = call i32 @sparrow__tls__ssl_ctx_load_verify_locations_s2533466702(i64 %t96, {ptr, ptr} %t98, i64 0)
  %t101 = add i32 0, 1
  %t102 = icmp eq i32 %t100, %t101
  %t103 = zext i1 %t102 to i8
  br label %L158
L158:
  br label %L154
L154:
  %t104 = phi i8 [ %t95, %L157 ], [ %t103, %L158 ]
  store i8 %t104, ptr %loaded_s12202  ; assignment
  ; [sparrow-tls.adb:293:10]
  ; IF statement
  ; -- evaluate condition
  %t106 = load i8, ptr %loaded_s12202, !range !7
  %t108 = icmp ne i8 %t106, 0
  %t109 = xor i1 %t108, 1
  %t107 = zext i1 %t109 to i8
  %t110 = icmp ne i8 %t107, 0
  br i1 %t110, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-tls.adb:294:13]
  ; CALL Describe
  ; apply Describe (procedure)
  %t111 = getelementptr [29 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd10, 1
  %t115 = getelementptr i8, ptr %this_s12197, i64 9  ; field
  %t117 = getelementptr i8, ptr %this_s12197, i64 209  ; field
  %t119 = load i32, ptr %t117
  store i32 %t119, ptr %t118  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.113, ptr %t115, ptr %t118)
  %t120 = load i32, ptr %t118  ; copy-out
  %t123 = icmp sge i32 %t120, 0
  %t124 = icmp sle i32 %t120, 200
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L163, label %L162, !prof !1
L162:
  br label %L147  ; bound check
L163:
  store i32 %t120, ptr %t117  ; OUT param copy-back
  ; [sparrow-tls.adb:295:13]
  ; CALL SSL_CTX_Free
  ; apply SSL_CTX_Free (procedure)
  %t126 = load i64, ptr %handle_s12201
  call void @sparrow__tls__ssl_ctx_free_s3976579171(i64 %t126)
  ; [sparrow-tls.adb:296:13]
  ; RETURN from Open_Client
  %ss.mark.held.127 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.127)  ; leaving every secondary stack master
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  br label %L151
  ; -- END IF
L151:
  ; [sparrow-tls.adb:300:7]
  ; ASSIGN .Verify :=
  %t129 = getelementptr i8, ptr %this_s12197, i64 8  ; field
  %t130 = load i8, ptr %verify_s12198, !range !9
  ; bound check omitted: the operands confine the value to Verification
  store i8 %t130, ptr %t129  ; assignment
  ; [sparrow-tls.adb:301:7]
  ; ASSIGN .Handle :=
  %t132 = getelementptr i8, ptr %this_s12197, i64 0  ; field
  %t133 = load i64, ptr %handle_s12201
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t133, ptr %t132  ; assignment
  %ss.mark.held.134 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.134)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-tls.adb:308:4]
; ============================================================
define void @sparrow__tls__close_s4137191494(ptr nonnull noalias dereferenceable(213) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L165, label %L164, !prof !1  ; stack extent probe
L164:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L165
L165:
  %this_s12203 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:309:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12203, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L167, label %L168  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L167:
  ; [sparrow-tls.adb:310:10]
  ; CALL SSL_CTX_Free
  ; apply SSL_CTX_Free (procedure)
  %t13 = getelementptr i8, ptr %this_s12203, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  call void @sparrow__tls__ssl_ctx_free_s3976579171(i64 %t14)
  ; [sparrow-tls.adb:311:10]
  ; ASSIGN .Handle :=
  %t16 = getelementptr i8, ptr %this_s12203, i64 0  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t16  ; assignment
  br label %L166
L168:
  br label %L166
  ; -- END IF
L166:
  ret void
}


; ============================================================
; FUNCTION Last_Failure
  ; [sparrow-tls.adb:319:4]
; ============================================================
define {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr nonnull readonly dereferenceable(213) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12204 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:319:71]
  ; RETURN from Last_Failure
  %t6 = getelementptr i8, ptr %this_s12204, i64 9  ; field
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %this_s12204, i64 209  ; field
  %t10 = load i32, ptr %t9  ; .Failure_Length
  %t13 = icmp slt i32 %t7, 1
  %t14 = icmp sgt i32 %t7, 200
  %t15 = or i1 %t13, %t14
  %t16 = icmp slt i32 %t10, 1
  %t17 = or i1 %t15, %t16
  %t18 = icmp sgt i32 %t10, 200
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %t7, %t10
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L171, label %L172, !prof !0
L171:
  br label %L173
L173:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; slice bound outside array
  unreachable
L172:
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
; FUNCTION Last_Failure
  ; [sparrow-tls.adb:320:4]
; ============================================================
define {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr nonnull readonly dereferenceable(212) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12205 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:320:71]
  ; RETURN from Last_Failure
  %t6 = getelementptr i8, ptr %this_s12205, i64 8  ; field
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %this_s12205, i64 208  ; field
  %t10 = load i32, ptr %t9  ; .Failure_Length
  %t13 = icmp slt i32 %t7, 1
  %t14 = icmp sgt i32 %t7, 200
  %t15 = or i1 %t13, %t14
  %t16 = icmp slt i32 %t10, 1
  %t17 = or i1 %t15, %t16
  %t18 = icmp sgt i32 %t10, 200
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %t7, %t10
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L176, label %L177, !prof !0
L176:
  br label %L178
L178:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; slice bound outside array
  unreachable
L177:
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
; PROCEDURE Start
  ; [sparrow-tls.adb:323:4]
; ============================================================
define void @sparrow__tls__start_s3450594372(ptr nonnull noalias nocapture dereferenceable(212) %p0, ptr nonnull readonly dereferenceable(213) %p1, i64 %p2) {
entry:
  %socket_s12209 = alloca i64
  %handle_s12210 = alloca i64
  %t24 = alloca i32  ; copy-in/copy-out temp
  %t69 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L180, label %L179, !prof !1  ; stack extent probe
L179:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L180
L180:
  %this_s12207 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %using_s12208 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %socket_s12209
  ; [sparrow-tls.adb:324:7]
  ; CONST Handle : i64
  ; apply SSL_New (function)
  %t6 = getelementptr i8, ptr %using_s12208, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t8 = call i64 @sparrow__tls__ssl_new_s2657558939(i64 %t7)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t8, ptr %handle_s12210
  ; [sparrow-tls.adb:326:7]
  ; ASSIGN .Failure_Length :=
  %t10 = getelementptr i8, ptr %this_s12207, i64 208  ; field
  %t11 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t11, ptr %t10  ; assignment
  ; [sparrow-tls.adb:327:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load i64, ptr %handle_s12210
  %t14 = icmp eq i64 %t12, 0
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L182, label %L183  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L182:
  ; [sparrow-tls.adb:328:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t17 = getelementptr [27 x i8], ptr @.str11, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd11, 1
  %t21 = getelementptr i8, ptr %this_s12207, i64 8  ; field
  %t23 = getelementptr i8, ptr %this_s12207, i64 208  ; field
  %t25 = load i32, ptr %t23
  store i32 %t25, ptr %t24  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat, ptr %t21, ptr %t24)
  %t26 = load i32, ptr %t24  ; copy-out
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 200
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L185, label %L184, !prof !1
L184:
  br label %L186
L186:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; bound check
  unreachable
L185:
  store i32 %t26, ptr %t23  ; OUT param copy-back
  br label %L181

  ; -- ELSIF #1
  ; [sparrow-tls.adb:329:7]
L183:
  %t33 = load i64, ptr %socket_s12209, !range !10
  %t34 = add i32 0, 0
  ; apply Socket_Handle (type conversion)
  %t35 = add i32 0, 2147483647  ; Last'LAST
  ; bound check omitted: the operands confine the value to Socket_Handle
  %t36 = sext i32 %t35 to i64
  %t37 = sext i32 %t34 to i64
  %t38 = icmp sge i64 %t33, %t37
  %t39 = icmp sle i64 %t33, %t36
  %t40 = and i1 %t38, %t39
  %t41 = xor i1 %t40, 1
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check189
Lorelse_check189:
  br i1 %t43, label %Lorelse_done188, label %Lorelse_right187
Lorelse_right187:
  ; apply SSL_Set_Fd (function)
  %t44 = load i64, ptr %handle_s12210
  ; apply int (type conversion)
  %t45 = load i64, ptr %socket_s12209, !range !10
  %t48 = sext i32 -2147483648 to i64
  %t49 = sext i32 2147483647 to i64
  %t50 = icmp sge i64 %t45, %t48
  %t51 = icmp sle i64 %t45, %t49
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L191, label %L190, !prof !1
L190:
  br label %L186  ; bound check
L191:
  %t53 = trunc i64 %t45 to i32
  %t54 = call i32 @sparrow__tls__ssl_set_fd_s2227016965(i64 %t44, i32 %t53)
  %t55 = add i32 0, 1
  %t56 = icmp ne i32 %t54, %t55
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Lorelse_merge192
Lorelse_merge192:
  br label %Lorelse_done188
Lorelse_done188:
  %t59 = phi i1 [ true, %Lorelse_check189 ], [ %t58, %Lorelse_merge192 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L193, label %L194  ; ELSIF cond
L193:
  ; [sparrow-tls.adb:330:10]
  ; CALL Describe
  ; apply Describe (procedure)
  %t62 = getelementptr [43 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr @.bnd12, 1
  %t66 = getelementptr i8, ptr %this_s12207, i64 8  ; field
  %t68 = getelementptr i8, ptr %this_s12207, i64 208  ; field
  %t70 = load i32, ptr %t68
  store i32 %t70, ptr %t69  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.64, ptr %t66, ptr %t69)
  %t71 = load i32, ptr %t69  ; copy-out
  %t74 = icmp sge i32 %t71, 0
  %t75 = icmp sle i32 %t71, 200
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L196, label %L195, !prof !1
L195:
  br label %L186  ; bound check
L196:
  store i32 %t71, ptr %t68  ; OUT param copy-back
  ; [sparrow-tls.adb:331:10]
  ; CALL SSL_Free
  ; apply SSL_Free (procedure)
  %t77 = load i64, ptr %handle_s12210
  call void @sparrow__tls__ssl_free_s3976579171(i64 %t77)
  br label %L181
L194:
  ; -- ELSE branch
  ; [sparrow-tls.adb:333:10]
  ; ASSIGN .Handle :=
  %t79 = getelementptr i8, ptr %this_s12207, i64 0  ; field
  %t80 = load i64, ptr %handle_s12210
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t80, ptr %t79  ; assignment
  br label %L181
  ; -- END IF
L181:
  ret void
}


; ============================================================
; PROCEDURE Start_Server
  ; [sparrow-tls.adb:341:4]
; ============================================================
define void @sparrow__tls__start_server_s3450594372(ptr nonnull noalias dereferenceable(212) %p0, ptr nonnull readonly dereferenceable(213) %p1, i64 %p2) {
entry:
  %socket_s12213 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L198, label %L197, !prof !1  ; stack extent probe
L197:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L198
L198:
  %this_s12211 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %using_s12212 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %socket_s12213
  ; [sparrow-tls.adb:342:7]
  ; CALL Start
  ; apply Start (procedure)
  %t7 = load i64, ptr %socket_s12213, !range !10
  call void @sparrow__tls__start_s3450594372(ptr %this_s12211, ptr %using_s12212, i64 %t7)
  ; [sparrow-tls.adb:343:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = getelementptr i8, ptr %this_s12211, i64 0  ; field
  %t10 = load i64, ptr %t9  ; .Handle
  %t12 = icmp ne i64 %t10, 0
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L200, label %L201  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L200:
  ; [sparrow-tls.adb:344:10]
  ; CALL SSL_Set_Accept_State
  ; apply SSL_Set_Accept_State (procedure)
  %t16 = getelementptr i8, ptr %this_s12211, i64 0  ; field
  %t17 = load i64, ptr %t16  ; .Handle
  call void @sparrow__tls__ssl_set_accept_state_s3976579171(i64 %t17)
  br label %L199
L201:
  br label %L199
  ; -- END IF
L199:
  ret void
}


; ============================================================
; PROCEDURE Start_Client
  ; [sparrow-tls.adb:352:4]
; ============================================================
define void @sparrow__tls__start_client_s3993820098(ptr nonnull noalias nocapture dereferenceable(212) %p0, ptr nonnull readonly dereferenceable(213) %p1, i64 %p2, {ptr, ptr} %p3) {
entry:
  %socket_s12216 = alloca i64
  %host_name_s12217 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %named_s12220 = alloca i8, align 4
  %t26 = alloca i8
  %symbol__component_s12260 = alloca ptr  ; the component this iteration names
  %t27 = alloca i64  ; which component the iteration is at
  %ss.mark.70 = alloca { ptr, i64, i64 }
  %handle_s12221 = alloca i64
  %name_s12222 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t138 = alloca i32  ; copy-in/copy-out temp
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
  %this_s12214 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %using_s12215 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %socket_s12216
  store {ptr, ptr} %p3, ptr %host_name_s12217
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-tls.adb:353:7]
  ; CONST Named : i8
  %t8 = load {ptr, ptr}, ptr %host_name_s12217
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
  %t20 = add i32 0, 0
  %t22 = sext i32 %t20 to i64
  %t21 = icmp sgt i64 %t19, %t22
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Landthen_check206
Landthen_check206:
  br i1 %t24, label %Landthen_right204, label %Landthen_done205
Landthen_right204:
  ; [sparrow-tls.adb:353:66]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t26
  ; [sparrow-tls.adb:353:66]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t28 = load {ptr, ptr}, ptr %host_name_s12217
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = sext i32 %a1.first.32 to i64
  %t36 = sext i32 %a1.last.34 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %Symbol.last = sub i64 %t40, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t40, 0
  br i1 %Symbol.none, label %L212, label %L209, !prof !5  ; -> loop.exit / loop.init
L209:
  store i64 0, ptr %t27
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L210
L210:
  %t45 = load i64, ptr %t27
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t45  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12260  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t48 = load ptr, ptr %symbol__component_s12260  ; renamed address
  %t47 = load i8, ptr %t48
  %t50 = icmp ne i8 %t47, 0
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L213, label %L214  ; the predicate decides / the domain goes on
L214:
  br label %L208
L213:
  br label %L211
L211:
  %t53 = icmp eq i64 %t45, %Symbol.last
  br i1 %t53, label %L212, label %L215  ; -> loop.exit / loop.inc
L215:
  %t54 = add nsw i64 %t45, 1
  store i64 %t54, ptr %t27
  br label %L210
L212:
  br label %L207
  ; -- the predicate decided the value before the domain ran out
L208:
  store i8 0, ptr %t26
  br label %L207
L207:
  %t55 = load i8, ptr %t26
  %t56 = icmp ne i8 %t55, 0
  br label %Landthen_merge216
Landthen_merge216:
  br label %Landthen_done205
Landthen_done205:
  %t57 = phi i1 [ false, %Landthen_check206 ], [ %t56, %Landthen_merge216 ]
  %t58 = zext i1 %t57 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t58, ptr %named_s12220
  ; [sparrow-tls.adb:355:7]
  ; CALL Start
  ; apply Start (procedure)
  %t61 = load i64, ptr %socket_s12216, !range !10
  call void @sparrow__tls__start_s3450594372(ptr %this_s12214, ptr %using_s12215, i64 %t61)
  ; [sparrow-tls.adb:356:7]
  ; IF statement
  ; -- evaluate condition
  %t63 = getelementptr i8, ptr %this_s12214, i64 0  ; field
  %t64 = load i64, ptr %t63  ; .Handle
  %t66 = icmp eq i64 %t64, 0
  %t67 = zext i1 %t66 to i8
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L218, label %L219  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L218:
  ; [sparrow-tls.adb:357:10]
  ; RETURN from Start_Client
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L219:
  br label %L217
  ; -- END IF
L217:
  ; [sparrow-tls.adb:360:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.71 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.71, ptr %ss.mark.70
  ; [sparrow-tls.adb:361:10]
  ; CONST Handle : i64
  %t73 = getelementptr i8, ptr %this_s12214, i64 0  ; field
  %t74 = load i64, ptr %t73  ; .Handle
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t74, ptr %handle_s12221
  ; [sparrow-tls.adb:362:10]
  ; VAR Name : {ptr, ptr}
  ; apply To_C (function)
  ; [sparrow-tls.adb:362:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t75 = load i8, ptr %named_s12220, !range !7
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L221, label %L222  ; IF expression condition
L221:
  %t77 = load {ptr, ptr}, ptr %host_name_s12217
  br label %L223
L223:
  br label %L220
L222:
  %t78 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t78, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd13, 1
  br label %L224
L224:
  br label %L220
L220:
  %t81 = phi {ptr, ptr} [ %t77, %L223 ], [ %fat, %L224 ]
  %t82 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t81)
  %a.data.83 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = sext i32 %a1.first.86 to i64
  %t90 = sext i32 %a1.last.88 to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %stack.now.95 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.96 = ptrtoint ptr %stack.now.95 to i64
  %frame.reaches = sub i64 %stack.now.addr.96, %t94  ; where this frame reaches
  %stack.floor.98 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.99 = icmp ugt i64 %frame.reaches, %stack.floor.98
  br i1 %stack.fits.99, label %L226, label %L225, !prof !1  ; stack extent probe
L225:
  call void @__ada_stack_check(i64 %t94)  ; storage exhaustion check
  br label %L226
L226:
  %t100 = alloca i8, i64 %t94, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t100)
  call void @llvm.memcpy.p0.p0.i64(ptr %t100, ptr %a.data.83, i64 %t94, i1 false)
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.86, ptr %a1.first.addr.102
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.88, ptr %a1.last.addr.103
  %fat.data.104 = insertvalue {ptr, ptr} undef, ptr %t100, 0
  %fat.105 = insertvalue {ptr, ptr} %fat.data.104, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.105, ptr %name_s12222
  ; [sparrow-tls.adb:364:10]
  ; IF statement
  ; -- evaluate condition
  %t107 = getelementptr i8, ptr %using_s12215, i64 8  ; field
  %t108 = load i8, ptr %t107  ; .Verify
  %t110 = icmp eq i8 %t108, 0
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br label %Landthen_check230
Landthen_check230:
  br i1 %t112, label %Landthen_right228, label %Landthen_done229
Landthen_right228:
  %t113 = load i8, ptr %named_s12220, !range !7
  %t115 = icmp ne i8 %t113, 0
  %t116 = xor i1 %t115, 1
  %t114 = zext i1 %t116 to i8
  %t117 = icmp ne i8 %t114, 0
  br label %Lorelse_check233
Lorelse_check233:
  br i1 %t117, label %Lorelse_done232, label %Lorelse_right231
Lorelse_right231:
  ; apply SSL_Set1_Host (function)
  %t118 = load i64, ptr %handle_s12221
  %t119 = load {ptr, ptr}, ptr %name_s12222
  %t120 = call i32 @sparrow__tls__ssl_set1_host_s4254534340(i64 %t118, {ptr, ptr} %t119)
  %t121 = add i32 0, 1
  %t122 = icmp ne i32 %t120, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Lorelse_merge234
Lorelse_merge234:
  br label %Lorelse_done232
Lorelse_done232:
  %t125 = phi i1 [ true, %Lorelse_check233 ], [ %t124, %Lorelse_merge234 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br label %Landthen_merge235
Landthen_merge235:
  br label %Landthen_done229
Landthen_done229:
  %t128 = phi i1 [ false, %Landthen_check230 ], [ %t127, %Landthen_merge235 ]
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br i1 %t130, label %L236, label %L237  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L236:
  ; [sparrow-tls.adb:368:13]
  ; CALL Describe
  ; apply Describe (procedure)
  %t131 = getelementptr [53 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.132 = insertvalue {ptr, ptr} undef, ptr %t131, 0
  %fat.133 = insertvalue {ptr, ptr} %fat.data.132, ptr @.bnd14, 1
  %t135 = getelementptr i8, ptr %this_s12214, i64 8  ; field
  %t137 = getelementptr i8, ptr %this_s12214, i64 208  ; field
  %t139 = load i32, ptr %t137
  store i32 %t139, ptr %t138  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %fat.133, ptr %t135, ptr %t138)
  %t140 = load i32, ptr %t138  ; copy-out
  %t143 = icmp sge i32 %t140, 0
  %t144 = icmp sle i32 %t140, 200
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L239, label %L238, !prof !1
L238:
  br label %L240
L240:
  %t146 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t146)  ; bound check
  unreachable
L239:
  store i32 %t140, ptr %t137  ; OUT param copy-back
  ; [sparrow-tls.adb:369:13]
  ; CALL SSL_Free
  ; apply SSL_Free (procedure)
  %t147 = load i64, ptr %handle_s12221
  call void @sparrow__tls__ssl_free_s3976579171(i64 %t147)
  ; [sparrow-tls.adb:370:13]
  ; ASSIGN .Handle :=
  %t149 = getelementptr i8, ptr %this_s12214, i64 0  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t149  ; assignment
  ; [sparrow-tls.adb:371:13]
  ; RETURN from Start_Client
  %ss.mark.held.151 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.151)  ; leaving every secondary stack master
  ret void
L237:
  br label %L227
  ; -- END IF
L227:
  ; [sparrow-tls.adb:374:10]
  ; IF statement
  ; -- evaluate condition
  %t152 = load i8, ptr %named_s12220, !range !7
  %t153 = icmp ne i8 %t152, 0
  br label %Landthen_check244
Landthen_check244:
  br i1 %t153, label %Landthen_right242, label %Landthen_done243
Landthen_right242:
  ; apply SSL_Ctrl (function)
  %t154 = load i64, ptr %handle_s12221
  %t156 = add i32 0, 0
  %t157 = sext i32 %t156 to i64
  %t159 = load {ptr, ptr}, ptr %name_s12222
  %a.data.160 = extractvalue {ptr, ptr} %t159, 0
  %t158 = ptrtoint ptr %a.data.160 to i64  ; 'ADDRESS (array data)
  %t161 = call i64 @sparrow__tls__ssl_ctrl_s3675068306(i64 %t154, i32 55, i64 %t157, i64 %t158)
  %t162 = add i32 0, 1
  %t164 = sext i32 %t162 to i64
  %t163 = icmp ne i64 %t161, %t164
  %t165 = zext i1 %t163 to i8
  %t166 = icmp ne i8 %t165, 0
  br label %Landthen_merge245
Landthen_merge245:
  br label %Landthen_done243
Landthen_done243:
  %t167 = phi i1 [ false, %Landthen_check244 ], [ %t166, %Landthen_merge245 ]
  %t168 = zext i1 %t167 to i8
  %t169 = icmp ne i8 %t168, 0
  br i1 %t169, label %L246, label %L247  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L246:
  ; [sparrow-tls.adb:375:13]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  br label %L241
L247:
  br label %L241
  ; -- END IF
L241:
  ; [sparrow-tls.adb:377:10]
  ; CALL SSL_Set_Connect_State
  ; apply SSL_Set_Connect_State (procedure)
  %t170 = load i64, ptr %handle_s12221
  call void @sparrow__tls__ssl_set_connect_state_s3976579171(i64 %t170)
  %ss.mark.held.171 = load { ptr, i64, i64 }, ptr %ss.mark.70
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.171)  ; secondary stack master left
  %ss.mark.held.172 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.172)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Classify
  ; [sparrow-tls.adb:382:4]
; ============================================================
define void @sparrow__tls__classify_s3180638084(ptr nonnull noalias dereferenceable(212) %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %returned_s12225 = alloca i32
  %what_s12226 = alloca {ptr, ptr}
  %code_s12228 = alloca i32
  %t22 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L249, label %L248, !prof !1  ; stack extent probe
L248:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L249
L249:
  %this_s12224 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %returned_s12225
  store {ptr, ptr} %p2, ptr %what_s12226
  %result_s12227 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-tls.adb:383:7]
  ; CONST Code : i32
  ; apply SSL_Get_Error (function)
  %t6 = getelementptr i8, ptr %this_s12224, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t8 = load i32, ptr %returned_s12225
  %t9 = call i32 @sparrow__tls__ssl_get_error_s2227016965(i64 %t7, i32 %t8)
  ; bound check omitted: the operands confine the value to int
  store i32 %t9, ptr %code_s12228
  ; [sparrow-tls.adb:385:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t10 = load i32, ptr %code_s12228
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i32 %t10, label %L254 [ i32 2, label %L251 i32 3, label %L252 i32 6, label %L253 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L251)
L251:
  ; [sparrow-tls.adb:386:40]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12227  ; assignment
  br label %L250
  ; -- alternative #2 body (L252)
L252:
  ; [sparrow-tls.adb:387:40]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 2, ptr %result_s12227  ; assignment
  br label %L250
  ; -- alternative #3 body (L253)
L253:
  ; [sparrow-tls.adb:388:40]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 3, ptr %result_s12227  ; assignment
  br label %L250
  ; -- alternative #4 body (L254)
L254:
  ; [sparrow-tls.adb:390:13]
  ; CALL Describe
  ; apply Describe (procedure)
  %t17 = load {ptr, ptr}, ptr %what_s12226
  %t19 = getelementptr i8, ptr %this_s12224, i64 8  ; field
  %t21 = getelementptr i8, ptr %this_s12224, i64 208  ; field
  %t23 = load i32, ptr %t21
  store i32 %t23, ptr %t22  ; copy-in
  call void @sparrow__tls__describe_s3716037368({ptr, ptr} %t17, ptr %t19, ptr %t22)
  %t24 = load i32, ptr %t22  ; copy-out
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 200
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L256, label %L255, !prof !1
L255:
  br label %L257
L257:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; bound check
  unreachable
L256:
  store i32 %t24, ptr %t21  ; OUT param copy-back
  ; [sparrow-tls.adb:391:13]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 4, ptr %result_s12227  ; assignment
  br label %L250
  ; -- END CASE (L250)
L250:
  ; [sparrow-tls.adb:393:7]
  ; IF statement
  ; -- evaluate condition
  %t33 = load i8, ptr %result_s12227, !range !11
  %t35 = icmp ne i8 %t33, 4
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br i1 %t37, label %L259, label %L260  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L259:
  ; [sparrow-tls.adb:394:10]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  br label %L258
L260:
  br label %L258
  ; -- END IF
L258:
  ret void
}


; ============================================================
; PROCEDURE Inactive
  ; [sparrow-tls.adb:398:4]
; ============================================================
define void @sparrow__tls__inactive_s2909406275(ptr nonnull noalias nocapture dereferenceable(212) %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) {
entry:
  %text_s12232 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12230 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12231 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-tls.adb:399:7]
  ; CONST Text : {ptr, ptr}
  %t5 = getelementptr [33 x i8], ptr @.str15, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.20 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.21 = ptrtoint ptr %stack.now.20 to i64
  %frame.reaches = sub i64 %stack.now.addr.21, %t19  ; where this frame reaches
  %stack.floor.23 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.24 = icmp ugt i64 %frame.reaches, %stack.floor.23
  br i1 %stack.fits.24, label %L264, label %L263, !prof !1  ; stack extent probe
L263:
  call void @__ada_stack_check(i64 %t19)  ; storage exhaustion check
  br label %L264
L264:
  %t25 = alloca i8, i64 %t19, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t25)
  call void @llvm.memcpy.p0.p0.i64(ptr %t25, ptr %a.data, i64 %t19, i1 false)
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.27
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.28
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.30, ptr %text_s12232
  ; [sparrow-tls.adb:401:7]
  ; ASSIGN indexed/slice :=
  %t32 = getelementptr i8, ptr %this_s12230, i64 8  ; field
  %t33 = add i32 0, 1
  %t35 = load {ptr, ptr}, ptr %text_s12232
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t41 = sext i32 %a1.first.38 to i64
  %t42 = sext i32 %a1.last.40 to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %t47 = sext i32 %t33 to i64
  %t50 = icmp slt i64 %t47, 1
  %t51 = icmp sgt i64 %t47, 200
  %t52 = or i1 %t50, %t51
  %t53 = icmp slt i64 %t46, 1
  %t54 = or i1 %t52, %t53
  %t55 = icmp sgt i64 %t46, 200
  %t56 = or i1 %t54, %t55
  %t57 = icmp sle i64 %t47, %t46
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L265, label %L266, !prof !0
L265:
  br label %L267
L267:
  %t59 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t59)  ; slice bound outside array
  unreachable
L266:
  %t60 = sub i64 %t47, 1  ; slice start - array low
  %t61 = sext i64 %t47 to i128
  %t62 = sext i64 %t46 to i128
  %t63 = sub i128 %t62, %t61
  %t64 = add i128 %t63, 1
  %t65 = icmp sgt i128 %t61, %t62
  %t66 = select i1 %t65, i128 0, i128 %t64
  %t67 = trunc i128 %t66 to i64
  %t68 = load {ptr, ptr}, ptr %text_s12232
  %a.data.70 = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %t68, 1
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
  %t83 = icmp ne i64 %t82, %t67
  br i1 %t83, label %L268, label %L269, !prof !0
L268:
  br label %L267  ; length check failed
L269:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t32, i64 %t60  ; &A (component)
  %a.elt.addr.85 = getelementptr inbounds [1 x i8], ptr %a.data.70, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.85, i64 %t67, i1 false)
  ; [sparrow-tls.adb:402:7]
  ; ASSIGN .Failure_Length :=
  %t87 = getelementptr i8, ptr %this_s12230, i64 208  ; field
  %t89 = load {ptr, ptr}, ptr %text_s12232
  %a.bounds.90 = extractvalue {ptr, ptr} %t89, 1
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
  %t103 = sext i32 0 to i64
  %t104 = sext i32 200 to i64
  %t105 = icmp sge i64 %t100, %t103
  %t106 = icmp sle i64 %t100, %t104
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L271, label %L270, !prof !1
L270:
  br label %L267  ; bound check
L271:
  %t108 = trunc i64 %t100 to i32
  store i32 %t108, ptr %t87  ; assignment
  ; [sparrow-tls.adb:403:7]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 4, ptr %result_s12231  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Handshake
  ; [sparrow-tls.adb:410:4]
; ============================================================
define void @sparrow__tls__handshake_s2909406275(ptr nonnull noalias dereferenceable(212) %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) {
entry:
  %returned_s12235 = alloca i32
  %t14 = alloca i8  ; copy-in/copy-out temp
  %t42 = alloca i8  ; copy-in/copy-out temp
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
  %this_s12233 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12234 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-tls.adb:411:7]
  ; VAR Returned : i32
  ; [sparrow-tls.adb:413:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12233, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp eq i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L275, label %L276  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L275:
  ; [sparrow-tls.adb:414:10]
  ; CALL Inactive
  ; apply Inactive (procedure)
  %t15 = load i8, ptr %result_s12234
  store i8 %t15, ptr %t14  ; copy-in
  call void @sparrow__tls__inactive_s2909406275(ptr %this_s12233, ptr %t14)
  %t16 = load i8, ptr %t14  ; copy-out
  %t19 = sext i8 %t16 to i32
  %t20 = icmp sge i32 %t19, 0
  %t21 = icmp sle i32 %t19, 4
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L278, label %L277, !prof !1
L277:
  br label %L279
L279:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L278:
  store i8 %t16, ptr %result_s12234  ; OUT param copy-back
  ; [sparrow-tls.adb:415:10]
  ; RETURN from Handshake
  ret void
L276:
  br label %L274
  ; -- END IF
L274:
  ; [sparrow-tls.adb:418:7]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  ; [sparrow-tls.adb:419:7]
  ; ASSIGN Returned :=
  ; apply SSL_Do_Handshake (function)
  %t25 = getelementptr i8, ptr %this_s12233, i64 0  ; field
  %t26 = load i64, ptr %t25  ; .Handle
  %t27 = call i32 @sparrow__tls__ssl_do_handshake_s2296585664(i64 %t26)
  ; bound check omitted: the operands confine the value to int
  store i32 %t27, ptr %returned_s12235  ; assignment
  ; [sparrow-tls.adb:420:7]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i32, ptr %returned_s12235
  %t30 = add i32 0, 1
  %t31 = icmp eq i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L281, label %L282  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L281:
  ; [sparrow-tls.adb:421:10]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %result_s12234  ; assignment
  br label %L280
L282:
  ; -- ELSE branch
  ; [sparrow-tls.adb:423:10]
  ; CALL Classify
  ; apply Classify (procedure)
  %t37 = load i32, ptr %returned_s12235
  %t38 = getelementptr [20 x i8], ptr @.str16, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd16, 1
  %t43 = load i8, ptr %result_s12234
  store i8 %t43, ptr %t42  ; copy-in
  call void @sparrow__tls__classify_s3180638084(ptr %this_s12233, i32 %t37, {ptr, ptr} %fat, ptr %t42)
  %t44 = load i8, ptr %t42  ; copy-out
  %t47 = sext i8 %t44 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 4
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L284, label %L283, !prof !1
L283:
  br label %L279  ; bound check
L284:
  store i8 %t44, ptr %result_s12234  ; OUT param copy-back
  br label %L280
  ; -- END IF
L280:
  ret void
}


; ============================================================
; PROCEDURE Receive
  ; [sparrow-tls.adb:431:4]
; ============================================================
define void @sparrow__tls__receive_s4091191834(ptr nonnull noalias dereferenceable(212) %p0, ptr nonnull noalias %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %returned_s12240 = alloca i32
  %t16 = alloca i8  ; copy-in/copy-out temp
  %t124 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L286, label %L285, !prof !1  ; stack extent probe
L285:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L286
L286:
  %this_s12236 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12237 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %count_s12238 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %result_s12239 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-tls.adb:432:7]
  ; VAR Returned : i32
  ; [sparrow-tls.adb:434:7]
  ; ASSIGN Count :=
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %count_s12238  ; assignment
  ; [sparrow-tls.adb:435:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12236, i64 0  ; field
  %t9 = load i64, ptr %t8  ; .Handle
  %t11 = icmp eq i64 %t9, 0
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L288, label %L289  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L288:
  ; [sparrow-tls.adb:436:10]
  ; CALL Inactive
  ; apply Inactive (procedure)
  %t17 = load i8, ptr %result_s12239
  store i8 %t17, ptr %t16  ; copy-in
  call void @sparrow__tls__inactive_s2909406275(ptr %this_s12236, ptr %t16)
  %t18 = load i8, ptr %t16  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 4
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L291, label %L290, !prof !1
L290:
  br label %L292
L292:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; bound check
  unreachable
L291:
  store i8 %t18, ptr %result_s12239  ; OUT param copy-back
  ; [sparrow-tls.adb:437:10]
  ; RETURN from Receive
  ret void
L289:
  br label %L287
  ; -- END IF
L287:
  ; [sparrow-tls.adb:440:7]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  ; [sparrow-tls.adb:441:7]
  ; ASSIGN Returned :=
  ; apply SSL_Read (function)
  %t27 = getelementptr i8, ptr %this_s12236, i64 0  ; field
  %t28 = load i64, ptr %t27  ; .Handle
  %t30 = load {ptr, ptr}, ptr %into_s12237
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = load {ptr, ptr}, ptr %into_s12237
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a.last = sext i32 %a1.first.41 to i64
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t43  ; index - first
  %t46 = sub i64 %t44, %t43
  %t47 = add i64 %t46, 1
  %t48 = icmp slt i64 %t47, 1
  %index.room = select i1 %t48, i64 0, i64 %t47  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L293, label %L294, !prof !0
L293:
  br label %L292  ; index check failed
L294:
  %t51 = sext i32 %a1.first.41 to i64
  %t52 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t51, %t52  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t29 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply int (type conversion)
  %t56 = load {ptr, ptr}, ptr %into_s12237
  %a.bounds.57 = extractvalue {ptr, ptr} %t56, 1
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
  %t70 = sext i32 -2147483648 to i64
  %t71 = sext i32 2147483647 to i64
  %t72 = icmp sge i64 %t67, %t70
  %t73 = icmp sle i64 %t67, %t71
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L296, label %L295, !prof !1
L295:
  br label %L292  ; bound check
L296:
  %t75 = trunc i64 %t67 to i32
  %t76 = call i32 @sparrow__tls__ssl_read_s4115845245(i64 %t28, i64 %t29, i32 %t75)
  ; bound check omitted: the operands confine the value to int
  store i32 %t76, ptr %returned_s12240  ; assignment
  ; [sparrow-tls.adb:442:7]
  ; IF statement
  ; -- evaluate condition
  %t78 = load i32, ptr %returned_s12240
  %t79 = add i32 0, 0
  %t80 = icmp sgt i32 %t78, %t79
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br label %Landthen_check300
Landthen_check300:
  br i1 %t82, label %Landthen_right298, label %Landthen_done299
Landthen_right298:
  ; apply NATURAL (type conversion)
  %t83 = load i32, ptr %returned_s12240
  %t86 = icmp sge i32 %t83, 0
  %t87 = icmp sle i32 %t83, 2147483647
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L302, label %L301, !prof !1
L301:
  br label %L292  ; bound check
L302:
  %t90 = load {ptr, ptr}, ptr %into_s12237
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
  %t103 = sext i32 %t83 to i64
  %t102 = icmp sle i64 %t103, %t101
  %t104 = zext i1 %t102 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Landthen_merge303
Landthen_merge303:
  br label %Landthen_done299
Landthen_done299:
  %t106 = phi i1 [ false, %Landthen_check300 ], [ %t105, %Landthen_merge303 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L304, label %L305  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L304:
  ; [sparrow-tls.adb:443:10]
  ; ASSIGN Count :=
  ; apply NATURAL (type conversion)
  %t109 = load i32, ptr %returned_s12240
  %t112 = icmp sge i32 %t109, 0
  %t113 = icmp sle i32 %t109, 2147483647
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L307, label %L306, !prof !1
L306:
  br label %L292  ; bound check
L307:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t109, ptr %count_s12238  ; assignment
  ; [sparrow-tls.adb:444:10]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %result_s12239  ; assignment
  br label %L297
L305:
  ; -- ELSE branch
  ; [sparrow-tls.adb:446:10]
  ; CALL Classify
  ; apply Classify (procedure)
  %t119 = load i32, ptr %returned_s12240
  %t120 = getelementptr [15 x i8], ptr @.str17, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd17, 1
  %t125 = load i8, ptr %result_s12239
  store i8 %t125, ptr %t124  ; copy-in
  call void @sparrow__tls__classify_s3180638084(ptr %this_s12236, i32 %t119, {ptr, ptr} %fat, ptr %t124)
  %t126 = load i8, ptr %t124  ; copy-out
  %t129 = sext i8 %t126 to i32
  %t130 = icmp sge i32 %t129, 0
  %t131 = icmp sle i32 %t129, 4
  %t132 = and i1 %t130, %t131
  br i1 %t132, label %L309, label %L308, !prof !1
L308:
  br label %L292  ; bound check
L309:
  store i8 %t126, ptr %result_s12239  ; OUT param copy-back
  br label %L297
  ; -- END IF
L297:
  ret void
}


; ============================================================
; FUNCTION Has_Pending
  ; [sparrow-tls.adb:454:4]
; ============================================================
define i8 @sparrow__tls__has_pending_s2251480440(ptr nonnull readonly dereferenceable(212) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L311, label %L310, !prof !1  ; stack extent probe
L310:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L311
L311:
  %this_s12241 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:455:42]
  ; RETURN from Has_Pending
  %t6 = getelementptr i8, ptr %this_s12241, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check314
Landthen_check314:
  br i1 %t11, label %Landthen_right312, label %Landthen_done313
Landthen_right312:
  ; apply SSL_Pending (function)
  %t13 = getelementptr i8, ptr %this_s12241, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i32 @sparrow__tls__ssl_pending_s2296585664(i64 %t14)
  %t16 = add i32 0, 0
  %t17 = icmp sgt i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge315
Landthen_merge315:
  br label %Landthen_done313
Landthen_done313:
  %t20 = phi i1 [ false, %Landthen_check314 ], [ %t19, %Landthen_merge315 ]
  %t21 = zext i1 %t20 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t21
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-tls.adb:461:4]
; ============================================================
define void @sparrow__tls__send_s4091191834(ptr nonnull noalias dereferenceable(212) %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %from_s12243 = alloca {ptr, ptr}
  %returned_s12246 = alloca i32
  %t16 = alloca i8  ; copy-in/copy-out temp
  %t124 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L317, label %L316, !prof !1  ; stack extent probe
L316:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L317
L317:
  %this_s12242 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %from_s12243
  %count_s12244 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %result_s12245 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-tls.adb:462:7]
  ; VAR Returned : i32
  ; [sparrow-tls.adb:464:7]
  ; ASSIGN Count :=
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %count_s12244  ; assignment
  ; [sparrow-tls.adb:465:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12242, i64 0  ; field
  %t9 = load i64, ptr %t8  ; .Handle
  %t11 = icmp eq i64 %t9, 0
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L319, label %L320  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L319:
  ; [sparrow-tls.adb:466:10]
  ; CALL Inactive
  ; apply Inactive (procedure)
  %t17 = load i8, ptr %result_s12245
  store i8 %t17, ptr %t16  ; copy-in
  call void @sparrow__tls__inactive_s2909406275(ptr %this_s12242, ptr %t16)
  %t18 = load i8, ptr %t16  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 4
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L322, label %L321, !prof !1
L321:
  br label %L323
L323:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; bound check
  unreachable
L322:
  store i8 %t18, ptr %result_s12245  ; OUT param copy-back
  ; [sparrow-tls.adb:467:10]
  ; RETURN from Send
  ret void
L320:
  br label %L318
  ; -- END IF
L318:
  ; [sparrow-tls.adb:470:7]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  ; [sparrow-tls.adb:471:7]
  ; ASSIGN Returned :=
  ; apply SSL_Write (function)
  %t27 = getelementptr i8, ptr %this_s12242, i64 0  ; field
  %t28 = load i64, ptr %t27  ; .Handle
  %t30 = load {ptr, ptr}, ptr %from_s12243
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = load {ptr, ptr}, ptr %from_s12243
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a.last = sext i32 %a1.first.41 to i64
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t43  ; index - first
  %t46 = sub i64 %t44, %t43
  %t47 = add i64 %t46, 1
  %t48 = icmp slt i64 %t47, 1
  %index.room = select i1 %t48, i64 0, i64 %t47  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L324, label %L325, !prof !0
L324:
  br label %L323  ; index check failed
L325:
  %t51 = sext i32 %a1.first.41 to i64
  %t52 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t51, %t52  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t29 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply int (type conversion)
  %t56 = load {ptr, ptr}, ptr %from_s12243
  %a.bounds.57 = extractvalue {ptr, ptr} %t56, 1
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
  %t70 = sext i32 -2147483648 to i64
  %t71 = sext i32 2147483647 to i64
  %t72 = icmp sge i64 %t67, %t70
  %t73 = icmp sle i64 %t67, %t71
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L327, label %L326, !prof !1
L326:
  br label %L323  ; bound check
L327:
  %t75 = trunc i64 %t67 to i32
  %t76 = call i32 @sparrow__tls__ssl_write_s4115845245(i64 %t28, i64 %t29, i32 %t75)
  ; bound check omitted: the operands confine the value to int
  store i32 %t76, ptr %returned_s12246  ; assignment
  ; [sparrow-tls.adb:472:7]
  ; IF statement
  ; -- evaluate condition
  %t78 = load i32, ptr %returned_s12246
  %t79 = add i32 0, 0
  %t80 = icmp sgt i32 %t78, %t79
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br label %Landthen_check331
Landthen_check331:
  br i1 %t82, label %Landthen_right329, label %Landthen_done330
Landthen_right329:
  ; apply NATURAL (type conversion)
  %t83 = load i32, ptr %returned_s12246
  %t86 = icmp sge i32 %t83, 0
  %t87 = icmp sle i32 %t83, 2147483647
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L333, label %L332, !prof !1
L332:
  br label %L323  ; bound check
L333:
  %t90 = load {ptr, ptr}, ptr %from_s12243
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
  %t103 = sext i32 %t83 to i64
  %t102 = icmp sle i64 %t103, %t101
  %t104 = zext i1 %t102 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Landthen_merge334
Landthen_merge334:
  br label %Landthen_done330
Landthen_done330:
  %t106 = phi i1 [ false, %Landthen_check331 ], [ %t105, %Landthen_merge334 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L335, label %L336  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L335:
  ; [sparrow-tls.adb:473:10]
  ; ASSIGN Count :=
  ; apply NATURAL (type conversion)
  %t109 = load i32, ptr %returned_s12246
  %t112 = icmp sge i32 %t109, 0
  %t113 = icmp sle i32 %t109, 2147483647
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L338, label %L337, !prof !1
L337:
  br label %L323  ; bound check
L338:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t109, ptr %count_s12244  ; assignment
  ; [sparrow-tls.adb:474:10]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %result_s12245  ; assignment
  br label %L328
L336:
  ; -- ELSE branch
  ; [sparrow-tls.adb:476:10]
  ; CALL Classify
  ; apply Classify (procedure)
  %t119 = load i32, ptr %returned_s12246
  %t120 = getelementptr [16 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  %t125 = load i8, ptr %result_s12245
  store i8 %t125, ptr %t124  ; copy-in
  call void @sparrow__tls__classify_s3180638084(ptr %this_s12242, i32 %t119, {ptr, ptr} %fat, ptr %t124)
  %t126 = load i8, ptr %t124  ; copy-out
  %t129 = sext i8 %t126 to i32
  %t130 = icmp sge i32 %t129, 0
  %t131 = icmp sle i32 %t129, 4
  %t132 = and i1 %t130, %t131
  br i1 %t132, label %L340, label %L339, !prof !1
L339:
  br label %L323  ; bound check
L340:
  store i8 %t126, ptr %result_s12245  ; OUT param copy-back
  br label %L328
  ; -- END IF
L328:
  ret void
}


; ============================================================
; PROCEDURE Shut_Down
  ; [sparrow-tls.adb:484:4]
; ============================================================
define void @sparrow__tls__shut_down_s2909406275(ptr nonnull noalias dereferenceable(212) %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) {
entry:
  %returned_s12249 = alloca i32
  %t14 = alloca i8  ; copy-in/copy-out temp
  %t42 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L342, label %L341, !prof !1  ; stack extent probe
L341:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L342
L342:
  %this_s12247 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12248 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-tls.adb:485:7]
  ; VAR Returned : i32
  ; [sparrow-tls.adb:487:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp eq i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L344, label %L345  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L344:
  ; [sparrow-tls.adb:488:10]
  ; CALL Inactive
  ; apply Inactive (procedure)
  %t15 = load i8, ptr %result_s12248
  store i8 %t15, ptr %t14  ; copy-in
  call void @sparrow__tls__inactive_s2909406275(ptr %this_s12247, ptr %t14)
  %t16 = load i8, ptr %t14  ; copy-out
  %t19 = sext i8 %t16 to i32
  %t20 = icmp sge i32 %t19, 0
  %t21 = icmp sle i32 %t19, 4
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L347, label %L346, !prof !1
L346:
  br label %L348
L348:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L347:
  store i8 %t16, ptr %result_s12248  ; OUT param copy-back
  ; [sparrow-tls.adb:489:10]
  ; RETURN from Shut_Down
  ret void
L345:
  br label %L343
  ; -- END IF
L343:
  ; [sparrow-tls.adb:492:7]
  ; CALL ERR_Clear_Error
  ; apply ERR_Clear_Error (procedure)
  call void @sparrow__tls__err_clear_error_s3825267641()
  ; [sparrow-tls.adb:493:7]
  ; ASSIGN Returned :=
  ; apply SSL_Shutdown (function)
  %t25 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t26 = load i64, ptr %t25  ; .Handle
  %t27 = call i32 @sparrow__tls__ssl_shutdown_s2296585664(i64 %t26)
  ; bound check omitted: the operands confine the value to int
  store i32 %t27, ptr %returned_s12249  ; assignment
  ; [sparrow-tls.adb:494:7]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i32, ptr %returned_s12249
  %t30 = add i32 0, 0
  %t31 = icmp sge i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L350, label %L351  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L350:
  ; [sparrow-tls.adb:495:10]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %result_s12248  ; assignment
  br label %L349
L351:
  ; -- ELSE branch
  ; [sparrow-tls.adb:497:10]
  ; CALL Classify
  ; apply Classify (procedure)
  %t37 = load i32, ptr %returned_s12249
  %t38 = getelementptr [19 x i8], ptr @.str19, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  %t43 = load i8, ptr %result_s12248
  store i8 %t43, ptr %t42  ; copy-in
  call void @sparrow__tls__classify_s3180638084(ptr %this_s12247, i32 %t37, {ptr, ptr} %fat, ptr %t42)
  %t44 = load i8, ptr %t42  ; copy-out
  %t47 = sext i8 %t44 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 4
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L353, label %L352, !prof !1
L352:
  br label %L348  ; bound check
L353:
  store i8 %t44, ptr %result_s12248  ; OUT param copy-back
  br label %L349
  ; -- END IF
L349:
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-tls.adb:505:4]
; ============================================================
define void @sparrow__tls__free_s2356184169(ptr nonnull noalias dereferenceable(212) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L355, label %L354, !prof !1  ; stack extent probe
L354:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L355
L355:
  %this_s12250 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:506:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12250, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L357, label %L358  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L357:
  ; [sparrow-tls.adb:507:10]
  ; CALL SSL_Free
  ; apply SSL_Free (procedure)
  %t13 = getelementptr i8, ptr %this_s12250, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  call void @sparrow__tls__ssl_free_s3976579171(i64 %t14)
  ; [sparrow-tls.adb:508:10]
  ; ASSIGN .Handle :=
  %t16 = getelementptr i8, ptr %this_s12250, i64 0  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t16  ; assignment
  br label %L356
L358:
  br label %L356
  ; -- END IF
L356:
  ret void
}


; ============================================================
; FUNCTION Negotiated_Version
  ; [sparrow-tls.adb:516:4]
; ============================================================
define i8 @sparrow__tls__negotiated_version_s3794030932(ptr nonnull readonly dereferenceable(212) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L360, label %L359, !prof !1  ; stack extent probe
L359:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L360
L360:
  %this_s12251 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:517:7]
  ; RETURN from Negotiated_Version
  ; [sparrow-tls.adb:517:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply SSL_Version (function)
  %t6 = getelementptr i8, ptr %this_s12251, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t8 = call i32 @sparrow__tls__ssl_version_s2296585664(i64 %t7)
  %t10 = icmp sge i32 %t8, 772
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L362, label %L363  ; IF expression condition
L362:
  br label %L364
L364:
  br label %L361
L363:
  br label %L365
L365:
  br label %L361
L361:
  %t15 = phi i8 [ 1, %L364 ], [ 0, %L365 ]
  ret i8 %t15
}


; ============================================================
; FUNCTION Negotiated_Protocol
  ; [sparrow-tls.adb:519:4]
; ============================================================
define {ptr, ptr} @sparrow__tls__negotiated_protocol_s2996809841(ptr nonnull readonly dereferenceable(212) %p0) {
entry:
  %data_s12253 = alloca i64
  %length_s12254 = alloca i32
  %t9 = alloca i64  ; copy-in/copy-out temp
  %t12 = alloca i32  ; copy-in/copy-out temp
  %name__at_s12256 = alloca {ptr, ptr}  ; overlay address cell
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L367, label %L366, !prof !1  ; stack extent probe
L366:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L367
L367:
  %this_s12252 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-tls.adb:520:7]
  ; VAR Data : i64
  ; [sparrow-tls.adb:521:7]
  ; VAR Length : i32
  ; [sparrow-tls.adb:523:7]
  ; CALL SSL_Get0_Alpn_Selected
  ; apply SSL_Get0_Alpn_Selected (procedure)
  %t6 = getelementptr i8, ptr %this_s12252, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t10 = load i64, ptr %data_s12253
  store i64 %t10, ptr %t9  ; copy-in
  %t13 = load i32, ptr %length_s12254
  store i32 %t13, ptr %t12  ; copy-in
  call void @sparrow__tls__ssl_get0_alpn_selected_s3066842412(i64 %t7, ptr %t9, ptr %t12)
  %t14 = load i64, ptr %t9  ; copy-out
  store i64 %t14, ptr %data_s12253  ; OUT param copy-back
  %t15 = load i32, ptr %t12  ; copy-out
  store i32 %t15, ptr %length_s12254  ; OUT param copy-back
  ; [sparrow-tls.adb:524:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i64, ptr %data_s12253
  %t18 = icmp eq i64 %t16, 0
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Lorelse_check371
Lorelse_check371:
  br i1 %t20, label %Lorelse_done370, label %Lorelse_right369
Lorelse_right369:
  %t21 = load i32, ptr %length_s12254
  %t22 = add i32 0, 0
  %t23 = icmp eq i32 %t21, %t22
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Lorelse_merge372
Lorelse_merge372:
  br label %Lorelse_done370
Lorelse_done370:
  %t26 = phi i1 [ true, %Lorelse_check371 ], [ %t25, %Lorelse_merge372 ]
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_check375
Lorelse_check375:
  br i1 %t28, label %Lorelse_done374, label %Lorelse_right373
Lorelse_right373:
  %t29 = load i32, ptr %length_s12254
  %t30 = add i32 0, 255
  %t31 = icmp ugt i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Lorelse_merge376
Lorelse_merge376:
  br label %Lorelse_done374
Lorelse_done374:
  %t34 = phi i1 [ true, %Lorelse_check375 ], [ %t33, %Lorelse_merge376 ]
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L377, label %L378  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L377:
  ; [sparrow-tls.adb:525:10]
  ; RETURN from Negotiated_Protocol
  %t37 = getelementptr [0 x i8], ptr @.str20, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd20, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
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
L378:
  br label %L368
  ; -- END IF
L368:
  ; [sparrow-tls.adb:527:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-tls.adb:528:58]
  ; FOR Name USE AT (overlay)
  %t58 = load i64, ptr %data_s12253
  %t59 = inttoptr i64 %t58 to ptr
  ; apply NATURAL (type conversion)
  %t61 = load i32, ptr %length_s12254
  %t64 = zext i32 %t61 to i64
  %t65 = sext i32 0 to i64
  %t66 = sext i32 2147483647 to i64
  %t67 = icmp sge i64 %t64, %t65
  %t68 = icmp sle i64 %t64, %t66
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L380, label %L379, !prof !1
L379:
  br label %L381
L381:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t70)  ; bound check
  unreachable
L380:
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t61, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.75, ptr %name__at_s12256  ; the overlaid object, with its own subtype's bounds
  ; [sparrow-tls.adb:530:10]
  ; RETURN from Negotiated_Protocol
  %t76 = load {ptr, ptr}, ptr %name__at_s12256
  %a.data.78 = extractvalue {ptr, ptr} %t76, 0
  %t79 = icmp eq ptr %a.data.78, null
  br i1 %t79, label %L382, label %L383, !prof !0
L382:
  br label %L381  ; access check (null dereference)
L383:
  %a.data.80 = extractvalue {ptr, ptr} %t76, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = sext i32 %a1.first.83 to i64
  %t87 = sext i32 %a1.last.85 to i64
  %t88 = sub i64 %t87, %t86
  %t89 = add i64 %t88, 1
  %t90 = icmp sgt i64 %t86, %t87
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = mul i64 %t91, 1
  %a.block.bytes.93 = add i64 %t92, 8  ; bounds and elements together
  %a.bounds.94 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.93)
  %a.data.95 = getelementptr i8, ptr %a.bounds.94, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.94, ptr %a.bounds.81, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.95, ptr %a.data.80, i64 %t92, i1 false)
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %a.data.95, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.94, 1
  ret {ptr, ptr} %fat.97
}


; Package body elaboration
define void @sparrow__tls___elab() nounwind uwtable {
entry:
  %t6 = alloca [12 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i1 true, ptr @sparrow__tls__is_open_s3542379335.elab  ; Is_Open body elaborated
  store i1 true, ptr @sparrow__tls__is_active_s2251480440.elab  ; Is_Active body elaborated
  ; elaborate Server_Protocols
  %t5 = getelementptr i8, ptr @sparrow__tls__server_protocols.data, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t6, ptr @__agg1, i64 12, i1 false)  ; the aggregate's components, as a constant
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 12, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.16 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.16
  %a1.last.addr.18 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.18
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = icmp slt i64 %t25, 0
  %t27 = select i1 %t26, i64 0, i64 %t25
  call void @llvm.memmove.p0.p0.i64(ptr %t5, ptr %a.data, i64 %t27, i1 false)
  store i1 true, ptr @sparrow__tls__select_protocol_s4245862539.elab  ; Select_Protocol body elaborated
  store i1 true, ptr @sparrow__tls__open_server_s4140012450.elab  ; Open_Server body elaborated
  store i1 true, ptr @sparrow__tls__open_client_s2706797692.elab  ; Open_Client body elaborated
  store i1 true, ptr @sparrow__tls__close_s4137191494.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__tls__last_failure_s3926599230.elab  ; Last_Failure body elaborated
  store i1 true, ptr @sparrow__tls__last_failure_s2996809841.elab  ; Last_Failure body elaborated
  store i1 true, ptr @sparrow__tls__start_server_s3450594372.elab  ; Start_Server body elaborated
  store i1 true, ptr @sparrow__tls__start_client_s3993820098.elab  ; Start_Client body elaborated
  store i1 true, ptr @sparrow__tls__handshake_s2909406275.elab  ; Handshake body elaborated
  store i1 true, ptr @sparrow__tls__receive_s4091191834.elab  ; Receive body elaborated
  store i1 true, ptr @sparrow__tls__has_pending_s2251480440.elab  ; Has_Pending body elaborated
  store i1 true, ptr @sparrow__tls__send_s4091191834.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__tls__shut_down_s2909406275.elab  ; Shut_Down body elaborated
  store i1 true, ptr @sparrow__tls__free_s2356184169.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__tls__negotiated_version_s3794030932.elab  ; Negotiated_Version body elaborated
  store i1 true, ptr @sparrow__tls__negotiated_protocol_s2996809841.elab  ; Negotiated_Protocol body elaborated
  store i1 true, ptr @sparrow__tls.elab  ; Tls body elaborated
  ret void
}


; String constants
@sparrow__tls.elab = linkonce_odr global i1 false
@sparrow__tls__is_open_s3542379335.elab = linkonce_odr global i1 false
@sparrow__tls__open_server_s4140012450.elab = linkonce_odr global i1 false
@sparrow__tls__open_client_s2706797692.elab = linkonce_odr global i1 false
@sparrow__tls__close_s4137191494.elab = linkonce_odr global i1 false
@sparrow__tls__last_failure_s3926599230.elab = linkonce_odr global i1 false
@sparrow__tls__is_active_s2251480440.elab = linkonce_odr global i1 false
@sparrow__tls__start_server_s3450594372.elab = linkonce_odr global i1 false
@sparrow__tls__start_client_s3993820098.elab = linkonce_odr global i1 false
@sparrow__tls__handshake_s2909406275.elab = linkonce_odr global i1 false
@sparrow__tls__receive_s4091191834.elab = linkonce_odr global i1 false
@sparrow__tls__has_pending_s2251480440.elab = linkonce_odr global i1 false
@sparrow__tls__send_s4091191834.elab = linkonce_odr global i1 false
@sparrow__tls__shut_down_s2909406275.elab = linkonce_odr global i1 false
@sparrow__tls__free_s2356184169.elab = linkonce_odr global i1 false
@sparrow__tls__negotiated_version_s3794030932.elab = linkonce_odr global i1 false
@sparrow__tls__negotiated_protocol_s2996809841.elab = linkonce_odr global i1 false
@sparrow__tls__last_failure_s2996809841.elab = linkonce_odr global i1 false
@sparrow__tls__ssl_ctx_use_certificate_chain_file_s4254534340.elab = linkonce_odr global i1 false
@sparrow__tls__ssl_ctx_use_private_key_file_s3437762323.elab = linkonce_odr global i1 false
@sparrow__tls__ssl_ctx_load_verify_locations_s2533466702.elab = linkonce_odr global i1 false
@sparrow__tls__ssl_set1_host_s4254534340.elab = linkonce_odr global i1 false
@sparrow__tls__version_number_s3095271573.elab = linkonce_odr global i1 false
@sparrow__tls__usable_s3862502820.elab = linkonce_odr global i1 false
@sparrow__tls__describe_s3716037368.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__tls__new_context_s4216611851.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [27 x i8] c"cannot create a TLS context", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [34 x i8] c"cannot set the minimum TLS version", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@sparrow__tls__select_protocol_s4245862539.elab = linkonce_odr global i1 false
@.str5 = private unnamed_addr constant [49 x i8] c"the certificate and key file names are not usable", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 49]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [28 x i8] c"cannot load the certificate ", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [28 x i8] c"cannot load the private key ", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [46 x i8] c"the private key does not match the certificate", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [33 x i8] c"the trust file name is not usable", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 33]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [29 x i8] c"cannot load the trusted roots", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@sparrow__tls__start_s3450594372.elab = linkonce_odr global i1 false
@.str11 = private unnamed_addr constant [27 x i8] c"cannot create a TLS session", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [43 x i8] c"cannot attach the TLS session to its socket", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 43]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [53 x i8] c"no usable host name to verify the certificate against", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 53]  ; static bounds for 1 dims
@sparrow__tls__classify_s3180638084.elab = linkonce_odr global i1 false
@sparrow__tls__inactive_s2909406275.elab = linkonce_odr global i1 false
@.str15 = private unnamed_addr constant [33 x i8] c"the TLS session was never started", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 33]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [20 x i8] c"TLS handshake failed", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [15 x i8] c"TLS read failed", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [16 x i8] c"TLS write failed", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [19 x i8] c"TLS shutdown failed", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@__agg1 = private unnamed_addr constant [12 x i8] [i8 2, i8 104, i8 50, i8 8, i8 104, i8 116, i8 116, i8 112, i8 47, i8 49, i8 46, i8 49]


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
  br i1 %stack.fits, label %L1086, label %L1085, !prof !1  ; stack extent probe
L1085:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1086
L1086:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1088, label %L1087, !prof !1
L1087:
  br label %L1089
L1089:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1088:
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
!9 = !{i8 0, i8 3}
!10 = !{i64 -1, i64 -9223372036854775808}
!11 = !{i8 0, i8 5}
!12 = !{i8 0, i8 -128}
!13 = !{i32 1, i32 -2147483648}
