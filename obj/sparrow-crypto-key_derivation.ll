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
; ---- Storage: the general heap, the collection pools, the stack probe,
;      the secondary stack ----
; new returns fresh storage, so it aliases nothing the caller holds.
; This is the storage that belongs to no collection -- the bounds of a
; library-level unconstrained array, and the allocator of a pooled
; collection whose created subtype outgrew the block -- so the only
; exhaustion it can report is the operating system's refusal.  A
; collection's own reservation is @__ada_collection_spare, and a
; collection sized by RM 13.2 'STORAGE_SIZE is counted object by object
; by its own @__rt_sscap global.
define linkonce_odr noalias ptr @__ada_allocate(i64 %size) uwtable {
entry:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %exhausted, label %ok
ok:
  ret ptr %p
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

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
@sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488.name = linkonce_odr constant [18 x i8] c"PKCS5_PBKDF2_HMAC\00"
@sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488(i64 %p0, i32 %p1, i64 %p2, i32 %p3, i32 %p4, i64 %p5, i32 %p6, i64 %p7) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488.name, ptr @sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i64 %p2, i32 %p3, i32 %p4, i64 %p5, i32 %p6, i64 %p7)
  ret i32 %result
}

@sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975.name = linkonce_odr constant [15 x i8] c"EVP_PBE_scrypt\00"
@sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4, i64 %p5, i64 %p6, i64 %p7, i64 %p8, i64 %p9) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975.name, ptr @sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4, i64 %p5, i64 %p6, i64 %p7, i64 %p8, i64 %p9)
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

  ; [sparrow-crypto-key_derivation.ads:6:4]
  ; CONST Max_Length : i32

; ============================================================
; FUNCTION Octets
  ; [sparrow-crypto-key_derivation.adb:22:4]
; ============================================================
define i320 @sparrow__crypto__key_derivation__octets_s3380353388({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %key_s12161 = alloca {ptr, ptr}
  %value_s12162 = alloca {ptr, ptr}
  %t5 = alloca [40 x i8]  ; record aggregate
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
  store {ptr, ptr} %p0, ptr %key_s12161
  store {ptr, ptr} %p1, ptr %value_s12162
  ; [sparrow-crypto-key_derivation.adb:23:7]
  ; RETURN from Octets
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %key_s12161
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %t7 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  store i64 %t7, ptr %t6
  %t10 = getelementptr i8, ptr %t5, i64 8  ; field
  store i32 5, ptr %t10
  %t12 = getelementptr i8, ptr %t5, i64 16  ; field
  ; apply Start_Of (function)
  %t13 = load {ptr, ptr}, ptr %value_s12162
  %t14 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t13)
  store i64 %t14, ptr %t12
  %t15 = getelementptr i8, ptr %t5, i64 24  ; field
  %t17 = load {ptr, ptr}, ptr %value_s12162
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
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
  store i64 %t28, ptr %t15
  %t29 = getelementptr i8, ptr %t5, i64 32  ; field
  %t30 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t30, ptr %t29
  %t31 = load i320, ptr %t5, align 1  ; the result travels in registers
  ret i320 %t31
}


; ============================================================
; FUNCTION Number
  ; [sparrow-crypto-key_derivation.adb:25:4]
; ============================================================
define i320 @sparrow__crypto__key_derivation__number_s2674860424({ptr, ptr} %p0, i64 %p1) inlinehint nounwind uwtable {
entry:
  %key_s12164 = alloca {ptr, ptr}
  %value_s12165 = alloca i64
  %t5 = alloca [40 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %key_s12164
  store i64 %p1, ptr %value_s12165
  ; [sparrow-crypto-key_derivation.adb:26:7]
  ; RETURN from Number
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %key_s12164
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %t7 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  store i64 %t7, ptr %t6
  %t10 = getelementptr i8, ptr %t5, i64 8  ; field
  store i32 2, ptr %t10
  %t12 = getelementptr i8, ptr %t5, i64 16  ; field
  %t13 = load i64, ptr %value_s12165
  store i64 %t13, ptr %t12
  %t14 = getelementptr i8, ptr %t5, i64 24  ; field
  %t15 = add i64 0, 4
  store i64 %t15, ptr %t14
  %t16 = getelementptr i8, ptr %t5, i64 32  ; field
  %t17 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t17, ptr %t16
  %t18 = load i320, ptr %t5, align 1  ; the result travels in registers
  ret i320 %t18
}


; ============================================================
; FUNCTION Text
  ; [sparrow-crypto-key_derivation.adb:28:4]
; ============================================================
define i320 @sparrow__crypto__key_derivation__text_s3380353388({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint nounwind uwtable {
entry:
  %key_s12167 = alloca {ptr, ptr}
  %value_s12168 = alloca {ptr, ptr}
  %t5 = alloca [40 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %key_s12167
  store {ptr, ptr} %p1, ptr %value_s12168
  ; [sparrow-crypto-key_derivation.adb:29:7]
  ; RETURN from Text
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %key_s12167
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %t7 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  store i64 %t7, ptr %t6
  %t10 = getelementptr i8, ptr %t5, i64 8  ; field
  store i32 4, ptr %t10
  %t12 = getelementptr i8, ptr %t5, i64 16  ; field
  %t14 = load {ptr, ptr}, ptr %value_s12168
  %a.data.15 = extractvalue {ptr, ptr} %t14, 0
  %t13 = ptrtoint ptr %a.data.15 to i64  ; 'ADDRESS (array data)
  store i64 %t13, ptr %t12
  %t16 = getelementptr i8, ptr %t5, i64 24  ; field
  %t18 = load {ptr, ptr}, ptr %value_s12168
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last to i64
  %t26 = sub i64 %t25, %t24
  %t27 = add i64 %t26, 1
  %t28 = icmp sgt i64 %t24, %t25
  %t29 = select i1 %t28, i64 0, i64 %t27
  %t30 = add i32 0, 1
  %t32 = sext i32 %t30 to i64
  %t33 = sub i64 %t29, %t32
  store i64 %t33, ptr %t16
  %t34 = getelementptr i8, ptr %t5, i64 32  ; field
  %t35 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t35, ptr %t34
  %t36 = load i320, ptr %t5, align 1  ; the result travels in registers
  ret i320 %t36
}

  ; [sparrow-crypto-key_derivation.adb:31:4]
  ; CONST End_Of_List : ptr
@sparrow__crypto__key_derivation__end_of_list = global [40 x i8] zeroinitializer, align 8
  ; [sparrow-crypto-key_derivation.adb:33:4]
  ; CONST Digest_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__digest_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:34:4]
  ; CONST Key_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__key_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:35:4]
  ; CONST Salt_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__salt_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:36:4]
  ; CONST Info_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__info_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:37:4]
  ; CONST Pass_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__pass_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:38:4]
  ; CONST Iter_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__iter_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:39:4]
  ; CONST Memcost_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__memcost_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:40:4]
  ; CONST Lanes_Key : {ptr, ptr}
@sparrow__crypto__key_derivation__lanes_key = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-crypto-key_derivation.adb:42:4]
  ; CONST Has_Argon2 : i8
@sparrow__crypto__key_derivation__has_argon2 = global i8 0, align 4

; ============================================================
; FUNCTION Argon2_Available
  ; [sparrow-crypto-key_derivation.adb:44:4]
; ============================================================
define i8 @sparrow__crypto__key_derivation__argon2_available_s2215151940() inlinehint nounwind uwtable {
entry:
  ; [sparrow-crypto-key_derivation.adb:44:49]
  ; RETURN from Argon2_Available
  %t5 = load i8, ptr @sparrow__crypto__key_derivation__has_argon2
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t5
}


; ============================================================
; FUNCTION Pbkdf2
  ; [sparrow-crypto-key_derivation.adb:46:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__key_derivation__pbkdf2_s2617018273(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3, i32 %p4) {
entry:
  %algorithm_s12179 = alloca i8
  %password_s12180 = alloca {ptr, ptr}
  %salt_s12181 = alloca {ptr, ptr}
  %iterations_s12182 = alloca i32
  %length_s12183 = alloca i32
  %result_s12184 = alloca {ptr, ptr}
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
  store i8 %p0, ptr %algorithm_s12179
  store {ptr, ptr} %p1, ptr %password_s12180
  store {ptr, ptr} %p2, ptr %salt_s12181
  store i32 %p3, ptr %iterations_s12182
  store i32 %p4, ptr %length_s12183
  ; [sparrow-crypto-key_derivation.adb:53:7]
  ; VAR Result : {ptr, ptr}
  %t5 = load i32, ptr %length_s12183, !range !7
  %t9 = icmp slt i32 1, 1
  %t10 = icmp sgt i32 %t5, 2147483647
  %t11 = or i1 %t9, %t10
  %t12 = icmp sle i32 1, %t5
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L11, label %L12, !prof !0
L11:
  br label %L13
L13:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index range not compatible with index subtype
  unreachable
L12:
  %t16 = sext i32 1 to i64
  %t17 = sext i32 %t5 to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = mul i64 %t21, 1
  %t23 = icmp ugt i64 %t22, 2147483647
  br i1 %t23, label %L14, label %L15, !prof !0
L14:
  br label %L16
L16:
  %t24 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t24)  ; array object size exceeds INTEGER range
  unreachable
L15:
  %stack.now.25 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.26 = ptrtoint ptr %stack.now.25 to i64
  %frame.reaches = sub i64 %stack.now.addr.26, %t22  ; where this frame reaches
  %stack.floor.28 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.29 = icmp ugt i64 %frame.reaches, %stack.floor.28
  br i1 %stack.fits.29, label %L18, label %L17, !prof !1  ; stack extent probe
L17:
  call void @__ada_stack_check(i64 %t22)  ; storage exhaustion check
  br label %L18
L18:
  %t30 = alloca i8, i64 %t22, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t30)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t5, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12184
  ; [sparrow-crypto-key_derivation.adb:55:7]
  ; IF statement
  ; -- evaluate condition
  ; apply PKCS5_PBKDF2_HMAC (function)
  ; apply Start_Of (function)
  %t36 = load {ptr, ptr}, ptr %password_s12180
  %t37 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t36)
  ; apply int (type conversion)
  %t39 = load {ptr, ptr}, ptr %password_s12180
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 -2147483648 to i64
  %t54 = sext i32 2147483647 to i64
  %t55 = icmp sge i64 %t50, %t53
  %t56 = icmp sle i64 %t50, %t54
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L21, label %L20, !prof !1
L20:
  br label %L13  ; bound check
