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
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
; ---- "**": square-and-multiply, checked, wrapping and reduced ----
define linkonce_odr i64 @__ada_integer_pow (i64 %base, i64 %exp) uwtable {
entry:
  %negative = icmp slt i64 %exp, 0
  br i1 %negative, label %no_value, label %start
no_value:  ; a negative exponent has no integer value
  %exc_negative = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %exc_negative)
  unreachable
start:
  %is_zero = icmp eq i64 %exp, 0
  br i1 %is_zero, label %ret_one, label %loop
ret_one:
  ret i64 1
loop:
  %result = phi i64 [ 1, %start ], [ %squared, %step ]
  %b = phi i64 [ %base, %start ], [ %next_b, %step ]
  %e = phi i64 [ %exp, %start ], [ %next_e, %step ]
  %low_bit = and i64 %e, 1
  %odd = icmp ne i64 %low_bit, 0
  br i1 %odd, label %multiply, label %square
multiply:
  %pair_r = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %result, i64 %b)
  %product = extractvalue {i64, i1} %pair_r, 0
  %over_r = extractvalue {i64, i1} %pair_r, 1
  br i1 %over_r, label %overflow, label %square
square:
  %squared = phi i64 [ %result, %loop ], [ %product, %multiply ]
  %next_e = lshr i64 %e, 1
  %spent = icmp eq i64 %next_e, 0
  br i1 %spent, label %exit, label %step
step:
  %pair_b = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %b, i64 %b)
  %next_b = extractvalue {i64, i1} %pair_b, 0
  %over_b = extractvalue {i64, i1} %pair_b, 1
  br i1 %over_b, label %overflow, label %loop
overflow:
  %exc_overflow = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %exc_overflow)
  unreachable
exit:
  ret i64 %squared
}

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


; ============================================================
; FUNCTION Digit
  ; [sparrow-times.adb:7:4]
; ============================================================
define i8 @sparrow__times__digit_s3447170647(i64 %p0) inlinehint {
entry:
  %value_s11875 = alloca i64
  store i64 %p0, ptr %value_s11875
  ; [sparrow-times.adb:7:54]
  ; RETURN from Digit
  %t7 = add i8 0, 48
  %t8 = zext i8 %t7 to i32
  ; apply NATURAL (type conversion)
  %t9 = load i64, ptr %value_s11875
  %t12 = sext i32 0 to i64
  %t13 = sext i32 2147483647 to i64
  %t14 = icmp sge i64 %t9, %t12
  %t15 = icmp sle i64 %t9, %t13
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L4, label %L3, !prof !1
L3:
  br label %L5
L5:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L4:
  %t18 = trunc i64 %t9 to i32
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t8, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L6, label %L7, !prof !0
L6:
  br label %L5  ; arithmetic overflow
L7:
  %t23 = icmp slt i32 %t21, 0
  br i1 %t23, label %L10, label %L8, !prof !0
L8:
  %t24 = icmp sgt i32 %t21, 255
  br i1 %t24, label %L10, label %L9, !prof !0
L10:
  br label %L5  ; 'VAL
L9:
  %t25 = trunc i32 %t21 to i8
  %t28 = zext i8 %t25 to i32
  %t29 = icmp sge i32 %t28, 0
  %t30 = icmp sle i32 %t28, 255
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L12, label %L11, !prof !1
L11:
  br label %L5  ; bound check
L12:
  ret i8 %t25
}


; ============================================================
; FUNCTION Floor_Divide
  ; [sparrow-times.adb:10:4]
; ============================================================
define i64 @sparrow__times__floor_divide_s2728324082(i64 %p0, i64 %p1) inlinehint {
entry:
  %left_s11877 = alloca i64
  %right_s11878 = alloca i64
  store i64 %p0, ptr %left_s11877
  store i64 %p1, ptr %right_s11878
  ; [sparrow-times.adb:11:7]
  ; RETURN from Floor_Divide
  ; [sparrow-times.adb:11:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i64, ptr %left_s11877
  %t6 = add i32 0, 0
  %t8 = sext i32 %t6 to i64
  %t7 = icmp sge i64 %t5, %t8
  %t9 = zext i1 %t7 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L16, label %L17  ; IF expression condition
L16:
  %t11 = load i64, ptr %left_s11877
  %t12 = load i64, ptr %right_s11878
  %t14 = icmp eq i64 %t12, 0
  br i1 %t14, label %L18, label %L19, !prof !0
L18:
  br label %L20
L20:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; division by zero
  unreachable
L19:
  %t16 = icmp eq i64 %t12, -1
  %t17 = shl i64 1, 63  ; type min magnitude
  %t18 = sub i64 0, %t17  ; negate to get actual min
  %t19 = icmp eq i64 %t11, %t18
  %t20 = and i1 %t16, %t19
  br i1 %t20, label %L21, label %L22, !prof !0
L21:
  br label %L20  ; division overflow (T'FIRST / -1)
L22:
  %t13 = sdiv i64 %t11, %t12
  br label %L23
L23:
  br label %L15
L17:
  %t21 = load i64, ptr %left_s11877
  %t22 = add i32 0, 1
  %t24 = sext i32 %t22 to i64
  %t25 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t21, i64 %t24)
  %t26 = extractvalue {i64, i1} %t25, 0
  %t27 = extractvalue {i64, i1} %t25, 1
  br i1 %t27, label %L24, label %L25, !prof !0
L24:
  br label %L20  ; arithmetic overflow
L25:
  %t30 = sub nsw i64 0, %t26  ; wrapping here is erroneous or impossible
  %t31 = load i64, ptr %right_s11878
  %t33 = icmp eq i64 %t31, 0
  br i1 %t33, label %L26, label %L27, !prof !0
L26:
  br label %L20  ; division by zero
L27:
  %t34 = icmp eq i64 %t31, -1
  %t35 = shl i64 1, 63  ; type min magnitude
  %t36 = sub i64 0, %t35  ; negate to get actual min
  %t37 = icmp eq i64 %t30, %t36
  %t38 = and i1 %t34, %t37
  br i1 %t38, label %L28, label %L29, !prof !0
L28:
  br label %L20  ; division overflow (T'FIRST / -1)
L29:
  %t32 = sdiv i64 %t30, %t31
  %t41 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t32)
  %t42 = extractvalue {i64, i1} %t41, 0
  %t43 = extractvalue {i64, i1} %t41, 1
  br i1 %t43, label %L30, label %L31, !prof !0
L30:
  br label %L20  ; arithmetic overflow
L31:
  %t44 = add i32 0, 1
  %t46 = sext i32 %t44 to i64
  %t47 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t42, i64 %t46)
  %t48 = extractvalue {i64, i1} %t47, 0
  %t49 = extractvalue {i64, i1} %t47, 1
  br i1 %t49, label %L32, label %L33, !prof !0
L32:
  br label %L20  ; arithmetic overflow
L33:
  br label %L34
L34:
  br label %L15
L15:
  %t50 = phi i64 [ %t13, %L23 ], [ %t48, %L34 ]
  ret i64 %t50
}


; ============================================================
; FUNCTION To_Civil
  ; [sparrow-times.adb:20:4]
; ============================================================
define i192 @sparrow__times__to_civil_s3734321707(i64 %p0) {
entry:
  %day_s11881 = alloca i64
  %shifted_s11882 = alloca i64
  %era_s11883 = alloca i64
  %day_of_era_s11884 = alloca i64
  %year_of_era_s11885 = alloca i64
  %day_of_year_s11886 = alloca i64
  %march_month_s11887 = alloca i64
  %day_of_month_s11888 = alloca i64
  %month_s11889 = alloca i64
  %t149 = alloca [24 x i8]  ; record aggregate
  store i64 %p0, ptr %day_s11881
  ; [sparrow-times.adb:22:7]
  ; CONST Shifted : i64
  %t5 = load i64, ptr %day_s11881
  %t6 = add i32 0, 719468
  %t8 = sext i32 %t6 to i64
  %t9 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t5, i64 %t8)
  %t10 = extractvalue {i64, i1} %t9, 0
  %t11 = extractvalue {i64, i1} %t9, 1
  br i1 %t11, label %L37, label %L38, !prof !0
L37:
  br label %L39
L39:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; arithmetic overflow
  unreachable
L38:
  store i64 %t10, ptr %shifted_s11882
  ; [sparrow-times.adb:23:7]
  ; CONST Era : i64
  ; apply Floor_Divide (function)
  %t13 = load i64, ptr %shifted_s11882
  %t14 = add i32 0, 146097
  %t15 = sext i32 %t14 to i64
  %t16 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t13, i64 %t15)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t16, ptr %era_s11883
  ; [sparrow-times.adb:24:7]
  ; CONST Day_Of_Era : i64
  %t17 = load i64, ptr %shifted_s11882
  %t18 = load i64, ptr %era_s11883
  %t19 = add i32 0, 146097
  %t21 = sext i32 %t19 to i64
  %t22 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t18, i64 %t21)
  %t23 = extractvalue {i64, i1} %t22, 0
  %t24 = extractvalue {i64, i1} %t22, 1
  br i1 %t24, label %L40, label %L41, !prof !0
L40:
  br label %L39  ; arithmetic overflow
L41:
  %t26 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t17, i64 %t23)
  %t27 = extractvalue {i64, i1} %t26, 0
  %t28 = extractvalue {i64, i1} %t26, 1
  br i1 %t28, label %L42, label %L43, !prof !0
L42:
  br label %L39  ; arithmetic overflow
L43:
  %t31 = sext i32 0 to i64
  %t32 = sext i32 146096 to i64
  %t33 = icmp sge i64 %t27, %t31
  %t34 = icmp sle i64 %t27, %t32
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L45, label %L44, !prof !1
L44:
  br label %L39  ; bound check
L45:
  store i64 %t27, ptr %day_of_era_s11884
  ; [sparrow-times.adb:25:7]
  ; CONST Year_Of_Era : i64
  %t36 = load i64, ptr %day_of_era_s11884, !range !7
  %t37 = load i64, ptr %day_of_era_s11884, !range !7
  %t38 = add i32 0, 1460
  %t40 = sext i32 %t38 to i64
  %t39 = udiv i64 %t37, %t40
  %t42 = sub nsw i64 %t36, %t39  ; wrapping here is erroneous or impossible
  %t43 = load i64, ptr %day_of_era_s11884, !range !7
  %t44 = add i32 0, 36524
  %t46 = sext i32 %t44 to i64
  %t45 = udiv i64 %t43, %t46
  %t48 = add nsw i64 %t42, %t45  ; wrapping here is erroneous or impossible
  %t49 = load i64, ptr %day_of_era_s11884, !range !7
  %t50 = add i32 0, 146096
  %t52 = sext i32 %t50 to i64
  %t51 = udiv i64 %t49, %t52
  %t54 = sub nsw i64 %t48, %t51  ; wrapping here is erroneous or impossible
  %t55 = add i32 0, 365
  %t57 = sext i32 %t55 to i64
  %t56 = sdiv i64 %t54, %t57
  %t60 = sext i32 0 to i64
  %t61 = sext i32 399 to i64
  %t62 = icmp sge i64 %t56, %t60
  %t63 = icmp sle i64 %t56, %t61
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L47, label %L46, !prof !1
L46:
  br label %L39  ; bound check
L47:
  store i64 %t56, ptr %year_of_era_s11885
  ; [sparrow-times.adb:27:7]
  ; CONST Day_Of_Year : i64
  %t65 = load i64, ptr %day_of_era_s11884, !range !7
  %t66 = add i32 0, 365
  %t67 = load i64, ptr %year_of_era_s11885, !range !8
  %t69 = sext i32 %t66 to i64
  %t70 = mul nsw i64 %t69, %t67  ; wrapping here is erroneous or impossible
  %t71 = load i64, ptr %year_of_era_s11885, !range !8
  %t72 = add i32 0, 4
  %t74 = sext i32 %t72 to i64
  %t73 = udiv i64 %t71, %t74
  %t76 = add nsw i64 %t70, %t73  ; wrapping here is erroneous or impossible
  %t77 = load i64, ptr %year_of_era_s11885, !range !8
  %t78 = add i32 0, 100
  %t80 = sext i32 %t78 to i64
  %t79 = udiv i64 %t77, %t80
  %t82 = sub nsw i64 %t76, %t79  ; wrapping here is erroneous or impossible
  %t84 = sub nsw i64 %t65, %t82  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Long
  store i64 %t84, ptr %day_of_year_s11886
  ; [sparrow-times.adb:28:7]
  ; CONST March_Month : i64
  %t85 = add i32 0, 5
  %t86 = load i64, ptr %day_of_year_s11886
  %t88 = sext i32 %t85 to i64
  %t89 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t88, i64 %t86)
  %t90 = extractvalue {i64, i1} %t89, 0
  %t91 = extractvalue {i64, i1} %t89, 1
  br i1 %t91, label %L48, label %L49, !prof !0
L48:
  br label %L39  ; arithmetic overflow
L49:
  %t92 = add i32 0, 2
  %t94 = sext i32 %t92 to i64
  %t95 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t90, i64 %t94)
  %t96 = extractvalue {i64, i1} %t95, 0
  %t97 = extractvalue {i64, i1} %t95, 1
  br i1 %t97, label %L50, label %L51, !prof !0
L50:
  br label %L39  ; arithmetic overflow
L51:
  %t98 = add i32 0, 153
  %t100 = sext i32 %t98 to i64
  %t99 = sdiv i64 %t96, %t100
  store i64 %t99, ptr %march_month_s11887
  ; [sparrow-times.adb:29:7]
  ; CONST Day_Of_Month : i64
  %t101 = load i64, ptr %day_of_year_s11886
  %t102 = add i32 0, 153
  %t103 = load i64, ptr %march_month_s11887
  %t105 = sext i32 %t102 to i64
  %t106 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t105, i64 %t103)
  %t107 = extractvalue {i64, i1} %t106, 0
  %t108 = extractvalue {i64, i1} %t106, 1
  br i1 %t108, label %L52, label %L53, !prof !0
L52:
  br label %L39  ; arithmetic overflow
L53:
  %t109 = add i32 0, 2
  %t111 = sext i32 %t109 to i64
  %t112 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t107, i64 %t111)
  %t113 = extractvalue {i64, i1} %t112, 0
  %t114 = extractvalue {i64, i1} %t112, 1
  br i1 %t114, label %L54, label %L55, !prof !0
L54:
  br label %L39  ; arithmetic overflow
L55:
  %t115 = add i32 0, 5
  %t117 = sext i32 %t115 to i64
  %t116 = sdiv i64 %t113, %t117
  %t119 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t101, i64 %t116)
  %t120 = extractvalue {i64, i1} %t119, 0
  %t121 = extractvalue {i64, i1} %t119, 1
  br i1 %t121, label %L56, label %L57, !prof !0
L56:
  br label %L39  ; arithmetic overflow
L57:
  %t122 = add i32 0, 1
  %t124 = sext i32 %t122 to i64
  %t125 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t120, i64 %t124)
  %t126 = extractvalue {i64, i1} %t125, 0
  %t127 = extractvalue {i64, i1} %t125, 1
  br i1 %t127, label %L58, label %L59, !prof !0
L58:
  br label %L39  ; arithmetic overflow
L59:
  store i64 %t126, ptr %day_of_month_s11888
  ; [sparrow-times.adb:30:7]
  ; CONST Month : i64
  ; [sparrow-times.adb:30:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t128 = load i64, ptr %march_month_s11887
  %t129 = add i32 0, 10
  %t131 = sext i32 %t129 to i64
  %t130 = icmp slt i64 %t128, %t131
  %t132 = zext i1 %t130 to i8
  %t133 = icmp ne i8 %t132, 0
  br i1 %t133, label %L61, label %L62  ; IF expression condition
L61:
  %t134 = load i64, ptr %march_month_s11887
  %t135 = add i32 0, 3
  %t137 = sext i32 %t135 to i64
  %t138 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t134, i64 %t137)
  %t139 = extractvalue {i64, i1} %t138, 0
  %t140 = extractvalue {i64, i1} %t138, 1
  br i1 %t140, label %L63, label %L64, !prof !0
L63:
  br label %L39  ; arithmetic overflow
L64:
  br label %L65
L65:
  br label %L60
L62:
  %t141 = load i64, ptr %march_month_s11887
  %t142 = add i32 0, 9
  %t144 = sext i32 %t142 to i64
  %t145 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t141, i64 %t144)
  %t146 = extractvalue {i64, i1} %t145, 0
  %t147 = extractvalue {i64, i1} %t145, 1
  br i1 %t147, label %L66, label %L67, !prof !0
L66:
  br label %L39  ; arithmetic overflow
L67:
  br label %L68
L68:
  br label %L60
L60:
  %t148 = phi i64 [ %t139, %L65 ], [ %t146, %L68 ]
  store i64 %t148, ptr %month_s11889
  ; [sparrow-times.adb:33:7]
  ; RETURN from To_Civil
  %t150 = getelementptr i8, ptr %t149, i64 0  ; field
  %t151 = load i64, ptr %year_of_era_s11885, !range !8
  %t152 = load i64, ptr %era_s11883
  %t153 = add i32 0, 400
  %t155 = sext i32 %t153 to i64
  %t156 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t152, i64 %t155)
  %t157 = extractvalue {i64, i1} %t156, 0
  %t158 = extractvalue {i64, i1} %t156, 1
  br i1 %t158, label %L69, label %L70, !prof !0
L69:
  br label %L39  ; arithmetic overflow
L70:
  %t160 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t151, i64 %t157)
  %t161 = extractvalue {i64, i1} %t160, 0
  %t162 = extractvalue {i64, i1} %t160, 1
  br i1 %t162, label %L71, label %L72, !prof !0
L71:
  br label %L39  ; arithmetic overflow
