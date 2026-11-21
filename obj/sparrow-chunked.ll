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
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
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

  ; [sparrow-chunked.ads:29:4]
  ; CONST Largest_Body : i32

; ============================================================
; FUNCTION New_Decoder
  ; [sparrow-chunked.ads:32:4]
; ============================================================
define i272 @sparrow__chunked__new_decoder_s4267621592(i64 %p0, i32 %p1) inlinehint {
entry:
  %max_body_length_s11919 = alloca i64
  %max_framing_s11920 = alloca i32
  %t5 = alloca [34 x i8]  ; record aggregate
  store i64 %p0, ptr %max_body_length_s11919
  store i32 %p1, ptr %max_framing_s11920
  ; [sparrow-chunked.ads:33:7]
  ; RETURN from New_Decoder
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  store i8 0, ptr %t6
  %t8 = getelementptr i8, ptr %t5, i64 1  ; field
  %t9 = add i64 0, 0
  %t12 = sext i32 0 to i64
  %t13 = icmp sge i64 %t9, %t12
  %t14 = icmp sle i64 %t9, 4611686018427387904
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L4, label %L3, !prof !1
L3:
  br label %L5
L5:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L4:
  store i64 %t9, ptr %t8
  %t17 = getelementptr i8, ptr %t5, i64 9  ; field
  %t18 = add i64 0, 0
  %t21 = sext i32 0 to i64
  %t22 = icmp sge i64 %t18, %t21
  %t23 = icmp sle i64 %t18, 4611686018427387904
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L7, label %L6, !prof !1
L6:
  br label %L5  ; bound check
L7:
  store i64 %t18, ptr %t17
  %t25 = getelementptr i8, ptr %t5, i64 17  ; field
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L9, label %L8, !prof !1
L8:
  br label %L5  ; bound check
L9:
  store i32 %t26, ptr %t25
  %t32 = getelementptr i8, ptr %t5, i64 21  ; field
  %t33 = load i64, ptr %max_body_length_s11919, !range !7
  store i64 %t33, ptr %t32
  %t34 = getelementptr i8, ptr %t5, i64 29  ; field
  %t35 = load i32, ptr %max_framing_s11920, !range !8
  store i32 %t35, ptr %t34
  %t36 = getelementptr i8, ptr %t5, i64 33  ; field
  store i8 0, ptr %t36
  %t38 = load i272, ptr %t5, align 1  ; the result travels in registers
  ret i272 %t38
}


; ============================================================
; FUNCTION Valid
  ; [sparrow-chunked.ads:36:4]
; ============================================================
define i8 @sparrow__chunked__valid_s2388912309(ptr nonnull readonly dereferenceable(34) %p0) inlinehint nounwind uwtable {
entry:
  %t39 = alloca i1  ; membership choices
  %this_s11922 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-chunked.ads:43:7]
  ; RETURN from Valid
  %t6 = getelementptr i8, ptr %this_s11922, i64 21  ; field
  %t7 = load i64, ptr %t6  ; .Body_Limit
  %t9 = icmp sle i64 %t7, 4611686018427387888
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check14
Landthen_check14:
  br i1 %t11, label %Landthen_right12, label %Landthen_done13
Landthen_right12:
  %t13 = getelementptr i8, ptr %this_s11922, i64 9  ; field
  %t14 = load i64, ptr %t13  ; .Decoded
  %t16 = getelementptr i8, ptr %this_s11922, i64 21  ; field
  %t17 = load i64, ptr %t16  ; .Body_Limit
  %t18 = icmp sle i64 %t14, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Landthen_merge15
Landthen_merge15:
  br label %Landthen_done13
Landthen_done13:
  %t21 = phi i1 [ false, %Landthen_check14 ], [ %t20, %Landthen_merge15 ]
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_check18
Landthen_check18:
  br i1 %t23, label %Landthen_right16, label %Landthen_done17
Landthen_right16:
  %t25 = getelementptr i8, ptr %this_s11922, i64 17  ; field
  %t26 = load i32, ptr %t25  ; .Framing
  %t28 = getelementptr i8, ptr %this_s11922, i64 29  ; field
  %t29 = load i32, ptr %t28  ; .Framing_Limit
  %t30 = icmp sle i32 %t26, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_merge19
Landthen_merge19:
  br label %Landthen_done17
Landthen_done17:
  %t33 = phi i1 [ false, %Landthen_check18 ], [ %t32, %Landthen_merge19 ]
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Landthen_check22
Landthen_check22:
  br i1 %t35, label %Landthen_right20, label %Landthen_done21
Landthen_right20:
  ; [sparrow-chunked.ads:40:17]
  ; IF expression (1 arm(s))
  ; -- condition of arm #1
  %t37 = getelementptr i8, ptr %this_s11922, i64 0  ; field
  %t38 = load i8, ptr %t37  ; .State
  store i1 true, ptr %t39
  %t41 = icmp eq i8 %t38, 2
  %t42 = xor i1 %t41, 1
  %t43 = load i1, ptr %t39
  %t44 = and i1 %t43, %t42
  store i1 %t44, ptr %t39
  %t45 = load i1, ptr %t39
  br i1 %t45, label %L25, label %L24  ; try the next choice while none has matched
L25:
  %t47 = icmp eq i8 %t38, 3
  %t48 = xor i1 %t47, 1
  %t49 = load i1, ptr %t39
  %t50 = and i1 %t49, %t48
  store i1 %t50, ptr %t39
  %t51 = load i1, ptr %t39
  br i1 %t51, label %L26, label %L24  ; try the next choice while none has matched
L26:
  %t53 = icmp eq i8 %t38, 4
  %t54 = xor i1 %t53, 1
  %t55 = load i1, ptr %t39
  %t56 = and i1 %t55, %t54
  store i1 %t56, ptr %t39
  br label %L24
L24:
  %t57 = load i1, ptr %t39
  %t58 = xor i1 %t57, 1
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L27, label %L28  ; IF expression condition
L27:
  %t62 = getelementptr i8, ptr %this_s11922, i64 1  ; field
  %t63 = load i64, ptr %t62  ; .Remaining
  %t65 = getelementptr i8, ptr %this_s11922, i64 21  ; field
  %t66 = load i64, ptr %t65  ; .Body_Limit
  %t68 = getelementptr i8, ptr %this_s11922, i64 9  ; field
  %t69 = load i64, ptr %t68  ; .Decoded
  %t71 = sub nsw i64 %t66, %t69  ; wrapping here is erroneous or impossible
  %t72 = icmp sle i64 %t63, %t71
  %t73 = zext i1 %t72 to i8
  br label %L29
L29:
  br label %L23
L28:
  ; -- no condition held and no else: the value is TRUE
  %t74 = add i8 0, 1
  br label %L30
L30:
  br label %L23