L21:
  %t58 = trunc i64 %t50 to i32
  ; apply Start_Of (function)
  %t59 = load {ptr, ptr}, ptr %salt_s12181
  %t60 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t59)
  ; apply int (type conversion)
  %t62 = load {ptr, ptr}, ptr %salt_s12181
  %a.bounds.63 = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t76 = sext i32 -2147483648 to i64
  %t77 = sext i32 2147483647 to i64
  %t78 = icmp sge i64 %t73, %t76
  %t79 = icmp sle i64 %t73, %t77
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L23, label %L22, !prof !1
L22:
  br label %L13  ; bound check
L23:
  %t81 = trunc i64 %t73 to i32
  ; apply int (type conversion)
  %t82 = load i32, ptr %iterations_s12182, !range !7
  ; bound check omitted: the operands confine the value to int
  ; apply Digest_Of (function)
  %t83 = load i8, ptr %algorithm_s12179, !range !8
  %t84 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t83)
  ; apply int (type conversion)
  %t85 = load i32, ptr %length_s12183, !range !7
  ; bound check omitted: the operands confine the value to int
  %t87 = load {ptr, ptr}, ptr %result_s12184
  %a.data = extractvalue {ptr, ptr} %t87, 0
  %t86 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t89 = call i32 @sparrow__crypto__key_derivation__pkcs5_pbkdf2_hmac_s3394881488(i64 %t37, i32 %t58, i64 %t60, i32 %t81, i32 %t82, i64 %t84, i32 %t85, i64 %t86)
  %t90 = add i32 0, 1
  %t91 = icmp ne i32 %t89, %t90
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L24, label %L25  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L24:
  ; [sparrow-crypto-key_derivation.adb:58:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t94 = getelementptr [17 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.96)
  br label %L19
L25:
  br label %L19
  ; -- END IF
L19:
  ; [sparrow-crypto-key_derivation.adb:60:7]
  ; RETURN from Pbkdf2
  %t97 = load {ptr, ptr}, ptr %result_s12184
  %a.data.98 = extractvalue {ptr, ptr} %t97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = sext i32 %a1.first.101 to i64
  %t105 = sext i32 %a1.last.103 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = mul i64 %t109, 1
  %a.block.bytes = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; ============================================================
; FUNCTION Hkdf
  ; [sparrow-crypto-key_derivation.adb:63:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__key_derivation__hkdf_s3841259706(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i32 %p4) {
entry:
  %algorithm_s12185 = alloca i8
  %secret_s12186 = alloca {ptr, ptr}
  %salt_s12187 = alloca {ptr, ptr}
  %info_s12188 = alloca {ptr, ptr}
  %length_s12189 = alloca i32
  %name_s12190 = alloca {ptr, ptr}
  %t17 = alloca i8
  %t61 = alloca [200 x i8]  ; array aggregate (composite elems)
  %t65 = alloca i320, align 8  ; the result came back as a value
  %t70 = alloca i320, align 8  ; the result came back as a value
  %t75 = alloca i320, align 8  ; the result came back as a value
  %t80 = alloca i320, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L27, label %L26, !prof !1  ; stack extent probe
L26:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L27
L27:
  store i8 %p0, ptr %algorithm_s12185
  store {ptr, ptr} %p1, ptr %secret_s12186
  store {ptr, ptr} %p2, ptr %salt_s12187
  store {ptr, ptr} %p3, ptr %info_s12188
  store i32 %p4, ptr %length_s12189
  ; [sparrow-crypto-key_derivation.adb:70:7]
  ; CONST Name : {ptr, ptr}
  ; apply Name_Of (function)
  %t5 = load i8, ptr %algorithm_s12185, !range !8
  %t6 = call {ptr, ptr} @sparrow__crypto__libcrypto__name_of_s2201832625(i8 %t5)
  store {ptr, ptr} %t6, ptr %name_s12190  ; the object IS the result
  ; [sparrow-crypto-key_derivation.adb:72:7]
  ; RETURN from Hkdf
  ; apply Derive (function)
  %t7 = getelementptr [4 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 0, ptr %t17
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd3, 1
  %a.bounds.20 = extractvalue {ptr, ptr} %fat.19, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %a.data.25 = extractvalue {ptr, ptr} %fat.19, 0
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = sext i32 %a1.first.22 to i64
  %t33 = sext i32 %a1.last.24 to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = add i64 %t31, %t37
  %t39 = icmp eq i64 %t31, 0
  %t40 = select i1 %t39, i32 %a1.first.22, i32 %a1.first  ; result low (null-left → right's low)
  %t41 = sext i32 %t40 to i64
  %t42 = add i64 %t41, %t38
  %t43 = sub i64 %t42, 1  ; low + total_len - 1
  %t44 = sext i32 %a1.last.24 to i64
  %t45 = select i1 %t39, i64 %t44, i64 %t43  ; result high (null-left → right's high)
  %t46 = icmp ne i64 %t38, 0
  %t48 = sext i32 2147483647 to i64
  %t49 = icmp sgt i64 %t45, %t48
  %t50 = and i1 %t49, %t46  ; upper-bound check (non-null result)
  br i1 %t50, label %L28, label %L29, !prof !0
L28:
  br label %L30
L30:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t51)  ; catenation result upper bound exceeds index subtype
  unreachable
L29:
  %a.block.bytes = add i64 %t38, 8  ; bounds and elements together
  %a.bounds.53 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.54 = getelementptr i8, ptr %a.bounds.53, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.54, ptr %a.data, i64 %t31, i1 false)
  %t55 = getelementptr i8, ptr %a.data.54, i64 %t31
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %a.data.25, i64 %t37, i1 false)
  %t56 = trunc i64 %t45 to i32
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  store i32 %t40, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  store i32 %t56, ptr %a1.last.addr.58
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %a.data.54, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr %a.bounds.53, 1
  ; apply Text (function)
  %t62 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__digest_key
  %t63 = load {ptr, ptr}, ptr %name_s12190
  %t64 = call i320 @sparrow__crypto__key_derivation__text_s3380353388({ptr, ptr} %t62, {ptr, ptr} %t63)
  store i320 %t64, ptr %t65, align 8
  %t66 = getelementptr i8, ptr %t61, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr %t65, i64 40, i1 false)
  ; apply Octets (function)
  %t67 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__key_key
  %t68 = load {ptr, ptr}, ptr %secret_s12186
  %t69 = call i320 @sparrow__crypto__key_derivation__octets_s3380353388({ptr, ptr} %t67, {ptr, ptr} %t68)
  store i320 %t69, ptr %t70, align 8
  %t71 = getelementptr i8, ptr %t61, i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr %t71, ptr %t70, i64 40, i1 false)
  ; apply Octets (function)
  %t72 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__salt_key
  %t73 = load {ptr, ptr}, ptr %salt_s12187
  %t74 = call i320 @sparrow__crypto__key_derivation__octets_s3380353388({ptr, ptr} %t72, {ptr, ptr} %t73)
  store i320 %t74, ptr %t75, align 8
  %t76 = getelementptr i8, ptr %t61, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %t75, i64 40, i1 false)
  ; apply Octets (function)
  %t77 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__info_key
  %t78 = load {ptr, ptr}, ptr %info_s12188
  %t79 = call i320 @sparrow__crypto__key_derivation__octets_s3380353388({ptr, ptr} %t77, {ptr, ptr} %t78)
  store i320 %t79, ptr %t80, align 8
  %t81 = getelementptr i8, ptr %t61, i64 120
  call void @llvm.memcpy.p0.p0.i64(ptr %t81, ptr %t80, i64 40, i1 false)
  %t83 = getelementptr i8, ptr %t61, i64 160
  call void @llvm.memcpy.p0.p0.i64(ptr %t83, ptr @sparrow__crypto__key_derivation__end_of_list, i64 40, i1 false)
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.87
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 5, ptr %a1.last.addr.88
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr %a.bounds.slot, 1
  %t91 = load i32, ptr %length_s12189, !range !7
  %t92 = call {ptr, ptr} @sparrow__crypto__libcrypto__derive_s3889367366({ptr, ptr} %fat.60, {ptr, ptr} %fat.90, i32 %t91)
  %a.data.93 = extractvalue {ptr, ptr} %t92, 0
  %a.bounds.94 = extractvalue {ptr, ptr} %t92, 1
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
  %t105 = mul i64 %t104, 1
  %a.block.bytes.106 = add i64 %t105, 8  ; bounds and elements together
  %a.bounds.107 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.106)
  %a.data.108 = getelementptr i8, ptr %a.bounds.107, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.107, ptr %a.bounds.94, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.108, ptr %a.data.93, i64 %t105, i1 false)
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %a.data.108, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr %a.bounds.107, 1
  ret {ptr, ptr} %fat.110
}