L72:
  ; [sparrow-times.adb:33:51]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t163 = load i64, ptr %month_s11889
  %t164 = add i32 0, 2
  %t166 = sext i32 %t164 to i64
  %t165 = icmp sle i64 %t163, %t166
  %t167 = zext i1 %t165 to i8
  %t168 = icmp ne i8 %t167, 0
  br i1 %t168, label %L74, label %L75  ; IF expression condition
L74:
  %t169 = add i32 0, 1
  br label %L76
L76:
  br label %L73
L75:
  %t170 = add i32 0, 0
  br label %L77
L77:
  br label %L73
L73:
  %t171 = phi i32 [ %t169, %L76 ], [ %t170, %L77 ]
  %t173 = sext i32 %t171 to i64
  %t174 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t161, i64 %t173)
  %t175 = extractvalue {i64, i1} %t174, 0
  %t176 = extractvalue {i64, i1} %t174, 1
  br i1 %t176, label %L78, label %L79, !prof !0
L78:
  br label %L39  ; arithmetic overflow
L79:
  store i64 %t175, ptr %t150
  %t177 = getelementptr i8, ptr %t149, i64 8  ; field
  %t179 = add i32 0, 1
  %t181 = add i32 0, 12
  %t182 = load i64, ptr %month_s11889
  %t183 = sext i32 %t181 to i64
  %t184 = icmp slt i64 %t183, %t182
  %t180 = select i1 %t184, i64 %t183, i64 %t182  ; 'MIN
  %t185 = sext i32 %t179 to i64
  %t186 = icmp sgt i64 %t185, %t180
  %t178 = select i1 %t186, i64 %t185, i64 %t180  ; 'MAX
  %t189 = sext i32 1 to i64
  %t190 = sext i32 12 to i64
  %t191 = icmp sge i64 %t178, %t189
  %t192 = icmp sle i64 %t178, %t190
  %t193 = and i1 %t191, %t192
  br i1 %t193, label %L81, label %L80, !prof !1
L80:
  br label %L39  ; bound check
L81:
  store i64 %t178, ptr %t177
  %t194 = getelementptr i8, ptr %t149, i64 16  ; field
  %t196 = add i32 0, 1
  %t198 = add i32 0, 31
  %t199 = load i64, ptr %day_of_month_s11888
  %t200 = sext i32 %t198 to i64
  %t201 = icmp slt i64 %t200, %t199
  %t197 = select i1 %t201, i64 %t200, i64 %t199  ; 'MIN
  %t202 = sext i32 %t196 to i64
  %t203 = icmp sgt i64 %t202, %t197
  %t195 = select i1 %t203, i64 %t202, i64 %t197  ; 'MAX
  %t206 = sext i32 1 to i64
  %t207 = sext i32 31 to i64
  %t208 = icmp sge i64 %t195, %t206
  %t209 = icmp sle i64 %t195, %t207
  %t210 = and i1 %t208, %t209
  br i1 %t210, label %L83, label %L82, !prof !1
L82:
  br label %L39  ; bound check
L83:
  store i64 %t195, ptr %t194
  %t211 = load i192, ptr %t149, align 1  ; the result travels in registers
  ret i192 %t211
}


; ============================================================
; FUNCTION From_Civil
  ; [sparrow-times.adb:39:4]
; ============================================================
define i64 @sparrow__times__from_civil_s2353567571(i64 %p0, i64 %p1, i64 %p2) {
entry:
  %year_s11891 = alloca i64
  %month_s11892 = alloca i64
  %day_s11893 = alloca i64
  %shifted_year_s11894 = alloca i64
  %era_s11895 = alloca i64
  %year_of_era_s11896 = alloca i64
  %day_of_year_s11897 = alloca i64
  %day_of_era_s11898 = alloca i64
  store i64 %p0, ptr %year_s11891
  store i64 %p1, ptr %month_s11892
  store i64 %p2, ptr %day_s11893
  ; [sparrow-times.adb:41:7]
  ; CONST Shifted_Year : i64
  ; [sparrow-times.adb:41:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i64, ptr %month_s11892
  %t6 = add i32 0, 2
  %t8 = sext i32 %t6 to i64
  %t7 = icmp sle i64 %t5, %t8
  %t9 = zext i1 %t7 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L87, label %L88  ; IF expression condition
L87:
  %t11 = load i64, ptr %year_s11891
  %t12 = add i32 0, 1
  %t14 = sext i32 %t12 to i64
  %t15 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t11, i64 %t14)
  %t16 = extractvalue {i64, i1} %t15, 0
  %t17 = extractvalue {i64, i1} %t15, 1
  br i1 %t17, label %L89, label %L90, !prof !0
L89:
  br label %L91
L91:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; arithmetic overflow
  unreachable
L90:
  br label %L92
L92:
  br label %L86
L88:
  %t19 = load i64, ptr %year_s11891
  br label %L93
L93:
  br label %L86
L86:
  %t20 = phi i64 [ %t16, %L92 ], [ %t19, %L93 ]
  store i64 %t20, ptr %shifted_year_s11894
  ; [sparrow-times.adb:42:7]
  ; CONST Era : i64
  ; apply Floor_Divide (function)
  %t21 = load i64, ptr %shifted_year_s11894
  %t22 = add i32 0, 400
  %t23 = sext i32 %t22 to i64
  %t24 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t21, i64 %t23)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t24, ptr %era_s11895
  ; [sparrow-times.adb:43:7]
  ; CONST Year_Of_Era : i64
  %t25 = load i64, ptr %shifted_year_s11894
  %t26 = load i64, ptr %era_s11895
  %t27 = add i32 0, 400
  %t29 = sext i32 %t27 to i64
  %t30 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t26, i64 %t29)
  %t31 = extractvalue {i64, i1} %t30, 0
  %t32 = extractvalue {i64, i1} %t30, 1
  br i1 %t32, label %L94, label %L95, !prof !0
L94:
  br label %L91  ; arithmetic overflow
L95:
  %t34 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t25, i64 %t31)
  %t35 = extractvalue {i64, i1} %t34, 0
  %t36 = extractvalue {i64, i1} %t34, 1
  br i1 %t36, label %L96, label %L97, !prof !0
L96:
  br label %L91  ; arithmetic overflow
L97:
  store i64 %t35, ptr %year_of_era_s11896
  ; [sparrow-times.adb:44:7]
  ; CONST Day_Of_Year : i64
  %t37 = add i32 0, 153
  ; [sparrow-times.adb:44:47]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t38 = load i64, ptr %month_s11892
  %t39 = add i32 0, 2
  %t41 = sext i32 %t39 to i64
  %t40 = icmp sgt i64 %t38, %t41
  %t42 = zext i1 %t40 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L99, label %L100  ; IF expression condition
L99:
  %t44 = load i64, ptr %month_s11892
  %t45 = add i32 0, 3
  %t47 = sext i32 %t45 to i64
  %t48 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t44, i64 %t47)
  %t49 = extractvalue {i64, i1} %t48, 0
  %t50 = extractvalue {i64, i1} %t48, 1
  br i1 %t50, label %L101, label %L102, !prof !0
L101:
  br label %L91  ; arithmetic overflow
L102:
  br label %L103
L103:
  br label %L98
L100:
  %t51 = load i64, ptr %month_s11892
  %t52 = add i32 0, 9
  %t54 = sext i32 %t52 to i64
  %t55 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t51, i64 %t54)
  %t56 = extractvalue {i64, i1} %t55, 0
  %t57 = extractvalue {i64, i1} %t55, 1
  br i1 %t57, label %L104, label %L105, !prof !0
L104:
  br label %L91  ; arithmetic overflow
L105:
  br label %L106
L106:
  br label %L98
L98:
  %t58 = phi i64 [ %t49, %L103 ], [ %t56, %L106 ]
  %t60 = sext i32 %t37 to i64
  %t61 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t60, i64 %t58)
  %t62 = extractvalue {i64, i1} %t61, 0
  %t63 = extractvalue {i64, i1} %t61, 1
  br i1 %t63, label %L107, label %L108, !prof !0
L107:
  br label %L91  ; arithmetic overflow
L108:
  %t64 = add i32 0, 2
  %t66 = sext i32 %t64 to i64
  %t67 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t62, i64 %t66)
  %t68 = extractvalue {i64, i1} %t67, 0
  %t69 = extractvalue {i64, i1} %t67, 1
  br i1 %t69, label %L109, label %L110, !prof !0
L109:
  br label %L91  ; arithmetic overflow
L110:
  %t70 = add i32 0, 5
  %t72 = sext i32 %t70 to i64
  %t71 = sdiv i64 %t68, %t72
  %t73 = load i64, ptr %day_s11893
  %t75 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t71, i64 %t73)
  %t76 = extractvalue {i64, i1} %t75, 0
  %t77 = extractvalue {i64, i1} %t75, 1
  br i1 %t77, label %L111, label %L112, !prof !0
L111:
  br label %L91  ; arithmetic overflow
L112:
  %t78 = add i32 0, 1
  %t80 = sext i32 %t78 to i64
  %t81 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t76, i64 %t80)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L113, label %L114, !prof !0
L113:
  br label %L91  ; arithmetic overflow
L114:
  store i64 %t82, ptr %day_of_year_s11897
  ; [sparrow-times.adb:45:7]
  ; CONST Day_Of_Era : i64
  %t84 = load i64, ptr %year_of_era_s11896
  %t85 = add i32 0, 365
  %t87 = sext i32 %t85 to i64
  %t88 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t84, i64 %t87)
  %t89 = extractvalue {i64, i1} %t88, 0
  %t90 = extractvalue {i64, i1} %t88, 1
  br i1 %t90, label %L115, label %L116, !prof !0
L115:
  br label %L91  ; arithmetic overflow
L116:
  %t91 = load i64, ptr %year_of_era_s11896
  %t92 = add i32 0, 4
  %t94 = sext i32 %t92 to i64
  %t93 = sdiv i64 %t91, %t94
  %t96 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t89, i64 %t93)
  %t97 = extractvalue {i64, i1} %t96, 0
  %t98 = extractvalue {i64, i1} %t96, 1
  br i1 %t98, label %L117, label %L118, !prof !0
L117:
  br label %L91  ; arithmetic overflow
L118:
  %t99 = load i64, ptr %year_of_era_s11896
  %t100 = add i32 0, 100
  %t102 = sext i32 %t100 to i64
  %t101 = sdiv i64 %t99, %t102
  %t104 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t97, i64 %t101)
  %t105 = extractvalue {i64, i1} %t104, 0
  %t106 = extractvalue {i64, i1} %t104, 1
  br i1 %t106, label %L119, label %L120, !prof !0
L119:
  br label %L91  ; arithmetic overflow
L120:
  %t107 = load i64, ptr %day_of_year_s11897
  %t109 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t105, i64 %t107)
  %t110 = extractvalue {i64, i1} %t109, 0
  %t111 = extractvalue {i64, i1} %t109, 1
  br i1 %t111, label %L121, label %L122, !prof !0
L121:
  br label %L91  ; arithmetic overflow
L122:
  store i64 %t110, ptr %day_of_era_s11898
  ; [sparrow-times.adb:47:7]
  ; RETURN from From_Civil
  %t112 = load i64, ptr %era_s11895
  %t113 = add i32 0, 146097
  %t115 = sext i32 %t113 to i64
  %t116 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t112, i64 %t115)
  %t117 = extractvalue {i64, i1} %t116, 0
  %t118 = extractvalue {i64, i1} %t116, 1
  br i1 %t118, label %L123, label %L124, !prof !0
L123:
  br label %L91  ; arithmetic overflow
L124:
  %t119 = load i64, ptr %day_of_era_s11898
  %t121 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t117, i64 %t119)
  %t122 = extractvalue {i64, i1} %t121, 0
  %t123 = extractvalue {i64, i1} %t121, 1
  br i1 %t123, label %L125, label %L126, !prof !0
L125:
  br label %L91  ; arithmetic overflow
L126:
  %t124 = add i32 0, 719468
  %t126 = sext i32 %t124 to i64
  %t127 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t122, i64 %t126)
  %t128 = extractvalue {i64, i1} %t127, 0
  %t129 = extractvalue {i64, i1} %t127, 1
  br i1 %t129, label %L127, label %L128, !prof !0
L127:
  br label %L91  ; arithmetic overflow
L128:
  ret i64 %t128
}


; ============================================================
; FUNCTION Days_In
  ; [sparrow-times.adb:50:4]
; ============================================================
define i64 @sparrow__times__days_in_s2728324082(i64 %p0, i64 %p1) inlinehint nounwind uwtable {
entry:
  %year_s11900 = alloca i64
  %month_s11901 = alloca i64
  store i64 %p0, ptr %year_s11900
  store i64 %p1, ptr %month_s11901
  ; [sparrow-times.adb:51:7]
  ; RETURN from Days_In
  ; [sparrow-times.adb:51:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i64, ptr %month_s11901
  ; -- dispatch 3 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i64 %t5, label %L134 [ i64 4, label %L132 i64 6, label %L132 i64 9, label %L132 i64 11, label %L132 i64 2, label %L133 ]
  ; -- CASE expression alternatives
L132:
  %t6 = add i32 0, 30
  %t7 = sext i32 %t6 to i64
  br label %L135
L135:
  br label %L131
L133:
  ; [sparrow-times.adb:53:34]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = load i64, ptr %year_s11900
  %t9 = add i32 0, 4
  %t11 = sext i32 %t9 to i64
  %t10 = and i64 %t8, 3  ; mod a power of two
  %t12 = add i32 0, 0
  %t14 = sext i32 %t12 to i64
  %t13 = icmp eq i64 %t10, %t14
  %t15 = zext i1 %t13 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Landthen_check139
Landthen_check139:
  br i1 %t16, label %Landthen_right137, label %Landthen_done138
Landthen_right137:
  %t17 = load i64, ptr %year_s11900
  %t18 = add i32 0, 100
  %t20 = sext i32 %t18 to i64
  %t21 = ashr i64 %t17, 63  ; all ones when the dividend is negative
  %t22 = xor i64 %t17, %t21  ; reflect a negative dividend
  %t23 = and i64 %t22, 9223372036854775807  ; the reflection is never negative
  %t24 = udiv i64 %t23, 100
  %t25 = xor i64 %t24, %t21  ; floor quotient
  %t26 = mul i64 %t25, 100
  %t19 = sub i64 %t17, %t26
  %t27 = add i32 0, 0
  %t29 = sext i32 %t27 to i64
  %t28 = icmp ne i64 %t19, %t29
  %t30 = zext i1 %t28 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Lorelse_check142
Lorelse_check142:
  br i1 %t31, label %Lorelse_done141, label %Lorelse_right140
Lorelse_right140:
  %t32 = load i64, ptr %year_s11900
  %t33 = add i32 0, 400
  %t35 = sext i32 %t33 to i64
  %t36 = ashr i64 %t32, 63  ; all ones when the dividend is negative
  %t37 = xor i64 %t32, %t36  ; reflect a negative dividend
  %t38 = and i64 %t37, 9223372036854775807  ; the reflection is never negative
  %t39 = udiv i64 %t38, 400
  %t40 = xor i64 %t39, %t36  ; floor quotient
  %t41 = mul i64 %t40, 400
  %t34 = sub i64 %t32, %t41
  %t42 = add i32 0, 0
  %t44 = sext i32 %t42 to i64
  %t43 = icmp eq i64 %t34, %t44
  %t45 = zext i1 %t43 to i8
  %t46 = icmp ne i8 %t45, 0
  br label %Lorelse_merge143
Lorelse_merge143:
  br label %Lorelse_done141
Lorelse_done141:
  %t47 = phi i1 [ true, %Lorelse_check142 ], [ %t46, %Lorelse_merge143 ]
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge144
Landthen_merge144:
  br label %Landthen_done138
Landthen_done138:
  %t50 = phi i1 [ false, %Landthen_check139 ], [ %t49, %Landthen_merge144 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L145, label %L146  ; IF expression condition
L145:
  %t53 = add i32 0, 29
  %t54 = sext i32 %t53 to i64
  br label %L147
L147:
  br label %L136
L146:
  %t55 = add i32 0, 28
  %t56 = sext i32 %t55 to i64
  br label %L148
L148:
  br label %L136
L136:
  %t57 = phi i64 [ %t54, %L147 ], [ %t56, %L148 ]
  br label %L149
L149:
  br label %L131
L134:
  %t58 = add i32 0, 31
  %t59 = sext i32 %t58 to i64
  br label %L150
L150:
  br label %L131
L131:
  %t60 = phi i64 [ %t7, %L135 ], [ %t57, %L149 ], [ %t59, %L150 ]
  ret i64 %t60
}

  ; [sparrow-times.adb:58:4]
  ; CONST Limit : i32

; ============================================================
; FUNCTION To_Seconds
  ; [sparrow-times.adb:64:4]
; ============================================================
define i64 @sparrow__times__to_seconds_s4180690285(i64 %p0) inlinehint {
entry:
  %time_s11903 = alloca i64
  store i64 %p0, ptr %time_s11903
  ; [sparrow-times.adb:65:20]
  ; RETURN from To_Seconds
  ; apply Unix_Seconds (type conversion)
  ; apply Floor_Divide (function)
  ; apply Wide (type conversion)
  %t5 = load i64, ptr %time_s11903
  ; bound check omitted: the operands confine the value to Long
  %t6 = add i32 0, 1000000
  %t7 = sext i32 %t6 to i64
  %t8 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t5, i64 %t7)
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ret i64 %t8
}


; ============================================================
; FUNCTION To_Microseconds
  ; [sparrow-times.adb:71:4]
; ============================================================
define i64 @sparrow__times__to_microseconds_s2798457269(i64 %p0) inlinehint {
entry:
  %time_s11904 = alloca i64
  store i64 %p0, ptr %time_s11904
  ; [sparrow-times.adb:72:25]
  ; RETURN from To_Microseconds
  ; apply Unix_Microseconds (type conversion)
  ; apply Wide (type conversion)
  %t5 = load i64, ptr %time_s11904
  ; bound check omitted: the operands confine the value to Long
  %t6 = add i32 0, 1000000
  %t8 = sext i32 %t6 to i64
  %t9 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t5, i64 %t8)
  %t10 = extractvalue {i64, i1} %t9, 0
  %t11 = extractvalue {i64, i1} %t9, 1
  br i1 %t11, label %L155, label %L156, !prof !0
L155:
  br label %L157
L157:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; arithmetic overflow
  unreachable
L156:
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  ret i64 %t10
}