L23:
  %t75 = phi i8 [ %t73, %L29 ], [ %t74, %L30 ]
  %t76 = icmp ne i8 %t75, 0
  br label %Landthen_merge31
Landthen_merge31:
  br label %Landthen_done21
Landthen_done21:
  %t77 = phi i1 [ false, %Landthen_check22 ], [ %t76, %Landthen_merge31 ]
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br label %Landthen_check34
Landthen_check34:
  br i1 %t79, label %Landthen_right32, label %Landthen_done33
Landthen_right32:
  ; [sparrow-chunked.ads:42:17]
  ; IF expression (1 arm(s))
  ; -- condition of arm #1
  %t81 = getelementptr i8, ptr %this_s11922, i64 0  ; field
  %t82 = load i8, ptr %t81  ; .State
  %t84 = icmp eq i8 %t82, 4
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L36, label %L37  ; IF expression condition
L36:
  %t88 = getelementptr i8, ptr %this_s11922, i64 1  ; field
  %t89 = load i64, ptr %t88  ; .Remaining
  %t90 = add i32 0, 0
  %t92 = sext i32 %t90 to i64
  %t91 = icmp sgt i64 %t89, %t92
  %t93 = zext i1 %t91 to i8
  br label %L38
L38:
  br label %L35
L37:
  ; -- no condition held and no else: the value is TRUE
  %t94 = add i8 0, 1
  br label %L39
L39:
  br label %L35
L35:
  %t95 = phi i8 [ %t93, %L38 ], [ %t94, %L39 ]
  %t96 = icmp ne i8 %t95, 0
  br label %Landthen_merge40
Landthen_merge40:
  br label %Landthen_done33
Landthen_done33:
  %t97 = phi i1 [ false, %Landthen_check34 ], [ %t96, %Landthen_merge40 ]
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br label %Landthen_check43
Landthen_check43:
  br i1 %t99, label %Landthen_right41, label %Landthen_done42
Landthen_right41:
  ; [sparrow-chunked.ads:43:17]
  ; IF expression (1 arm(s))
  ; -- condition of arm #1
  %t101 = getelementptr i8, ptr %this_s11922, i64 0  ; field
  %t102 = load i8, ptr %t101  ; .State
  %t104 = icmp eq i8 %t102, 1
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br i1 %t106, label %L45, label %L46  ; IF expression condition
L45:
  %t108 = getelementptr i8, ptr %this_s11922, i64 1  ; field
  %t109 = load i64, ptr %t108  ; .Remaining
  %t111 = getelementptr i8, ptr %this_s11922, i64 21  ; field
  %t112 = load i64, ptr %t111  ; .Body_Limit
  %t113 = add i32 0, 15
  %t115 = sext i32 %t113 to i64
  %t116 = add nsw i64 %t112, %t115  ; wrapping here is erroneous or impossible
  %t117 = icmp sle i64 %t109, %t116
  %t118 = zext i1 %t117 to i8
  br label %L47
L47:
  br label %L44
L46:
  ; -- no condition held and no else: the value is TRUE
  %t119 = add i8 0, 1
  br label %L48
L48:
  br label %L44
L44:
  %t120 = phi i8 [ %t118, %L47 ], [ %t119, %L48 ]
  %t121 = icmp ne i8 %t120, 0
  br label %Landthen_merge49
Landthen_merge49:
  br label %Landthen_done42
Landthen_done42:
  %t122 = phi i1 [ false, %Landthen_check43 ], [ %t121, %Landthen_merge49 ]
  %t123 = zext i1 %t122 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t123
}


; ============================================================
; FUNCTION Hex_Value
  ; [sparrow-chunked.adb:5:4]
; ============================================================
define i32 @sparrow__chunked__hex_value_s3615789739(i8 %p0) inlinehint {
entry:
  %symbol_s11925 = alloca i8
  store i8 %p0, ptr %symbol_s11925
  ; [sparrow-chunked.adb:6:7]
  ; RETURN from Hex_Value
  ; [sparrow-chunked.adb:6:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %symbol_s11925
  ; -- dispatch 4 alternative(s): 22 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L56 [ i8 48, label %L53 i8 49, label %L53 i8 50, label %L53 i8 51, label %L53 i8 52, label %L53 i8 53, label %L53 i8 54, label %L53 i8 55, label %L53 i8 56, label %L53 i8 57, label %L53 i8 97, label %L54 i8 98, label %L54 i8 99, label %L54 i8 100, label %L54 i8 101, label %L54 i8 102, label %L54 i8 65, label %L55 i8 66, label %L55 i8 67, label %L55 i8 68, label %L55 i8 69, label %L55 i8 70, label %L55 ]
  ; -- CASE expression alternatives
L53:
  %t7 = load i8, ptr %symbol_s11925
  %t8 = zext i8 %t7 to i32
  %t10 = add i8 0, 48
  %t11 = zext i8 %t10 to i32
  %t13 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t8, i32 %t11)
  %t14 = extractvalue {i32, i1} %t13, 0
  %t15 = extractvalue {i32, i1} %t13, 1
  br i1 %t15, label %L57, label %L58, !prof !0
L57:
  br label %L59
L59:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; arithmetic overflow
  unreachable
L58:
  br label %L60
L60:
  br label %L52
L54:
  %t18 = load i8, ptr %symbol_s11925
  %t19 = zext i8 %t18 to i32
  %t21 = add i8 0, 97
  %t22 = zext i8 %t21 to i32
  %t24 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t19, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L61, label %L62, !prof !0
L61:
  br label %L59  ; arithmetic overflow
L62:
  %t27 = add i32 0, 10
  %t29 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t25, i32 %t27)
  %t30 = extractvalue {i32, i1} %t29, 0
  %t31 = extractvalue {i32, i1} %t29, 1
  br i1 %t31, label %L63, label %L64, !prof !0
L63:
  br label %L59  ; arithmetic overflow
L64:
  br label %L65
L65:
  br label %L52
L55:
  %t33 = load i8, ptr %symbol_s11925
  %t34 = zext i8 %t33 to i32
  %t36 = add i8 0, 65
  %t37 = zext i8 %t36 to i32
  %t39 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t34, i32 %t37)
  %t40 = extractvalue {i32, i1} %t39, 0
  %t41 = extractvalue {i32, i1} %t39, 1
  br i1 %t41, label %L66, label %L67, !prof !0
L66:
  br label %L59  ; arithmetic overflow
L67:
  %t42 = add i32 0, 10
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t40, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L68, label %L69, !prof !0
L68:
  br label %L59  ; arithmetic overflow
L69:
  br label %L70
L70:
  br label %L52
L56:
  %t47 = add i32 0, 0
  br label %L71
L71:
  br label %L52