; ============================================================
; FUNCTION Scrypt
  ; [sparrow-crypto-key_derivation.adb:78:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__key_derivation__scrypt_s2251599003({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2, i32 %p3, i32 %p4, i32 %p5) {
entry:
  %password_s12191 = alloca {ptr, ptr}
  %salt_s12192 = alloca {ptr, ptr}
  %length_s12193 = alloca i32
  %cost_s12194 = alloca i32
  %block_size_s12195 = alloca i32
  %parallelism_s12196 = alloca i32
  %n_s12197 = alloca i64
  %r_s12198 = alloca i64
  %p_s12199 = alloca i64
  %result_s12200 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L32, label %L31, !prof !1  ; stack extent probe
L31:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L32
L32:
  store {ptr, ptr} %p0, ptr %password_s12191
  store {ptr, ptr} %p1, ptr %salt_s12192
  store i32 %p2, ptr %length_s12193
  store i32 %p3, ptr %cost_s12194
  store i32 %p4, ptr %block_size_s12195
  store i32 %p5, ptr %parallelism_s12196
  ; [sparrow-crypto-key_derivation.adb:86:7]
  ; CONST N : i64
  %t5 = add i32 0, 2
  %t6 = load i32, ptr %cost_s12194, !range !9
  %t8 = sext i32 %t5 to i64
  %t9 = sext i32 %t6 to i64
  %t10 = icmp slt i64 %t9, 0
  br i1 %t10, label %L34, label %L33, !prof !0
L34:
  br label %L35
L35:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; negative exponent
  unreachable
L33:
  %t12 = icmp ult i64 %t9, 64
  %t13 = shl i64 1, %t9  ; 2 ** N
  %t14 = select i1 %t12, i64 %t13, i64 0
  store i64 %t14, ptr %n_s12197
  ; [sparrow-crypto-key_derivation.adb:87:7]
  ; CONST R : i64
  ; apply Unsigned_64 (type conversion)
  %t15 = load i32, ptr %block_size_s12195, !range !7
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t16 = zext i32 %t15 to i64
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t16, ptr %r_s12198
  ; [sparrow-crypto-key_derivation.adb:88:7]
  ; CONST P : i64
  ; apply Unsigned_64 (type conversion)
  %t17 = load i32, ptr %parallelism_s12196, !range !7
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t18 = zext i32 %t17 to i64
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t18, ptr %p_s12199
  ; [sparrow-crypto-key_derivation.adb:89:7]
  ; VAR Result : {ptr, ptr}
  %t19 = load i32, ptr %length_s12193, !range !7
  %t23 = icmp slt i32 1, 1
  %t24 = icmp sgt i32 %t19, 2147483647
  %t25 = or i1 %t23, %t24
  %t26 = icmp sle i32 1, %t19
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L36, label %L37, !prof !0
L36:
  br label %L35  ; index range not compatible with index subtype
L37:
  %t29 = sext i32 1 to i64
  %t30 = sext i32 %t19 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = mul i64 %t34, 1
  %t36 = icmp ugt i64 %t35, 2147483647
  br i1 %t36, label %L38, label %L39, !prof !0
L38:
  br label %L40
L40:
  %t37 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t37)  ; array object size exceeds INTEGER range
  unreachable
L39:
  %stack.now.38 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.39 = ptrtoint ptr %stack.now.38 to i64
  %frame.reaches = sub i64 %stack.now.addr.39, %t35  ; where this frame reaches
  %stack.floor.41 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.42 = icmp ugt i64 %frame.reaches, %stack.floor.41
  br i1 %stack.fits.42, label %L42, label %L41, !prof !1  ; stack extent probe
L41:
  call void @__ada_stack_check(i64 %t35)  ; storage exhaustion check
  br label %L42
L42:
  %t43 = alloca i8, i64 %t35, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t43)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t19, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t43, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12200
  ; [sparrow-crypto-key_derivation.adb:92:7]
  ; IF statement
  ; -- evaluate condition
  ; apply EVP_PBE_scrypt (function)
  ; apply Start_Of (function)
  %t49 = load {ptr, ptr}, ptr %password_s12191
  %t50 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t49)
  %t52 = load {ptr, ptr}, ptr %password_s12191
  %a.bounds = extractvalue {ptr, ptr} %t52, 1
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
  %t66 = icmp uge i64 %t63, 0
  %t67 = icmp sge i64 %t63, 0
  %t68 = and i1 %t67, %t66
  %t69 = icmp ule i64 %t63, 18446744073709551615
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L45, label %L44, !prof !1
L44:
  br label %L35  ; bound check
L45:
  ; apply Start_Of (function)
  %t71 = load {ptr, ptr}, ptr %salt_s12192
  %t72 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t71)
  %t74 = load {ptr, ptr}, ptr %salt_s12192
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
  %t88 = icmp uge i64 %t85, 0
  %t89 = icmp sge i64 %t85, 0
  %t90 = and i1 %t89, %t88
  %t91 = icmp ule i64 %t85, 18446744073709551615
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L47, label %L46, !prof !1
L46:
  br label %L35  ; bound check
L47:
  %t93 = load i64, ptr %n_s12197
  %t94 = load i64, ptr %r_s12198
  %t95 = load i64, ptr %p_s12199
  %t96 = add i32 0, 128
  %t97 = load i64, ptr %r_s12198
  %t99 = sext i32 %t96 to i64
  %t100 = mul i64 %t99, %t97
  %t101 = load i64, ptr %n_s12197
  %t102 = add i32 0, 2
  %t104 = sext i32 %t102 to i64
  %t105 = add i64 %t101, %t104
  %t106 = load i64, ptr %p_s12199
  %t108 = add i64 %t105, %t106
  %t110 = mul i64 %t100, %t108
  %t111 = add i32 0, 2
  %t112 = add i32 0, 20
  %t114 = sext i32 %t111 to i64
  %t115 = sext i32 %t112 to i64
  %t116 = icmp slt i64 %t115, 0
  br i1 %t116, label %L49, label %L48, !prof !0
L49:
  br label %L35  ; negative exponent
L48:
  %t117 = icmp ult i64 %t115, 64
  %t118 = shl i64 1, %t115  ; 2 ** N
  %t119 = select i1 %t117, i64 %t118, i64 0
  %t121 = add i64 %t110, %t119
  %t123 = load {ptr, ptr}, ptr %result_s12200
  %a.data = extractvalue {ptr, ptr} %t123, 0
  %t122 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  ; apply size_t (type conversion)
  %t125 = load i32, ptr %length_s12193, !range !7
  ; bound check omitted: the operands confine the value to size_t
  %t126 = zext i32 %t125 to i64
  %t127 = call i32 @sparrow__crypto__key_derivation__evp_pbe_scrypt_s3330096975(i64 %t50, i64 %t63, i64 %t72, i64 %t85, i64 %t93, i64 %t94, i64 %t95, i64 %t121, i64 %t122, i64 %t126)
  %t128 = add i32 0, 1
  %t129 = icmp ne i32 %t127, %t128
  %t130 = zext i1 %t129 to i8
  %t131 = icmp ne i8 %t130, 0
  br i1 %t131, label %L50, label %L51  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L50:
  ; [sparrow-crypto-key_derivation.adb:95:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t132 = getelementptr [14 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.133 = insertvalue {ptr, ptr} undef, ptr %t132, 0
  %fat.134 = insertvalue {ptr, ptr} %fat.data.133, ptr @.bnd4, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.134)
  br label %L43
L51:
  br label %L43
  ; -- END IF
L43:
  ; [sparrow-crypto-key_derivation.adb:97:7]
  ; RETURN from Scrypt
  %t135 = load {ptr, ptr}, ptr %result_s12200
  %a.data.136 = extractvalue {ptr, ptr} %t135, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %t142 = sext i32 %a1.first.139 to i64
  %t143 = sext i32 %a1.last.141 to i64
  %t144 = sub i64 %t143, %t142
  %t145 = add i64 %t144, 1
  %t146 = icmp sgt i64 %t142, %t143
  %t147 = select i1 %t146, i64 0, i64 %t145
  %t148 = mul i64 %t147, 1
  %a.block.bytes = add i64 %t148, 8  ; bounds and elements together
  %a.bounds.150 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.151 = getelementptr i8, ptr %a.bounds.150, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.150, ptr %a.bounds.137, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.151, ptr %a.data.136, i64 %t148, i1 false)
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %a.data.151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr %a.bounds.150, 1
  ret {ptr, ptr} %fat.153
}