; ============================================================
; PROCEDURE Put
  ; [sparrow-times.adb:75:4]
; ============================================================
define void @sparrow__times__put_s4243128960(ptr nonnull noalias nocapture %p0, i32 %p1, i32 %p2, i64 %p3) {
entry:
  %first_s11907 = alloca i32
  %width_s11908 = alloca i32
  %value_s11909 = alloca i64
  %remaining_s11910 = alloca i64
  %offset_s11911 = alloca i32  ; loop parameter
  %text_s11906 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %first_s11907
  store i32 %p2, ptr %width_s11908
  store i64 %p3, ptr %value_s11909
  ; [sparrow-times.adb:77:7]
  ; VAR Remaining : i64
  %t5 = load i64, ptr %value_s11909
  ; bound check omitted: the operands confine the value to Long
  store i64 %t5, ptr %remaining_s11910
  ; [sparrow-times.adb:79:7]
  ; FOR Offset IN REVERSE ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t6 = add i32 0, 0
  %t7 = load i32, ptr %width_s11908, !range !9
  %t8 = add i32 0, 1
  %t10 = sub nsw i32 %t7, %t8  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t6, %t10
  br i1 %Offset.range.null, label %L163, label %L160, !prof !5  ; -> loop.exit / loop.init
L160:
  store i32 %t10, ptr %offset_s11911
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L161
L161:
  %t13 = load i32, ptr %offset_s11911
  ; [sparrow-times.adb:80:10]
  ; ASSIGN indexed/slice :=
  %t14 = load {ptr, ptr}, ptr %text_s11906
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = load i32, ptr %first_s11907, !range !9
  %t22 = load i32, ptr %offset_s11911, !range !9
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L164, label %L165, !prof !0
L164:
  br label %L166
L166:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L165:
  %a.last = sext i32 %t25 to i64
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t29  ; index - first
  %t32 = sub i64 %t30, %t29
  %t33 = add i64 %t32, 1
  %t34 = icmp slt i64 %t33, 1
  %index.room = select i1 %t34, i64 0, i64 %t33  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L167, label %L168, !prof !0
L167:
  br label %L166  ; index check failed
L168:
  %t37 = sext i32 %t25 to i64
  %t38 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t37, %t38  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; apply Digit (function)
  %t41 = load i64, ptr %remaining_s11910
  %t42 = add i32 0, 10
  %t44 = sext i32 %t42 to i64
  %t43 = srem i64 %t41, %t44
  %t47 = sub nsw i64 0, %t43  ; wrapping here is erroneous or impossible
  %t48 = icmp slt i64 %t43, 0
  %t45 = select i1 %t48, i64 %t47, i64 %t43
  %t49 = call i8 @sparrow__times__digit_s3447170647(i64 %t45)
  ; bound check omitted: the operands confine the value to Char
  store i8 %t49, ptr %a.elt.addr  ; assignment
  ; [sparrow-times.adb:81:10]
  ; ASSIGN Remaining :=
  %t50 = load i64, ptr %remaining_s11910
  %t51 = add i32 0, 10
  %t53 = sext i32 %t51 to i64
  %t52 = sdiv i64 %t50, %t53
  ; bound check omitted: the operands confine the value to Long
  store i64 %t52, ptr %remaining_s11910  ; assignment
  br label %L162
L162:
  %Offset.at.last = icmp eq i32 %t13, %t6
  br i1 %Offset.at.last, label %L163, label %L169  ; -> loop.exit / loop.inc
L169:
  %t56 = sub nsw i32 %t13, 1
  store i32 %t56, ptr %offset_s11911
  br label %L161
L163:
  ret void
}


; ============================================================
; FUNCTION Rfc3339
  ; [sparrow-times.adb:89:4]
; ============================================================
define i192 @sparrow__times__rfc3339_s3411323312(i64 %p0) {
entry:
  %time_s11912 = alloca i64
  %total_ms_s11913 = alloca i64
  %day_s11914 = alloca i64
  %of_day_s11915 = alloca i64
  %date_s11916 = alloca [24 x i8], align 8  ; record type
  %t43 = alloca i192, align 8  ; the result came back as a value
  %text_s11917 = alloca [24 x i8], align 4
  %t94 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t113 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t132 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t151 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t171 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t199 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t227 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  store i64 %p0, ptr %time_s11912
  ; [sparrow-times.adb:90:7]
  ; CONST Total_Ms : i64
  ; apply Floor_Divide (function)
  ; apply Wide (type conversion)
  %t5 = load i64, ptr %time_s11912
  ; bound check omitted: the operands confine the value to Long
  %t6 = add i32 0, 1000
  %t7 = sext i32 %t6 to i64
  %t8 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t5, i64 %t7)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t8, ptr %total_ms_s11913
  ; [sparrow-times.adb:91:7]
  ; CONST Day : i64
  ; apply Floor_Divide (function)
  %t9 = load i64, ptr %total_ms_s11913
  %t10 = add i32 0, 86400000
  %t11 = sext i32 %t10 to i64
  %t12 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t9, i64 %t11)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t12, ptr %day_s11914
  ; [sparrow-times.adb:92:7]
  ; CONST Of_Day : i64
  %t13 = load i64, ptr %total_ms_s11913
  %t14 = load i64, ptr %day_s11914
  %t15 = add i32 0, 86400000
  %t17 = sext i32 %t15 to i64
  %t18 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t14, i64 %t17)
  %t19 = extractvalue {i64, i1} %t18, 0
  %t20 = extractvalue {i64, i1} %t18, 1
  br i1 %t20, label %L172, label %L173, !prof !0
L172:
  br label %L174
L174:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; arithmetic overflow
  unreachable
L173:
  %t23 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t13, i64 %t19)
  %t24 = extractvalue {i64, i1} %t23, 0
  %t25 = extractvalue {i64, i1} %t23, 1
  br i1 %t25, label %L175, label %L176, !prof !0
L175:
  br label %L174  ; arithmetic overflow
L176:
  store i64 %t24, ptr %of_day_s11915
  ; [sparrow-times.adb:93:7]
  ; CONST Date : ptr
  ; apply To_Civil (function)
  %t28 = add i64 0, 100000000000000
  %t31 = sub nsw i64 0, %t28  ; wrapping here is erroneous or impossible
  %t33 = add i32 0, 10
  %t34 = add i32 0, 14
  %t36 = sext i32 %t33 to i64
  %t37 = sext i32 %t34 to i64
  %t38 = call i64 @__ada_integer_pow(i64 %t36, i64 %t37)
  %t39 = load i64, ptr %day_s11914
  %t40 = icmp slt i64 %t38, %t39
  %t32 = select i1 %t40, i64 %t38, i64 %t39  ; 'MIN
  %t41 = icmp sgt i64 %t31, %t32
  %t27 = select i1 %t41, i64 %t31, i64 %t32  ; 'MAX
  %t42 = call i192 @sparrow__times__to_civil_s3734321707(i64 %t27)
  store i192 %t42, ptr %t43, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %date_s11916, ptr %t43, i64 24, i1 false)
  ; [sparrow-times.adb:94:7]
  ; VAR Text : ptr
  %t46 = getelementptr [24 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t52 = sext i32 1 to i64
  %t53 = sext i32 24 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t63 = sext i32 %a1.first to i64
  %t64 = sext i32 %a1.last to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t73 = sext i32 %a1.first.70 to i64
  %t74 = sext i32 %a1.last.72 to i64
  %t75 = sub i64 %t74, %t73
  %t76 = add i64 %t75, 1
  %t77 = icmp sgt i64 %t73, %t74
  %t78 = select i1 %t77, i64 0, i64 %t76
  %t79 = sext i32 1 to i64
  %t80 = sext i32 24 to i64
  %t81 = sub i64 %t80, %t79
  %t82 = add i64 %t81, 1
  %t83 = icmp sgt i64 %t79, %t80
  %t84 = select i1 %t83, i64 0, i64 %t82
  %t85 = icmp ne i64 %t78, 0
  %t86 = icmp ne i64 %t57, 0
  %t87 = or i1 %t85, %t86
  %t88 = icmp ne i64 %t68, %t84
  %t89 = and i1 %t88, %t87
  br i1 %t89, label %L177, label %L178, !prof !0
L177:
  br label %L174  ; length check failed
L178:
  call void @llvm.memmove.p0.p0.i64(ptr %text_s11917, ptr %a.data, i64 24, i1 false)
  ; [sparrow-times.adb:96:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd2, 1
  store {ptr, ptr} %fat.93, ptr %t94
  %t95 = add i32 0, 1
  %t98 = icmp sge i32 %t95, 1
  %t99 = icmp sle i32 %t95, 2147483647
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L180, label %L179, !prof !1
L179:
  br label %L174  ; bound check
L180:
  %t101 = add i32 0, 4
  %t104 = icmp sge i32 %t101, 1
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L182, label %L181, !prof !1
L181:
  br label %L174  ; bound check
L182:
  %t108 = getelementptr i8, ptr %date_s11916, i64 0  ; field
  %t109 = load i64, ptr %t108  ; .Year
  call void @sparrow__times__put_s4243128960(ptr %t94, i32 %t95, i32 %t101, i64 %t109)
  ; [sparrow-times.adb:97:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr @.bnd3, 1
  store {ptr, ptr} %fat.112, ptr %t113
  %t114 = add i32 0, 6
  %t117 = icmp sge i32 %t114, 1
  %t118 = icmp sle i32 %t114, 2147483647
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L184, label %L183, !prof !1
L183:
  br label %L174  ; bound check
L184:
  %t120 = add i32 0, 2
  %t123 = icmp sge i32 %t120, 1
  %t124 = icmp sle i32 %t120, 2147483647
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L186, label %L185, !prof !1
L185:
  br label %L174  ; bound check
L186:
  %t127 = getelementptr i8, ptr %date_s11916, i64 8  ; field
  %t128 = load i64, ptr %t127  ; .Month
  call void @sparrow__times__put_s4243128960(ptr %t113, i32 %t114, i32 %t120, i64 %t128)
  ; [sparrow-times.adb:98:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr @.bnd4, 1
  store {ptr, ptr} %fat.131, ptr %t132
  %t133 = add i32 0, 9
  %t136 = icmp sge i32 %t133, 1
  %t137 = icmp sle i32 %t133, 2147483647
  %t138 = and i1 %t136, %t137
  br i1 %t138, label %L188, label %L187, !prof !1
L187:
  br label %L174  ; bound check
L188:
  %t139 = add i32 0, 2
  %t142 = icmp sge i32 %t139, 1
  %t143 = icmp sle i32 %t139, 2147483647
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L190, label %L189, !prof !1
L189:
  br label %L174  ; bound check
L190:
  %t146 = getelementptr i8, ptr %date_s11916, i64 16  ; field
  %t147 = load i64, ptr %t146  ; .Day
  call void @sparrow__times__put_s4243128960(ptr %t132, i32 %t133, i32 %t139, i64 %t147)
  ; [sparrow-times.adb:99:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.149 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.150 = insertvalue {ptr, ptr} %fat.data.149, ptr @.bnd5, 1
  store {ptr, ptr} %fat.150, ptr %t151
  %t152 = add i32 0, 12
  %t155 = icmp sge i32 %t152, 1
  %t156 = icmp sle i32 %t152, 2147483647
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L192, label %L191, !prof !1
L191:
  br label %L174  ; bound check
L192:
  %t158 = add i32 0, 2
  %t161 = icmp sge i32 %t158, 1
  %t162 = icmp sle i32 %t158, 2147483647
  %t163 = and i1 %t161, %t162
  br i1 %t163, label %L194, label %L193, !prof !1
L193:
  br label %L174  ; bound check
L194:
  %t164 = load i64, ptr %of_day_s11915
  %t165 = add i32 0, 3600000
  %t167 = sext i32 %t165 to i64
  %t166 = sdiv i64 %t164, %t167
  call void @sparrow__times__put_s4243128960(ptr %t151, i32 %t152, i32 %t158, i64 %t166)
  ; [sparrow-times.adb:100:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.169 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.170 = insertvalue {ptr, ptr} %fat.data.169, ptr @.bnd6, 1
  store {ptr, ptr} %fat.170, ptr %t171
  %t172 = add i32 0, 15
  %t175 = icmp sge i32 %t172, 1
  %t176 = icmp sle i32 %t172, 2147483647
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L196, label %L195, !prof !1
L195:
  br label %L174  ; bound check
L196:
  %t178 = add i32 0, 2
  %t181 = icmp sge i32 %t178, 1
  %t182 = icmp sle i32 %t178, 2147483647
  %t183 = and i1 %t181, %t182
  br i1 %t183, label %L198, label %L197, !prof !1
L197:
  br label %L174  ; bound check
L198:
  %t184 = load i64, ptr %of_day_s11915
  %t185 = add i32 0, 60000
  %t187 = sext i32 %t185 to i64
  %t186 = sdiv i64 %t184, %t187
  %t188 = add i32 0, 60
  %t190 = sext i32 %t188 to i64
  %t191 = ashr i64 %t186, 63  ; all ones when the dividend is negative
  %t192 = xor i64 %t186, %t191  ; reflect a negative dividend
  %t193 = udiv i64 %t192, 60
  %t194 = xor i64 %t193, %t191  ; floor quotient
  %t195 = mul i64 %t194, 60
  %t189 = sub i64 %t186, %t195
  call void @sparrow__times__put_s4243128960(ptr %t171, i32 %t172, i32 %t178, i64 %t189)
  ; [sparrow-times.adb:101:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.197 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.198 = insertvalue {ptr, ptr} %fat.data.197, ptr @.bnd7, 1
  store {ptr, ptr} %fat.198, ptr %t199
  %t200 = add i32 0, 18
  %t203 = icmp sge i32 %t200, 1
  %t204 = icmp sle i32 %t200, 2147483647
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L200, label %L199, !prof !1
L199:
  br label %L174  ; bound check
L200:
  %t206 = add i32 0, 2
  %t209 = icmp sge i32 %t206, 1
  %t210 = icmp sle i32 %t206, 2147483647
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L202, label %L201, !prof !1
L201:
  br label %L174  ; bound check
L202:
  %t212 = load i64, ptr %of_day_s11915
  %t213 = add i32 0, 1000
  %t215 = sext i32 %t213 to i64
  %t214 = sdiv i64 %t212, %t215
  %t216 = add i32 0, 60
  %t218 = sext i32 %t216 to i64
  %t219 = ashr i64 %t214, 63  ; all ones when the dividend is negative
  %t220 = xor i64 %t214, %t219  ; reflect a negative dividend
  %t221 = udiv i64 %t220, 60
  %t222 = xor i64 %t221, %t219  ; floor quotient
  %t223 = mul i64 %t222, 60
  %t217 = sub i64 %t214, %t223
  call void @sparrow__times__put_s4243128960(ptr %t199, i32 %t200, i32 %t206, i64 %t217)
  ; [sparrow-times.adb:102:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.225 = insertvalue {ptr, ptr} undef, ptr %text_s11917, 0
  %fat.226 = insertvalue {ptr, ptr} %fat.data.225, ptr @.bnd8, 1
  store {ptr, ptr} %fat.226, ptr %t227
  %t228 = add i32 0, 21
  %t231 = icmp sge i32 %t228, 1
  %t232 = icmp sle i32 %t228, 2147483647
  %t233 = and i1 %t231, %t232
  br i1 %t233, label %L204, label %L203, !prof !1
L203:
  br label %L174  ; bound check
L204:
  %t234 = add i32 0, 3
  %t237 = icmp sge i32 %t234, 1
  %t238 = icmp sle i32 %t234, 2147483647
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L206, label %L205, !prof !1
L205:
  br label %L174  ; bound check
L206:
  %t240 = load i64, ptr %of_day_s11915
  %t241 = add i32 0, 1000
  %t243 = sext i32 %t241 to i64
  %t244 = ashr i64 %t240, 63  ; all ones when the dividend is negative
  %t245 = xor i64 %t240, %t244  ; reflect a negative dividend
  %t246 = and i64 %t245, 9223372036854775807  ; the reflection is never negative
  %t247 = udiv i64 %t246, 1000
  %t248 = xor i64 %t247, %t244  ; floor quotient
  %t249 = mul i64 %t248, 1000
  %t242 = sub i64 %t240, %t249
  call void @sparrow__times__put_s4243128960(ptr %t227, i32 %t228, i32 %t234, i64 %t242)
  ; [sparrow-times.adb:103:7]
  ; RETURN from Rfc3339
  %t253 = sext i32 1 to i64
  %t254 = sext i32 24 to i64
  %t255 = sub i64 %t254, %t253
  %t256 = add i64 %t255, 1
  %t257 = icmp sgt i64 %t253, %t254
  %t258 = select i1 %t257, i64 0, i64 %t256
  %t261 = sext i32 1 to i64
  %t262 = sext i32 24 to i64
  %t263 = sub i64 %t262, %t261
  %t264 = add i64 %t263, 1
  %t265 = icmp sgt i64 %t261, %t262
  %t266 = select i1 %t265, i64 0, i64 %t264
  %t267 = sext i32 1 to i64
  %t268 = sext i32 24 to i64
  %t269 = sub i64 %t268, %t267
  %t270 = add i64 %t269, 1
  %t271 = icmp sgt i64 %t267, %t268
  %t272 = select i1 %t271, i64 0, i64 %t270
  %t273 = sext i32 1 to i64
  %t274 = sext i32 24 to i64
  %t275 = sub i64 %t274, %t273
  %t276 = add i64 %t275, 1
  %t277 = icmp sgt i64 %t273, %t274
  %t278 = select i1 %t277, i64 0, i64 %t276
  %t279 = icmp ne i64 %t272, 0
  %t280 = icmp ne i64 %t258, 0
  %t281 = or i1 %t279, %t280
  %t282 = icmp ne i64 %t266, %t278
  %t283 = and i1 %t282, %t281
  br i1 %t283, label %L207, label %L208, !prof !0
L207:
  br label %L174  ; length check failed
L208:
  %t284 = load i192, ptr %text_s11917, align 1  ; the result travels in registers
  ret i192 %t284
}


; ============================================================
; FUNCTION Http_Date
  ; [sparrow-times.adb:110:4]
; ============================================================
define i232 @sparrow__times__http_date_s3849867844(i64 %p0) {
entry:
  %time_s11918 = alloca i64
  %day_names_s11919 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %month_names_s11920 = alloca {ptr, ptr}
  %a.bounds.slot.52 = alloca [2 x i32]  ; bounds for 1 dims
  %clamped_s11921 = alloca i64
  %day_s11922 = alloca i64
  %of_day_s11923 = alloca i64
  %date_s11924 = alloca [24 x i8], align 8  ; record type
  %t87 = alloca i192, align 8  ; the result came back as a value
  %weekday_s11925 = alloca i32
  %month_s11926 = alloca i32
  %text_s11927 = alloca [29 x i8], align 4
  %t242 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t333 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t352 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t372 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t400 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  store i64 %p0, ptr %time_s11918
  ; [sparrow-times.adb:111:7]
  ; CONST Day_Names : {ptr, ptr}
  %t5 = getelementptr [21 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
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
  br i1 %stack.fits.24, label %L212, label %L211, !prof !1  ; stack extent probe
L211:
  call void @__ada_stack_check(i64 %t19)  ; storage exhaustion check
  br label %L212
L212:
  %t25 = alloca i8, i64 %t19, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t25)
  call void @llvm.memcpy.p0.p0.i64(ptr %t25, ptr %a.data, i64 %t19, i1 false)
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.27
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.28
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.30, ptr %day_names_s11919
  ; [sparrow-times.adb:112:7]
  ; CONST Month_Names : {ptr, ptr}
  %t31 = getelementptr [36 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr @.bnd10, 1
  %a.data.34 = extractvalue {ptr, ptr} %fat.33, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %fat.33, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %t40 = sext i32 %a1.first.37 to i64
  %t41 = sext i32 %a1.last.39 to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %stack.now.46 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.47 = ptrtoint ptr %stack.now.46 to i64
  %frame.reaches.48 = sub i64 %stack.now.addr.47, %t45  ; where this frame reaches
  %stack.floor.49 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.50 = icmp ugt i64 %frame.reaches.48, %stack.floor.49
  br i1 %stack.fits.50, label %L214, label %L213, !prof !1  ; stack extent probe
L213:
  call void @__ada_stack_check(i64 %t45)  ; storage exhaustion check
  br label %L214
L214:
  %t51 = alloca i8, i64 %t45, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t51)
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.34, i64 %t45, i1 false)
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.slot.52, i32 0
  store i32 %a1.first.37, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.slot.52, i32 1
  store i32 %a1.last.39, ptr %a1.last.addr.54
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr %a.bounds.slot.52, 1
  store {ptr, ptr} %fat.56, ptr %month_names_s11920
  ; [sparrow-times.adb:114:7]
  ; CONST Clamped : i64
  %t61 = sub nsw i64 0, 100000000000000000  ; wrapping here is erroneous or impossible
  ; apply Wide (type conversion)
  %t64 = load i64, ptr %time_s11918
  ; bound check omitted: the operands confine the value to Long
  %t65 = icmp slt i64 100000000000000000, %t64
  %t62 = select i1 %t65, i64 100000000000000000, i64 %t64  ; 'MIN
  %t66 = icmp sgt i64 %t61, %t62
  %t57 = select i1 %t66, i64 %t61, i64 %t62  ; 'MAX
  store i64 %t57, ptr %clamped_s11921
  ; [sparrow-times.adb:115:7]
  ; CONST Day : i64
  ; apply Floor_Divide (function)
  %t67 = load i64, ptr %clamped_s11921
  %t68 = add i32 0, 86400
  %t69 = sext i32 %t68 to i64
  %t70 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t67, i64 %t69)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t70, ptr %day_s11922
  ; [sparrow-times.adb:116:7]
  ; CONST Of_Day : i64
  %t71 = load i64, ptr %clamped_s11921
  %t72 = load i64, ptr %day_s11922
  %t73 = add i32 0, 86400
  %t75 = sext i32 %t73 to i64
  %t76 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t72, i64 %t75)
  %t77 = extractvalue {i64, i1} %t76, 0
  %t78 = extractvalue {i64, i1} %t76, 1
  br i1 %t78, label %L215, label %L216, !prof !0
L215:
  br label %L217
L217:
  %t79 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t79)  ; arithmetic overflow
  unreachable
L216:
  %t81 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t71, i64 %t77)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L218, label %L219, !prof !0
L218:
  br label %L217  ; arithmetic overflow
L219:
  store i64 %t82, ptr %of_day_s11923
  ; [sparrow-times.adb:117:7]
  ; CONST Date : ptr
  ; apply To_Civil (function)
  %t85 = load i64, ptr %day_s11922
  %t86 = call i192 @sparrow__times__to_civil_s3734321707(i64 %t85)
  store i192 %t86, ptr %t87, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %date_s11924, ptr %t87, i64 24, i1 false)
  ; [sparrow-times.adb:118:7]
  ; CONST Weekday : i32
  ; apply NATURAL (type conversion)
  %t89 = load i64, ptr %day_s11922
  ; apply Floor_Divide (function)
  %t90 = load i64, ptr %day_s11922
  %t91 = add i32 0, 7
  %t92 = sext i32 %t91 to i64
  %t93 = call i64 @sparrow__times__floor_divide_s2728324082(i64 %t90, i64 %t92)
  %t94 = add i32 0, 7
  %t96 = sext i32 %t94 to i64
  %t97 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t93, i64 %t96)
  %t98 = extractvalue {i64, i1} %t97, 0
  %t99 = extractvalue {i64, i1} %t97, 1
  br i1 %t99, label %L220, label %L221, !prof !0
L220:
  br label %L217  ; arithmetic overflow
L221:
  %t101 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t89, i64 %t98)
  %t102 = extractvalue {i64, i1} %t101, 0
  %t103 = extractvalue {i64, i1} %t101, 1
  br i1 %t103, label %L222, label %L223, !prof !0