L52:
  %t48 = phi i32 [ %t14, %L60 ], [ %t30, %L65 ], [ %t45, %L70 ], [ %t47, %L71 ]
  ret i32 %t48
}


; ============================================================
; PROCEDURE Decode
  ; [sparrow-chunked.adb:12:4]
; ============================================================
define void @sparrow__chunked__decode_s2643381909(ptr nonnull dereferenceable(34) %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(8) %p3) {
entry:
  %__frame_base = alloca i8, i64 48, align 16
  %received_s11927 = alloca {ptr, ptr}
  %position_s11930 = alloca i32
  %t32 = alloca i1  ; membership choices
  %run_s11933 = alloca i32
  %t103 = alloca [8 x i8]  ; record aggregate
  %symbol_s11934 = alloca i8, align 2
  %is_hex_s11935 = alloca i8, align 4
  %t233 = alloca i1  ; membership choices
  %t338 = alloca i1  ; membership choices
  %t375 = alloca i1  ; membership choices
  %t522 = alloca i1  ; membership choices
  ; Frame for nested function access
  %this_s11926 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  store {ptr, ptr} %p1, ptr %received_s11927
  %consumed_s11928 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %content_s11929 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-chunked.adb:13:7]
  ; VAR Position : i32
  store i1 true, ptr @fail_s11931.elab  ; Fail body elaborated
  ; [sparrow-chunked.adb:20:7]
  ; ASSIGN Content :=
  call void @llvm.memmove.p0.p0.i64(ptr %content_s11929, ptr @sparrow__encoding__empty, i64 8, i1 false)
  ; [sparrow-chunked.adb:21:7]
  ; ASSIGN Consumed :=
  %t9 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t9, ptr %consumed_s11928  ; assignment
  ; [sparrow-chunked.adb:22:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load {ptr, ptr}, ptr %received_s11927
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
  %t24 = add i32 0, 0
  %t26 = sext i32 %t24 to i64
  %t25 = icmp eq i64 %t23, %t26
  %t27 = zext i1 %t25 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_check77
Lorelse_check77:
  br i1 %t28, label %Lorelse_done76, label %Lorelse_right75
Lorelse_right75:
  %t30 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  %t31 = load i8, ptr %t30  ; .State
  store i1 true, ptr %t32
  %t34 = icmp eq i8 %t31, 11
  %t35 = xor i1 %t34, 1
  %t36 = load i1, ptr %t32
  %t37 = and i1 %t36, %t35
  store i1 %t37, ptr %t32
  %t38 = load i1, ptr %t32
  br i1 %t38, label %L79, label %L78  ; try the next choice while none has matched
L79:
  %t40 = icmp eq i8 %t31, 12
  %t41 = xor i1 %t40, 1
  %t42 = load i1, ptr %t32
  %t43 = and i1 %t42, %t41
  store i1 %t43, ptr %t32
  br label %L78
L78:
  %t44 = load i1, ptr %t32
  %t45 = xor i1 %t44, 1
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br label %Lorelse_merge80
Lorelse_merge80:
  br label %Lorelse_done76
Lorelse_done76:
  %t48 = phi i1 [ true, %Lorelse_check77 ], [ %t47, %Lorelse_merge80 ]
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L81, label %L82  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L81:
  ; [sparrow-chunked.adb:23:10]
  ; RETURN from Decode
  ret void
L82:
  br label %L74
  ; -- END IF
L74:
  ; [sparrow-chunked.adb:25:7]
  ; ASSIGN Position :=
  %t52 = load {ptr, ptr}, ptr %received_s11927
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  store i32 %a1.first.55, ptr %position_s11930  ; assignment
  ; [sparrow-chunked.adb:26:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L83
  ; -- loop header (L83)
L83:
  br label %L84
  ; -- loop body (L84)
L84:
  ; [sparrow-chunked.adb:28:10]
  ; IF statement
  ; -- evaluate condition
  %t59 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .State
  %t62 = icmp eq i8 %t60, 4
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L87, label %L88  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L87:
  ; [sparrow-chunked.adb:29:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-chunked.adb:30:16]
  ; CONST Run : i32
  ; apply POSITIVE (type conversion)
  %t67 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t68 = load i64, ptr %t67  ; .Remaining
  ; apply Body_Size (type conversion)
  %t70 = load {ptr, ptr}, ptr %received_s11927
  %a.bounds.71 = extractvalue {ptr, ptr} %t70, 1
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = load i32, ptr %position_s11930, !range !9
  %t76 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.73, i32 %t74)
  %t77 = extractvalue {i32, i1} %t76, 0
  %t78 = extractvalue {i32, i1} %t76, 1
  br i1 %t78, label %L89, label %L90, !prof !0
L89:
  br label %L91
L91:
  %t79 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t79)  ; arithmetic overflow
  unreachable
L90:
  %t80 = add i32 0, 1
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t77, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L92, label %L93, !prof !0
L92:
  br label %L91  ; arithmetic overflow
L93:
  %t87 = sext i32 %t83 to i64
  %t88 = sext i32 0 to i64
  %t89 = icmp sge i64 %t87, %t88
  %t90 = icmp sle i64 %t87, 4611686018427387904
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L95, label %L94, !prof !1
L94:
  br label %L91  ; bound check
L95:
  %t92 = sext i32 %t83 to i64
  %t93 = icmp slt i64 %t68, %t92
  %t65 = select i1 %t93, i64 %t68, i64 %t92  ; 'MIN
  %t96 = sext i32 1 to i64
  %t97 = sext i32 2147483647 to i64
  %t98 = icmp sge i64 %t65, %t96
  %t99 = icmp sle i64 %t65, %t97
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L97, label %L96, !prof !1
L96:
  br label %L91  ; bound check
L97:
  %t101 = trunc i64 %t65 to i32
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t101, ptr %run_s11933
  ; [sparrow-chunked.adb:33:16]
  ; ASSIGN Content :=
  %t104 = getelementptr i8, ptr %t103, i64 0  ; field
  %t105 = load i32, ptr %position_s11930, !range !9
  store i32 %t105, ptr %t104
  %t106 = getelementptr i8, ptr %t103, i64 4  ; field
  %t107 = load i32, ptr %position_s11930, !range !9
  %t108 = load i32, ptr %run_s11933, !range !9
  %t110 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t107, i32 %t108)
  %t111 = extractvalue {i32, i1} %t110, 0
  %t112 = extractvalue {i32, i1} %t110, 1
  br i1 %t112, label %L98, label %L99, !prof !0
L98:
  br label %L91  ; arithmetic overflow
L99:
  %t113 = add i32 0, 1
  %t115 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t111, i32 %t113)
  %t116 = extractvalue {i32, i1} %t115, 0
  %t117 = extractvalue {i32, i1} %t115, 1
  br i1 %t117, label %L100, label %L101, !prof !0