; ============================================================
; FUNCTION Argon2id
  ; [sparrow-crypto-key_derivation.adb:100:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__key_derivation__argon2id_s2251599003({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2, i32 %p3, i32 %p4, i32 %p5) {
entry:
  %password_s12201 = alloca {ptr, ptr}
  %salt_s12202 = alloca {ptr, ptr}
  %length_s12203 = alloca i32
  %memory_s12204 = alloca i32
  %iterations_s12205 = alloca i32
  %lanes_s12206 = alloca i32
  %memory_value_s12207 = alloca i32
  %iterations_value_s12208 = alloca i32
  %lanes_value_s12209 = alloca i32
  %t18 = alloca i8
  %t62 = alloca [240 x i8]  ; array aggregate (composite elems)
  %t66 = alloca i320, align 8  ; the result came back as a value
  %t71 = alloca i320, align 8  ; the result came back as a value
  %t76 = alloca i320, align 8  ; the result came back as a value
  %t81 = alloca i320, align 8  ; the result came back as a value
  %t86 = alloca i320, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L53, label %L52, !prof !1  ; stack extent probe
L52:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L53
L53:
  store {ptr, ptr} %p0, ptr %password_s12201
  store {ptr, ptr} %p1, ptr %salt_s12202
  store i32 %p2, ptr %length_s12203
  store i32 %p3, ptr %memory_s12204
  store i32 %p4, ptr %iterations_s12205
  store i32 %p5, ptr %lanes_s12206
  ; [sparrow-crypto-key_derivation.adb:108:7]
  ; CONST Memory_Value : i32
  ; apply Unsigned_32 (type conversion)
  %t5 = load i32, ptr %memory_s12204, !range !10
  ; bound check omitted: the operands confine the value to Unsigned_32
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t5, ptr %memory_value_s12207
  ; [sparrow-crypto-key_derivation.adb:109:7]
  ; CONST Iterations_Value : i32
  ; apply Unsigned_32 (type conversion)
  %t6 = load i32, ptr %iterations_s12205, !range !11
  ; bound check omitted: the operands confine the value to Unsigned_32
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t6, ptr %iterations_value_s12208
  ; [sparrow-crypto-key_derivation.adb:110:7]
  ; CONST Lanes_Value : i32
  ; apply Unsigned_32 (type conversion)
  %t7 = load i32, ptr %lanes_s12206, !range !12
  ; bound check omitted: the operands confine the value to Unsigned_32
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t7, ptr %lanes_value_s12209
  ; [sparrow-crypto-key_derivation.adb:113:7]
  ; RETURN from Argon2id
  ; apply Derive (function)
  %t8 = getelementptr [8 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 0, ptr %t18
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd6, 1
  %a.bounds.21 = extractvalue {ptr, ptr} %fat.20, 1
  %a1.first.addr.22 = getelementptr inbounds i32, ptr %a.bounds.21, i32 0
  %a1.first.23 = load i32, ptr %a1.first.addr.22
  %a1.last.addr.24 = getelementptr inbounds i32, ptr %a.bounds.21, i32 1
  %a1.last.25 = load i32, ptr %a1.last.addr.24
  %a.data.26 = extractvalue {ptr, ptr} %fat.20, 0
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = sext i32 %a1.first.23 to i64
  %t34 = sext i32 %a1.last.25 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %t39 = add i64 %t32, %t38
  %t40 = icmp eq i64 %t32, 0
  %t41 = select i1 %t40, i32 %a1.first.23, i32 %a1.first  ; result low (null-left → right's low)
  %t42 = sext i32 %t41 to i64
  %t43 = add i64 %t42, %t39
  %t44 = sub i64 %t43, 1  ; low + total_len - 1
  %t45 = sext i32 %a1.last.25 to i64
  %t46 = select i1 %t40, i64 %t45, i64 %t44  ; result high (null-left → right's high)
  %t47 = icmp ne i64 %t39, 0
  %t49 = sext i32 2147483647 to i64
  %t50 = icmp sgt i64 %t46, %t49
  %t51 = and i1 %t50, %t47  ; upper-bound check (non-null result)
  br i1 %t51, label %L54, label %L55, !prof !0
L54:
  br label %L56
L56:
  %t52 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t52)  ; catenation result upper bound exceeds index subtype
  unreachable
L55:
  %a.block.bytes = add i64 %t39, 8  ; bounds and elements together
  %a.bounds.54 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.55 = getelementptr i8, ptr %a.bounds.54, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t32, i1 false)
  %t56 = getelementptr i8, ptr %a.data.55, i64 %t32
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data.26, i64 %t38, i1 false)
  %t57 = trunc i64 %t46 to i32
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  store i32 %t41, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  store i32 %t57, ptr %a1.last.addr.59
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr %a.bounds.54, 1
  ; apply Octets (function)
  %t63 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__pass_key
  %t64 = load {ptr, ptr}, ptr %password_s12201
  %t65 = call i320 @sparrow__crypto__key_derivation__octets_s3380353388({ptr, ptr} %t63, {ptr, ptr} %t64)
  store i320 %t65, ptr %t66, align 8
  %t67 = getelementptr i8, ptr %t62, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t67, ptr %t66, i64 40, i1 false)
  ; apply Octets (function)
  %t68 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__salt_key
  %t69 = load {ptr, ptr}, ptr %salt_s12202
  %t70 = call i320 @sparrow__crypto__key_derivation__octets_s3380353388({ptr, ptr} %t68, {ptr, ptr} %t69)
  store i320 %t70, ptr %t71, align 8
  %t72 = getelementptr i8, ptr %t62, i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %t71, i64 40, i1 false)
  ; apply Number (function)
  %t73 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__iter_key
  %t74 = ptrtoint ptr %iterations_value_s12208 to i64  ; 'ADDRESS
  %t75 = call i320 @sparrow__crypto__key_derivation__number_s2674860424({ptr, ptr} %t73, i64 %t74)
  store i320 %t75, ptr %t76, align 8
  %t77 = getelementptr i8, ptr %t62, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t77, ptr %t76, i64 40, i1 false)
  ; apply Number (function)
  %t78 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__memcost_key
  %t79 = ptrtoint ptr %memory_value_s12207 to i64  ; 'ADDRESS
  %t80 = call i320 @sparrow__crypto__key_derivation__number_s2674860424({ptr, ptr} %t78, i64 %t79)
  store i320 %t80, ptr %t81, align 8
  %t82 = getelementptr i8, ptr %t62, i64 120
  call void @llvm.memcpy.p0.p0.i64(ptr %t82, ptr %t81, i64 40, i1 false)
  ; apply Number (function)
  %t83 = load {ptr, ptr}, ptr @sparrow__crypto__key_derivation__lanes_key
  %t84 = ptrtoint ptr %lanes_value_s12209 to i64  ; 'ADDRESS
  %t85 = call i320 @sparrow__crypto__key_derivation__number_s2674860424({ptr, ptr} %t83, i64 %t84)
  store i320 %t85, ptr %t86, align 8
  %t87 = getelementptr i8, ptr %t62, i64 160
  call void @llvm.memcpy.p0.p0.i64(ptr %t87, ptr %t86, i64 40, i1 false)
  %t89 = getelementptr i8, ptr %t62, i64 200
  call void @llvm.memcpy.p0.p0.i64(ptr %t89, ptr @sparrow__crypto__key_derivation__end_of_list, i64 40, i1 false)
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.93
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 6, ptr %a1.last.addr.94
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr %a.bounds.slot, 1
  %t97 = load i32, ptr %length_s12203, !range !7
  %t98 = call {ptr, ptr} @sparrow__crypto__libcrypto__derive_s3889367366({ptr, ptr} %fat.61, {ptr, ptr} %fat.96, i32 %t97)
  %a.data.99 = extractvalue {ptr, ptr} %t98, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  %a1.last.104 = load i32, ptr %a1.last.addr.103
  %t105 = sext i32 %a1.first.102 to i64
  %t106 = sext i32 %a1.last.104 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = mul i64 %t110, 1
  %a.block.bytes.112 = add i64 %t111, 8  ; bounds and elements together
  %a.bounds.113 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.112)
  %a.data.114 = getelementptr i8, ptr %a.bounds.113, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.113, ptr %a.bounds.100, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.114, ptr %a.data.99, i64 %t111, i1 false)
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %a.data.114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr %a.bounds.113, 1
  ret {ptr, ptr} %fat.116
}