L222:
  br label %L217  ; arithmetic overflow
L223:
  %t106 = sext i32 0 to i64
  %t107 = sext i32 2147483647 to i64
  %t108 = icmp sge i64 %t102, %t106
  %t109 = icmp sle i64 %t102, %t107
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L225, label %L224, !prof !1
L224:
  br label %L217  ; bound check
L225:
  %t111 = trunc i64 %t102 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t111, ptr %weekday_s11925
  ; [sparrow-times.adb:119:7]
  ; CONST Month : i32
  ; apply NATURAL (type conversion)
  %t113 = getelementptr i8, ptr %date_s11924, i64 8  ; field
  %t114 = load i64, ptr %t113  ; .Month
  ; bound check omitted: the operands confine the value to NATURAL
  %t115 = trunc i64 %t114 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t115, ptr %month_s11926
  ; [sparrow-times.adb:120:7]
  ; VAR Text : ptr
  %t117 = getelementptr [29 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd11, 1
  %a.data.120 = extractvalue {ptr, ptr} %fat.119, 0
  %t123 = sext i32 1 to i64
  %t124 = sext i32 29 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %a.bounds.129 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %t134 = sext i32 %a1.first.131 to i64
  %t135 = sext i32 %a1.last.133 to i64
  %t136 = sub i64 %t135, %t134
  %t137 = add i64 %t136, 1
  %t138 = icmp sgt i64 %t134, %t135
  %t139 = select i1 %t138, i64 0, i64 %t137
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %t144 = sext i32 %a1.first.141 to i64
  %t145 = sext i32 %a1.last.143 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t150 = sext i32 1 to i64
  %t151 = sext i32 29 to i64
  %t152 = sub i64 %t151, %t150
  %t153 = add i64 %t152, 1
  %t154 = icmp sgt i64 %t150, %t151
  %t155 = select i1 %t154, i64 0, i64 %t153
  %t156 = icmp ne i64 %t149, 0
  %t157 = icmp ne i64 %t128, 0
  %t158 = or i1 %t156, %t157
  %t159 = icmp ne i64 %t139, %t155
  %t160 = and i1 %t159, %t158
  br i1 %t160, label %L226, label %L227, !prof !0
L226:
  br label %L217  ; length check failed
L227:
  call void @llvm.memmove.p0.p0.i64(ptr %text_s11927, ptr %a.data.120, i64 29, i1 false)
  ; [sparrow-times.adb:122:7]
  ; ASSIGN indexed/slice :=
  %t163 = add i32 0, 1
  %t164 = add i32 0, 3
  %t165 = sext i32 %t163 to i64
  %t166 = sext i32 %t164 to i64
  %t169 = icmp slt i64 %t165, 1
  %t170 = icmp sgt i64 %t165, 29
  %t171 = or i1 %t169, %t170
  %t172 = icmp slt i64 %t166, 1
  %t173 = or i1 %t171, %t172
  %t174 = icmp sgt i64 %t166, 29
  %t175 = or i1 %t173, %t174
  %t176 = icmp sle i64 %t165, %t166
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L228, label %L229, !prof !0
L228:
  br label %L217  ; slice bound outside array
L229:
  %t178 = sub i64 %t165, 1  ; slice start - array low
  %t179 = sext i64 %t165 to i128
  %t180 = sext i64 %t166 to i128
  %t181 = sub i128 %t180, %t179
  %t182 = add i128 %t181, 1
  %t183 = icmp sgt i128 %t179, %t180
  %t184 = select i1 %t183, i128 0, i128 %t182
  %t185 = trunc i128 %t184 to i64
  %t186 = load {ptr, ptr}, ptr %day_names_s11919
  %a.data.187 = extractvalue {ptr, ptr} %t186, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = load i32, ptr %weekday_s11925, !range !10
  %t194 = add i32 0, 3
  %t196 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t193, i32 %t194)
  %t197 = extractvalue {i32, i1} %t196, 0
  %t198 = extractvalue {i32, i1} %t196, 1
  br i1 %t198, label %L230, label %L231, !prof !0
L230:
  br label %L217  ; arithmetic overflow
L231:
  %t199 = add i32 0, 1
  %t201 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t197, i32 %t199)
  %t202 = extractvalue {i32, i1} %t201, 0
  %t203 = extractvalue {i32, i1} %t201, 1
  br i1 %t203, label %L232, label %L233, !prof !0
L232:
  br label %L217  ; arithmetic overflow
L233:
  %t204 = load i32, ptr %weekday_s11925, !range !10
  %t205 = add i32 0, 3
  %t207 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t204, i32 %t205)
  %t208 = extractvalue {i32, i1} %t207, 0
  %t209 = extractvalue {i32, i1} %t207, 1
  br i1 %t209, label %L234, label %L235, !prof !0
L234:
  br label %L217  ; arithmetic overflow
L235:
  %t210 = add i32 0, 3
  %t212 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t208, i32 %t210)
  %t213 = extractvalue {i32, i1} %t212, 0
  %t214 = extractvalue {i32, i1} %t212, 1
  br i1 %t214, label %L236, label %L237, !prof !0
L236:
  br label %L217  ; arithmetic overflow
L237:
  %t215 = sext i32 %t202 to i64
  %t216 = sext i32 %t213 to i64
  %t217 = sext i32 %a1.first.190 to i64
  %t218 = sext i32 %a1.last.192 to i64
  %t219 = icmp slt i64 %t215, %t217
  %t220 = icmp sgt i64 %t215, %t218
  %t221 = or i1 %t219, %t220
  %t222 = icmp slt i64 %t216, %t217
  %t223 = or i1 %t221, %t222
  %t224 = icmp sgt i64 %t216, %t218
  %t225 = or i1 %t223, %t224
  %t226 = icmp sle i64 %t215, %t216
  %t227 = and i1 %t225, %t226
  br i1 %t227, label %L238, label %L239, !prof !0
L238:
  br label %L217  ; slice bound outside array
L239:
  %t228 = sub i64 %t215, %t217  ; slice start - array low
  %t229 = sext i64 %t215 to i128
  %t230 = sext i64 %t216 to i128
  %t231 = sub i128 %t230, %t229
  %t232 = add i128 %t231, 1
  %t233 = icmp sgt i128 %t229, %t230
  %t234 = select i1 %t233, i128 0, i128 %t232
  %t235 = trunc i128 %t234 to i64
  %t236 = icmp ne i64 %t235, %t185
  br i1 %t236, label %L240, label %L241, !prof !0
L240:
  br label %L217  ; length check failed
L241:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %text_s11927, i64 %t178  ; &A (component)
  %a.elt.addr.238 = getelementptr inbounds [1 x i8], ptr %a.data.187, i64 %t228  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.238, i64 %t185, i1 false)
  ; [sparrow-times.adb:123:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %text_s11927, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr @.bnd12, 1
  store {ptr, ptr} %fat.241, ptr %t242
  %t243 = add i32 0, 6
  %t246 = icmp sge i32 %t243, 1
  %t247 = icmp sle i32 %t243, 2147483647
  %t248 = and i1 %t246, %t247
  br i1 %t248, label %L243, label %L242, !prof !1
L242:
  br label %L217  ; bound check
L243:
  %t249 = add i32 0, 2
  %t252 = icmp sge i32 %t249, 1
  %t253 = icmp sle i32 %t249, 2147483647
  %t254 = and i1 %t252, %t253
  br i1 %t254, label %L245, label %L244, !prof !1
L244:
  br label %L217  ; bound check
L245:
  %t256 = getelementptr i8, ptr %date_s11924, i64 16  ; field
  %t257 = load i64, ptr %t256  ; .Day
  call void @sparrow__times__put_s4243128960(ptr %t242, i32 %t243, i32 %t249, i64 %t257)
  ; [sparrow-times.adb:124:7]
  ; ASSIGN indexed/slice :=
  %t259 = add i32 0, 9
  %t260 = add i32 0, 11
  %t261 = sext i32 %t259 to i64
  %t262 = sext i32 %t260 to i64
  %t265 = icmp slt i64 %t261, 1
  %t266 = icmp sgt i64 %t261, 29
  %t267 = or i1 %t265, %t266
  %t268 = icmp slt i64 %t262, 1
  %t269 = or i1 %t267, %t268
  %t270 = icmp sgt i64 %t262, 29
  %t271 = or i1 %t269, %t270
  %t272 = icmp sle i64 %t261, %t262
  %t273 = and i1 %t271, %t272
  br i1 %t273, label %L246, label %L247, !prof !0
L246:
  br label %L217  ; slice bound outside array
L247:
  %t274 = sub i64 %t261, 1  ; slice start - array low
  %t275 = sext i64 %t261 to i128
  %t276 = sext i64 %t262 to i128
  %t277 = sub i128 %t276, %t275
  %t278 = add i128 %t277, 1
  %t279 = icmp sgt i128 %t275, %t276
  %t280 = select i1 %t279, i128 0, i128 %t278
  %t281 = trunc i128 %t280 to i64
  %t282 = load {ptr, ptr}, ptr %month_names_s11920
  %a.data.283 = extractvalue {ptr, ptr} %t282, 0
  %a.bounds.284 = extractvalue {ptr, ptr} %t282, 1
  %a1.first.addr.285 = getelementptr inbounds i32, ptr %a.bounds.284, i32 0
  %a1.first.286 = load i32, ptr %a1.first.addr.285
  %a1.last.addr.287 = getelementptr inbounds i32, ptr %a.bounds.284, i32 1
  %a1.last.288 = load i32, ptr %a1.last.addr.287
  %t289 = load i32, ptr %month_s11926, !range !10
  %t290 = add i32 0, 3
  %t292 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t289, i32 %t290)
  %t293 = extractvalue {i32, i1} %t292, 0
  %t294 = extractvalue {i32, i1} %t292, 1
  br i1 %t294, label %L248, label %L249, !prof !0
L248:
  br label %L217  ; arithmetic overflow
L249:
  %t295 = add i32 0, 2
  %t297 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t293, i32 %t295)
  %t298 = extractvalue {i32, i1} %t297, 0
  %t299 = extractvalue {i32, i1} %t297, 1
  br i1 %t299, label %L250, label %L251, !prof !0
L250:
  br label %L217  ; arithmetic overflow
L251:
  %t300 = load i32, ptr %month_s11926, !range !10
  %t301 = add i32 0, 3
  %t303 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t300, i32 %t301)
  %t304 = extractvalue {i32, i1} %t303, 0
  %t305 = extractvalue {i32, i1} %t303, 1
  br i1 %t305, label %L252, label %L253, !prof !0
L252:
  br label %L217  ; arithmetic overflow
L253:
  %t306 = sext i32 %t298 to i64
  %t307 = sext i32 %t304 to i64
  %t308 = sext i32 %a1.first.286 to i64
  %t309 = sext i32 %a1.last.288 to i64
  %t310 = icmp slt i64 %t306, %t308
  %t311 = icmp sgt i64 %t306, %t309
  %t312 = or i1 %t310, %t311
  %t313 = icmp slt i64 %t307, %t308
  %t314 = or i1 %t312, %t313
  %t315 = icmp sgt i64 %t307, %t309
  %t316 = or i1 %t314, %t315
  %t317 = icmp sle i64 %t306, %t307
  %t318 = and i1 %t316, %t317
  br i1 %t318, label %L254, label %L255, !prof !0
L254:
  br label %L217  ; slice bound outside array