L100:
  br label %L91  ; arithmetic overflow
L101:
  store i32 %t116, ptr %t106
  call void @llvm.memmove.p0.p0.i64(ptr %content_s11929, ptr %t103, i64 8, i1 false)
  ; [sparrow-chunked.adb:34:16]
  ; ASSIGN .Remaining :=
  %t120 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t122 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t123 = load i64, ptr %t122  ; .Remaining
  ; apply Body_Size (type conversion)
  %t124 = load i32, ptr %run_s11933, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t125 = sext i32 %t124 to i64
  %t127 = sub nsw i64 %t123, %t125  ; wrapping here is erroneous or impossible
  %t130 = sext i32 0 to i64
  %t131 = icmp sge i64 %t127, %t130
  %t132 = icmp sle i64 %t127, 4611686018427387904
  %t133 = and i1 %t131, %t132
  br i1 %t133, label %L103, label %L102, !prof !1
L102:
  br label %L91  ; bound check
L103:
  store i64 %t127, ptr %t120  ; assignment
  ; [sparrow-chunked.adb:35:16]
  ; ASSIGN .Decoded :=
  %t135 = getelementptr i8, ptr %this_s11926, i64 9  ; field
  %t137 = getelementptr i8, ptr %this_s11926, i64 9  ; field
  %t138 = load i64, ptr %t137  ; .Decoded
  ; apply Body_Size (type conversion)
  %t139 = load i32, ptr %run_s11933, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t140 = sext i32 %t139 to i64
  %t142 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t138, i64 %t140)
  %t143 = extractvalue {i64, i1} %t142, 0
  %t144 = extractvalue {i64, i1} %t142, 1
  br i1 %t144, label %L104, label %L105, !prof !0
L104:
  br label %L91  ; arithmetic overflow
L105:
  %t147 = sext i32 0 to i64
  %t148 = icmp sge i64 %t143, %t147
  %t149 = icmp sle i64 %t143, 4611686018427387904
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L107, label %L106, !prof !1
L106:
  br label %L91  ; bound check
L107:
  store i64 %t143, ptr %t135  ; assignment
  ; [sparrow-chunked.adb:36:16]
  ; IF statement
  ; -- evaluate condition
  %t152 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t153 = load i64, ptr %t152  ; .Remaining
  %t154 = add i32 0, 0
  %t156 = sext i32 %t154 to i64
  %t155 = icmp eq i64 %t153, %t156
  %t157 = zext i1 %t155 to i8
  %t158 = icmp ne i8 %t157, 0
  br i1 %t158, label %L109, label %L110  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L109:
  ; [sparrow-chunked.adb:37:19]
  ; ASSIGN .State :=
  %t160 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 5, ptr %t160  ; assignment
  br label %L108
L110:
  br label %L108
  ; -- END IF
L108:
  ; [sparrow-chunked.adb:39:16]
  ; ASSIGN Consumed :=
  %t163 = getelementptr i8, ptr %content_s11929, i64 4  ; field
  %t164 = load i32, ptr %t163  ; .Last
  %t166 = load {ptr, ptr}, ptr %received_s11927
  %a.bounds.167 = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %t171 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t164, i32 %a1.first.169)
  %t172 = extractvalue {i32, i1} %t171, 0
  %t173 = extractvalue {i32, i1} %t171, 1
  br i1 %t173, label %L111, label %L112, !prof !0
L111:
  br label %L91  ; arithmetic overflow
L112:
  %t174 = add i32 0, 1
  %t176 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t172, i32 %t174)
  %t177 = extractvalue {i32, i1} %t176, 0
  %t178 = extractvalue {i32, i1} %t176, 1
  br i1 %t178, label %L113, label %L114, !prof !0
L113:
  br label %L91  ; arithmetic overflow
L114:
  %t182 = icmp sge i32 %t177, 0
  %t183 = icmp sle i32 %t177, 2147483647
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L116, label %L115, !prof !1
L115:
  br label %L91  ; bound check
L116:
  store i32 %t177, ptr %consumed_s11928  ; assignment
  ; [sparrow-chunked.adb:40:16]
  ; RETURN from Decode
  ret void
L88:
  br label %L86
  ; -- END IF
L86:
  ; [sparrow-chunked.adb:45:10]
  ; IF statement
  ; -- evaluate condition
  %t186 = getelementptr i8, ptr %this_s11926, i64 17  ; field
  %t187 = load i32, ptr %t186  ; .Framing
  %t189 = getelementptr i8, ptr %this_s11926, i64 29  ; field
  %t190 = load i32, ptr %t189  ; .Framing_Limit
  %t191 = icmp eq i32 %t187, %t190
  %t192 = zext i1 %t191 to i8
  %t193 = icmp ne i8 %t192, 0
  br i1 %t193, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-chunked.adb:46:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 1)
  br label %L117
L119:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:48:13]
  ; ASSIGN .Framing :=
  %t196 = getelementptr i8, ptr %this_s11926, i64 17  ; field
  %t198 = getelementptr i8, ptr %this_s11926, i64 17  ; field
  %t199 = load i32, ptr %t198  ; .Framing
  %t200 = add i32 0, 1
  %t202 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t199, i32 %t200)
  %t203 = extractvalue {i32, i1} %t202, 0
  %t204 = extractvalue {i32, i1} %t202, 1
  br i1 %t204, label %L120, label %L121, !prof !0
L120:
  br label %L91  ; arithmetic overflow
L121:
  %t207 = icmp sge i32 %t203, 0
  %t208 = icmp sle i32 %t203, 2147483647
  %t209 = and i1 %t207, %t208
  br i1 %t209, label %L123, label %L122, !prof !1
L122:
  br label %L91  ; bound check
L123:
  store i32 %t203, ptr %t196  ; assignment
  ; [sparrow-chunked.adb:49:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-chunked.adb:50:16]
  ; CONST Symbol : i8
  ; apply Received (symbol)
  %t210 = load {ptr, ptr}, ptr %received_s11927
  %a.data = extractvalue {ptr, ptr} %t210, 0
  %a.bounds.212 = extractvalue {ptr, ptr} %t210, 1
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.212, i32 0
  %a1.first.214 = load i32, ptr %a1.first.addr.213
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.212, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  %t217 = load i32, ptr %position_s11930, !range !9
  %a.last = sext i32 %t217 to i64
  %t219 = sext i32 %a1.first.214 to i64
  %t220 = sext i32 %a1.last.216 to i64
  %index.offset = sub i64 %a.last, %t219  ; index - first
  %t222 = sub i64 %t220, %t219
  %t223 = add i64 %t222, 1
  %t224 = icmp slt i64 %t223, 1
  %index.room = select i1 %t224, i64 0, i64 %t223  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L124, label %L125, !prof !0
L124:
  br label %L91  ; index check failed