; Package body elaboration
define void @sparrow__crypto__key_derivation___elab() {
entry:
  %t27 = alloca i8
  %t103 = alloca i8
  %t178 = alloca i8
  %t253 = alloca i8
  %t328 = alloca i8
  %t403 = alloca i8
  %t478 = alloca i8
  %t553 = alloca i8
  %t628 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L58, label %L57, !prof !1  ; stack extent probe
L57:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L58
L58:
  ; elaborate End_Of_List
  %t6 = getelementptr i8, ptr @sparrow__crypto__key_derivation__end_of_list, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  store i64 0, ptr %t7
  %t9 = getelementptr i8, ptr %t6, i64 8  ; field
  %t10 = add i32 0, 0
  store i32 %t10, ptr %t9
  %t11 = getelementptr i8, ptr %t6, i64 16  ; field
  store i64 0, ptr %t11
  %t13 = getelementptr i8, ptr %t6, i64 24  ; field
  %t14 = add i64 0, 0
  store i64 %t14, ptr %t13
  %t15 = getelementptr i8, ptr %t6, i64 32  ; field
  %t16 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t16, ptr %t15
  ; elaborate Digest_Key
  %t17 = getelementptr [6 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 0, ptr %t27
  %fat.data.28 = insertvalue {ptr, ptr} undef, ptr %t27, 0
  %fat.29 = insertvalue {ptr, ptr} %fat.data.28, ptr @.bnd8, 1
  %a.bounds.30 = extractvalue {ptr, ptr} %fat.29, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %fat.29, 0
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = sext i32 %a1.first.32 to i64
  %t43 = sext i32 %a1.last.34 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = add i64 %t41, %t47
  %t49 = icmp eq i64 %t41, 0
  %t50 = select i1 %t49, i32 %a1.first.32, i32 %a1.first  ; result low (null-left → right's low)
  %t51 = sext i32 %t50 to i64
  %t52 = add i64 %t51, %t48
  %t53 = sub i64 %t52, 1  ; low + total_len - 1
  %t54 = sext i32 %a1.last.34 to i64
  %t55 = select i1 %t49, i64 %t54, i64 %t53  ; result high (null-left → right's high)
  %t56 = icmp ne i64 %t48, 0
  %t58 = sext i32 2147483647 to i64
  %t59 = icmp sgt i64 %t55, %t58
  %t60 = and i1 %t59, %t56  ; upper-bound check (non-null result)
  br i1 %t60, label %L59, label %L60, !prof !0
L59:
  br label %L61
L61:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; catenation result upper bound exceeds index subtype
  unreachable
L60:
  %a.block.bytes = add i64 %t48, 8  ; bounds and elements together
  %a.bounds.63 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.64 = getelementptr i8, ptr %a.bounds.63, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.64, ptr %a.data, i64 %t41, i1 false)
  %t65 = getelementptr i8, ptr %a.data.64, i64 %t41
  call void @llvm.memcpy.p0.p0.i64(ptr %t65, ptr %a.data.35, i64 %t47, i1 false)
  %t66 = trunc i64 %t55 to i32
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  store i32 %t50, ptr %a1.first.addr.67
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  store i32 %t66, ptr %a1.last.addr.68
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %a.data.64, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr %a.bounds.63, 1
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.70, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = sext i32 %a1.first.77 to i64
  %t81 = sext i32 %a1.last.79 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %t86 = call ptr @__ada_allocate (i64 %t85)
  %a.data.87 = extractvalue {ptr, ptr} %fat.70, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t86, ptr %a.data.87, i64 %t85, i1 false)
  %t88 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %t88, i32 0
  store i32 %a1.first.73, ptr %a1.first.addr.89
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %t88, i32 1
  store i32 %a1.last.75, ptr %a1.last.addr.90
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr %t88, 1
  store {ptr, ptr} %fat.92, ptr @sparrow__crypto__key_derivation__digest_key
  ; elaborate Key_Key
  %t93 = getelementptr [3 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.94 = insertvalue {ptr, ptr} undef, ptr %t93, 0
  %fat.95 = insertvalue {ptr, ptr} %fat.data.94, ptr @.bnd9, 1
  %a.bounds.97 = extractvalue {ptr, ptr} %fat.95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %a.data.102 = extractvalue {ptr, ptr} %fat.95, 0
  store i8 0, ptr %t103
  %fat.data.104 = insertvalue {ptr, ptr} undef, ptr %t103, 0
  %fat.105 = insertvalue {ptr, ptr} %fat.data.104, ptr @.bnd10, 1
  %a.bounds.106 = extractvalue {ptr, ptr} %fat.105, 1
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %a.bounds.106, i32 0
  %a1.first.108 = load i32, ptr %a1.first.addr.107
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.106, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %a.data.111 = extractvalue {ptr, ptr} %fat.105, 0
  %t112 = sext i32 %a1.first.99 to i64
  %t113 = sext i32 %a1.last.101 to i64
  %t114 = sub i64 %t113, %t112
  %t115 = add i64 %t114, 1
  %t116 = icmp sgt i64 %t112, %t113
  %t117 = select i1 %t116, i64 0, i64 %t115
  %t118 = sext i32 %a1.first.108 to i64
  %t119 = sext i32 %a1.last.110 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %t124 = add i64 %t117, %t123
  %t125 = icmp eq i64 %t117, 0
  %t126 = select i1 %t125, i32 %a1.first.108, i32 %a1.first.99  ; result low (null-left → right's low)
  %t127 = sext i32 %t126 to i64
  %t128 = add i64 %t127, %t124
  %t129 = sub i64 %t128, 1  ; low + total_len - 1
  %t130 = sext i32 %a1.last.110 to i64
  %t131 = select i1 %t125, i64 %t130, i64 %t129  ; result high (null-left → right's high)
  %t132 = icmp ne i64 %t124, 0
  %t134 = sext i32 2147483647 to i64
  %t135 = icmp sgt i64 %t131, %t134
  %t136 = and i1 %t135, %t132  ; upper-bound check (non-null result)
  br i1 %t136, label %L62, label %L63, !prof !0
L62:
  br label %L61  ; catenation result upper bound exceeds index subtype
L63:
  %a.block.bytes.137 = add i64 %t124, 8  ; bounds and elements together
  %a.bounds.138 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.137)
  %a.data.139 = getelementptr i8, ptr %a.bounds.138, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.139, ptr %a.data.102, i64 %t117, i1 false)
  %t140 = getelementptr i8, ptr %a.data.139, i64 %t117
  call void @llvm.memcpy.p0.p0.i64(ptr %t140, ptr %a.data.111, i64 %t123, i1 false)
  %t141 = trunc i64 %t131 to i32
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  store i32 %t126, ptr %a1.first.addr.142
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  store i32 %t141, ptr %a1.last.addr.143
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr %a.bounds.138, 1
  %a.bounds.146 = extractvalue {ptr, ptr} %fat.145, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.152 = load i32, ptr %a1.first.addr.151
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.154 = load i32, ptr %a1.last.addr.153
  %t155 = sext i32 %a1.first.152 to i64
  %t156 = sext i32 %a1.last.154 to i64
  %t157 = sub i64 %t156, %t155
  %t158 = add i64 %t157, 1
  %t159 = icmp sgt i64 %t155, %t156
  %t160 = select i1 %t159, i64 0, i64 %t158
  %t161 = call ptr @__ada_allocate (i64 %t160)
  %a.data.162 = extractvalue {ptr, ptr} %fat.145, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t161, ptr %a.data.162, i64 %t160, i1 false)
  %t163 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %t163, i32 0
  store i32 %a1.first.148, ptr %a1.first.addr.164
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %t163, i32 1
  store i32 %a1.last.150, ptr %a1.last.addr.165
  %fat.data.166 = insertvalue {ptr, ptr} undef, ptr %t161, 0
  %fat.167 = insertvalue {ptr, ptr} %fat.data.166, ptr %t163, 1
  store {ptr, ptr} %fat.167, ptr @sparrow__crypto__key_derivation__key_key
  ; elaborate Salt_Key
  %t168 = getelementptr [4 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.169 = insertvalue {ptr, ptr} undef, ptr %t168, 0
  %fat.170 = insertvalue {ptr, ptr} %fat.data.169, ptr @.bnd11, 1
  %a.bounds.172 = extractvalue {ptr, ptr} %fat.170, 1
  %a1.first.addr.173 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.174 = load i32, ptr %a1.first.addr.173
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.176 = load i32, ptr %a1.last.addr.175
  %a.data.177 = extractvalue {ptr, ptr} %fat.170, 0
  store i8 0, ptr %t178
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd12, 1
  %a.bounds.181 = extractvalue {ptr, ptr} %fat.180, 1
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.181, i32 0
  %a1.first.183 = load i32, ptr %a1.first.addr.182
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.181, i32 1
  %a1.last.185 = load i32, ptr %a1.last.addr.184
  %a.data.186 = extractvalue {ptr, ptr} %fat.180, 0
  %t187 = sext i32 %a1.first.174 to i64
  %t188 = sext i32 %a1.last.176 to i64
  %t189 = sub i64 %t188, %t187
  %t190 = add i64 %t189, 1
  %t191 = icmp sgt i64 %t187, %t188
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = sext i32 %a1.first.183 to i64
  %t194 = sext i32 %a1.last.185 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = add i64 %t192, %t198
  %t200 = icmp eq i64 %t192, 0
  %t201 = select i1 %t200, i32 %a1.first.183, i32 %a1.first.174  ; result low (null-left → right's low)
  %t202 = sext i32 %t201 to i64
  %t203 = add i64 %t202, %t199
  %t204 = sub i64 %t203, 1  ; low + total_len - 1
  %t205 = sext i32 %a1.last.185 to i64
  %t206 = select i1 %t200, i64 %t205, i64 %t204  ; result high (null-left → right's high)
  %t207 = icmp ne i64 %t199, 0
  %t209 = sext i32 2147483647 to i64
  %t210 = icmp sgt i64 %t206, %t209
  %t211 = and i1 %t210, %t207  ; upper-bound check (non-null result)
  br i1 %t211, label %L64, label %L65, !prof !0
L64:
  br label %L61  ; catenation result upper bound exceeds index subtype
L65:
  %a.block.bytes.212 = add i64 %t199, 8  ; bounds and elements together
  %a.bounds.213 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.212)
  %a.data.214 = getelementptr i8, ptr %a.bounds.213, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.214, ptr %a.data.177, i64 %t192, i1 false)
  %t215 = getelementptr i8, ptr %a.data.214, i64 %t192
  call void @llvm.memcpy.p0.p0.i64(ptr %t215, ptr %a.data.186, i64 %t198, i1 false)
  %t216 = trunc i64 %t206 to i32
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.213, i32 0
  store i32 %t201, ptr %a1.first.addr.217
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.213, i32 1
  store i32 %t216, ptr %a1.last.addr.218
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %a.data.214, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr %a.bounds.213, 1
  %a.bounds.221 = extractvalue {ptr, ptr} %fat.220, 1
  %a1.first.addr.222 = getelementptr inbounds i32, ptr %a.bounds.221, i32 0
  %a1.first.223 = load i32, ptr %a1.first.addr.222
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.225 = load i32, ptr %a1.last.addr.224
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.221, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %t230 = sext i32 %a1.first.227 to i64
  %t231 = sext i32 %a1.last.229 to i64
  %t232 = sub i64 %t231, %t230
  %t233 = add i64 %t232, 1
  %t234 = icmp sgt i64 %t230, %t231
  %t235 = select i1 %t234, i64 0, i64 %t233
  %t236 = call ptr @__ada_allocate (i64 %t235)
  %a.data.237 = extractvalue {ptr, ptr} %fat.220, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t236, ptr %a.data.237, i64 %t235, i1 false)
  %t238 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %t238, i32 0
  store i32 %a1.first.223, ptr %a1.first.addr.239
  %a1.last.addr.240 = getelementptr inbounds i32, ptr %t238, i32 1
  store i32 %a1.last.225, ptr %a1.last.addr.240
  %fat.data.241 = insertvalue {ptr, ptr} undef, ptr %t236, 0
  %fat.242 = insertvalue {ptr, ptr} %fat.data.241, ptr %t238, 1
  store {ptr, ptr} %fat.242, ptr @sparrow__crypto__key_derivation__salt_key
  ; elaborate Info_Key
  %t243 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %t243, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr @.bnd13, 1
  %a.bounds.247 = extractvalue {ptr, ptr} %fat.245, 1
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.247, i32 0
  %a1.first.249 = load i32, ptr %a1.first.addr.248
  %a1.last.addr.250 = getelementptr inbounds i32, ptr %a.bounds.247, i32 1
  %a1.last.251 = load i32, ptr %a1.last.addr.250
  %a.data.252 = extractvalue {ptr, ptr} %fat.245, 0
  store i8 0, ptr %t253
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %t253, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr @.bnd14, 1
  %a.bounds.256 = extractvalue {ptr, ptr} %fat.255, 1
  %a1.first.addr.257 = getelementptr inbounds i32, ptr %a.bounds.256, i32 0
  %a1.first.258 = load i32, ptr %a1.first.addr.257
  %a1.last.addr.259 = getelementptr inbounds i32, ptr %a.bounds.256, i32 1
  %a1.last.260 = load i32, ptr %a1.last.addr.259
  %a.data.261 = extractvalue {ptr, ptr} %fat.255, 0
  %t262 = sext i32 %a1.first.249 to i64
  %t263 = sext i32 %a1.last.251 to i64
  %t264 = sub i64 %t263, %t262
  %t265 = add i64 %t264, 1
  %t266 = icmp sgt i64 %t262, %t263
  %t267 = select i1 %t266, i64 0, i64 %t265
  %t268 = sext i32 %a1.first.258 to i64
  %t269 = sext i32 %a1.last.260 to i64
  %t270 = sub i64 %t269, %t268
  %t271 = add i64 %t270, 1
  %t272 = icmp sgt i64 %t268, %t269
  %t273 = select i1 %t272, i64 0, i64 %t271
  %t274 = add i64 %t267, %t273
  %t275 = icmp eq i64 %t267, 0
  %t276 = select i1 %t275, i32 %a1.first.258, i32 %a1.first.249  ; result low (null-left → right's low)
  %t277 = sext i32 %t276 to i64
  %t278 = add i64 %t277, %t274
  %t279 = sub i64 %t278, 1  ; low + total_len - 1
  %t280 = sext i32 %a1.last.260 to i64
  %t281 = select i1 %t275, i64 %t280, i64 %t279  ; result high (null-left → right's high)
  %t282 = icmp ne i64 %t274, 0
  %t284 = sext i32 2147483647 to i64
  %t285 = icmp sgt i64 %t281, %t284
  %t286 = and i1 %t285, %t282  ; upper-bound check (non-null result)
  br i1 %t286, label %L66, label %L67, !prof !0
L66:
  br label %L61  ; catenation result upper bound exceeds index subtype
L67:
  %a.block.bytes.287 = add i64 %t274, 8  ; bounds and elements together
  %a.bounds.288 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.287)
  %a.data.289 = getelementptr i8, ptr %a.bounds.288, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.289, ptr %a.data.252, i64 %t267, i1 false)
  %t290 = getelementptr i8, ptr %a.data.289, i64 %t267
  call void @llvm.memcpy.p0.p0.i64(ptr %t290, ptr %a.data.261, i64 %t273, i1 false)
  %t291 = trunc i64 %t281 to i32
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.288, i32 0
  store i32 %t276, ptr %a1.first.addr.292
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %a.bounds.288, i32 1
  store i32 %t291, ptr %a1.last.addr.293
  %fat.data.294 = insertvalue {ptr, ptr} undef, ptr %a.data.289, 0
  %fat.295 = insertvalue {ptr, ptr} %fat.data.294, ptr %a.bounds.288, 1
  %a.bounds.296 = extractvalue {ptr, ptr} %fat.295, 1
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.298 = load i32, ptr %a1.first.addr.297
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %a1.first.addr.301 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.302 = load i32, ptr %a1.first.addr.301
  %a1.last.addr.303 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.304 = load i32, ptr %a1.last.addr.303
  %t305 = sext i32 %a1.first.302 to i64
  %t306 = sext i32 %a1.last.304 to i64
  %t307 = sub i64 %t306, %t305
  %t308 = add i64 %t307, 1
  %t309 = icmp sgt i64 %t305, %t306
  %t310 = select i1 %t309, i64 0, i64 %t308
  %t311 = call ptr @__ada_allocate (i64 %t310)
  %a.data.312 = extractvalue {ptr, ptr} %fat.295, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t311, ptr %a.data.312, i64 %t310, i1 false)
  %t313 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %t313, i32 0
  store i32 %a1.first.298, ptr %a1.first.addr.314
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %t313, i32 1
  store i32 %a1.last.300, ptr %a1.last.addr.315
  %fat.data.316 = insertvalue {ptr, ptr} undef, ptr %t311, 0
  %fat.317 = insertvalue {ptr, ptr} %fat.data.316, ptr %t313, 1
  store {ptr, ptr} %fat.317, ptr @sparrow__crypto__key_derivation__info_key
  ; elaborate Pass_Key
  %t318 = getelementptr [4 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.319 = insertvalue {ptr, ptr} undef, ptr %t318, 0
  %fat.320 = insertvalue {ptr, ptr} %fat.data.319, ptr @.bnd15, 1
  %a.bounds.322 = extractvalue {ptr, ptr} %fat.320, 1
  %a1.first.addr.323 = getelementptr inbounds i32, ptr %a.bounds.322, i32 0
  %a1.first.324 = load i32, ptr %a1.first.addr.323
  %a1.last.addr.325 = getelementptr inbounds i32, ptr %a.bounds.322, i32 1
  %a1.last.326 = load i32, ptr %a1.last.addr.325
  %a.data.327 = extractvalue {ptr, ptr} %fat.320, 0
  store i8 0, ptr %t328
  %fat.data.329 = insertvalue {ptr, ptr} undef, ptr %t328, 0
  %fat.330 = insertvalue {ptr, ptr} %fat.data.329, ptr @.bnd16, 1
  %a.bounds.331 = extractvalue {ptr, ptr} %fat.330, 1
  %a1.first.addr.332 = getelementptr inbounds i32, ptr %a.bounds.331, i32 0
  %a1.first.333 = load i32, ptr %a1.first.addr.332
  %a1.last.addr.334 = getelementptr inbounds i32, ptr %a.bounds.331, i32 1
  %a1.last.335 = load i32, ptr %a1.last.addr.334
  %a.data.336 = extractvalue {ptr, ptr} %fat.330, 0
  %t337 = sext i32 %a1.first.324 to i64
  %t338 = sext i32 %a1.last.326 to i64
  %t339 = sub i64 %t338, %t337
  %t340 = add i64 %t339, 1
  %t341 = icmp sgt i64 %t337, %t338
  %t342 = select i1 %t341, i64 0, i64 %t340
  %t343 = sext i32 %a1.first.333 to i64
  %t344 = sext i32 %a1.last.335 to i64
  %t345 = sub i64 %t344, %t343
  %t346 = add i64 %t345, 1
  %t347 = icmp sgt i64 %t343, %t344
  %t348 = select i1 %t347, i64 0, i64 %t346
  %t349 = add i64 %t342, %t348
  %t350 = icmp eq i64 %t342, 0
  %t351 = select i1 %t350, i32 %a1.first.333, i32 %a1.first.324  ; result low (null-left → right's low)
  %t352 = sext i32 %t351 to i64
  %t353 = add i64 %t352, %t349
  %t354 = sub i64 %t353, 1  ; low + total_len - 1
  %t355 = sext i32 %a1.last.335 to i64
  %t356 = select i1 %t350, i64 %t355, i64 %t354  ; result high (null-left → right's high)
  %t357 = icmp ne i64 %t349, 0
  %t359 = sext i32 2147483647 to i64
  %t360 = icmp sgt i64 %t356, %t359
  %t361 = and i1 %t360, %t357  ; upper-bound check (non-null result)
  br i1 %t361, label %L68, label %L69, !prof !0
L68:
  br label %L61  ; catenation result upper bound exceeds index subtype
L69:
  %a.block.bytes.362 = add i64 %t349, 8  ; bounds and elements together
  %a.bounds.363 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.362)
  %a.data.364 = getelementptr i8, ptr %a.bounds.363, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.364, ptr %a.data.327, i64 %t342, i1 false)
  %t365 = getelementptr i8, ptr %a.data.364, i64 %t342
  call void @llvm.memcpy.p0.p0.i64(ptr %t365, ptr %a.data.336, i64 %t348, i1 false)
  %t366 = trunc i64 %t356 to i32
  %a1.first.addr.367 = getelementptr inbounds i32, ptr %a.bounds.363, i32 0
  store i32 %t351, ptr %a1.first.addr.367
  %a1.last.addr.368 = getelementptr inbounds i32, ptr %a.bounds.363, i32 1
  store i32 %t366, ptr %a1.last.addr.368
  %fat.data.369 = insertvalue {ptr, ptr} undef, ptr %a.data.364, 0
  %fat.370 = insertvalue {ptr, ptr} %fat.data.369, ptr %a.bounds.363, 1
  %a.bounds.371 = extractvalue {ptr, ptr} %fat.370, 1
  %a1.first.addr.372 = getelementptr inbounds i32, ptr %a.bounds.371, i32 0
  %a1.first.373 = load i32, ptr %a1.first.addr.372
  %a1.last.addr.374 = getelementptr inbounds i32, ptr %a.bounds.371, i32 1
  %a1.last.375 = load i32, ptr %a1.last.addr.374
  %a1.first.addr.376 = getelementptr inbounds i32, ptr %a.bounds.371, i32 0
  %a1.first.377 = load i32, ptr %a1.first.addr.376
  %a1.last.addr.378 = getelementptr inbounds i32, ptr %a.bounds.371, i32 1
  %a1.last.379 = load i32, ptr %a1.last.addr.378
  %t380 = sext i32 %a1.first.377 to i64
  %t381 = sext i32 %a1.last.379 to i64
  %t382 = sub i64 %t381, %t380
  %t383 = add i64 %t382, 1
  %t384 = icmp sgt i64 %t380, %t381
  %t385 = select i1 %t384, i64 0, i64 %t383
  %t386 = call ptr @__ada_allocate (i64 %t385)
  %a.data.387 = extractvalue {ptr, ptr} %fat.370, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t386, ptr %a.data.387, i64 %t385, i1 false)
  %t388 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.389 = getelementptr inbounds i32, ptr %t388, i32 0
  store i32 %a1.first.373, ptr %a1.first.addr.389
  %a1.last.addr.390 = getelementptr inbounds i32, ptr %t388, i32 1
  store i32 %a1.last.375, ptr %a1.last.addr.390
  %fat.data.391 = insertvalue {ptr, ptr} undef, ptr %t386, 0
  %fat.392 = insertvalue {ptr, ptr} %fat.data.391, ptr %t388, 1
  store {ptr, ptr} %fat.392, ptr @sparrow__crypto__key_derivation__pass_key
  ; elaborate Iter_Key
  %t393 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.394 = insertvalue {ptr, ptr} undef, ptr %t393, 0
  %fat.395 = insertvalue {ptr, ptr} %fat.data.394, ptr @.bnd17, 1
  %a.bounds.397 = extractvalue {ptr, ptr} %fat.395, 1
  %a1.first.addr.398 = getelementptr inbounds i32, ptr %a.bounds.397, i32 0
  %a1.first.399 = load i32, ptr %a1.first.addr.398
  %a1.last.addr.400 = getelementptr inbounds i32, ptr %a.bounds.397, i32 1
  %a1.last.401 = load i32, ptr %a1.last.addr.400
  %a.data.402 = extractvalue {ptr, ptr} %fat.395, 0
  store i8 0, ptr %t403
  %fat.data.404 = insertvalue {ptr, ptr} undef, ptr %t403, 0
  %fat.405 = insertvalue {ptr, ptr} %fat.data.404, ptr @.bnd18, 1
  %a.bounds.406 = extractvalue {ptr, ptr} %fat.405, 1
  %a1.first.addr.407 = getelementptr inbounds i32, ptr %a.bounds.406, i32 0
  %a1.first.408 = load i32, ptr %a1.first.addr.407
  %a1.last.addr.409 = getelementptr inbounds i32, ptr %a.bounds.406, i32 1
  %a1.last.410 = load i32, ptr %a1.last.addr.409
  %a.data.411 = extractvalue {ptr, ptr} %fat.405, 0
  %t412 = sext i32 %a1.first.399 to i64
  %t413 = sext i32 %a1.last.401 to i64
  %t414 = sub i64 %t413, %t412
  %t415 = add i64 %t414, 1
  %t416 = icmp sgt i64 %t412, %t413
  %t417 = select i1 %t416, i64 0, i64 %t415
  %t418 = sext i32 %a1.first.408 to i64
  %t419 = sext i32 %a1.last.410 to i64
  %t420 = sub i64 %t419, %t418
  %t421 = add i64 %t420, 1
  %t422 = icmp sgt i64 %t418, %t419
  %t423 = select i1 %t422, i64 0, i64 %t421
  %t424 = add i64 %t417, %t423
  %t425 = icmp eq i64 %t417, 0
  %t426 = select i1 %t425, i32 %a1.first.408, i32 %a1.first.399  ; result low (null-left → right's low)
  %t427 = sext i32 %t426 to i64
  %t428 = add i64 %t427, %t424
  %t429 = sub i64 %t428, 1  ; low + total_len - 1
  %t430 = sext i32 %a1.last.410 to i64
  %t431 = select i1 %t425, i64 %t430, i64 %t429  ; result high (null-left → right's high)
  %t432 = icmp ne i64 %t424, 0
  %t434 = sext i32 2147483647 to i64
  %t435 = icmp sgt i64 %t431, %t434
  %t436 = and i1 %t435, %t432  ; upper-bound check (non-null result)
  br i1 %t436, label %L70, label %L71, !prof !0
L70:
  br label %L61  ; catenation result upper bound exceeds index subtype
L71:
  %a.block.bytes.437 = add i64 %t424, 8  ; bounds and elements together
  %a.bounds.438 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.437)
  %a.data.439 = getelementptr i8, ptr %a.bounds.438, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.439, ptr %a.data.402, i64 %t417, i1 false)
  %t440 = getelementptr i8, ptr %a.data.439, i64 %t417
  call void @llvm.memcpy.p0.p0.i64(ptr %t440, ptr %a.data.411, i64 %t423, i1 false)
  %t441 = trunc i64 %t431 to i32
  %a1.first.addr.442 = getelementptr inbounds i32, ptr %a.bounds.438, i32 0
  store i32 %t426, ptr %a1.first.addr.442
  %a1.last.addr.443 = getelementptr inbounds i32, ptr %a.bounds.438, i32 1
  store i32 %t441, ptr %a1.last.addr.443
  %fat.data.444 = insertvalue {ptr, ptr} undef, ptr %a.data.439, 0
  %fat.445 = insertvalue {ptr, ptr} %fat.data.444, ptr %a.bounds.438, 1
  %a.bounds.446 = extractvalue {ptr, ptr} %fat.445, 1
  %a1.first.addr.447 = getelementptr inbounds i32, ptr %a.bounds.446, i32 0
  %a1.first.448 = load i32, ptr %a1.first.addr.447
  %a1.last.addr.449 = getelementptr inbounds i32, ptr %a.bounds.446, i32 1
  %a1.last.450 = load i32, ptr %a1.last.addr.449
  %a1.first.addr.451 = getelementptr inbounds i32, ptr %a.bounds.446, i32 0
  %a1.first.452 = load i32, ptr %a1.first.addr.451
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.446, i32 1
  %a1.last.454 = load i32, ptr %a1.last.addr.453
  %t455 = sext i32 %a1.first.452 to i64
  %t456 = sext i32 %a1.last.454 to i64
  %t457 = sub i64 %t456, %t455
  %t458 = add i64 %t457, 1
  %t459 = icmp sgt i64 %t455, %t456
  %t460 = select i1 %t459, i64 0, i64 %t458
  %t461 = call ptr @__ada_allocate (i64 %t460)
  %a.data.462 = extractvalue {ptr, ptr} %fat.445, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t461, ptr %a.data.462, i64 %t460, i1 false)
  %t463 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.464 = getelementptr inbounds i32, ptr %t463, i32 0
  store i32 %a1.first.448, ptr %a1.first.addr.464
  %a1.last.addr.465 = getelementptr inbounds i32, ptr %t463, i32 1
  store i32 %a1.last.450, ptr %a1.last.addr.465
  %fat.data.466 = insertvalue {ptr, ptr} undef, ptr %t461, 0
  %fat.467 = insertvalue {ptr, ptr} %fat.data.466, ptr %t463, 1
  store {ptr, ptr} %fat.467, ptr @sparrow__crypto__key_derivation__iter_key
  ; elaborate Memcost_Key
  %t468 = getelementptr [7 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.469 = insertvalue {ptr, ptr} undef, ptr %t468, 0
  %fat.470 = insertvalue {ptr, ptr} %fat.data.469, ptr @.bnd19, 1
  %a.bounds.472 = extractvalue {ptr, ptr} %fat.470, 1
  %a1.first.addr.473 = getelementptr inbounds i32, ptr %a.bounds.472, i32 0
  %a1.first.474 = load i32, ptr %a1.first.addr.473
  %a1.last.addr.475 = getelementptr inbounds i32, ptr %a.bounds.472, i32 1
  %a1.last.476 = load i32, ptr %a1.last.addr.475
  %a.data.477 = extractvalue {ptr, ptr} %fat.470, 0
  store i8 0, ptr %t478
  %fat.data.479 = insertvalue {ptr, ptr} undef, ptr %t478, 0
  %fat.480 = insertvalue {ptr, ptr} %fat.data.479, ptr @.bnd20, 1
  %a.bounds.481 = extractvalue {ptr, ptr} %fat.480, 1
  %a1.first.addr.482 = getelementptr inbounds i32, ptr %a.bounds.481, i32 0
  %a1.first.483 = load i32, ptr %a1.first.addr.482
  %a1.last.addr.484 = getelementptr inbounds i32, ptr %a.bounds.481, i32 1
  %a1.last.485 = load i32, ptr %a1.last.addr.484
  %a.data.486 = extractvalue {ptr, ptr} %fat.480, 0
  %t487 = sext i32 %a1.first.474 to i64
  %t488 = sext i32 %a1.last.476 to i64
  %t489 = sub i64 %t488, %t487
  %t490 = add i64 %t489, 1
  %t491 = icmp sgt i64 %t487, %t488
  %t492 = select i1 %t491, i64 0, i64 %t490
  %t493 = sext i32 %a1.first.483 to i64
  %t494 = sext i32 %a1.last.485 to i64
  %t495 = sub i64 %t494, %t493
  %t496 = add i64 %t495, 1
  %t497 = icmp sgt i64 %t493, %t494
  %t498 = select i1 %t497, i64 0, i64 %t496
  %t499 = add i64 %t492, %t498
  %t500 = icmp eq i64 %t492, 0
  %t501 = select i1 %t500, i32 %a1.first.483, i32 %a1.first.474  ; result low (null-left → right's low)
  %t502 = sext i32 %t501 to i64
  %t503 = add i64 %t502, %t499
  %t504 = sub i64 %t503, 1  ; low + total_len - 1
  %t505 = sext i32 %a1.last.485 to i64
  %t506 = select i1 %t500, i64 %t505, i64 %t504  ; result high (null-left → right's high)
  %t507 = icmp ne i64 %t499, 0
  %t509 = sext i32 2147483647 to i64
  %t510 = icmp sgt i64 %t506, %t509
  %t511 = and i1 %t510, %t507  ; upper-bound check (non-null result)
  br i1 %t511, label %L72, label %L73, !prof !0
L72:
  br label %L61  ; catenation result upper bound exceeds index subtype
L73:
  %a.block.bytes.512 = add i64 %t499, 8  ; bounds and elements together
  %a.bounds.513 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.512)
  %a.data.514 = getelementptr i8, ptr %a.bounds.513, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.514, ptr %a.data.477, i64 %t492, i1 false)
  %t515 = getelementptr i8, ptr %a.data.514, i64 %t492
  call void @llvm.memcpy.p0.p0.i64(ptr %t515, ptr %a.data.486, i64 %t498, i1 false)
  %t516 = trunc i64 %t506 to i32
  %a1.first.addr.517 = getelementptr inbounds i32, ptr %a.bounds.513, i32 0
  store i32 %t501, ptr %a1.first.addr.517
  %a1.last.addr.518 = getelementptr inbounds i32, ptr %a.bounds.513, i32 1
  store i32 %t516, ptr %a1.last.addr.518
  %fat.data.519 = insertvalue {ptr, ptr} undef, ptr %a.data.514, 0
  %fat.520 = insertvalue {ptr, ptr} %fat.data.519, ptr %a.bounds.513, 1
  %a.bounds.521 = extractvalue {ptr, ptr} %fat.520, 1
  %a1.first.addr.522 = getelementptr inbounds i32, ptr %a.bounds.521, i32 0
  %a1.first.523 = load i32, ptr %a1.first.addr.522
  %a1.last.addr.524 = getelementptr inbounds i32, ptr %a.bounds.521, i32 1
  %a1.last.525 = load i32, ptr %a1.last.addr.524
  %a1.first.addr.526 = getelementptr inbounds i32, ptr %a.bounds.521, i32 0
  %a1.first.527 = load i32, ptr %a1.first.addr.526
  %a1.last.addr.528 = getelementptr inbounds i32, ptr %a.bounds.521, i32 1
  %a1.last.529 = load i32, ptr %a1.last.addr.528
  %t530 = sext i32 %a1.first.527 to i64
  %t531 = sext i32 %a1.last.529 to i64
  %t532 = sub i64 %t531, %t530
  %t533 = add i64 %t532, 1
  %t534 = icmp sgt i64 %t530, %t531
  %t535 = select i1 %t534, i64 0, i64 %t533
  %t536 = call ptr @__ada_allocate (i64 %t535)
  %a.data.537 = extractvalue {ptr, ptr} %fat.520, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t536, ptr %a.data.537, i64 %t535, i1 false)
  %t538 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.539 = getelementptr inbounds i32, ptr %t538, i32 0
  store i32 %a1.first.523, ptr %a1.first.addr.539
  %a1.last.addr.540 = getelementptr inbounds i32, ptr %t538, i32 1
  store i32 %a1.last.525, ptr %a1.last.addr.540
  %fat.data.541 = insertvalue {ptr, ptr} undef, ptr %t536, 0
  %fat.542 = insertvalue {ptr, ptr} %fat.data.541, ptr %t538, 1
  store {ptr, ptr} %fat.542, ptr @sparrow__crypto__key_derivation__memcost_key
  ; elaborate Lanes_Key
  %t543 = getelementptr [5 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.544 = insertvalue {ptr, ptr} undef, ptr %t543, 0
  %fat.545 = insertvalue {ptr, ptr} %fat.data.544, ptr @.bnd21, 1
  %a.bounds.547 = extractvalue {ptr, ptr} %fat.545, 1
  %a1.first.addr.548 = getelementptr inbounds i32, ptr %a.bounds.547, i32 0
  %a1.first.549 = load i32, ptr %a1.first.addr.548
  %a1.last.addr.550 = getelementptr inbounds i32, ptr %a.bounds.547, i32 1
  %a1.last.551 = load i32, ptr %a1.last.addr.550
  %a.data.552 = extractvalue {ptr, ptr} %fat.545, 0
  store i8 0, ptr %t553
  %fat.data.554 = insertvalue {ptr, ptr} undef, ptr %t553, 0
  %fat.555 = insertvalue {ptr, ptr} %fat.data.554, ptr @.bnd22, 1
  %a.bounds.556 = extractvalue {ptr, ptr} %fat.555, 1
  %a1.first.addr.557 = getelementptr inbounds i32, ptr %a.bounds.556, i32 0
  %a1.first.558 = load i32, ptr %a1.first.addr.557
  %a1.last.addr.559 = getelementptr inbounds i32, ptr %a.bounds.556, i32 1
  %a1.last.560 = load i32, ptr %a1.last.addr.559
  %a.data.561 = extractvalue {ptr, ptr} %fat.555, 0
  %t562 = sext i32 %a1.first.549 to i64
  %t563 = sext i32 %a1.last.551 to i64
  %t564 = sub i64 %t563, %t562
  %t565 = add i64 %t564, 1
  %t566 = icmp sgt i64 %t562, %t563
  %t567 = select i1 %t566, i64 0, i64 %t565
  %t568 = sext i32 %a1.first.558 to i64
  %t569 = sext i32 %a1.last.560 to i64
  %t570 = sub i64 %t569, %t568
  %t571 = add i64 %t570, 1
  %t572 = icmp sgt i64 %t568, %t569
  %t573 = select i1 %t572, i64 0, i64 %t571
  %t574 = add i64 %t567, %t573
  %t575 = icmp eq i64 %t567, 0
  %t576 = select i1 %t575, i32 %a1.first.558, i32 %a1.first.549  ; result low (null-left → right's low)
  %t577 = sext i32 %t576 to i64
  %t578 = add i64 %t577, %t574
  %t579 = sub i64 %t578, 1  ; low + total_len - 1
  %t580 = sext i32 %a1.last.560 to i64
  %t581 = select i1 %t575, i64 %t580, i64 %t579  ; result high (null-left → right's high)
  %t582 = icmp ne i64 %t574, 0
  %t584 = sext i32 2147483647 to i64
  %t585 = icmp sgt i64 %t581, %t584
  %t586 = and i1 %t585, %t582  ; upper-bound check (non-null result)
  br i1 %t586, label %L74, label %L75, !prof !0
L74:
  br label %L61  ; catenation result upper bound exceeds index subtype
L75:
  %a.block.bytes.587 = add i64 %t574, 8  ; bounds and elements together
  %a.bounds.588 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.587)
  %a.data.589 = getelementptr i8, ptr %a.bounds.588, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.589, ptr %a.data.552, i64 %t567, i1 false)
  %t590 = getelementptr i8, ptr %a.data.589, i64 %t567
  call void @llvm.memcpy.p0.p0.i64(ptr %t590, ptr %a.data.561, i64 %t573, i1 false)
  %t591 = trunc i64 %t581 to i32
  %a1.first.addr.592 = getelementptr inbounds i32, ptr %a.bounds.588, i32 0
  store i32 %t576, ptr %a1.first.addr.592
  %a1.last.addr.593 = getelementptr inbounds i32, ptr %a.bounds.588, i32 1
  store i32 %t591, ptr %a1.last.addr.593
  %fat.data.594 = insertvalue {ptr, ptr} undef, ptr %a.data.589, 0
  %fat.595 = insertvalue {ptr, ptr} %fat.data.594, ptr %a.bounds.588, 1
  %a.bounds.596 = extractvalue {ptr, ptr} %fat.595, 1
  %a1.first.addr.597 = getelementptr inbounds i32, ptr %a.bounds.596, i32 0
  %a1.first.598 = load i32, ptr %a1.first.addr.597
  %a1.last.addr.599 = getelementptr inbounds i32, ptr %a.bounds.596, i32 1
  %a1.last.600 = load i32, ptr %a1.last.addr.599
  %a1.first.addr.601 = getelementptr inbounds i32, ptr %a.bounds.596, i32 0
  %a1.first.602 = load i32, ptr %a1.first.addr.601
  %a1.last.addr.603 = getelementptr inbounds i32, ptr %a.bounds.596, i32 1
  %a1.last.604 = load i32, ptr %a1.last.addr.603
  %t605 = sext i32 %a1.first.602 to i64
  %t606 = sext i32 %a1.last.604 to i64
  %t607 = sub i64 %t606, %t605
  %t608 = add i64 %t607, 1
  %t609 = icmp sgt i64 %t605, %t606
  %t610 = select i1 %t609, i64 0, i64 %t608
  %t611 = call ptr @__ada_allocate (i64 %t610)
  %a.data.612 = extractvalue {ptr, ptr} %fat.595, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t611, ptr %a.data.612, i64 %t610, i1 false)
  %t613 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.614 = getelementptr inbounds i32, ptr %t613, i32 0
  store i32 %a1.first.598, ptr %a1.first.addr.614
  %a1.last.addr.615 = getelementptr inbounds i32, ptr %t613, i32 1
  store i32 %a1.last.600, ptr %a1.last.addr.615
  %fat.data.616 = insertvalue {ptr, ptr} undef, ptr %t611, 0
  %fat.617 = insertvalue {ptr, ptr} %fat.data.616, ptr %t613, 1
  store {ptr, ptr} %fat.617, ptr @sparrow__crypto__key_derivation__lanes_key
  ; elaborate Has_Argon2
  ; apply Has_Kdf (function)
  %t618 = getelementptr [8 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.619 = insertvalue {ptr, ptr} undef, ptr %t618, 0
  %fat.620 = insertvalue {ptr, ptr} %fat.data.619, ptr @.bnd23, 1
  %a.bounds.622 = extractvalue {ptr, ptr} %fat.620, 1
  %a1.first.addr.623 = getelementptr inbounds i32, ptr %a.bounds.622, i32 0
  %a1.first.624 = load i32, ptr %a1.first.addr.623
  %a1.last.addr.625 = getelementptr inbounds i32, ptr %a.bounds.622, i32 1
  %a1.last.626 = load i32, ptr %a1.last.addr.625
  %a.data.627 = extractvalue {ptr, ptr} %fat.620, 0
  store i8 0, ptr %t628
  %fat.data.629 = insertvalue {ptr, ptr} undef, ptr %t628, 0
  %fat.630 = insertvalue {ptr, ptr} %fat.data.629, ptr @.bnd24, 1
  %a.bounds.631 = extractvalue {ptr, ptr} %fat.630, 1
  %a1.first.addr.632 = getelementptr inbounds i32, ptr %a.bounds.631, i32 0
  %a1.first.633 = load i32, ptr %a1.first.addr.632
  %a1.last.addr.634 = getelementptr inbounds i32, ptr %a.bounds.631, i32 1
  %a1.last.635 = load i32, ptr %a1.last.addr.634
  %a.data.636 = extractvalue {ptr, ptr} %fat.630, 0
  %t637 = sext i32 %a1.first.624 to i64
  %t638 = sext i32 %a1.last.626 to i64
  %t639 = sub i64 %t638, %t637
  %t640 = add i64 %t639, 1
  %t641 = icmp sgt i64 %t637, %t638
  %t642 = select i1 %t641, i64 0, i64 %t640
  %t643 = sext i32 %a1.first.633 to i64
  %t644 = sext i32 %a1.last.635 to i64
  %t645 = sub i64 %t644, %t643
  %t646 = add i64 %t645, 1
  %t647 = icmp sgt i64 %t643, %t644
  %t648 = select i1 %t647, i64 0, i64 %t646
  %t649 = add i64 %t642, %t648
  %t650 = icmp eq i64 %t642, 0
  %t651 = select i1 %t650, i32 %a1.first.633, i32 %a1.first.624  ; result low (null-left → right's low)
  %t652 = sext i32 %t651 to i64
  %t653 = add i64 %t652, %t649
  %t654 = sub i64 %t653, 1  ; low + total_len - 1
  %t655 = sext i32 %a1.last.635 to i64
  %t656 = select i1 %t650, i64 %t655, i64 %t654  ; result high (null-left → right's high)
  %t657 = icmp ne i64 %t649, 0
  %t659 = sext i32 2147483647 to i64
  %t660 = icmp sgt i64 %t656, %t659
  %t661 = and i1 %t660, %t657  ; upper-bound check (non-null result)
  br i1 %t661, label %L76, label %L77, !prof !0
L76:
  br label %L61  ; catenation result upper bound exceeds index subtype
L77:
  %a.block.bytes.662 = add i64 %t649, 8  ; bounds and elements together
  %a.bounds.663 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.662)
  %a.data.664 = getelementptr i8, ptr %a.bounds.663, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.664, ptr %a.data.627, i64 %t642, i1 false)
  %t665 = getelementptr i8, ptr %a.data.664, i64 %t642
  call void @llvm.memcpy.p0.p0.i64(ptr %t665, ptr %a.data.636, i64 %t648, i1 false)
  %t666 = trunc i64 %t656 to i32
  %a1.first.addr.667 = getelementptr inbounds i32, ptr %a.bounds.663, i32 0
  store i32 %t651, ptr %a1.first.addr.667
  %a1.last.addr.668 = getelementptr inbounds i32, ptr %a.bounds.663, i32 1
  store i32 %t666, ptr %a1.last.addr.668
  %fat.data.669 = insertvalue {ptr, ptr} undef, ptr %a.data.664, 0
  %fat.670 = insertvalue {ptr, ptr} %fat.data.669, ptr %a.bounds.663, 1
  %t671 = call i8 @sparrow__crypto__libcrypto__has_kdf_s3862502820({ptr, ptr} %fat.670)
  store i8 %t671, ptr @sparrow__crypto__key_derivation__has_argon2
  store i1 true, ptr @sparrow__crypto__key_derivation__argon2_available_s2215151940.elab  ; Argon2_Available body elaborated
  store i1 true, ptr @sparrow__crypto__key_derivation__pbkdf2_s2617018273.elab  ; Pbkdf2 body elaborated
  store i1 true, ptr @sparrow__crypto__key_derivation__hkdf_s3841259706.elab  ; Hkdf body elaborated
  store i1 true, ptr @sparrow__crypto__key_derivation__scrypt_s2251599003.elab  ; Scrypt body elaborated
  store i1 true, ptr @sparrow__crypto__key_derivation__argon2id_s2251599003.elab  ; Argon2id body elaborated
  store i1 true, ptr @sparrow__crypto__key_derivation.elab  ; Key_Derivation body elaborated
  ret void
}