L255:
  %t319 = sub i64 %t306, %t308  ; slice start - array low
  %t320 = sext i64 %t306 to i128
  %t321 = sext i64 %t307 to i128
  %t322 = sub i128 %t321, %t320
  %t323 = add i128 %t322, 1
  %t324 = icmp sgt i128 %t320, %t321
  %t325 = select i1 %t324, i128 0, i128 %t323
  %t326 = trunc i128 %t325 to i64
  %t327 = icmp ne i64 %t326, %t281
  br i1 %t327, label %L256, label %L257, !prof !0
L256:
  br label %L217  ; length check failed
L257:
  %a.elt.addr.328 = getelementptr inbounds [1 x i8], ptr %text_s11927, i64 %t274  ; &A (component)
  %a.elt.addr.329 = getelementptr inbounds [1 x i8], ptr %a.data.283, i64 %t319  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.328, ptr %a.elt.addr.329, i64 %t281, i1 false)
  ; [sparrow-times.adb:125:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.331 = insertvalue {ptr, ptr} undef, ptr %text_s11927, 0
  %fat.332 = insertvalue {ptr, ptr} %fat.data.331, ptr @.bnd13, 1
  store {ptr, ptr} %fat.332, ptr %t333
  %t334 = add i32 0, 13
  %t337 = icmp sge i32 %t334, 1
  %t338 = icmp sle i32 %t334, 2147483647
  %t339 = and i1 %t337, %t338
  br i1 %t339, label %L259, label %L258, !prof !1
L258:
  br label %L217  ; bound check
L259:
  %t340 = add i32 0, 4
  %t343 = icmp sge i32 %t340, 1
  %t344 = icmp sle i32 %t340, 2147483647
  %t345 = and i1 %t343, %t344
  br i1 %t345, label %L261, label %L260, !prof !1
L260:
  br label %L217  ; bound check
L261:
  %t347 = getelementptr i8, ptr %date_s11924, i64 0  ; field
  %t348 = load i64, ptr %t347  ; .Year
  call void @sparrow__times__put_s4243128960(ptr %t333, i32 %t334, i32 %t340, i64 %t348)
  ; [sparrow-times.adb:126:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.350 = insertvalue {ptr, ptr} undef, ptr %text_s11927, 0
  %fat.351 = insertvalue {ptr, ptr} %fat.data.350, ptr @.bnd14, 1
  store {ptr, ptr} %fat.351, ptr %t352
  %t353 = add i32 0, 18
  %t356 = icmp sge i32 %t353, 1
  %t357 = icmp sle i32 %t353, 2147483647
  %t358 = and i1 %t356, %t357
  br i1 %t358, label %L263, label %L262, !prof !1
L262:
  br label %L217  ; bound check
L263:
  %t359 = add i32 0, 2
  %t362 = icmp sge i32 %t359, 1
  %t363 = icmp sle i32 %t359, 2147483647
  %t364 = and i1 %t362, %t363
  br i1 %t364, label %L265, label %L264, !prof !1
L264:
  br label %L217  ; bound check
L265:
  %t365 = load i64, ptr %of_day_s11923
  %t366 = add i32 0, 3600
  %t368 = sext i32 %t366 to i64
  %t367 = sdiv i64 %t365, %t368
  call void @sparrow__times__put_s4243128960(ptr %t352, i32 %t353, i32 %t359, i64 %t367)
  ; [sparrow-times.adb:127:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.370 = insertvalue {ptr, ptr} undef, ptr %text_s11927, 0
  %fat.371 = insertvalue {ptr, ptr} %fat.data.370, ptr @.bnd15, 1
  store {ptr, ptr} %fat.371, ptr %t372
  %t373 = add i32 0, 21
  %t376 = icmp sge i32 %t373, 1
  %t377 = icmp sle i32 %t373, 2147483647
  %t378 = and i1 %t376, %t377
  br i1 %t378, label %L267, label %L266, !prof !1
L266:
  br label %L217  ; bound check
L267:
  %t379 = add i32 0, 2
  %t382 = icmp sge i32 %t379, 1
  %t383 = icmp sle i32 %t379, 2147483647
  %t384 = and i1 %t382, %t383
  br i1 %t384, label %L269, label %L268, !prof !1
L268:
  br label %L217  ; bound check
L269:
  %t385 = load i64, ptr %of_day_s11923
  %t386 = add i32 0, 60
  %t388 = sext i32 %t386 to i64
  %t387 = sdiv i64 %t385, %t388
  %t389 = add i32 0, 60
  %t391 = sext i32 %t389 to i64
  %t392 = ashr i64 %t387, 63  ; all ones when the dividend is negative
  %t393 = xor i64 %t387, %t392  ; reflect a negative dividend
  %t394 = udiv i64 %t393, 60
  %t395 = xor i64 %t394, %t392  ; floor quotient
  %t396 = mul i64 %t395, 60
  %t390 = sub i64 %t387, %t396
  call void @sparrow__times__put_s4243128960(ptr %t372, i32 %t373, i32 %t379, i64 %t390)
  ; [sparrow-times.adb:128:7]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.398 = insertvalue {ptr, ptr} undef, ptr %text_s11927, 0
  %fat.399 = insertvalue {ptr, ptr} %fat.data.398, ptr @.bnd16, 1
  store {ptr, ptr} %fat.399, ptr %t400
  %t401 = add i32 0, 24
  %t404 = icmp sge i32 %t401, 1
  %t405 = icmp sle i32 %t401, 2147483647
  %t406 = and i1 %t404, %t405
  br i1 %t406, label %L271, label %L270, !prof !1
L270:
  br label %L217  ; bound check
L271:
  %t407 = add i32 0, 2
  %t410 = icmp sge i32 %t407, 1
  %t411 = icmp sle i32 %t407, 2147483647
  %t412 = and i1 %t410, %t411
  br i1 %t412, label %L273, label %L272, !prof !1
L272:
  br label %L217  ; bound check
L273:
  %t413 = load i64, ptr %of_day_s11923
  %t414 = add i32 0, 60
  %t416 = sext i32 %t414 to i64
  %t417 = ashr i64 %t413, 63  ; all ones when the dividend is negative
  %t418 = xor i64 %t413, %t417  ; reflect a negative dividend
  %t419 = udiv i64 %t418, 60
  %t420 = xor i64 %t419, %t417  ; floor quotient
  %t421 = mul i64 %t420, 60
  %t415 = sub i64 %t413, %t421
  call void @sparrow__times__put_s4243128960(ptr %t400, i32 %t401, i32 %t407, i64 %t415)
  ; [sparrow-times.adb:129:7]
  ; RETURN from Http_Date
  %t425 = sext i32 1 to i64
  %t426 = sext i32 29 to i64
  %t427 = sub i64 %t426, %t425
  %t428 = add i64 %t427, 1
  %t429 = icmp sgt i64 %t425, %t426
  %t430 = select i1 %t429, i64 0, i64 %t428
  %t433 = sext i32 1 to i64
  %t434 = sext i32 29 to i64
  %t435 = sub i64 %t434, %t433
  %t436 = add i64 %t435, 1
  %t437 = icmp sgt i64 %t433, %t434
  %t438 = select i1 %t437, i64 0, i64 %t436
  %t439 = sext i32 1 to i64
  %t440 = sext i32 29 to i64
  %t441 = sub i64 %t440, %t439
  %t442 = add i64 %t441, 1
  %t443 = icmp sgt i64 %t439, %t440
  %t444 = select i1 %t443, i64 0, i64 %t442
  %t445 = sext i32 1 to i64
  %t446 = sext i32 29 to i64
  %t447 = sub i64 %t446, %t445
  %t448 = add i64 %t447, 1
  %t449 = icmp sgt i64 %t445, %t446
  %t450 = select i1 %t449, i64 0, i64 %t448
  %t451 = icmp ne i64 %t444, 0
  %t452 = icmp ne i64 %t430, 0
  %t453 = or i1 %t451, %t452
  %t454 = icmp ne i64 %t438, %t450
  %t455 = and i1 %t454, %t453
  br i1 %t455, label %L274, label %L275, !prof !0
L274:
  br label %L217  ; length check failed
L275:
  %t456 = load i232, ptr %text_s11927, align 1  ; the result travels in registers
  ret i232 %t456
}


; ============================================================
; PROCEDURE Parse_Rfc3339
  ; [sparrow-times.adb:136:4]
; ============================================================
define void @sparrow__times__parse_rfc3339_s3688438107({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %__frame_base = alloca i8, i64 32, align 16
  %next_s11931 = getelementptr i8, ptr %__frame_base, i64 16  ; Next in the activation record
  %bad_s11932 = getelementptr i8, ptr %__frame_base, i64 20  ; Bad in the activation record
  %year_s11941 = alloca i64
  %month_s11942 = alloca i64
  %day_s11943 = alloca i64
  %hour_s11944 = alloca i64
  %minute_s11945 = alloca i64
  %second_s11946 = alloca i64
  %micros_s11947 = alloca i64
  %scale_s11948 = alloca i64
  %offset_s11949 = alloca i64
  %offset_hour_s11950 = alloca i64
  %offset_minute_s11951 = alloca i64
  %west_s11952 = alloca i8, align 4
  %t65 = alloca i64  ; copy-in/copy-out temp
  %t78 = alloca i64  ; copy-in/copy-out temp
  %t91 = alloca i64  ; copy-in/copy-out temp
  %t104 = alloca i64  ; copy-in/copy-out temp
  %t117 = alloca i64  ; copy-in/copy-out temp
  %t130 = alloca i64  ; copy-in/copy-out temp
  %t356 = alloca i1  ; membership choices
  %t401 = alloca i1  ; membership choices
  %t457 = alloca i64  ; copy-in/copy-out temp
  %t470 = alloca i64  ; copy-in/copy-out temp
  ; Frame for nested function access
  %source_s11928 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %source_s11928
  %time_s11929 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s11930 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-times.adb:137:7]
  ; VAR Next : i32
  %t6 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %next_s11931
  ; [sparrow-times.adb:138:7]
  ; VAR Bad : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %bad_s11932
  store i1 true, ptr @number_s11933.elab  ; Number body elaborated
  store i1 true, ptr @expect_s11937.elab  ; Expect body elaborated
  ; [sparrow-times.adb:163:7]
  ; VAR Year : i64
  ; VAR Month : i64
  ; VAR Day : i64
  ; VAR Hour : i64
  ; VAR Minute : i64
  ; VAR Second : i64
  ; [sparrow-times.adb:164:7]
  ; VAR Micros : i64
  %t11 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t12 = sext i32 %t11 to i64
  store i64 %t12, ptr %micros_s11947
  ; [sparrow-times.adb:165:7]
  ; VAR Scale : i64
  %t13 = add i32 0, 100000
  ; bound check omitted: the operands confine the value to Long
  %t14 = sext i32 %t13 to i64
  store i64 %t14, ptr %scale_s11948
  ; [sparrow-times.adb:166:7]
  ; VAR Offset : i64
  %t15 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t16 = sext i32 %t15 to i64
  store i64 %t16, ptr %offset_s11949
  ; [sparrow-times.adb:167:7]
  ; VAR Offset_Hour : i64
  ; [sparrow-times.adb:168:7]
  ; VAR Offset_Minute : i64
  ; [sparrow-times.adb:169:7]
  ; VAR West : i8
  ; [sparrow-times.adb:171:7]
  ; ASSIGN Time :=
  %t17 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  %t19 = sext i32 %t17 to i64
  store i64 %t19, ptr %time_s11929  ; assignment
  ; [sparrow-times.adb:172:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s11930  ; assignment
  ; [sparrow-times.adb:173:7]
  ; IF statement
  ; -- evaluate condition
  %t23 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.24 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t29 = sext i32 %a1.first.26 to i64
  %t30 = sext i32 %a1.last to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i32 0, 20
  %t36 = add i32 0, 40
  %t37 = sext i32 %t35 to i64
  %t38 = sext i32 %t36 to i64
  %t39 = icmp sge i64 %t34, %t37
  %t40 = icmp sle i64 %t34, %t38
  %t41 = and i1 %t39, %t40
  %t42 = xor i1 %t41, 1
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Lorelse_check281
Lorelse_check281:
  br i1 %t44, label %Lorelse_done280, label %Lorelse_right279
Lorelse_right279:
  %t46 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.47 = extractvalue {ptr, ptr} %t46, 1
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = add i32 0, 2147483647  ; Last'LAST
  %t51 = icmp eq i32 %a1.last.49, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Lorelse_merge282
Lorelse_merge282:
  br label %Lorelse_done280
Lorelse_done280:
  %t54 = phi i1 [ true, %Lorelse_check281 ], [ %t53, %Lorelse_merge282 ]
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L283, label %L284  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L283:
  ; [sparrow-times.adb:174:10]
  ; RETURN from Parse_Rfc3339
  ret void
L284:
  br label %L278
  ; -- END IF
L278:
  ; [sparrow-times.adb:177:7]
  ; CALL Number
  ; apply Number (procedure)
  %t57 = add i32 0, 4
  %t60 = icmp sge i32 %t57, 1
  %t61 = icmp sle i32 %t57, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L286, label %L285, !prof !1
L285:
  br label %L287
L287:
  %t63 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t63)  ; bound check
  unreachable
L286:
  %t66 = load i64, ptr %year_s11941
  store i64 %t66, ptr %t65  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t57, ptr %t65)
  %t67 = load i64, ptr %t65  ; copy-out
  store i64 %t67, ptr %year_s11941  ; OUT param copy-back
  ; [sparrow-times.adb:177:27]
  ; CALL Expect
  ; apply Expect (procedure)
  %t68 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd17, 1
  call void @expect_s11937(ptr %__frame_base, {ptr, ptr} %fat)
  ; [sparrow-times.adb:178:7]
  ; CALL Number
  ; apply Number (procedure)
  %t71 = add i32 0, 2
  %t74 = icmp sge i32 %t71, 1
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L289, label %L288, !prof !1
L288:
  br label %L287  ; bound check
L289:
  %t79 = load i64, ptr %month_s11942
  store i64 %t79, ptr %t78  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t71, ptr %t78)
  %t80 = load i64, ptr %t78  ; copy-out
  store i64 %t80, ptr %month_s11942  ; OUT param copy-back
  ; [sparrow-times.adb:178:27]
  ; CALL Expect
  ; apply Expect (procedure)
  %t81 = getelementptr [1 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.82 = insertvalue {ptr, ptr} undef, ptr %t81, 0
  %fat.83 = insertvalue {ptr, ptr} %fat.data.82, ptr @.bnd18, 1
  call void @expect_s11937(ptr %__frame_base, {ptr, ptr} %fat.83)
  ; [sparrow-times.adb:179:7]
  ; CALL Number
  ; apply Number (procedure)
  %t84 = add i32 0, 2
  %t87 = icmp sge i32 %t84, 1
  %t88 = icmp sle i32 %t84, 2147483647
  %t89 = and i1 %t87, %t88
  br i1 %t89, label %L291, label %L290, !prof !1
L290:
  br label %L287  ; bound check
L291:
  %t92 = load i64, ptr %day_s11943
  store i64 %t92, ptr %t91  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t84, ptr %t91)
  %t93 = load i64, ptr %t91  ; copy-out
  store i64 %t93, ptr %day_s11943  ; OUT param copy-back
  ; [sparrow-times.adb:179:27]
  ; CALL Expect
  ; apply Expect (procedure)
  %t94 = getelementptr [3 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr @.bnd19, 1
  call void @expect_s11937(ptr %__frame_base, {ptr, ptr} %fat.96)
  ; [sparrow-times.adb:180:7]
  ; CALL Number
  ; apply Number (procedure)
  %t97 = add i32 0, 2
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L293, label %L292, !prof !1
L292:
  br label %L287  ; bound check
L293:
  %t105 = load i64, ptr %hour_s11944
  store i64 %t105, ptr %t104  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t97, ptr %t104)
  %t106 = load i64, ptr %t104  ; copy-out
  store i64 %t106, ptr %hour_s11944  ; OUT param copy-back
  ; [sparrow-times.adb:180:27]
  ; CALL Expect
  ; apply Expect (procedure)
  %t107 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr @.bnd20, 1
  call void @expect_s11937(ptr %__frame_base, {ptr, ptr} %fat.109)
  ; [sparrow-times.adb:181:7]
  ; CALL Number
  ; apply Number (procedure)
  %t110 = add i32 0, 2
  %t113 = icmp sge i32 %t110, 1
  %t114 = icmp sle i32 %t110, 2147483647
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L295, label %L294, !prof !1
L294:
  br label %L287  ; bound check
L295:
  %t118 = load i64, ptr %minute_s11945
  store i64 %t118, ptr %t117  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t110, ptr %t117)
  %t119 = load i64, ptr %t117  ; copy-out
  store i64 %t119, ptr %minute_s11945  ; OUT param copy-back
  ; [sparrow-times.adb:181:27]
  ; CALL Expect
  ; apply Expect (procedure)
  %t120 = getelementptr [1 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr @.bnd21, 1
  call void @expect_s11937(ptr %__frame_base, {ptr, ptr} %fat.122)
  ; [sparrow-times.adb:182:7]
  ; CALL Number
  ; apply Number (procedure)
  %t123 = add i32 0, 2
  %t126 = icmp sge i32 %t123, 1
  %t127 = icmp sle i32 %t123, 2147483647
  %t128 = and i1 %t126, %t127
  br i1 %t128, label %L297, label %L296, !prof !1
L296:
  br label %L287  ; bound check
L297:
  %t131 = load i64, ptr %second_s11946
  store i64 %t131, ptr %t130  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t123, ptr %t130)
  %t132 = load i64, ptr %t130  ; copy-out
  store i64 %t132, ptr %second_s11946  ; OUT param copy-back
  ; [sparrow-times.adb:183:7]
  ; IF statement
  ; -- evaluate condition
  %t133 = load i8, ptr %bad_s11932
  %t134 = icmp ne i8 %t133, 0
  br i1 %t134, label %L299, label %L300  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L299:
  ; [sparrow-times.adb:184:10]
  ; RETURN from Parse_Rfc3339
  ret void