L125:
  %t227 = sext i32 %t217 to i64
  %t228 = sext i32 %a1.first.214 to i64
  %elt.offset = sub nsw i64 %t227, %t228  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt, ptr %symbol_s11934
  ; [sparrow-chunked.adb:51:16]
  ; CONST Is_Hex : i8
  %t232 = load i8, ptr %symbol_s11934
  store i1 true, ptr %t233
  %t234 = add i8 0, 48
  %t235 = add i8 0, 57
  %t236 = zext i8 %t232 to i32
  %t237 = zext i8 %t234 to i32
  %t238 = zext i8 %t235 to i32
  %t239 = icmp sge i32 %t236, %t237
  %t240 = icmp sle i32 %t236, %t238
  %t241 = and i1 %t239, %t240
  %t242 = xor i1 %t241, 1
  %t243 = load i1, ptr %t233
  %t244 = and i1 %t243, %t242
  store i1 %t244, ptr %t233
  %t245 = load i1, ptr %t233
  br i1 %t245, label %L127, label %L126  ; try the next choice while none has matched
L127:
  %t246 = add i8 0, 97
  %t247 = add i8 0, 102
  %t248 = zext i8 %t232 to i32
  %t249 = zext i8 %t246 to i32
  %t250 = zext i8 %t247 to i32
  %t251 = icmp sge i32 %t248, %t249
  %t252 = icmp sle i32 %t248, %t250
  %t253 = and i1 %t251, %t252
  %t254 = xor i1 %t253, 1
  %t255 = load i1, ptr %t233
  %t256 = and i1 %t255, %t254
  store i1 %t256, ptr %t233
  %t257 = load i1, ptr %t233
  br i1 %t257, label %L128, label %L126  ; try the next choice while none has matched
L128:
  %t258 = add i8 0, 65
  %t259 = add i8 0, 70
  %t260 = zext i8 %t232 to i32
  %t261 = zext i8 %t258 to i32
  %t262 = zext i8 %t259 to i32
  %t263 = icmp sge i32 %t260, %t261
  %t264 = icmp sle i32 %t260, %t262
  %t265 = and i1 %t263, %t264
  %t266 = xor i1 %t265, 1
  %t267 = load i1, ptr %t233
  %t268 = and i1 %t267, %t266
  store i1 %t268, ptr %t233
  br label %L126
L126:
  %t269 = load i1, ptr %t233
  %t270 = xor i1 %t269, 1
  %t271 = zext i1 %t270 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t271, ptr %is_hex_s11935
  ; [sparrow-chunked.adb:53:16]
  ; CASE statement
  ; -- evaluate selector expression
  %t273 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  %t274 = load i8, ptr %t273  ; .State
  ; -- dispatch 11 alternative(s): 13 switch entry(s), 0 range compare(s)
  switch i8 %t274, label %L129 [ i8 0, label %L130 i8 1, label %L131 i8 2, label %L132 i8 3, label %L133 i8 5, label %L134 i8 6, label %L135 i8 7, label %L136 i8 8, label %L137 i8 9, label %L138 i8 10, label %L139 i8 4, label %L140 i8 11, label %L140 i8 12, label %L140 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L130)
L130:
  ; [sparrow-chunked.adb:55:22]
  ; IF statement
  ; -- evaluate condition
  %t275 = load i8, ptr %is_hex_s11935, !range !10
  %t276 = icmp ne i8 %t275, 0
  br i1 %t276, label %L142, label %L143  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L142:
  ; [sparrow-chunked.adb:56:25]
  ; ASSIGN .Remaining :=
  %t278 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  ; apply Body_Size (type conversion)
  ; apply Hex_Value (function)
  %t279 = load i8, ptr %symbol_s11934
  %t282 = zext i8 %t279 to i32
  %t283 = icmp sge i32 %t282, 0
  %t284 = icmp sle i32 %t282, 255
  %t285 = and i1 %t283, %t284
  br i1 %t285, label %L145, label %L144, !prof !1
L144:
  br label %L91  ; bound check
L145:
  %t286 = call i32 @sparrow__chunked__hex_value_s3615789739(i8 %t279)
  ; bound check omitted: the operands confine the value to Long
  %t287 = sext i32 %t286 to i64
  ; bound check omitted: the operands confine the value to Long
  store i64 %t287, ptr %t278  ; assignment
  ; [sparrow-chunked.adb:57:25]
  ; ASSIGN .State :=
  %t289 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 1, ptr %t289  ; assignment
  br label %L141
L143:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:59:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L141
  ; -- END IF
L141:
  br label %L129
  ; -- alternative #2 body (L131)
L131:
  ; [sparrow-chunked.adb:62:22]
  ; IF statement
  ; -- evaluate condition
  %t292 = load i8, ptr %is_hex_s11935, !range !10
  %t293 = icmp ne i8 %t292, 0
  br i1 %t293, label %L147, label %L148  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L147:
  ; [sparrow-chunked.adb:63:25]
  ; IF statement
  ; -- evaluate condition
  %t295 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t296 = load i64, ptr %t295  ; .Remaining
  %t298 = getelementptr i8, ptr %this_s11926, i64 21  ; field
  %t299 = load i64, ptr %t298  ; .Body_Limit
  %t300 = add i32 0, 16
  %t302 = sext i32 %t300 to i64
  %t301 = udiv i64 %t299, %t302
  %t303 = icmp sgt i64 %t296, %t301
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L150, label %L151  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L150:
  ; [sparrow-chunked.adb:64:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 1)
  br label %L149
L151:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:66:28]
  ; ASSIGN .Remaining :=
  %t308 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t310 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t311 = load i64, ptr %t310  ; .Remaining
  %t312 = add i32 0, 16
  %t314 = sext i32 %t312 to i64
  %t315 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t311, i64 %t314)
  %t316 = extractvalue {i64, i1} %t315, 0
  %t317 = extractvalue {i64, i1} %t315, 1
  br i1 %t317, label %L152, label %L153, !prof !0
L152:
  br label %L91  ; arithmetic overflow
L153:
  ; apply Body_Size (type conversion)
  ; apply Hex_Value (function)
  %t318 = load i8, ptr %symbol_s11934
  %t321 = zext i8 %t318 to i32
  %t322 = icmp sge i32 %t321, 0
  %t323 = icmp sle i32 %t321, 255
  %t324 = and i1 %t322, %t323
  br i1 %t324, label %L155, label %L154, !prof !1
L154:
  br label %L91  ; bound check
L155:
  %t325 = call i32 @sparrow__chunked__hex_value_s3615789739(i8 %t318)
  ; bound check omitted: the operands confine the value to Long
  %t326 = sext i32 %t325 to i64
  %t328 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t316, i64 %t326)
  %t329 = extractvalue {i64, i1} %t328, 0
  %t330 = extractvalue {i64, i1} %t328, 1
  br i1 %t330, label %L156, label %L157, !prof !0