; String constants
@sparrow__crypto__key_derivation.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__pbkdf2_s2617018273.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__hkdf_s3841259706.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__scrypt_s2251599003.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__argon2_available_s2215151940.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__argon2id_s2251599003.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__octets_s3380353388.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__number_s2674860424.elab = linkonce_odr global i1 false
@sparrow__crypto__key_derivation__text_s3380353388.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [17 x i8] c"PKCS5_PBKDF2_HMAC", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [4 x i8] c"HKDF", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [14 x i8] c"EVP_PBE_scrypt", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [8 x i8] c"ARGON2ID", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [6 x i8] c"digest", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [3 x i8] c"key", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [4 x i8] c"salt", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c"info", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [4 x i8] c"pass", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"iter", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [7 x i8] c"memcost", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [5 x i8] c"lanes", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [8 x i8] c"ARGON2ID", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L778, label %L777, !prof !1  ; stack extent probe
L777:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L778
L778:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L780, label %L779, !prof !1
L779:
  br label %L781
L781:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L780:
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
!7 = !{i32 1, i32 -2147483648}
!8 = !{i8 0, i8 6}
!9 = !{i32 1, i32 25}
!10 = !{i32 8, i32 4194305}
!11 = !{i32 1, i32 1001}
!12 = !{i32 1, i32 65}
!13 = !{i32 0, i32 -2147483648}
!14 = !{i8 0, i8 -128}
!15 = !{i8 0, i8 2}
!16 = !{i8 0, i8 3}