L300:
  br label %L298
  ; -- END IF
L298:
  ; [sparrow-times.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t135 = load i32, ptr %next_s11931
  %t137 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.138 = extractvalue {ptr, ptr} %t137, 1
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %t141 = icmp sle i32 %t135, %a1.last.140
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br label %Landthen_check304
Landthen_check304:
  br i1 %t143, label %Landthen_right302, label %Landthen_done303
Landthen_right302:
  ; apply Source (symbol)
  %t144 = load {ptr, ptr}, ptr %source_s11928
  %a.data = extractvalue {ptr, ptr} %t144, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %t144, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %t151 = load i32, ptr %next_s11931
  %a.last = sext i32 %t151 to i64
  %t153 = sext i32 %a1.first.148 to i64
  %t154 = sext i32 %a1.last.150 to i64
  %index.offset = sub i64 %a.last, %t153  ; index - first
  %t156 = sub i64 %t154, %t153
  %t157 = add i64 %t156, 1
  %t158 = icmp slt i64 %t157, 1
  %index.room = select i1 %t158, i64 0, i64 %t157  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L305, label %L306, !prof !0
L305:
  br label %L287  ; index check failed
L306:
  %t161 = sext i32 %t151 to i64
  %t162 = sext i32 %a1.first.148 to i64
  %elt.offset = sub nsw i64 %t161, %t162  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t166 = add i8 0, 46
  %t167 = icmp eq i8 %a.elt, %t166
  %t168 = zext i1 %t167 to i8
  %t169 = icmp ne i8 %t168, 0
  br label %Landthen_merge307
Landthen_merge307:
  br label %Landthen_done303
Landthen_done303:
  %t170 = phi i1 [ false, %Landthen_check304 ], [ %t169, %Landthen_merge307 ]
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br i1 %t172, label %L308, label %L309  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L308:
  ; [sparrow-times.adb:188:10]
  ; ASSIGN Next :=
  %t173 = load i32, ptr %next_s11931
  %t174 = add i32 0, 1
  %t176 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t173, i32 %t174)
  %t177 = extractvalue {i32, i1} %t176, 0
  %t178 = extractvalue {i32, i1} %t176, 1
  br i1 %t178, label %L310, label %L311, !prof !0
L310:
  br label %L287  ; arithmetic overflow
L311:
  store i32 %t177, ptr %next_s11931  ; assignment
  ; [sparrow-times.adb:189:10]
  ; IF statement
  ; -- evaluate condition
  %t180 = load i32, ptr %next_s11931
  %t182 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.183 = extractvalue {ptr, ptr} %t182, 1
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.185 = load i32, ptr %a1.last.addr.184
  %t186 = icmp sgt i32 %t180, %a1.last.185
  %t187 = zext i1 %t186 to i8
  %t188 = icmp ne i8 %t187, 0
  br label %Lorelse_check315
Lorelse_check315:
  br i1 %t188, label %Lorelse_done314, label %Lorelse_right313
Lorelse_right313:
  ; apply Source (symbol)
  %t189 = load {ptr, ptr}, ptr %source_s11928
  %a.data.190 = extractvalue {ptr, ptr} %t189, 0
  %a.bounds.191 = extractvalue {ptr, ptr} %t189, 1
  %a1.first.addr.192 = getelementptr inbounds i32, ptr %a.bounds.191, i32 0
  %a1.first.193 = load i32, ptr %a1.first.addr.192
  %a1.last.addr.194 = getelementptr inbounds i32, ptr %a.bounds.191, i32 1
  %a1.last.195 = load i32, ptr %a1.last.addr.194
  %t196 = load i32, ptr %next_s11931
  %a.last.197 = sext i32 %t196 to i64
  %t198 = sext i32 %a1.first.193 to i64
  %t199 = sext i32 %a1.last.195 to i64
  %index.offset.200 = sub i64 %a.last.197, %t198  ; index - first
  %t201 = sub i64 %t199, %t198
  %t202 = add i64 %t201, 1
  %t203 = icmp slt i64 %t202, 1
  %index.room.204 = select i1 %t203, i64 0, i64 %t202  ; the elements
  %index.outside.205 = icmp uge i64 %index.offset.200, %index.room.204
  br i1 %index.outside.205, label %L316, label %L317, !prof !0
L316:
  br label %L287  ; index check failed
L317:
  %t206 = sext i32 %t196 to i64
  %t207 = sext i32 %a1.first.193 to i64
  %elt.offset.208 = sub nsw i64 %t206, %t207  ; index - A'FIRST
  %a.elt.addr.209 = getelementptr inbounds i8, ptr %a.data.190, i64 %elt.offset.208  ; &A (I)
  %a.elt.210 = load i8, ptr %a.elt.addr.209  ; A (I)
  %t211 = add i8 0, 48
  %t212 = add i8 0, 57
  %t213 = zext i8 %a.elt.210 to i32
  %t214 = zext i8 %t211 to i32
  %t215 = zext i8 %t212 to i32
  %t216 = icmp sge i32 %t213, %t214
  %t217 = icmp sle i32 %t213, %t215
  %t218 = and i1 %t216, %t217
  %t219 = xor i1 %t218, 1
  %t220 = zext i1 %t219 to i8
  %t221 = icmp ne i8 %t220, 0
  br label %Lorelse_merge318
Lorelse_merge318:
  br label %Lorelse_done314
Lorelse_done314:
  %t222 = phi i1 [ true, %Lorelse_check315 ], [ %t221, %Lorelse_merge318 ]
  %t223 = zext i1 %t222 to i8
  %t224 = icmp ne i8 %t223, 0
  br i1 %t224, label %L319, label %L320  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L319:
  ; [sparrow-times.adb:190:13]
  ; RETURN from Parse_Rfc3339
  ret void
L320:
  br label %L312
  ; -- END IF
L312:
  ; [sparrow-times.adb:192:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L321
  ; -- loop header (L321)
L321:
  ; -- WHILE condition
  %t226 = load i32, ptr %next_s11931
  %t228 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.229 = extractvalue {ptr, ptr} %t228, 1
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.229, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %t232 = icmp sle i32 %t226, %a1.last.231
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br label %Landthen_check326
Landthen_check326:
  br i1 %t234, label %Landthen_right324, label %Landthen_done325
Landthen_right324:
  ; apply Source (symbol)
  %t235 = load {ptr, ptr}, ptr %source_s11928
  %a.data.236 = extractvalue {ptr, ptr} %t235, 0
  %a.bounds.237 = extractvalue {ptr, ptr} %t235, 1
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.237, i32 0
  %a1.first.239 = load i32, ptr %a1.first.addr.238
  %a1.last.addr.240 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.241 = load i32, ptr %a1.last.addr.240
  %t242 = load i32, ptr %next_s11931
  %a.last.243 = sext i32 %t242 to i64
  %t244 = sext i32 %a1.first.239 to i64
  %t245 = sext i32 %a1.last.241 to i64
  %index.offset.246 = sub i64 %a.last.243, %t244  ; index - first
  %t247 = sub i64 %t245, %t244
  %t248 = add i64 %t247, 1
  %t249 = icmp slt i64 %t248, 1
  %index.room.250 = select i1 %t249, i64 0, i64 %t248  ; the elements
  %index.outside.251 = icmp uge i64 %index.offset.246, %index.room.250
  br i1 %index.outside.251, label %L327, label %L328, !prof !0
L327:
  br label %L287  ; index check failed
L328:
  %t252 = sext i32 %t242 to i64
  %t253 = sext i32 %a1.first.239 to i64
  %elt.offset.254 = sub nsw i64 %t252, %t253  ; index - A'FIRST
  %a.elt.addr.255 = getelementptr inbounds i8, ptr %a.data.236, i64 %elt.offset.254  ; &A (I)
  %a.elt.256 = load i8, ptr %a.elt.addr.255  ; A (I)
  %t257 = add i8 0, 48
  %t258 = add i8 0, 57
  %t259 = zext i8 %a.elt.256 to i32
  %t260 = zext i8 %t257 to i32
  %t261 = zext i8 %t258 to i32
  %t262 = icmp sge i32 %t259, %t260
  %t263 = icmp sle i32 %t259, %t261
  %t264 = and i1 %t262, %t263
  %t265 = zext i1 %t264 to i8
  %t266 = icmp ne i8 %t265, 0
  br label %Landthen_merge329
Landthen_merge329:
  br label %Landthen_done325
Landthen_done325:
  %t267 = phi i1 [ false, %Landthen_check326 ], [ %t266, %Landthen_merge329 ]
  %t268 = zext i1 %t267 to i8
  %t269 = icmp ne i8 %t268, 0
  br i1 %t269, label %L322, label %L323  ; WHILE cond -> body/exit
  ; -- loop body (L322)
L322:
  ; [sparrow-times.adb:193:13]
  ; ASSIGN Micros :=
  %t270 = load i64, ptr %micros_s11947
  %t271 = load i64, ptr %scale_s11948
  ; apply Source (symbol)
  %t273 = load {ptr, ptr}, ptr %source_s11928
  %a.data.274 = extractvalue {ptr, ptr} %t273, 0
  %a.bounds.275 = extractvalue {ptr, ptr} %t273, 1
  %a1.first.addr.276 = getelementptr inbounds i32, ptr %a.bounds.275, i32 0
  %a1.first.277 = load i32, ptr %a1.first.addr.276
  %a1.last.addr.278 = getelementptr inbounds i32, ptr %a.bounds.275, i32 1
  %a1.last.279 = load i32, ptr %a1.last.addr.278
  %t280 = load i32, ptr %next_s11931
  %a.last.281 = sext i32 %t280 to i64
  %t282 = sext i32 %a1.first.277 to i64
  %t283 = sext i32 %a1.last.279 to i64
  %index.offset.284 = sub i64 %a.last.281, %t282  ; index - first
  %t285 = sub i64 %t283, %t282
  %t286 = add i64 %t285, 1
  %t287 = icmp slt i64 %t286, 1
  %index.room.288 = select i1 %t287, i64 0, i64 %t286  ; the elements
  %index.outside.289 = icmp uge i64 %index.offset.284, %index.room.288
  br i1 %index.outside.289, label %L330, label %L331, !prof !0
L330:
  br label %L287  ; index check failed
L331:
  %t290 = sext i32 %t280 to i64
  %t291 = sext i32 %a1.first.277 to i64
  %elt.offset.292 = sub nsw i64 %t290, %t291  ; index - A'FIRST
  %a.elt.addr.293 = getelementptr inbounds i8, ptr %a.data.274, i64 %elt.offset.292  ; &A (I)
  %a.elt.294 = load i8, ptr %a.elt.addr.293  ; A (I)
  %t295 = zext i8 %a.elt.294 to i32
  %t297 = add i8 0, 48
  %t298 = zext i8 %t297 to i32
  %t300 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t295, i32 %t298)
  %t301 = extractvalue {i32, i1} %t300, 0
  %t302 = extractvalue {i32, i1} %t300, 1
  br i1 %t302, label %L332, label %L333, !prof !0
L332:
  br label %L287  ; arithmetic overflow
L333:
  %t304 = sext i32 %t301 to i64
  %t305 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t271, i64 %t304)
  %t306 = extractvalue {i64, i1} %t305, 0
  %t307 = extractvalue {i64, i1} %t305, 1
  br i1 %t307, label %L334, label %L335, !prof !0
L334:
  br label %L287  ; arithmetic overflow
L335:
  %t309 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t270, i64 %t306)
  %t310 = extractvalue {i64, i1} %t309, 0
  %t311 = extractvalue {i64, i1} %t309, 1
  br i1 %t311, label %L336, label %L337, !prof !0
L336:
  br label %L287  ; arithmetic overflow
L337:
  store i64 %t310, ptr %micros_s11947  ; assignment
  ; [sparrow-times.adb:194:13]
  ; ASSIGN Scale :=
  %t313 = load i64, ptr %scale_s11948
  %t314 = add i32 0, 10
  %t316 = sext i32 %t314 to i64
  %t315 = sdiv i64 %t313, %t316
  ; bound check omitted: the operands confine the value to Long
  store i64 %t315, ptr %scale_s11948  ; assignment
  ; [sparrow-times.adb:195:13]
  ; ASSIGN Next :=
  %t318 = load i32, ptr %next_s11931
  %t319 = add i32 0, 1
  %t321 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t318, i32 %t319)
  %t322 = extractvalue {i32, i1} %t321, 0
  %t323 = extractvalue {i32, i1} %t321, 1
  br i1 %t323, label %L338, label %L339, !prof !0
L338:
  br label %L287  ; arithmetic overflow
L339:
  store i32 %t322, ptr %next_s11931  ; assignment
  ; -- back to loop header
  br label %L321
  ; -- END LOOP (L323)
L323:
  br label %L301
L309:
  br label %L301
  ; -- END IF
L301:
  ; [sparrow-times.adb:199:7]
  ; IF statement
  ; -- evaluate condition
  %t325 = load i32, ptr %next_s11931
  %t327 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.328 = extractvalue {ptr, ptr} %t327, 1
  %a1.last.addr.329 = getelementptr inbounds i32, ptr %a.bounds.328, i32 1
  %a1.last.330 = load i32, ptr %a1.last.addr.329
  %t331 = icmp sgt i32 %t325, %a1.last.330
  %t332 = zext i1 %t331 to i8
  %t333 = icmp ne i8 %t332, 0
  br i1 %t333, label %L341, label %L342  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L341:
  ; [sparrow-times.adb:200:10]
  ; RETURN from Parse_Rfc3339
  ret void

  ; -- ELSIF #1
  ; [sparrow-times.adb:201:7]
L342:
  ; apply Source (symbol)
  %t334 = load {ptr, ptr}, ptr %source_s11928
  %a.data.335 = extractvalue {ptr, ptr} %t334, 0
  %a.bounds.336 = extractvalue {ptr, ptr} %t334, 1
  %a1.first.addr.337 = getelementptr inbounds i32, ptr %a.bounds.336, i32 0
  %a1.first.338 = load i32, ptr %a1.first.addr.337
  %a1.last.addr.339 = getelementptr inbounds i32, ptr %a.bounds.336, i32 1
  %a1.last.340 = load i32, ptr %a1.last.addr.339
  %t341 = load i32, ptr %next_s11931
  %a.last.342 = sext i32 %t341 to i64
  %t343 = sext i32 %a1.first.338 to i64
  %t344 = sext i32 %a1.last.340 to i64
  %index.offset.345 = sub i64 %a.last.342, %t343  ; index - first
  %t346 = sub i64 %t344, %t343
  %t347 = add i64 %t346, 1
  %t348 = icmp slt i64 %t347, 1
  %index.room.349 = select i1 %t348, i64 0, i64 %t347  ; the elements
  %index.outside.350 = icmp uge i64 %index.offset.345, %index.room.349
  br i1 %index.outside.350, label %L343, label %L344, !prof !0
L343:
  br label %L287  ; index check failed
L344:
  %t351 = sext i32 %t341 to i64
  %t352 = sext i32 %a1.first.338 to i64
  %elt.offset.353 = sub nsw i64 %t351, %t352  ; index - A'FIRST
  %a.elt.addr.354 = getelementptr inbounds i8, ptr %a.data.335, i64 %elt.offset.353  ; &A (I)
  %a.elt.355 = load i8, ptr %a.elt.addr.354  ; A (I)
  store i1 true, ptr %t356
  %t357 = add i8 0, 90
  %t358 = icmp eq i8 %a.elt.355, %t357
  %t359 = xor i1 %t358, 1
  %t360 = load i1, ptr %t356
  %t361 = and i1 %t360, %t359
  store i1 %t361, ptr %t356
  %t362 = load i1, ptr %t356
  br i1 %t362, label %L346, label %L345  ; try the next choice while none has matched
L346:
  %t363 = add i8 0, 122
  %t364 = icmp eq i8 %a.elt.355, %t363
  %t365 = xor i1 %t364, 1
  %t366 = load i1, ptr %t356
  %t367 = and i1 %t366, %t365
  store i1 %t367, ptr %t356
  br label %L345
L345:
  %t368 = load i1, ptr %t356
  %t369 = xor i1 %t368, 1
  %t370 = zext i1 %t369 to i8
  %t371 = icmp ne i8 %t370, 0
  br i1 %t371, label %L347, label %L348  ; ELSIF cond
L347:
  ; [sparrow-times.adb:202:10]
  ; ASSIGN Next :=
  %t372 = load i32, ptr %next_s11931
  %t373 = add i32 0, 1
  %t375 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t372, i32 %t373)
  %t376 = extractvalue {i32, i1} %t375, 0
  %t377 = extractvalue {i32, i1} %t375, 1
  br i1 %t377, label %L349, label %L350, !prof !0
L349:
  br label %L287  ; arithmetic overflow
L350:
  store i32 %t376, ptr %next_s11931  ; assignment
  br label %L340

  ; -- ELSIF #2
  ; [sparrow-times.adb:203:7]
L348:
  ; apply Source (symbol)
  %t379 = load {ptr, ptr}, ptr %source_s11928
  %a.data.380 = extractvalue {ptr, ptr} %t379, 0
  %a.bounds.381 = extractvalue {ptr, ptr} %t379, 1
  %a1.first.addr.382 = getelementptr inbounds i32, ptr %a.bounds.381, i32 0
  %a1.first.383 = load i32, ptr %a1.first.addr.382
  %a1.last.addr.384 = getelementptr inbounds i32, ptr %a.bounds.381, i32 1
  %a1.last.385 = load i32, ptr %a1.last.addr.384
  %t386 = load i32, ptr %next_s11931
  %a.last.387 = sext i32 %t386 to i64
  %t388 = sext i32 %a1.first.383 to i64
  %t389 = sext i32 %a1.last.385 to i64
  %index.offset.390 = sub i64 %a.last.387, %t388  ; index - first
  %t391 = sub i64 %t389, %t388
  %t392 = add i64 %t391, 1
  %t393 = icmp slt i64 %t392, 1
  %index.room.394 = select i1 %t393, i64 0, i64 %t392  ; the elements
  %index.outside.395 = icmp uge i64 %index.offset.390, %index.room.394
  br i1 %index.outside.395, label %L351, label %L352, !prof !0