L156:
  br label %L91  ; arithmetic overflow
L157:
  %t333 = sext i32 0 to i64
  %t334 = icmp sge i64 %t329, %t333
  %t335 = icmp sle i64 %t329, 4611686018427387904
  %t336 = and i1 %t334, %t335
  br i1 %t336, label %L159, label %L158, !prof !1
L158:
  br label %L91  ; bound check
L159:
  store i64 %t329, ptr %t308  ; assignment
  br label %L149
  ; -- END IF
L149:
  br label %L146

  ; -- ELSIF #1
  ; [sparrow-chunked.adb:68:22]
L148:
  %t337 = load i8, ptr %symbol_s11934
  store i1 true, ptr %t338
  %t339 = add i8 0, 59
  %t340 = icmp eq i8 %t337, %t339
  %t341 = xor i1 %t340, 1
  %t342 = load i1, ptr %t338
  %t343 = and i1 %t342, %t341
  store i1 %t343, ptr %t338
  %t344 = load i1, ptr %t338
  br i1 %t344, label %L161, label %L160  ; try the next choice while none has matched
L161:
  %t345 = add i8 0, 32
  %t346 = icmp eq i8 %t337, %t345
  %t347 = xor i1 %t346, 1
  %t348 = load i1, ptr %t338
  %t349 = and i1 %t348, %t347
  store i1 %t349, ptr %t338
  %t350 = load i1, ptr %t338
  br i1 %t350, label %L162, label %L160  ; try the next choice while none has matched
L162:
  %t352 = icmp eq i8 %t337, 9
  %t353 = xor i1 %t352, 1
  %t354 = load i1, ptr %t338
  %t355 = and i1 %t354, %t353
  store i1 %t355, ptr %t338
  br label %L160
L160:
  %t356 = load i1, ptr %t338
  %t357 = xor i1 %t356, 1
  %t358 = zext i1 %t357 to i8
  %t359 = icmp ne i8 %t358, 0
  br i1 %t359, label %L163, label %L164  ; ELSIF cond
L163:
  ; [sparrow-chunked.adb:69:25]
  ; ASSIGN .State :=
  %t361 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 2, ptr %t361  ; assignment
  br label %L146

  ; -- ELSIF #2
  ; [sparrow-chunked.adb:70:22]
L164:
  %t363 = load i8, ptr %symbol_s11934
  %t365 = icmp eq i8 %t363, 13
  %t366 = zext i1 %t365 to i8
  %t367 = icmp ne i8 %t366, 0
  br i1 %t367, label %L165, label %L166  ; ELSIF cond
L165:
  ; [sparrow-chunked.adb:71:25]
  ; ASSIGN .State :=
  %t369 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 3, ptr %t369  ; assignment
  br label %L146
L166:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:73:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L146
  ; -- END IF
L146:
  ; [sparrow-chunked.adb:75:22]
  ; IF statement
  ; -- evaluate condition
  %t373 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  %t374 = load i8, ptr %t373  ; .State
  store i1 true, ptr %t375
  %t377 = icmp eq i8 %t374, 2
  %t378 = xor i1 %t377, 1
  %t379 = load i1, ptr %t375
  %t380 = and i1 %t379, %t378
  store i1 %t380, ptr %t375
  %t381 = load i1, ptr %t375
  br i1 %t381, label %L169, label %L168  ; try the next choice while none has matched
L169:
  %t383 = icmp eq i8 %t374, 3
  %t384 = xor i1 %t383, 1
  %t385 = load i1, ptr %t375
  %t386 = and i1 %t385, %t384
  store i1 %t386, ptr %t375
  br label %L168
L168:
  %t387 = load i1, ptr %t375
  %t388 = xor i1 %t387, 1
  %t389 = zext i1 %t388 to i8
  %t390 = icmp ne i8 %t389, 0
  br label %Landthen_check172
Landthen_check172:
  br i1 %t390, label %Landthen_right170, label %Landthen_done171
Landthen_right170:
  %t392 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t393 = load i64, ptr %t392  ; .Remaining
  %t395 = getelementptr i8, ptr %this_s11926, i64 21  ; field
  %t396 = load i64, ptr %t395  ; .Body_Limit
  %t398 = getelementptr i8, ptr %this_s11926, i64 9  ; field
  %t399 = load i64, ptr %t398  ; .Decoded
  %t401 = sub nsw i64 %t396, %t399  ; wrapping here is erroneous or impossible
  %t402 = icmp sgt i64 %t393, %t401
  %t403 = zext i1 %t402 to i8
  %t404 = icmp ne i8 %t403, 0
  br label %Landthen_merge173
Landthen_merge173:
  br label %Landthen_done171
Landthen_done171:
  %t405 = phi i1 [ false, %Landthen_check172 ], [ %t404, %Landthen_merge173 ]
  %t406 = zext i1 %t405 to i8
  %t407 = icmp ne i8 %t406, 0
  br i1 %t407, label %L174, label %L175  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L174:
  ; [sparrow-chunked.adb:77:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 1)
  br label %L167
L175:
  br label %L167
  ; -- END IF
L167:
  br label %L129
  ; -- alternative #3 body (L132)
L132:
  ; [sparrow-chunked.adb:80:22]
  ; IF statement
  ; -- evaluate condition
  %t409 = load i8, ptr %symbol_s11934
  %t411 = icmp eq i8 %t409, 13
  %t412 = zext i1 %t411 to i8
  %t413 = icmp ne i8 %t412, 0
  br i1 %t413, label %L177, label %L178  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L177:
  ; [sparrow-chunked.adb:81:25]
  ; ASSIGN .State :=
  %t415 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 3, ptr %t415  ; assignment
  br label %L176

  ; -- ELSIF #1
  ; [sparrow-chunked.adb:82:22]
L178:
  %t417 = load i8, ptr %symbol_s11934
  %t419 = icmp eq i8 %t417, 10
  %t420 = zext i1 %t419 to i8
  %t421 = icmp ne i8 %t420, 0
  br i1 %t421, label %L179, label %L180  ; ELSIF cond
L179:
  ; [sparrow-chunked.adb:83:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L176
L180:
  br label %L176
  ; -- END IF
L176:
  br label %L129
  ; -- alternative #4 body (L133)
L133:
  ; [sparrow-chunked.adb:86:22]
  ; IF statement
  ; -- evaluate condition
  %t423 = load i8, ptr %symbol_s11934
  %t425 = icmp ne i8 %t423, 10
  %t426 = zext i1 %t425 to i8
  %t427 = icmp ne i8 %t426, 0
  br i1 %t427, label %L182, label %L183  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L182:
  ; [sparrow-chunked.adb:87:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L181

  ; -- ELSIF #1
  ; [sparrow-chunked.adb:88:22]
L183:
  %t430 = getelementptr i8, ptr %this_s11926, i64 1  ; field
  %t431 = load i64, ptr %t430  ; .Remaining
  %t432 = add i32 0, 0
  %t434 = sext i32 %t432 to i64
  %t433 = icmp eq i64 %t431, %t434
  %t435 = zext i1 %t433 to i8
  %t436 = icmp ne i8 %t435, 0
  br i1 %t436, label %L184, label %L185  ; ELSIF cond
L184:
  ; [sparrow-chunked.adb:89:25]
  ; ASSIGN .State :=
  %t438 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 7, ptr %t438  ; assignment
  br label %L181
L185:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:91:25]
  ; ASSIGN .State :=
  %t441 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 4, ptr %t441  ; assignment
  br label %L181
  ; -- END IF
L181:
  br label %L129
  ; -- alternative #5 body (L134)
L134:
  ; [sparrow-chunked.adb:94:22]
  ; IF statement
  ; -- evaluate condition
  %t443 = load i8, ptr %symbol_s11934
  %t445 = icmp eq i8 %t443, 13
  %t446 = zext i1 %t445 to i8
  %t447 = icmp ne i8 %t446, 0
  br i1 %t447, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  ; [sparrow-chunked.adb:95:25]
  ; ASSIGN .State :=
  %t449 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 6, ptr %t449  ; assignment
  br label %L186
L188:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:97:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L186
  ; -- END IF
L186:
  br label %L129
  ; -- alternative #6 body (L135)
L135:
  ; [sparrow-chunked.adb:100:22]
  ; IF statement
  ; -- evaluate condition
  %t452 = load i8, ptr %symbol_s11934
  %t454 = icmp eq i8 %t452, 10
  %t455 = zext i1 %t454 to i8
  %t456 = icmp ne i8 %t455, 0
  br i1 %t456, label %L190, label %L191  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L190:
  ; [sparrow-chunked.adb:101:25]
  ; ASSIGN .State :=
  %t458 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 0, ptr %t458  ; assignment
  br label %L189
L191:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:103:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L189
  ; -- END IF
L189:
  br label %L129
  ; -- alternative #7 body (L136)
L136:
  ; [sparrow-chunked.adb:106:22]
  ; IF statement
  ; -- evaluate condition
  %t461 = load i8, ptr %symbol_s11934
  %t463 = icmp eq i8 %t461, 13
  %t464 = zext i1 %t463 to i8
  %t465 = icmp ne i8 %t464, 0
  br i1 %t465, label %L193, label %L194  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L193:
  ; [sparrow-chunked.adb:107:25]
  ; ASSIGN .State :=
  %t467 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 10, ptr %t467  ; assignment
  br label %L192

  ; -- ELSIF #1
  ; [sparrow-chunked.adb:108:22]
L194:
  %t469 = load i8, ptr %symbol_s11934
  %t471 = icmp eq i8 %t469, 10
  %t472 = zext i1 %t471 to i8
  %t473 = icmp ne i8 %t472, 0
  br i1 %t473, label %L195, label %L196  ; ELSIF cond
L195:
  ; [sparrow-chunked.adb:109:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L192
L196:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:111:25]
  ; ASSIGN .State :=
  %t476 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 8, ptr %t476  ; assignment
  br label %L192
  ; -- END IF
L192:
  br label %L129
  ; -- alternative #8 body (L137)
L137:
  ; [sparrow-chunked.adb:114:22]
  ; IF statement
  ; -- evaluate condition
  %t478 = load i8, ptr %symbol_s11934
  %t480 = icmp eq i8 %t478, 13
  %t481 = zext i1 %t480 to i8
  %t482 = icmp ne i8 %t481, 0
  br i1 %t482, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-chunked.adb:115:25]
  ; ASSIGN .State :=
  %t484 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 9, ptr %t484  ; assignment
  br label %L197

  ; -- ELSIF #1
  ; [sparrow-chunked.adb:116:22]
L199:
  %t486 = load i8, ptr %symbol_s11934
  %t488 = icmp eq i8 %t486, 10
  %t489 = zext i1 %t488 to i8
  %t490 = icmp ne i8 %t489, 0
  br i1 %t490, label %L200, label %L201  ; ELSIF cond