L351:
  br label %L287  ; index check failed
L352:
  %t396 = sext i32 %t386 to i64
  %t397 = sext i32 %a1.first.383 to i64
  %elt.offset.398 = sub nsw i64 %t396, %t397  ; index - A'FIRST
  %a.elt.addr.399 = getelementptr inbounds i8, ptr %a.data.380, i64 %elt.offset.398  ; &A (I)
  %a.elt.400 = load i8, ptr %a.elt.addr.399  ; A (I)
  store i1 true, ptr %t401
  %t402 = add i8 0, 43
  %t403 = icmp eq i8 %a.elt.400, %t402
  %t404 = xor i1 %t403, 1
  %t405 = load i1, ptr %t401
  %t406 = and i1 %t405, %t404
  store i1 %t406, ptr %t401
  %t407 = load i1, ptr %t401
  br i1 %t407, label %L354, label %L353  ; try the next choice while none has matched
L354:
  %t408 = add i8 0, 45
  %t409 = icmp eq i8 %a.elt.400, %t408
  %t410 = xor i1 %t409, 1
  %t411 = load i1, ptr %t401
  %t412 = and i1 %t411, %t410
  store i1 %t412, ptr %t401
  br label %L353
L353:
  %t413 = load i1, ptr %t401
  %t414 = xor i1 %t413, 1
  %t415 = zext i1 %t414 to i8
  %t416 = icmp ne i8 %t415, 0
  br i1 %t416, label %L355, label %L356  ; ELSIF cond
L355:
  ; [sparrow-times.adb:204:10]
  ; ASSIGN West :=
  ; apply Source (symbol)
  %t417 = load {ptr, ptr}, ptr %source_s11928
  %a.data.418 = extractvalue {ptr, ptr} %t417, 0
  %a.bounds.419 = extractvalue {ptr, ptr} %t417, 1
  %a1.first.addr.420 = getelementptr inbounds i32, ptr %a.bounds.419, i32 0
  %a1.first.421 = load i32, ptr %a1.first.addr.420
  %a1.last.addr.422 = getelementptr inbounds i32, ptr %a.bounds.419, i32 1
  %a1.last.423 = load i32, ptr %a1.last.addr.422
  %t424 = load i32, ptr %next_s11931
  %a.last.425 = sext i32 %t424 to i64
  %t426 = sext i32 %a1.first.421 to i64
  %t427 = sext i32 %a1.last.423 to i64
  %index.offset.428 = sub i64 %a.last.425, %t426  ; index - first
  %t429 = sub i64 %t427, %t426
  %t430 = add i64 %t429, 1
  %t431 = icmp slt i64 %t430, 1
  %index.room.432 = select i1 %t431, i64 0, i64 %t430  ; the elements
  %index.outside.433 = icmp uge i64 %index.offset.428, %index.room.432
  br i1 %index.outside.433, label %L357, label %L358, !prof !0
L357:
  br label %L287  ; index check failed
L358:
  %t434 = sext i32 %t424 to i64
  %t435 = sext i32 %a1.first.421 to i64
  %elt.offset.436 = sub nsw i64 %t434, %t435  ; index - A'FIRST
  %a.elt.addr.437 = getelementptr inbounds i8, ptr %a.data.418, i64 %elt.offset.436  ; &A (I)
  %a.elt.438 = load i8, ptr %a.elt.addr.437  ; A (I)
  %t439 = add i8 0, 45
  %t440 = icmp eq i8 %a.elt.438, %t439
  %t441 = zext i1 %t440 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t441, ptr %west_s11952  ; assignment
  ; [sparrow-times.adb:205:10]
  ; ASSIGN Next :=
  %t443 = load i32, ptr %next_s11931
  %t444 = add i32 0, 1
  %t446 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t443, i32 %t444)
  %t447 = extractvalue {i32, i1} %t446, 0
  %t448 = extractvalue {i32, i1} %t446, 1
  br i1 %t448, label %L359, label %L360, !prof !0
L359:
  br label %L287  ; arithmetic overflow
L360:
  store i32 %t447, ptr %next_s11931  ; assignment
  ; [sparrow-times.adb:206:10]
  ; CALL Number
  ; apply Number (procedure)
  %t450 = add i32 0, 2
  %t453 = icmp sge i32 %t450, 1
  %t454 = icmp sle i32 %t450, 2147483647
  %t455 = and i1 %t453, %t454
  br i1 %t455, label %L362, label %L361, !prof !1
L361:
  br label %L287  ; bound check
L362:
  %t458 = load i64, ptr %offset_hour_s11950
  store i64 %t458, ptr %t457  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t450, ptr %t457)
  %t459 = load i64, ptr %t457  ; copy-out
  store i64 %t459, ptr %offset_hour_s11950  ; OUT param copy-back
  ; [sparrow-times.adb:206:35]
  ; CALL Expect
  ; apply Expect (procedure)
  %t460 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.461 = insertvalue {ptr, ptr} undef, ptr %t460, 0
  %fat.462 = insertvalue {ptr, ptr} %fat.data.461, ptr @.bnd22, 1
  call void @expect_s11937(ptr %__frame_base, {ptr, ptr} %fat.462)
  ; [sparrow-times.adb:207:10]
  ; CALL Number
  ; apply Number (procedure)
  %t463 = add i32 0, 2
  %t466 = icmp sge i32 %t463, 1
  %t467 = icmp sle i32 %t463, 2147483647
  %t468 = and i1 %t466, %t467
  br i1 %t468, label %L364, label %L363, !prof !1
L363:
  br label %L287  ; bound check
L364:
  %t471 = load i64, ptr %offset_minute_s11951
  store i64 %t471, ptr %t470  ; copy-in
  call void @number_s11933(ptr %__frame_base, i32 %t463, ptr %t470)
  %t472 = load i64, ptr %t470  ; copy-out
  store i64 %t472, ptr %offset_minute_s11951  ; OUT param copy-back
  ; [sparrow-times.adb:208:10]
  ; IF statement
  ; -- evaluate condition
  %t473 = load i8, ptr %bad_s11932
  %t474 = icmp ne i8 %t473, 0
  br label %Lorelse_check368
Lorelse_check368:
  br i1 %t474, label %Lorelse_done367, label %Lorelse_right366
Lorelse_right366:
  %t475 = load i64, ptr %offset_hour_s11950
  %t476 = add i32 0, 23
  %t478 = sext i32 %t476 to i64
  %t477 = icmp sgt i64 %t475, %t478
  %t479 = zext i1 %t477 to i8
  %t480 = icmp ne i8 %t479, 0
  br label %Lorelse_merge369
Lorelse_merge369:
  br label %Lorelse_done367
Lorelse_done367:
  %t481 = phi i1 [ true, %Lorelse_check368 ], [ %t480, %Lorelse_merge369 ]
  %t482 = zext i1 %t481 to i8
  %t483 = icmp ne i8 %t482, 0
  br label %Lorelse_check372
Lorelse_check372:
  br i1 %t483, label %Lorelse_done371, label %Lorelse_right370
Lorelse_right370:
  %t484 = load i64, ptr %offset_minute_s11951
  %t485 = add i32 0, 59
  %t487 = sext i32 %t485 to i64
  %t486 = icmp sgt i64 %t484, %t487
  %t488 = zext i1 %t486 to i8
  %t489 = icmp ne i8 %t488, 0
  br label %Lorelse_merge373
Lorelse_merge373:
  br label %Lorelse_done371
Lorelse_done371:
  %t490 = phi i1 [ true, %Lorelse_check372 ], [ %t489, %Lorelse_merge373 ]
  %t491 = zext i1 %t490 to i8
  %t492 = icmp ne i8 %t491, 0
  br i1 %t492, label %L374, label %L375  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L374:
  ; [sparrow-times.adb:209:13]
  ; RETURN from Parse_Rfc3339
  ret void
L375:
  br label %L365
  ; -- END IF
L365:
  ; [sparrow-times.adb:211:10]
  ; ASSIGN Offset :=
  ; [sparrow-times.adb:211:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t493 = load i8, ptr %west_s11952, !range !11
  %t494 = icmp ne i8 %t493, 0
  br i1 %t494, label %L377, label %L378  ; IF expression condition
L377:
  %t495 = load i64, ptr %offset_hour_s11950
  %t496 = add i32 0, 60
  %t498 = sext i32 %t496 to i64
  %t499 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t495, i64 %t498)
  %t500 = extractvalue {i64, i1} %t499, 0
  %t501 = extractvalue {i64, i1} %t499, 1
  br i1 %t501, label %L379, label %L380, !prof !0
L379:
  br label %L287  ; arithmetic overflow
L380:
  %t502 = load i64, ptr %offset_minute_s11951
  %t504 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t500, i64 %t502)
  %t505 = extractvalue {i64, i1} %t504, 0
  %t506 = extractvalue {i64, i1} %t504, 1
  br i1 %t506, label %L381, label %L382, !prof !0
L381:
  br label %L287  ; arithmetic overflow
L382:
  %t509 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t505)
  %t510 = extractvalue {i64, i1} %t509, 0
  %t511 = extractvalue {i64, i1} %t509, 1
  br i1 %t511, label %L383, label %L384, !prof !0
L383:
  br label %L287  ; arithmetic overflow
L384:
  br label %L385
L385:
  br label %L376
L378:
  %t512 = load i64, ptr %offset_hour_s11950
  %t513 = add i32 0, 60
  %t515 = sext i32 %t513 to i64
  %t516 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t512, i64 %t515)
  %t517 = extractvalue {i64, i1} %t516, 0
  %t518 = extractvalue {i64, i1} %t516, 1
  br i1 %t518, label %L386, label %L387, !prof !0
L386:
  br label %L287  ; arithmetic overflow
L387:
  %t519 = load i64, ptr %offset_minute_s11951
  %t521 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t517, i64 %t519)
  %t522 = extractvalue {i64, i1} %t521, 0
  %t523 = extractvalue {i64, i1} %t521, 1
  br i1 %t523, label %L388, label %L389, !prof !0
L388:
  br label %L287  ; arithmetic overflow
L389:
  br label %L390
L390:
  br label %L376
L376:
  %t524 = phi i64 [ %t510, %L385 ], [ %t522, %L390 ]
  %t528 = sext i32 -1439 to i64
  %t529 = sext i32 1439 to i64
  %t530 = icmp sge i64 %t524, %t528
  %t531 = icmp sle i64 %t524, %t529
  %t532 = and i1 %t530, %t531
  br i1 %t532, label %L392, label %L391, !prof !1
L391:
  br label %L287  ; bound check
L392:
  store i64 %t524, ptr %offset_s11949  ; assignment
  br label %L340
L356:
  ; -- ELSE branch
  ; [sparrow-times.adb:213:10]
  ; RETURN from Parse_Rfc3339
  ret void
  ; -- END IF
L340:
  ; [sparrow-times.adb:216:7]
  ; IF statement
  ; -- evaluate condition
  %t533 = load i32, ptr %next_s11931
  %t535 = load {ptr, ptr}, ptr %source_s11928
  %a.bounds.536 = extractvalue {ptr, ptr} %t535, 1
  %a1.last.addr.537 = getelementptr inbounds i32, ptr %a.bounds.536, i32 1
  %a1.last.538 = load i32, ptr %a1.last.addr.537
  %t539 = add i32 0, 1
  %t541 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.538, i32 %t539)
  %t542 = extractvalue {i32, i1} %t541, 0
  %t543 = extractvalue {i32, i1} %t541, 1
  br i1 %t543, label %L394, label %L395, !prof !0
L394:
  br label %L287  ; arithmetic overflow
L395:
  %t544 = icmp ne i32 %t533, %t542
  %t545 = zext i1 %t544 to i8
  %t546 = icmp ne i8 %t545, 0
  br label %Lorelse_check398
Lorelse_check398:
  br i1 %t546, label %Lorelse_done397, label %Lorelse_right396
Lorelse_right396:
  %t547 = load i64, ptr %month_s11942
  %t548 = add i32 0, 1
  %t549 = add i32 0, 12
  %t550 = sext i32 %t548 to i64
  %t551 = sext i32 %t549 to i64
  %t552 = icmp sge i64 %t547, %t550
  %t553 = icmp sle i64 %t547, %t551
  %t554 = and i1 %t552, %t553
  %t555 = xor i1 %t554, 1
  %t556 = zext i1 %t555 to i8
  %t557 = icmp ne i8 %t556, 0
  br label %Lorelse_merge399
Lorelse_merge399:
  br label %Lorelse_done397
Lorelse_done397:
  %t558 = phi i1 [ true, %Lorelse_check398 ], [ %t557, %Lorelse_merge399 ]
  %t559 = zext i1 %t558 to i8
  %t560 = icmp ne i8 %t559, 0
  br label %Lorelse_check402
Lorelse_check402:
  br i1 %t560, label %Lorelse_done401, label %Lorelse_right400
Lorelse_right400:
  %t561 = load i64, ptr %day_s11943
  %t562 = add i32 0, 1
  %t563 = add i32 0, 31
  %t564 = sext i32 %t562 to i64
  %t565 = sext i32 %t563 to i64
  %t566 = icmp sge i64 %t561, %t564
  %t567 = icmp sle i64 %t561, %t565
  %t568 = and i1 %t566, %t567
  %t569 = xor i1 %t568, 1
  %t570 = zext i1 %t569 to i8
  %t571 = icmp ne i8 %t570, 0
  br label %Lorelse_merge403
Lorelse_merge403:
  br label %Lorelse_done401
Lorelse_done401:
  %t572 = phi i1 [ true, %Lorelse_check402 ], [ %t571, %Lorelse_merge403 ]
  %t573 = zext i1 %t572 to i8
  %t574 = icmp ne i8 %t573, 0
  br label %Lorelse_check406
Lorelse_check406:
  br i1 %t574, label %Lorelse_done405, label %Lorelse_right404
Lorelse_right404:
  %t575 = load i64, ptr %day_s11943
  ; apply Days_In (function)
  %t576 = load i64, ptr %year_s11941
  %t577 = load i64, ptr %month_s11942
  %t578 = call i64 @sparrow__times__days_in_s2728324082(i64 %t576, i64 %t577)
  %t579 = icmp sgt i64 %t575, %t578
  %t580 = zext i1 %t579 to i8
  %t581 = icmp ne i8 %t580, 0
  br label %Lorelse_merge407
Lorelse_merge407:
  br label %Lorelse_done405
Lorelse_done405:
  %t582 = phi i1 [ true, %Lorelse_check406 ], [ %t581, %Lorelse_merge407 ]
  %t583 = zext i1 %t582 to i8
  %t584 = icmp ne i8 %t583, 0
  br label %Lorelse_check410
Lorelse_check410:
  br i1 %t584, label %Lorelse_done409, label %Lorelse_right408
Lorelse_right408:
  %t585 = load i64, ptr %hour_s11944
  %t586 = add i32 0, 23
  %t588 = sext i32 %t586 to i64
  %t587 = icmp sgt i64 %t585, %t588
  %t589 = zext i1 %t587 to i8
  %t590 = icmp ne i8 %t589, 0
  br label %Lorelse_merge411
Lorelse_merge411:
  br label %Lorelse_done409
Lorelse_done409:
  %t591 = phi i1 [ true, %Lorelse_check410 ], [ %t590, %Lorelse_merge411 ]
  %t592 = zext i1 %t591 to i8
  %t593 = icmp ne i8 %t592, 0
  br label %Lorelse_check414
Lorelse_check414:
  br i1 %t593, label %Lorelse_done413, label %Lorelse_right412
Lorelse_right412:
  %t594 = load i64, ptr %minute_s11945
  %t595 = add i32 0, 59
  %t597 = sext i32 %t595 to i64
  %t596 = icmp sgt i64 %t594, %t597
  %t598 = zext i1 %t596 to i8
  %t599 = icmp ne i8 %t598, 0
  br label %Lorelse_merge415
Lorelse_merge415:
  br label %Lorelse_done413
Lorelse_done413:
  %t600 = phi i1 [ true, %Lorelse_check414 ], [ %t599, %Lorelse_merge415 ]
  %t601 = zext i1 %t600 to i8
  %t602 = icmp ne i8 %t601, 0
  br label %Lorelse_check418
Lorelse_check418:
  br i1 %t602, label %Lorelse_done417, label %Lorelse_right416
Lorelse_right416:
  %t603 = load i64, ptr %second_s11946
  %t604 = add i32 0, 60
  %t606 = sext i32 %t604 to i64
  %t605 = icmp sgt i64 %t603, %t606
  %t607 = zext i1 %t605 to i8
  %t608 = icmp ne i8 %t607, 0
  br label %Lorelse_merge419
Lorelse_merge419:
  br label %Lorelse_done417
Lorelse_done417:
  %t609 = phi i1 [ true, %Lorelse_check418 ], [ %t608, %Lorelse_merge419 ]
  %t610 = zext i1 %t609 to i8
  %t611 = icmp ne i8 %t610, 0
  br i1 %t611, label %L420, label %L421  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L420:
  ; [sparrow-times.adb:224:10]
  ; RETURN from Parse_Rfc3339
  ret void
L421:
  br label %L393
  ; -- END IF