L200:
  ; [sparrow-chunked.adb:117:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L197
L201:
  br label %L197
  ; -- END IF
L197:
  br label %L129
  ; -- alternative #9 body (L138)
L138:
  ; [sparrow-chunked.adb:120:22]
  ; IF statement
  ; -- evaluate condition
  %t492 = load i8, ptr %symbol_s11934
  %t494 = icmp eq i8 %t492, 10
  %t495 = zext i1 %t494 to i8
  %t496 = icmp ne i8 %t495, 0
  br i1 %t496, label %L203, label %L204  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L203:
  ; [sparrow-chunked.adb:121:25]
  ; ASSIGN .State :=
  %t498 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 7, ptr %t498  ; assignment
  br label %L202
L204:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:123:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L202
  ; -- END IF
L202:
  br label %L129
  ; -- alternative #10 body (L139)
L139:
  ; [sparrow-chunked.adb:126:22]
  ; IF statement
  ; -- evaluate condition
  %t501 = load i8, ptr %symbol_s11934
  %t503 = icmp eq i8 %t501, 10
  %t504 = zext i1 %t503 to i8
  %t505 = icmp ne i8 %t504, 0
  br i1 %t505, label %L206, label %L207  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L206:
  ; [sparrow-chunked.adb:127:25]
  ; ASSIGN .State :=
  %t507 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 11, ptr %t507  ; assignment
  br label %L205
L207:
  ; -- ELSE branch
  ; [sparrow-chunked.adb:129:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @fail_s11931(ptr %__frame_base, i8 0)
  br label %L205
  ; -- END IF
L205:
  br label %L129
  ; -- alternative #11 body (L140)
L140:
  br label %L129
  ; -- END CASE (L129)
L129:
  br label %L117
  ; -- END IF
L117:
  ; [sparrow-chunked.adb:136:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t510 = load i32, ptr %position_s11930, !range !9
  %t512 = load {ptr, ptr}, ptr %received_s11927
  %a.bounds.513 = extractvalue {ptr, ptr} %t512, 1
  %a1.last.addr.514 = getelementptr inbounds i32, ptr %a.bounds.513, i32 1
  %a1.last.515 = load i32, ptr %a1.last.addr.514
  %t516 = icmp eq i32 %t510, %a1.last.515
  %t517 = zext i1 %t516 to i8
  %t518 = icmp ne i8 %t517, 0
  br label %Lorelse_check210
Lorelse_check210:
  br i1 %t518, label %Lorelse_done209, label %Lorelse_right208
Lorelse_right208:
  %t520 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  %t521 = load i8, ptr %t520  ; .State
  store i1 true, ptr %t522
  %t524 = icmp eq i8 %t521, 11
  %t525 = xor i1 %t524, 1
  %t526 = load i1, ptr %t522
  %t527 = and i1 %t526, %t525
  store i1 %t527, ptr %t522
  %t528 = load i1, ptr %t522
  br i1 %t528, label %L212, label %L211  ; try the next choice while none has matched
L212:
  %t530 = icmp eq i8 %t521, 12
  %t531 = xor i1 %t530, 1
  %t532 = load i1, ptr %t522
  %t533 = and i1 %t532, %t531
  store i1 %t533, ptr %t522
  br label %L211
L211:
  %t534 = load i1, ptr %t522
  %t535 = xor i1 %t534, 1
  %t536 = zext i1 %t535 to i8
  %t537 = icmp ne i8 %t536, 0
  br label %Lorelse_merge213
Lorelse_merge213:
  br label %Lorelse_done209
Lorelse_done209:
  %t538 = phi i1 [ true, %Lorelse_check210 ], [ %t537, %Lorelse_merge213 ]
  %t539 = zext i1 %t538 to i8
  %t540 = icmp ne i8 %t539, 0
  br i1 %t540, label %L85, label %L214
L214:
  ; [sparrow-chunked.adb:137:10]
  ; ASSIGN Position :=
  %t541 = load i32, ptr %position_s11930, !range !9
  %t542 = add i32 0, 1
  %t544 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t541, i32 %t542)
  %t545 = extractvalue {i32, i1} %t544, 0
  %t546 = extractvalue {i32, i1} %t544, 1
  br i1 %t546, label %L215, label %L216, !prof !0
L215:
  br label %L91  ; arithmetic overflow
L216:
  %t550 = icmp sge i32 %t545, 1
  %t551 = icmp sle i32 %t545, 2147483647
  %t552 = and i1 %t550, %t551
  br i1 %t552, label %L218, label %L217, !prof !1
L217:
  br label %L91  ; bound check
L218:
  store i32 %t545, ptr %position_s11930  ; assignment
  ; -- back to loop header
  br label %L83
  ; -- END LOOP (L85)
L85:
  ; [sparrow-chunked.adb:140:7]
  ; ASSIGN Consumed :=
  ; [sparrow-chunked.adb:140:20]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t554 = getelementptr i8, ptr %this_s11926, i64 0  ; field
  %t555 = load i8, ptr %t554  ; .State
  %t557 = icmp eq i8 %t555, 12
  %t558 = zext i1 %t557 to i8
  %t559 = icmp ne i8 %t558, 0
  br i1 %t559, label %L220, label %L221  ; IF expression condition
L220:
  %t560 = load i32, ptr %position_s11930, !range !9
  %t562 = load {ptr, ptr}, ptr %received_s11927
  %a.bounds.563 = extractvalue {ptr, ptr} %t562, 1
  %a1.first.addr.564 = getelementptr inbounds i32, ptr %a.bounds.563, i32 0
  %a1.first.565 = load i32, ptr %a1.first.addr.564
  %t567 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t560, i32 %a1.first.565)
  %t568 = extractvalue {i32, i1} %t567, 0
  %t569 = extractvalue {i32, i1} %t567, 1
  br i1 %t569, label %L222, label %L223, !prof !0
L222:
  br label %L91  ; arithmetic overflow
L223:
  br label %L224
L224:
  br label %L219
L221:
  %t570 = load i32, ptr %position_s11930, !range !9
  %t572 = load {ptr, ptr}, ptr %received_s11927
  %a.bounds.573 = extractvalue {ptr, ptr} %t572, 1
  %a1.first.addr.574 = getelementptr inbounds i32, ptr %a.bounds.573, i32 0
  %a1.first.575 = load i32, ptr %a1.first.addr.574
  %t577 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t570, i32 %a1.first.575)
  %t578 = extractvalue {i32, i1} %t577, 0
  %t579 = extractvalue {i32, i1} %t577, 1
  br i1 %t579, label %L225, label %L226, !prof !0
L225:
  br label %L91  ; arithmetic overflow
L226:
  %t580 = add i32 0, 1
  %t582 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t578, i32 %t580)
  %t583 = extractvalue {i32, i1} %t582, 0
  %t584 = extractvalue {i32, i1} %t582, 1
  br i1 %t584, label %L227, label %L228, !prof !0
L227:
  br label %L91  ; arithmetic overflow
L228:
  br label %L229
L229:
  br label %L219
L219:
  %t585 = phi i32 [ %t568, %L224 ], [ %t583, %L229 ]
  store i32 %t585, ptr %consumed_s11928  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Fail (nested)
  ; [sparrow-chunked.adb:15:7]
; ============================================================
define internal void @fail_s11931(ptr %__parent_frame, i8 %p0) nounwind uwtable {
entry:
  %too_large_s11932 = alloca i8
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11926 = load ptr, ptr %t5
  store i8 %p0, ptr %too_large_s11932
  ; [sparrow-chunked.adb:16:10]
  ; ASSIGN .State :=
  %t7 = getelementptr i8, ptr %__frame.this_s11926, i64 0  ; field
  ; bound check omitted: the operands confine the value to Decoder_State
  store i8 12, ptr %t7  ; assignment
  ; [sparrow-chunked.adb:17:10]
  ; ASSIGN .Too_Large :=
  %t10 = getelementptr i8, ptr %__frame.this_s11926, i64 33  ; field
  %t11 = load i8, ptr %too_large_s11932, !range !10
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t11, ptr %t10  ; assignment
  ret void
}


; Package body elaboration
define void @sparrow__chunked___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__chunked__decode_s2643381909.elab  ; Decode body elaborated
  store i1 true, ptr @sparrow__chunked.elab  ; Chunked body elaborated
  ret void
}


; String constants
@sparrow__chunked.elab = linkonce_odr global i1 false
@sparrow__chunked__new_decoder_s4267621592.elab = linkonce_odr global i1 false
@sparrow__chunked__valid_s2388912309.elab = linkonce_odr global i1 false
@sparrow__chunked__decode_s2643381909.elab = linkonce_odr global i1 false
@sparrow__chunked__hex_value_s3615789739.elab = linkonce_odr global i1 false
@fail_s11931.elab = linkonce_odr global i1 false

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
  br i1 %stack.fits, label %L655, label %L654, !prof !1  ; stack extent probe
L654:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L655
L655:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L657, label %L656, !prof !1
L656:
  br label %L658
L658:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L657:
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
@sparrow__encoding__empty = external global [8 x i8]  ; SEPARATE-boundary data
!7 = !{i64 0, i64 4611686018427387905}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