L393:
  ; [sparrow-times.adb:227:7]
  ; ASSIGN Time :=
  ; apply Unix_Microseconds (type conversion)
  ; apply From_Civil (function)
  %t612 = load i64, ptr %year_s11941
  %t613 = load i64, ptr %month_s11942
  %t614 = load i64, ptr %day_s11943
  %t615 = call i64 @sparrow__times__from_civil_s2353567571(i64 %t612, i64 %t613, i64 %t614)
  %t616 = add i32 0, 86400
  %t618 = sext i32 %t616 to i64
  %t619 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t615, i64 %t618)
  %t620 = extractvalue {i64, i1} %t619, 0
  %t621 = extractvalue {i64, i1} %t619, 1
  br i1 %t621, label %L422, label %L423, !prof !0
L422:
  br label %L287  ; arithmetic overflow
L423:
  %t622 = load i64, ptr %hour_s11944
  %t623 = add i32 0, 3600
  %t625 = sext i32 %t623 to i64
  %t626 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t622, i64 %t625)
  %t627 = extractvalue {i64, i1} %t626, 0
  %t628 = extractvalue {i64, i1} %t626, 1
  br i1 %t628, label %L424, label %L425, !prof !0
L424:
  br label %L287  ; arithmetic overflow
L425:
  %t630 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t620, i64 %t627)
  %t631 = extractvalue {i64, i1} %t630, 0
  %t632 = extractvalue {i64, i1} %t630, 1
  br i1 %t632, label %L426, label %L427, !prof !0
L426:
  br label %L287  ; arithmetic overflow
L427:
  %t633 = load i64, ptr %minute_s11945
  %t634 = add i32 0, 60
  %t636 = sext i32 %t634 to i64
  %t637 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t633, i64 %t636)
  %t638 = extractvalue {i64, i1} %t637, 0
  %t639 = extractvalue {i64, i1} %t637, 1
  br i1 %t639, label %L428, label %L429, !prof !0
L428:
  br label %L287  ; arithmetic overflow
L429:
  %t641 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t631, i64 %t638)
  %t642 = extractvalue {i64, i1} %t641, 0
  %t643 = extractvalue {i64, i1} %t641, 1
  br i1 %t643, label %L430, label %L431, !prof !0
L430:
  br label %L287  ; arithmetic overflow
L431:
  %t644 = load i64, ptr %second_s11946
  %t646 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t642, i64 %t644)
  %t647 = extractvalue {i64, i1} %t646, 0
  %t648 = extractvalue {i64, i1} %t646, 1
  br i1 %t648, label %L432, label %L433, !prof !0
L432:
  br label %L287  ; arithmetic overflow
L433:
  %t649 = load i64, ptr %offset_s11949, !range !12
  %t650 = add i32 0, 60
  %t652 = sext i32 %t650 to i64
  %t653 = mul nsw i64 %t649, %t652  ; wrapping here is erroneous or impossible
  %t655 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t647, i64 %t653)
  %t656 = extractvalue {i64, i1} %t655, 0
  %t657 = extractvalue {i64, i1} %t655, 1
  br i1 %t657, label %L434, label %L435, !prof !0
L434:
  br label %L287  ; arithmetic overflow
L435:
  %t658 = add i32 0, 1000000
  %t660 = sext i32 %t658 to i64
  %t661 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t656, i64 %t660)
  %t662 = extractvalue {i64, i1} %t661, 0
  %t663 = extractvalue {i64, i1} %t661, 1
  br i1 %t663, label %L436, label %L437, !prof !0
L436:
  br label %L287  ; arithmetic overflow
L437:
  %t664 = load i64, ptr %micros_s11947
  %t666 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t662, i64 %t664)
  %t667 = extractvalue {i64, i1} %t666, 0
  %t668 = extractvalue {i64, i1} %t666, 1
  br i1 %t668, label %L438, label %L439, !prof !0
L438:
  br label %L287  ; arithmetic overflow
L439:
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  store i64 %t667, ptr %time_s11929  ; assignment
  ; [sparrow-times.adb:230:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s11930  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Expect (nested)
  ; [sparrow-times.adb:154:7]
; ============================================================
define internal void @expect_s11937(ptr %__parent_frame, {ptr, ptr} %p0) {
entry:
  %symbols_s11938 = alloca {ptr, ptr}
  %t15 = alloca i8
  %symbol__component_s11954 = alloca ptr  ; the component this iteration names
  %t16 = alloca i64  ; which component the iteration is at
  %__frame.source_s11928 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.next_s11931 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.bad_s11932 = getelementptr i8, ptr %__parent_frame, i64 20
  store {ptr, ptr} %p0, ptr %symbols_s11938
  ; [sparrow-times.adb:156:10]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %__frame.next_s11931
  %t7 = load {ptr, ptr}, ptr %__frame.source_s11928
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = icmp sgt i32 %t5, %a1.last
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check445
Lorelse_check445:
  br i1 %t13, label %Lorelse_done444, label %Lorelse_right443
Lorelse_right443:
  ; [sparrow-times.adb:156:41]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t15
  ; [sparrow-times.adb:156:41]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t17 = load {ptr, ptr}, ptr %symbols_s11938
  %a.data = extractvalue {ptr, ptr} %t17, 0
  %a.bounds.19 = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.22 = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last.23 = load i32, ptr %a1.last.addr.22
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last.23 to i64
  %t26 = sub i64 %t25, %t24
  %t27 = add i64 %t26, 1
  %t28 = icmp sgt i64 %t24, %t25
  %t29 = select i1 %t28, i64 0, i64 %t27
  %Symbol.last = sub i64 %t29, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t29, 0
  br i1 %Symbol.none, label %L451, label %L448, !prof !5  ; -> loop.exit / loop.init
L448:
  store i64 0, ptr %t16
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L449
L449:
  %t34 = load i64, ptr %t16
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t34  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s11954  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t37 = load ptr, ptr %symbol__component_s11954  ; renamed address
  %t36 = load i8, ptr %t37
  ; apply Source (symbol)
  %t38 = load {ptr, ptr}, ptr %__frame.source_s11928
  %a.data.39 = extractvalue {ptr, ptr} %t38, 0
  %a.bounds.40 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %t45 = load i32, ptr %__frame.next_s11931
  %a.last = sext i32 %t45 to i64
  %t47 = sext i32 %a1.first.42 to i64
  %t48 = sext i32 %a1.last.44 to i64
  %index.offset = sub i64 %a.last, %t47  ; index - first
  %t50 = sub i64 %t48, %t47
  %t51 = add i64 %t50, 1
  %t52 = icmp slt i64 %t51, 1
  %index.room = select i1 %t52, i64 0, i64 %t51  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L452, label %L453, !prof !0
L452:
  br label %L454
L454:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t55)  ; index check failed
  unreachable
L453:
  %t56 = sext i32 %t45 to i64
  %t57 = sext i32 %a1.first.42 to i64
  %elt.offset = sub nsw i64 %t56, %t57  ; index - A'FIRST
  %a.elt.addr.59 = getelementptr inbounds i8, ptr %a.data.39, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.59  ; A (I)
  %t61 = icmp ne i8 %t36, %a.elt
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L455, label %L456  ; the predicate decides / the domain goes on
L456:
  br label %L447
L455:
  br label %L450
L450:
  %t64 = icmp eq i64 %t34, %Symbol.last
  br i1 %t64, label %L451, label %L457  ; -> loop.exit / loop.inc
L457:
  %t65 = add nsw i64 %t34, 1
  store i64 %t65, ptr %t16
  br label %L449
L451:
  br label %L446
  ; -- the predicate decided the value before the domain ran out
L447:
  store i8 0, ptr %t15
  br label %L446
L446:
  %t66 = load i8, ptr %t15
  %t67 = icmp ne i8 %t66, 0
  br label %Lorelse_merge458
Lorelse_merge458:
  br label %Lorelse_done444
Lorelse_done444:
  %t68 = phi i1 [ true, %Lorelse_check445 ], [ %t67, %Lorelse_merge458 ]
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L459, label %L460  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L459:
  ; [sparrow-times.adb:157:13]
  ; ASSIGN Bad :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.bad_s11932  ; assignment
  br label %L442
L460:
  ; -- ELSE branch
  ; [sparrow-times.adb:159:13]
  ; ASSIGN Next :=
  %t73 = load i32, ptr %__frame.next_s11931
  %t74 = add i32 0, 1
  %t76 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t73, i32 %t74)
  %t77 = extractvalue {i32, i1} %t76, 0
  %t78 = extractvalue {i32, i1} %t76, 1
  br i1 %t78, label %L461, label %L462, !prof !0
L461:
  br label %L454  ; arithmetic overflow
L462:
  store i32 %t77, ptr %__frame.next_s11931  ; assignment
  br label %L442
  ; -- END IF
L442:
  ret void
}


; ============================================================
; PROCEDURE Number (nested)
  ; [sparrow-times.adb:141:7]
; ============================================================
define internal void @number_s11933(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1) {
entry:
  %width_s11934 = alloca i32
  %count_s11936 = alloca i32  ; loop parameter
  %__frame.source_s11928 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.next_s11931 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.bad_s11932 = getelementptr i8, ptr %__parent_frame, i64 20
  store i32 %p0, ptr %width_s11934
  %value_s11935 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-times.adb:143:10]
  ; ASSIGN Value :=
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t7 = sext i32 %t5 to i64
  store i64 %t7, ptr %value_s11935  ; assignment
  ; [sparrow-times.adb:144:10]
  ; FOR Count IN  ... LOOP
  ; -- storage for loop parameter Count
  ; -- compute range bounds
  %t8 = add i32 0, 1
  %t9 = load i32, ptr %width_s11934, !range !9
  ; -- loop.entry: no iteration at all if the range is null
  %Count.range.null = icmp sgt i32 %t8, %t9
  br i1 %Count.range.null, label %L468, label %L465, !prof !5  ; -> loop.exit / loop.init
L465:
  store i32 %t8, ptr %count_s11936
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L466
L466:
  %t12 = load i32, ptr %count_s11936
  ; [sparrow-times.adb:145:13]
  ; IF statement
  ; -- evaluate condition
  %t13 = load i32, ptr %__frame.next_s11931
  %t15 = load {ptr, ptr}, ptr %__frame.source_s11928
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = icmp sgt i32 %t13, %a1.last
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_check472
Lorelse_check472:
  br i1 %t21, label %Lorelse_done471, label %Lorelse_right470
Lorelse_right470:
  ; apply Source (symbol)
  %t22 = load {ptr, ptr}, ptr %__frame.source_s11928
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t29 = load i32, ptr %__frame.next_s11931
  %a.last = sext i32 %t29 to i64
  %t31 = sext i32 %a1.first to i64
  %t32 = sext i32 %a1.last.28 to i64
  %index.offset = sub i64 %a.last, %t31  ; index - first
  %t34 = sub i64 %t32, %t31
  %t35 = add i64 %t34, 1
  %t36 = icmp slt i64 %t35, 1
  %index.room = select i1 %t36, i64 0, i64 %t35  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L473, label %L474, !prof !0
L473:
  br label %L475
L475:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; index check failed
  unreachable
L474:
  %t40 = sext i32 %t29 to i64
  %t41 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t40, %t41  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t45 = add i8 0, 48
  %t46 = add i8 0, 57
  %t47 = zext i8 %a.elt to i32
  %t48 = zext i8 %t45 to i32
  %t49 = zext i8 %t46 to i32
  %t50 = icmp sge i32 %t47, %t48
  %t51 = icmp sle i32 %t47, %t49
  %t52 = and i1 %t50, %t51
  %t53 = xor i1 %t52, 1
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br label %Lorelse_merge476
Lorelse_merge476:
  br label %Lorelse_done471
Lorelse_done471:
  %t56 = phi i1 [ true, %Lorelse_check472 ], [ %t55, %Lorelse_merge476 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L477, label %L478  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L477:
  ; [sparrow-times.adb:146:16]
  ; ASSIGN Bad :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.bad_s11932  ; assignment
  ; [sparrow-times.adb:147:16]
  ; RETURN from Number
  ret void
L478:
  br label %L469
  ; -- END IF
L469:
  ; [sparrow-times.adb:149:13]
  ; ASSIGN Value :=
  %t61 = load i64, ptr %value_s11935
  %t62 = add i32 0, 10
  %t64 = sext i32 %t62 to i64
  %t65 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t61, i64 %t64)
  %t66 = extractvalue {i64, i1} %t65, 0
  %t67 = extractvalue {i64, i1} %t65, 1
  br i1 %t67, label %L479, label %L480, !prof !0
L479:
  br label %L475  ; arithmetic overflow
L480:
  ; apply Source (symbol)
  %t69 = load {ptr, ptr}, ptr %__frame.source_s11928
  %a.data.70 = extractvalue {ptr, ptr} %t69, 0
  %a.bounds.71 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %t76 = load i32, ptr %__frame.next_s11931
  %a.last.77 = sext i32 %t76 to i64
  %t78 = sext i32 %a1.first.73 to i64
  %t79 = sext i32 %a1.last.75 to i64
  %index.offset.80 = sub i64 %a.last.77, %t78  ; index - first
  %t81 = sub i64 %t79, %t78
  %t82 = add i64 %t81, 1
  %t83 = icmp slt i64 %t82, 1
  %index.room.84 = select i1 %t83, i64 0, i64 %t82  ; the elements
  %index.outside.85 = icmp uge i64 %index.offset.80, %index.room.84
  br i1 %index.outside.85, label %L481, label %L482, !prof !0
L481:
  br label %L475  ; index check failed
L482:
  %t86 = sext i32 %t76 to i64
  %t87 = sext i32 %a1.first.73 to i64
  %elt.offset.88 = sub nsw i64 %t86, %t87  ; index - A'FIRST
  %a.elt.addr.89 = getelementptr inbounds i8, ptr %a.data.70, i64 %elt.offset.88  ; &A (I)
  %a.elt.90 = load i8, ptr %a.elt.addr.89  ; A (I)
  %t91 = zext i8 %a.elt.90 to i32
  %t93 = add i8 0, 48
  %t94 = zext i8 %t93 to i32
  %t96 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t91, i32 %t94)
  %t97 = extractvalue {i32, i1} %t96, 0
  %t98 = extractvalue {i32, i1} %t96, 1
  br i1 %t98, label %L483, label %L484, !prof !0
L483:
  br label %L475  ; arithmetic overflow
L484:
  %t100 = sext i32 %t97 to i64
  %t101 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t66, i64 %t100)
  %t102 = extractvalue {i64, i1} %t101, 0
  %t103 = extractvalue {i64, i1} %t101, 1
  br i1 %t103, label %L485, label %L486, !prof !0
L485:
  br label %L475  ; arithmetic overflow
L486:
  store i64 %t102, ptr %value_s11935  ; assignment
  ; [sparrow-times.adb:150:13]
  ; ASSIGN Next :=
  %t105 = load i32, ptr %__frame.next_s11931
  %t106 = add i32 0, 1
  %t108 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t105, i32 %t106)
  %t109 = extractvalue {i32, i1} %t108, 0
  %t110 = extractvalue {i32, i1} %t108, 1
  br i1 %t110, label %L487, label %L488, !prof !0
L487:
  br label %L475  ; arithmetic overflow
L488:
  store i32 %t109, ptr %__frame.next_s11931  ; assignment
  br label %L467
L467:
  %Count.at.last = icmp eq i32 %t12, %t9
  br i1 %Count.at.last, label %L468, label %L489  ; -> loop.exit / loop.inc
L489:
  %t113 = add nsw i32 %t12, 1
  store i32 %t113, ptr %count_s11936
  br label %L466
L468:
  ret void
}


; Package body elaboration
define void @sparrow__times___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__times__to_seconds_s4180690285.elab  ; To_Seconds body elaborated
  store i1 true, ptr @sparrow__times__to_microseconds_s2798457269.elab  ; To_Microseconds body elaborated
  store i1 true, ptr @sparrow__times__rfc3339_s3411323312.elab  ; Rfc3339 body elaborated
  store i1 true, ptr @sparrow__times__http_date_s3849867844.elab  ; Http_Date body elaborated
  store i1 true, ptr @sparrow__times__parse_rfc3339_s3688438107.elab  ; Parse_Rfc3339 body elaborated
  store i1 true, ptr @sparrow__times.elab  ; Times body elaborated
  ret void
}


; String constants
@sparrow__times.elab = linkonce_odr global i1 false
@sparrow__times__to_seconds_s4180690285.elab = linkonce_odr global i1 false
@sparrow__times__to_microseconds_s2798457269.elab = linkonce_odr global i1 false
@sparrow__times__rfc3339_s3411323312.elab = linkonce_odr global i1 false
@sparrow__times__parse_rfc3339_s3688438107.elab = linkonce_odr global i1 false
@sparrow__times__http_date_s3849867844.elab = linkonce_odr global i1 false
@sparrow__times__digit_s3447170647.elab = linkonce_odr global i1 false
@sparrow__times__floor_divide_s2728324082.elab = linkonce_odr global i1 false
@sparrow__times__to_civil_s3734321707.elab = linkonce_odr global i1 false
@sparrow__times__from_civil_s2353567571.elab = linkonce_odr global i1 false
@sparrow__times__days_in_s2728324082.elab = linkonce_odr global i1 false
@sparrow__times__put_s4243128960.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [24 x i8] c"0000-00-00T00:00:00.000Z", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [21 x i8] c"ThuFriSatSunMonTueWed", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [36 x i8] c"JanFebMarAprMayJunJulAugSepOctNovDec", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [29 x i8] c"Thu, 01 Jan 1970 00:00:00 GMT", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@number_s11933.elab = linkonce_odr global i1 false
@expect_s11937.elab = linkonce_odr global i1 false
@.str5 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [3 x i8] c"Tt ", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L913, label %L912, !prof !1  ; stack extent probe
L912:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L913
L913:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L915, label %L914, !prof !1
L914:
  br label %L916
L916:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L915:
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
!7 = !{i64 0, i64 146097}
!8 = !{i64 0, i64 400}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i32 0, i32 -2147483648}
!11 = !{i8 0, i8 2}
!12 = !{i64 -1439, i64 1440}
!13 = !{i8 0, i8 3}
