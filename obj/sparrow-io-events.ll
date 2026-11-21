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
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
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
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



; External Ada subprogram declarations
declare i32 @sparrow__io__posix__last_errno_s3548187960()
declare i40 @sparrow__io__posix__last_failure_s3628972314()
declare i40 @sparrow__io__posix__classify_s2907241055(i32)
declare i64 @read(i32, i64, i64)
declare i64 @write(i32, i64, i64)
declare i32 @close(i32)
declare i32 @pipe(i64)
declare i64 @signal(i32, i64)
declare i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32, i8)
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
  ; [sparrow-io-events.ads:104:4]
; ============================================================
define i8 @sparrow__io__events__is_open_s2328689388(ptr nonnull readonly dereferenceable(17) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12144 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.ads:104:60]
  ; RETURN from Is_Open
  %t6 = getelementptr i8, ptr %this_s12144, i64 16  ; field
  %t7 = load i8, ptr %t6  ; .Open
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Is_Open
  ; [sparrow-io-events.ads:105:4]
; ============================================================
define i8 @sparrow__io__events__is_open_s2185952772(ptr nonnull readonly dereferenceable(16) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12145 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.ads:105:69]
  ; RETURN from Is_Open
  %t6 = getelementptr i8, ptr %this_s12145, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Read_End
  %t9 = icmp ne i64 %t7, -1
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Watched_End
  ; [sparrow-io-events.ads:106:4]
; ============================================================
define i64 @sparrow__io__events__watched_end_s3761727197(ptr nonnull readonly dereferenceable(16) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12146 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.ads:106:66]
  ; RETURN from Watched_End
  %t6 = getelementptr i8, ptr %this_s12146, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Read_End
  ; bound check omitted: the operands confine the value to Descriptor
  ret i64 %t7
}

  ; [sparrow-io-events.adb:14:4]
  ; CONST EPOLLIN : i32
  ; [sparrow-io-events.adb:15:4]
  ; CONST EPOLLOUT : i32
  ; [sparrow-io-events.adb:16:4]
  ; CONST EPOLLERR : i32
  ; [sparrow-io-events.adb:17:4]
  ; CONST EPOLLHUP : i32
  ; [sparrow-io-events.adb:18:4]
  ; CONST EPOLLRDHUP : i32
  ; [sparrow-io-events.adb:19:4]
  ; CONST EPOLLET : i32
  ; [sparrow-io-events.adb:20:4]
  ; CONST EPOLL_CLOEXEC : i32
  ; [sparrow-io-events.adb:21:4]
  ; CONST EPOLL_CTL_ADD : i32
  ; [sparrow-io-events.adb:22:4]
  ; CONST EPOLL_CTL_DEL : i32
  ; [sparrow-io-events.adb:23:4]
  ; CONST EPOLL_CTL_MOD : i32
  ; [sparrow-io-events.adb:24:4]
  ; CONST EFD_NONBLOCK : i32
  ; [sparrow-io-events.adb:25:4]
  ; CONST EFD_CLOEXEC : i32
  ; [sparrow-io-events.adb:30:4]
  ; CONST Packed : i8
@sparrow__io__events__packed = global i8 0, align 4
  ; [sparrow-io-events.adb:31:4]
  ; CONST Stride : i32
@sparrow__io__events__stride = global i32 0
  ; [sparrow-io-events.adb:32:4]
  ; CONST Data_Word : i32
@sparrow__io__events__data_word = global i32 0

; ============================================================
; FUNCTION Reports_Changes
  ; [sparrow-io-events.adb:49:4]
; ============================================================
define i8 @sparrow__io__events__reports_changes_s2215151940() inlinehint nounwind uwtable {
entry:
  ; [sparrow-io-events.adb:49:48]
  ; RETURN from Reports_Changes
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-io-events.adb:55:4]
; ============================================================
define void @sparrow__io__events__open_s4208701908(ptr nonnull noalias nocapture dereferenceable(17) %p0, ptr nonnull noalias nocapture dereferenceable(5) %p1) {
entry:
  %handle_s12201 = alloca i32
  %t14 = alloca i40, align 8  ; the result came back as a value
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
  %this_s12199 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %failure_s12200 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:56:7]
  ; CONST Handle : i32
  ; apply C_Epoll_Create1 (function)
  %t6 = call i32 @epoll_create1(i32 524288)
  ; bound check omitted: the operands confine the value to int
  store i32 %t6, ptr %handle_s12201
  ; [sparrow-io-events.adb:58:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr %handle_s12201
  %t8 = add i32 0, 0
  %t9 = icmp slt i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L12, label %L13  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L12:
  ; [sparrow-io-events.adb:59:10]
  ; ASSIGN Failure :=
  %t13 = call i40 @sparrow__io__posix__last_failure_s3628972314()
  store i40 %t13, ptr %t14, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12200, ptr %t14, i64 5, i1 false)
  ; [sparrow-io-events.adb:60:10]
  ; IF statement
  ; -- evaluate condition
  %t17 = getelementptr i8, ptr %failure_s12200, i64 0  ; field
  %t18 = load i8, ptr %t17  ; .Kind
  %t20 = icmp eq i8 %t18, 0
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L15, label %L16  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L15:
  ; [sparrow-io-events.adb:61:13]
  ; ASSIGN .Kind :=
  %t24 = getelementptr i8, ptr %failure_s12200, i64 0  ; field
  ; bound check omitted: the operands confine the value to Error_Kind
  store i8 10, ptr %t24  ; assignment
  br label %L14
L16:
  br label %L14
  ; -- END IF
L14:
  br label %L11
L13:
  ; -- ELSE branch
  ; [sparrow-io-events.adb:64:10]
  ; ASSIGN .Handle :=
  %t27 = getelementptr i8, ptr %this_s12199, i64 0  ; field
  ; apply Descriptor (type conversion)
  %t28 = load i32, ptr %handle_s12201
  %t31 = sext i32 %t28 to i64
  %t32 = sext i32 -1 to i64
  %t33 = icmp sge i64 %t31, %t32
  %t34 = icmp sle i64 %t31, 9223372036854775807
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L18, label %L17, !prof !1
L17:
  br label %L19
L19:
  %t36 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t36)  ; bound check
  unreachable
L18:
  %t37 = sext i32 %t28 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t37, ptr %t27  ; assignment
  ; [sparrow-io-events.adb:65:10]
  ; ASSIGN .Open :=
  %t39 = getelementptr i8, ptr %this_s12199, i64 16  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t39  ; assignment
  ; [sparrow-io-events.adb:66:10]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12200, ptr @sparrow__io__no_error, i64 5, i1 false)
  br label %L11
  ; -- END IF
L11:
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-io-events.adb:74:4]
; ============================================================
define void @sparrow__io__events__close_s3182161995(ptr nonnull noalias nocapture dereferenceable(17) %p0) {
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
  %this_s12202 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:75:7]
  ; CALL Close
  ; apply Close (procedure)
  %t6 = getelementptr i8, ptr %this_s12202, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  call void @sparrow__io__close_s2769315645(i64 %t7)
  ; [sparrow-io-events.adb:76:7]
  ; ASSIGN .Handle :=
  %t9 = getelementptr i8, ptr %this_s12202, i64 0  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t9  ; assignment
  ; [sparrow-io-events.adb:77:7]
  ; ASSIGN .Open :=
  %t12 = getelementptr i8, ptr %this_s12202, i64 16  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t12  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Control
  ; [sparrow-io-events.adb:80:4]
; ============================================================
define void @sparrow__io__events__control_s2359002000(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, i64 %p2, ptr nonnull readonly nocapture dereferenceable(2) %p3) {
entry:
  %operation_s12205 = alloca i32
  %item_s12206 = alloca i64
  %event_s12208 = alloca [4 x i32]
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L23, label %L22, !prof !1  ; stack extent probe
L22:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L23
L23:
  %this_s12204 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %operation_s12205
  store i64 %p2, ptr %item_s12206
  %wanted_s12207 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:81:7]
  ; VAR Event : ptr
  call void @llvm.memset.p0.i64(ptr %event_s12208, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 3
  ; [sparrow-io-events.adb:83:7]
  ; ASSIGN indexed/slice :=
  %t7 = add i32 0, 0
  %t8 = zext i32 %t7 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %event_s12208, i64 %t8  ; &A (I)
  %t13 = sext i32 8192 to i64
  %t12 = or i64 2147483648, %t13
  %t14 = and i64 %t12, 4294967295  ; wrap at the modulus
  %t15 = trunc i64 %t14 to i32
  ; [sparrow-io-events.adb:84:13]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t17 = getelementptr i8, ptr %wanted_s12207, i64 0  ; field
  %t18 = load i8, ptr %t17  ; .Readable
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L25, label %L26  ; IF expression condition
L25:
  br label %L27
L27:
  br label %L24
L26:
  %t21 = add i32 0, 0
  br label %L28
L28:
  br label %L24
L24:
  %t22 = phi i32 [ 1, %L27 ], [ %t21, %L28 ]
  %t23 = or i32 %t15, %t22
  ; [sparrow-io-events.adb:84:57]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t25 = getelementptr i8, ptr %wanted_s12207, i64 1  ; field
  %t26 = load i8, ptr %t25  ; .Writable
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L30, label %L31  ; IF expression condition
L30:
  br label %L32
L32:
  br label %L29
L31:
  %t29 = add i32 0, 0
  br label %L33
L33:
  br label %L29
L29:
  %t30 = phi i32 [ 4, %L32 ], [ %t29, %L33 ]
  %t31 = or i32 %t23, %t30
  store i32 %t31, ptr %a.elt.addr  ; assignment
  ; [sparrow-io-events.adb:85:7]
  ; ASSIGN indexed/slice :=
  %t34 = zext i32 1 to i64
  %a.elt.addr.35 = getelementptr inbounds i32, ptr %event_s12208, i64 %t34  ; &A (I)
  ; apply Unsigned_32 (type conversion)
  %t36 = load i64, ptr %item_s12206, !range !7
  %t39 = zext i32 0 to i64
  %t40 = zext i32 4294967295 to i64
  %t41 = icmp uge i64 %t36, %t39
  %t42 = icmp sge i64 %t36, 0
  %t43 = and i1 %t42, %t41
  %t44 = icmp ule i64 %t36, %t40
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L35, label %L34, !prof !1
L34:
  br label %L36
L36:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; bound check
  unreachable
L35:
  %t47 = trunc i64 %t36 to i32
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t47, ptr %a.elt.addr.35  ; assignment
  ; [sparrow-io-events.adb:86:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Epoll_Ctl (function)
  ; apply int (type conversion)
  %t49 = getelementptr i8, ptr %this_s12204, i64 0  ; field
  %t50 = load i64, ptr %t49  ; .Handle
  %t53 = sext i32 -2147483648 to i64
  %t54 = sext i32 2147483647 to i64
  %t55 = icmp sge i64 %t50, %t53
  %t56 = icmp sle i64 %t50, %t54
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L39, label %L38, !prof !1
L38:
  br label %L36  ; bound check
L39:
  %t58 = trunc i64 %t50 to i32
  %t59 = load i32, ptr %operation_s12205
  ; apply int (type conversion)
  %t60 = load i64, ptr %item_s12206, !range !7
  %t63 = sext i32 -2147483648 to i64
  %t64 = sext i32 2147483647 to i64
  %t65 = icmp sge i64 %t60, %t63
  %t66 = icmp sle i64 %t60, %t64
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L41, label %L40, !prof !1
L40:
  br label %L36  ; bound check
L41:
  %t68 = trunc i64 %t60 to i32
  %t69 = ptrtoint ptr %event_s12208 to i64  ; 'ADDRESS
  %t70 = call i32 @epoll_ctl(i32 %t58, i32 %t59, i32 %t68, i64 %t69)
  %t71 = add i32 0, 0
  %t72 = icmp ne i32 %t70, %t71
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L42, label %L43  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L42:
  br label %L37
L43:
  br label %L37
  ; -- END IF
L37:
  ret void
}


; ============================================================
; PROCEDURE Watch
  ; [sparrow-io-events.adb:95:4]
; ============================================================
define void @sparrow__io__events__watch_s4249713511(ptr nonnull noalias dereferenceable(17) %p0, i64 %p1, ptr nonnull readonly nocapture dereferenceable(2) %p2) {
entry:
  %item_s12210 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L45, label %L44, !prof !1  ; stack extent probe
L44:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L45
L45:
  %this_s12209 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %item_s12210
  %wanted_s12211 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:96:7]
  ; CALL Control
  ; apply Control (procedure)
  %t7 = load i64, ptr %item_s12210, !range !7
  call void @sparrow__io__events__control_s2359002000(ptr %this_s12209, i32 1, i64 %t7, ptr %wanted_s12211)
  ret void
}


; ============================================================
; PROCEDURE Rewatch
  ; [sparrow-io-events.adb:103:4]
; ============================================================
define void @sparrow__io__events__rewatch_s4249713511(ptr nonnull noalias dereferenceable(17) %p0, i64 %p1, ptr nonnull readonly nocapture dereferenceable(2) %p2) {
entry:
  %item_s12213 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L47, label %L46, !prof !1  ; stack extent probe
L46:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L47
L47:
  %this_s12212 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %item_s12213
  %wanted_s12214 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:104:7]
  ; CALL Control
  ; apply Control (procedure)
  %t7 = load i64, ptr %item_s12213, !range !7
  call void @sparrow__io__events__control_s2359002000(ptr %this_s12212, i32 3, i64 %t7, ptr %wanted_s12214)
  ret void
}


; ============================================================
; PROCEDURE Unwatch
  ; [sparrow-io-events.adb:111:4]
; ============================================================
define void @sparrow__io__events__unwatch_s3236235319(ptr nonnull noalias dereferenceable(17) %p0, i64 %p1) {
entry:
  %item_s12216 = alloca i64
  %t8 = alloca [2 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L49, label %L48, !prof !1  ; stack extent probe
L48:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L49
L49:
  %this_s12215 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %item_s12216
  ; [sparrow-io-events.adb:112:7]
  ; CALL Control
  ; apply Control (procedure)
  %t7 = load i64, ptr %item_s12216, !range !7
  %t9 = getelementptr i8, ptr %t8, i64 0  ; field
  store i8 0, ptr %t9
  %t11 = getelementptr i8, ptr %t8, i64 1  ; field
  store i8 0, ptr %t11
  call void @sparrow__io__events__control_s2359002000(ptr %this_s12215, i32 2, i64 %t7, ptr %t8)
  ret void
}


; ============================================================
; PROCEDURE Wait
  ; [sparrow-io-events.adb:119:4]
; ============================================================
define void @sparrow__io__events__wait_s3675926517(ptr nonnull noalias dereferenceable(17) %p0, ptr nonnull noalias nocapture %p1, i64 %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3) {
entry:
  %timeout_s12219 = alloca i64
  %raw_s12221 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %wait_for_s12222 = alloca i32
  %got_s12223 = alloca i32
  %index_s12224 = alloca i32  ; loop parameter
  %mask_s12225 = alloca i32
  %t223 = alloca [11 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L51, label %L50, !prof !1  ; stack extent probe
L50:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L51
L51:
  %this_s12217 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12218 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %timeout_s12219
  %count_s12220 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:120:7]
  ; VAR Raw : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %into_s12218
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
  %t20 = sext i32 3 to i64
  %t21 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t17, i64 %t20)
  %t22 = extractvalue {i64, i1} %t21, 0
  %t23 = extractvalue {i64, i1} %t21, 1
  br i1 %t23, label %L52, label %L53, !prof !0
L52:
  br label %L54
L54:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; arithmetic overflow
  unreachable
L53:
  %t25 = add i32 0, 1
  %t27 = sext i32 %t25 to i64
  %t28 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t22, i64 %t27)
  %t29 = extractvalue {i64, i1} %t28, 0
  %t30 = extractvalue {i64, i1} %t28, 1
  br i1 %t30, label %L55, label %L56, !prof !0
L55:
  br label %L54  ; arithmetic overflow
L56:
  %t32 = trunc i64 %t29 to i32
  %t35 = icmp slt i32 0, 0
  %t36 = icmp sgt i32 %t32, 2147483647
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 0, %t32
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L57, label %L58, !prof !0
L57:
  br label %L54  ; index range not compatible with index subtype
L58:
  %t41 = trunc i64 %t29 to i32
  %t42 = sext i32 0 to i64
  %t43 = sext i32 %t41 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = mul i64 %t47, 4
  %t49 = icmp ugt i64 %t48, 2147483647
  br i1 %t49, label %L59, label %L60, !prof !0
L59:
  br label %L61
L61:
  %t50 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t50)  ; array object size exceeds INTEGER range
  unreachable
L60:
  %stack.now.51 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.52 = ptrtoint ptr %stack.now.51 to i64
  %frame.reaches = sub i64 %stack.now.addr.52, %t48  ; where this frame reaches
  %stack.floor.54 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.55 = icmp ugt i64 %frame.reaches, %stack.floor.54
  br i1 %stack.fits.55, label %L63, label %L62, !prof !1  ; stack extent probe
L62:
  call void @__ada_stack_check(i64 %t48)  ; storage exhaustion check
  br label %L63
L63:
  %t56 = alloca i8, i64 %t48, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t56)
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 0, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t41, ptr %a1.last.addr.59
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %raw_s12221
  ; [sparrow-io-events.adb:121:7]
  ; CONST Wait_For : i32
  ; [sparrow-io-events.adb:122:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t62 = load i64, ptr %timeout_s12219
  %t63 = add i32 0, 0
  %t65 = sext i32 %t63 to i64
  %t64 = icmp slt i64 %t62, %t65
  %t66 = zext i1 %t64 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L65, label %L66  ; IF expression condition
L65:
  %t68 = add i32 0, 1
  %t71 = sub nsw i32 0, %t68  ; wrapping here is erroneous or impossible
  br label %L67
L67:
  br label %L64
L66:
  ; apply int (type conversion)
  %t73 = load i64, ptr %timeout_s12219
  ; apply Milliseconds (type conversion)
  %t74 = add i32 0, 2147483647  ; Last'LAST
  ; bound check omitted: the operands confine the value to Milliseconds
  %t75 = sext i32 %t74 to i64
  %t76 = icmp slt i64 %t73, %t75
  %t72 = select i1 %t76, i64 %t73, i64 %t75  ; 'MIN
  %t79 = sext i32 -2147483648 to i64
  %t80 = sext i32 2147483647 to i64
  %t81 = icmp sge i64 %t72, %t79
  %t82 = icmp sle i64 %t72, %t80
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L69, label %L68, !prof !1
L68:
  br label %L54  ; bound check
L69:
  %t84 = trunc i64 %t72 to i32
  br label %L70
L70:
  br label %L64
L64:
  %t85 = phi i32 [ %t71, %L67 ], [ %t84, %L70 ]
  store i32 %t85, ptr %wait_for_s12222
  ; [sparrow-io-events.adb:123:7]
  ; CONST Got : i32
  ; apply C_Epoll_Wait (function)
  ; apply int (type conversion)
  %t87 = getelementptr i8, ptr %this_s12217, i64 0  ; field
  %t88 = load i64, ptr %t87  ; .Handle
  %t91 = sext i32 -2147483648 to i64
  %t92 = sext i32 2147483647 to i64
  %t93 = icmp sge i64 %t88, %t91
  %t94 = icmp sle i64 %t88, %t92
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L72, label %L71, !prof !1
L71:
  br label %L54  ; bound check
L72:
  %t96 = trunc i64 %t88 to i32
  %t98 = load {ptr, ptr}, ptr %raw_s12221
  %a.data = extractvalue {ptr, ptr} %t98, 0
  %t97 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  ; apply int (type conversion)
  %t101 = load {ptr, ptr}, ptr %into_s12218
  %a.bounds.102 = extractvalue {ptr, ptr} %t101, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = sext i32 %a1.first.104 to i64
  %t108 = sext i32 %a1.last.106 to i64
  %t109 = sub i64 %t108, %t107
  %t110 = add i64 %t109, 1
  %t111 = icmp sgt i64 %t107, %t108
  %t112 = select i1 %t111, i64 0, i64 %t110
  %t115 = sext i32 -2147483648 to i64
  %t116 = sext i32 2147483647 to i64
  %t117 = icmp sge i64 %t112, %t115
  %t118 = icmp sle i64 %t112, %t116
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L74, label %L73, !prof !1
L73:
  br label %L54  ; bound check
L74:
  %t120 = trunc i64 %t112 to i32
  %t121 = load i32, ptr %wait_for_s12222
  %t122 = call i32 @epoll_wait(i32 %t96, i64 %t97, i32 %t120, i32 %t121)
  ; bound check omitted: the operands confine the value to int
  store i32 %t122, ptr %got_s12223
  ; [sparrow-io-events.adb:125:7]
  ; ASSIGN Count :=
  ; [sparrow-io-events.adb:125:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t123 = load i32, ptr %got_s12223
  %t124 = add i32 0, 0
  %t125 = icmp slt i32 %t123, %t124
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L76, label %L77  ; IF expression condition
L76:
  %t128 = add i32 0, 0
  br label %L78
L78:
  br label %L75
L77:
  ; apply NATURAL (type conversion)
  %t130 = load i32, ptr %got_s12223
  %t133 = icmp sge i32 %t130, 0
  %t134 = icmp sle i32 %t130, 2147483647
  %t135 = and i1 %t133, %t134
  br i1 %t135, label %L80, label %L79, !prof !1
L79:
  br label %L54  ; bound check
L80:
  %t137 = load {ptr, ptr}, ptr %into_s12218
  %a.bounds.138 = extractvalue {ptr, ptr} %t137, 1
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  %a1.first.140 = load i32, ptr %a1.first.addr.139
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  %t143 = sext i32 %a1.first.140 to i64
  %t144 = sext i32 %a1.last.142 to i64
  %t145 = sub i64 %t144, %t143
  %t146 = add i64 %t145, 1
  %t147 = icmp sgt i64 %t143, %t144
  %t148 = select i1 %t147, i64 0, i64 %t146
  %t149 = trunc i64 %t148 to i32
  %t150 = icmp slt i32 %t130, %t149
  %t129 = select i1 %t150, i32 %t130, i32 %t149  ; 'MIN
  br label %L81
L81:
  br label %L75
L75:
  %t151 = phi i32 [ %t128, %L78 ], [ %t129, %L81 ]
  %t155 = icmp sge i32 %t151, 0
  %t156 = icmp sle i32 %t151, 2147483647
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L83, label %L82, !prof !1
L82:
  br label %L54  ; bound check
L83:
  store i32 %t151, ptr %count_s12220  ; assignment
  ; [sparrow-io-events.adb:126:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t158 = add i32 0, 0
  %t159 = load i32, ptr %count_s12220, !range !8
  %t160 = add i32 0, 1
  %t162 = sub nsw i32 %t159, %t160  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t158, %t162
  br i1 %Index.range.null, label %L87, label %L84, !prof !5  ; -> loop.exit / loop.init
L84:
  store i32 %t158, ptr %index_s12224
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L85
L85:
  %t165 = load i32, ptr %index_s12224
  ; [sparrow-io-events.adb:127:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-events.adb:128:13]
  ; CONST Mask : i32
  ; apply Raw (symbol)
  %t166 = load {ptr, ptr}, ptr %raw_s12221
  %a.data.167 = extractvalue {ptr, ptr} %t166, 0
  %a.bounds.168 = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t173 = load i32, ptr %index_s12224, !range !8
  %t176 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t173, i32 3)
  %t177 = extractvalue {i32, i1} %t176, 0
  %t178 = extractvalue {i32, i1} %t176, 1
  br i1 %t178, label %L88, label %L89, !prof !0
L88:
  br label %L54  ; arithmetic overflow
L89:
  %a.last = sext i32 %t177 to i64
  %t180 = sext i32 %a1.first.170 to i64
  %t181 = sext i32 %a1.last.172 to i64
  %index.offset = sub i64 %a.last, %t180  ; index - first
  %t183 = sub i64 %t181, %t180
  %t184 = add i64 %t183, 1
  %t185 = icmp slt i64 %t184, 1
  %index.room = select i1 %t185, i64 0, i64 %t184  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L90, label %L91, !prof !0
L90:
  br label %L54  ; index check failed
L91:
  %t188 = sext i32 %t177 to i64
  %t189 = sext i32 %a1.first.170 to i64
  %elt.offset = sub nsw i64 %t188, %t189  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %a.data.167, i64 %elt.offset  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %a.elt, ptr %mask_s12225
  ; [sparrow-io-events.adb:130:13]
  ; ASSIGN indexed/slice :=
  %t193 = load {ptr, ptr}, ptr %into_s12218
  %a.data.194 = extractvalue {ptr, ptr} %t193, 0
  %a.bounds.195 = extractvalue {ptr, ptr} %t193, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  %a1.last.199 = load i32, ptr %a1.last.addr.198
  %t201 = load {ptr, ptr}, ptr %into_s12218
  %a.bounds.202 = extractvalue {ptr, ptr} %t201, 1
  %a1.first.addr.203 = getelementptr inbounds i32, ptr %a.bounds.202, i32 0
  %a1.first.204 = load i32, ptr %a1.first.addr.203
  %t205 = load i32, ptr %index_s12224, !range !8
  %t207 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.204, i32 %t205)
  %t208 = extractvalue {i32, i1} %t207, 0
  %t209 = extractvalue {i32, i1} %t207, 1
  br i1 %t209, label %L92, label %L93, !prof !0
L92:
  br label %L54  ; arithmetic overflow
L93:
  %a.last.210 = sext i32 %t208 to i64
  %t211 = sext i32 %a1.first.197 to i64
  %t212 = sext i32 %a1.last.199 to i64
  %index.offset.213 = sub i64 %a.last.210, %t211  ; index - first
  %t214 = sub i64 %t212, %t211
  %t215 = add i64 %t214, 1
  %t216 = icmp slt i64 %t215, 1
  %index.room.217 = select i1 %t216, i64 0, i64 %t215  ; the elements
  %index.outside.218 = icmp uge i64 %index.offset.213, %index.room.217
  br i1 %index.outside.218, label %L94, label %L95, !prof !0
L94:
  br label %L54  ; index check failed
L95:
  %t219 = sext i32 %t208 to i64
  %t220 = sext i32 %a1.first.197 to i64
  %elt.offset.221 = sub nsw i64 %t219, %t220  ; index - A'FIRST
  %a.elt.addr.222 = getelementptr inbounds [11 x i8], ptr %a.data.194, i64 %elt.offset.221  ; &A (I) (composite component)
  %t224 = getelementptr i8, ptr %t223, i64 0  ; field
  ; apply Descriptor (type conversion)
  ; apply Raw (symbol)
  %t225 = load {ptr, ptr}, ptr %raw_s12221
  %a.data.226 = extractvalue {ptr, ptr} %t225, 0
  %a.bounds.227 = extractvalue {ptr, ptr} %t225, 1
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 0
  %a1.first.229 = load i32, ptr %a1.first.addr.228
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %t232 = load i32, ptr %index_s12224, !range !8
  %t235 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t232, i32 3)
  %t236 = extractvalue {i32, i1} %t235, 0
  %t237 = extractvalue {i32, i1} %t235, 1
  br i1 %t237, label %L96, label %L97, !prof !0
L96:
  br label %L54  ; arithmetic overflow
L97:
  %t240 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t236, i32 1)
  %t241 = extractvalue {i32, i1} %t240, 0
  %t242 = extractvalue {i32, i1} %t240, 1
  br i1 %t242, label %L98, label %L99, !prof !0
L98:
  br label %L54  ; arithmetic overflow
L99:
  %a.last.243 = sext i32 %t241 to i64
  %t244 = sext i32 %a1.first.229 to i64
  %t245 = sext i32 %a1.last.231 to i64
  %index.offset.246 = sub i64 %a.last.243, %t244  ; index - first
  %t247 = sub i64 %t245, %t244
  %t248 = add i64 %t247, 1
  %t249 = icmp slt i64 %t248, 1
  %index.room.250 = select i1 %t249, i64 0, i64 %t248  ; the elements
  %index.outside.251 = icmp uge i64 %index.offset.246, %index.room.250
  br i1 %index.outside.251, label %L100, label %L101, !prof !0
L100:
  br label %L54  ; index check failed
L101:
  %t252 = sext i32 %t241 to i64
  %t253 = sext i32 %a1.first.229 to i64
  %elt.offset.254 = sub nsw i64 %t252, %t253  ; index - A'FIRST
  %a.elt.addr.255 = getelementptr inbounds i32, ptr %a.data.226, i64 %elt.offset.254  ; &A (I)
  %a.elt.256 = load i32, ptr %a.elt.addr.255  ; A (I)
  ; bound check omitted: the operands confine the value to Descriptor
  %t257 = zext i32 %a.elt.256 to i64
  store i64 %t257, ptr %t224
  %t258 = getelementptr i8, ptr %t223, i64 8  ; field
  %t259 = load i32, ptr %mask_s12225
  %t261 = and i32 %t259, 1
  %t262 = add i32 0, 0
  %t263 = icmp ne i32 %t261, %t262
  %t264 = zext i1 %t263 to i8
  store i8 %t264, ptr %t258
  %t265 = getelementptr i8, ptr %t223, i64 9  ; field
  %t266 = load i32, ptr %mask_s12225
  %t268 = and i32 %t266, 4
  %t269 = add i32 0, 0
  %t270 = icmp ne i32 %t268, %t269
  %t271 = zext i1 %t270 to i8
  store i8 %t271, ptr %t265
  %t272 = getelementptr i8, ptr %t223, i64 10  ; field
  %t273 = load i32, ptr %mask_s12225
  %t276 = or i32 8, 16
  %t278 = or i32 %t276, 8192
  %t279 = and i32 %t273, %t278
  %t280 = add i32 0, 0
  %t281 = icmp ne i32 %t279, %t280
  %t282 = zext i1 %t281 to i8
  store i8 %t282, ptr %t272
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.222, ptr %t223, i64 11, i1 false)
  br label %L86
L86:
  %Index.at.last = icmp eq i32 %t165, %t162
  br i1 %Index.at.last, label %L87, label %L102  ; -> loop.exit / loop.inc
L102:
  %t285 = add nsw i32 %t165, 1
  store i32 %t285, ptr %index_s12224
  br label %L85
L87:
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-io-events.adb:143:4]
; ============================================================
define void @sparrow__io__events__open_s2973086156(ptr nonnull noalias nocapture dereferenceable(16) %p0, ptr nonnull noalias nocapture dereferenceable(5) %p1) {
entry:
  %handle_s12228 = alloca i32
  %t23 = alloca i40, align 8  ; the result came back as a value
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
  %this_s12226 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %failure_s12227 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:144:7]
  ; CONST Handle : i32
  ; apply C_Eventfd (function)
  %t5 = add i32 0, 0
  %t8 = icmp uge i32 %t5, 0
  %t9 = icmp sge i32 %t5, 0
  %t10 = and i1 %t9, %t8
  %t11 = icmp ule i32 %t5, 4294967295
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L106, label %L105, !prof !1
L105:
  br label %L107
L107:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L106:
  %t14 = add i32 0, 526336
  %t15 = call i32 @eventfd(i32 %t5, i32 %t14)
  ; bound check omitted: the operands confine the value to int
  store i32 %t15, ptr %handle_s12228
  ; [sparrow-io-events.adb:146:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i32, ptr %handle_s12228
  %t17 = add i32 0, 0
  %t18 = icmp slt i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L109, label %L110  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L109:
  ; [sparrow-io-events.adb:147:10]
  ; ASSIGN Failure :=
  %t22 = call i40 @sparrow__io__posix__last_failure_s3628972314()
  store i40 %t22, ptr %t23, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12227, ptr %t23, i64 5, i1 false)
  ; [sparrow-io-events.adb:148:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = getelementptr i8, ptr %failure_s12227, i64 0  ; field
  %t27 = load i8, ptr %t26  ; .Kind
  %t29 = icmp eq i8 %t27, 0
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L112, label %L113  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L112:
  ; [sparrow-io-events.adb:149:13]
  ; ASSIGN .Kind :=
  %t33 = getelementptr i8, ptr %failure_s12227, i64 0  ; field
  ; bound check omitted: the operands confine the value to Error_Kind
  store i8 10, ptr %t33  ; assignment
  br label %L111
L113:
  br label %L111
  ; -- END IF
L111:
  br label %L108
L110:
  ; -- ELSE branch
  ; [sparrow-io-events.adb:152:10]
  ; ASSIGN .Read_End :=
  %t36 = getelementptr i8, ptr %this_s12226, i64 0  ; field
  ; apply Descriptor (type conversion)
  %t37 = load i32, ptr %handle_s12228
  %t40 = sext i32 %t37 to i64
  %t41 = sext i32 -1 to i64
  %t42 = icmp sge i64 %t40, %t41
  %t43 = icmp sle i64 %t40, 9223372036854775807
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L115, label %L114, !prof !1
L114:
  br label %L107  ; bound check
L115:
  %t45 = sext i32 %t37 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t45, ptr %t36  ; assignment
  ; [sparrow-io-events.adb:153:10]
  ; ASSIGN .Write_End :=
  %t47 = getelementptr i8, ptr %this_s12226, i64 8  ; field
  ; apply Descriptor (type conversion)
  %t48 = load i32, ptr %handle_s12228
  %t51 = sext i32 %t48 to i64
  %t52 = sext i32 -1 to i64
  %t53 = icmp sge i64 %t51, %t52
  %t54 = icmp sle i64 %t51, 9223372036854775807
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L117, label %L116, !prof !1
L116:
  br label %L107  ; bound check
L117:
  %t56 = sext i32 %t48 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t56, ptr %t47  ; assignment
  ; [sparrow-io-events.adb:154:10]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12227, ptr @sparrow__io__no_error, i64 5, i1 false)
  br label %L108
  ; -- END IF
L108:
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-io-events.adb:162:4]
; ============================================================
define void @sparrow__io__events__close_s3294666273(ptr nonnull noalias nocapture dereferenceable(16) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L119, label %L118, !prof !1  ; stack extent probe
L118:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L119
L119:
  %this_s12229 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:163:7]
  ; CALL Close
  ; apply Close (procedure)
  %t6 = getelementptr i8, ptr %this_s12229, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Read_End
  call void @sparrow__io__close_s2769315645(i64 %t7)
  ; [sparrow-io-events.adb:164:7]
  ; ASSIGN .Read_End :=
  %t9 = getelementptr i8, ptr %this_s12229, i64 0  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t9  ; assignment
  ; [sparrow-io-events.adb:165:7]
  ; ASSIGN .Write_End :=
  %t12 = getelementptr i8, ptr %this_s12229, i64 8  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t12  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Raise_Counter
  ; [sparrow-io-events.adb:169:4]
; ============================================================
define void @sparrow__io__events__raise_counter_s3720965720(i32 %p0) {
entry:
  %file_s12231 = alloca i32
  %one_s12232 = alloca i64
  %written_s12233 = alloca i64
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
  store i32 %p0, ptr %file_s12231
  ; [sparrow-io-events.adb:170:7]
  ; VAR One : i64
  %t5 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr %one_s12232
  ; [sparrow-io-events.adb:171:7]
  ; VAR Written : i64
  ; [sparrow-io-events.adb:173:7]
  ; ASSIGN Written :=
  ; apply C_Write (function)
  %t7 = load i32, ptr %file_s12231
  %t8 = ptrtoint ptr %one_s12232 to i64  ; 'ADDRESS
  %t9 = add i32 0, 8
  %t12 = zext i32 %t9 to i64
  %t13 = icmp uge i64 %t12, 0
  %t14 = icmp sge i32 %t9, 0
  %t15 = and i1 %t14, %t13
  %t16 = icmp ule i64 %t12, 18446744073709551615
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L123, label %L122, !prof !1
L122:
  br label %L124
L124:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; bound check
  unreachable
L123:
  %t19 = sext i32 %t9 to i64
  %t20 = call i64 @write(i32 %t7, i64 %t8, i64 %t19)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t20, ptr %written_s12233  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Signal
  ; [sparrow-io-events.adb:180:4]
; ============================================================
define void @sparrow__io__events__signal_s3294666273(ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L126, label %L125, !prof !1  ; stack extent probe
L125:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L126
L126:
  %this_s12234 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:181:7]
  ; CALL Raise_Counter
  ; apply Raise_Counter (procedure)
  ; apply int (type conversion)
  %t6 = getelementptr i8, ptr %this_s12234, i64 8  ; field
  %t7 = load i64, ptr %t6  ; .Write_End
  %t10 = sext i32 -2147483648 to i64
  %t11 = sext i32 2147483647 to i64
  %t12 = icmp sge i64 %t7, %t10
  %t13 = icmp sle i64 %t7, %t11
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L128, label %L127, !prof !1
L127:
  br label %L129
L129:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L128:
  %t16 = trunc i64 %t7 to i32
  call void @sparrow__io__events__raise_counter_s3720965720(i32 %t16)
  ret void
}


; ============================================================
; PROCEDURE Drain
  ; [sparrow-io-events.adb:188:4]
; ============================================================
define void @sparrow__io__events__drain_s3294666273(ptr nonnull readonly dereferenceable(16) %p0) {
entry:
  %value_s12236 = alloca i64
  %got_s12237 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L131, label %L130, !prof !1  ; stack extent probe
L130:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L131
L131:
  %this_s12235 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:189:7]
  ; VAR Value : i64
  ; [sparrow-io-events.adb:190:7]
  ; VAR Got : i64
  ; [sparrow-io-events.adb:192:7]
  ; ASSIGN Got :=
  ; apply C_Read (function)
  ; apply int (type conversion)
  %t6 = getelementptr i8, ptr %this_s12235, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Read_End
  %t10 = sext i32 -2147483648 to i64
  %t11 = sext i32 2147483647 to i64
  %t12 = icmp sge i64 %t7, %t10
  %t13 = icmp sle i64 %t7, %t11
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L133, label %L132, !prof !1
L132:
  br label %L134
L134:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L133:
  %t16 = trunc i64 %t7 to i32
  %t17 = ptrtoint ptr %value_s12236 to i64  ; 'ADDRESS
  %t18 = add i32 0, 8
  %t21 = zext i32 %t18 to i64
  %t22 = icmp uge i64 %t21, 0
  %t23 = icmp sge i32 %t18, 0
  %t24 = and i1 %t23, %t22
  %t25 = icmp ule i64 %t21, 18446744073709551615
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L136, label %L135, !prof !1
L135:
  br label %L134  ; bound check
L136:
  %t27 = sext i32 %t18 to i64
  %t28 = call i64 @read(i32 %t16, i64 %t17, i64 %t27)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t28, ptr %got_s12237  ; assignment
  ret void
}

  ; [sparrow-io-events.adb:199:4]
  ; VAR Termination_File : i32
@sparrow__io__events__termination_file = global i32 0

; ============================================================
; PROCEDURE On_Termination
  ; [sparrow-io-events.adb:204:4]
; ============================================================
define void @sparrow__io__events__on_termination_s3720965720(i32 %p0) {
entry:
  %signal_number_s12240 = alloca i32
  %file_s12241 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L138, label %L137, !prof !1  ; stack extent probe
L137:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L138
L138:
  store i32 %p0, ptr %signal_number_s12240
  ; [sparrow-io-events.adb:205:7]
  ; CONST File : i32
  %t5 = load atomic volatile i32, ptr @sparrow__io__events__termination_file seq_cst, align 4
  ; bound check omitted: the operands confine the value to int
  store i32 %t5, ptr %file_s12241
  ; [sparrow-io-events.adb:207:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i32, ptr %file_s12241
  %t7 = add i32 0, 0
  %t8 = icmp sge i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L140, label %L141  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L140:
  ; [sparrow-io-events.adb:208:10]
  ; CALL Raise_Counter
  ; apply Raise_Counter (procedure)
  %t11 = load i32, ptr %file_s12241
  call void @sparrow__io__events__raise_counter_s3720965720(i32 %t11)
  br label %L139
L141:
  br label %L139
  ; -- END IF
L139:
  ret void
}


; ============================================================
; PROCEDURE Signal_On_Termination
  ; [sparrow-io-events.adb:212:4]
; ============================================================
define void @sparrow__io__events__signal_on_termination_s3294666273(ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  %old_interrupt_s12243 = alloca i64
  %old_terminate_s12244 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L143, label %L142, !prof !1  ; stack extent probe
L142:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L143
L143:
  %this_s12242 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-events.adb:213:7]
  ; VAR Old_Interrupt : i64
  ; VAR Old_Terminate : i64
  ; [sparrow-io-events.adb:215:7]
  ; ASSIGN Termination_File :=
  ; apply int (type conversion)
  %t6 = getelementptr i8, ptr %this_s12242, i64 8  ; field
  %t7 = load i64, ptr %t6  ; .Write_End
  %t10 = sext i32 -2147483648 to i64
  %t11 = sext i32 2147483647 to i64
  %t12 = icmp sge i64 %t7, %t10
  %t13 = icmp sle i64 %t7, %t11
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L145, label %L144, !prof !1
L144:
  br label %L146
L146:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L145:
  %t16 = trunc i64 %t7 to i32
  ; bound check omitted: the operands confine the value to int
  store atomic volatile i32 %t16, ptr @sparrow__io__events__termination_file seq_cst, align 4  ; assignment
  ; [sparrow-io-events.adb:216:7]
  ; ASSIGN Old_Interrupt :=
  ; apply C_Signal (function)
  %t19 = ptrtoint ptr @sparrow__io__events__on_termination_s3720965720 to i64  ; 'On_Termination'ADDRESS (subprogram)
  %t20 = call i64 @signal(i32 2, i64 %t19)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t20, ptr %old_interrupt_s12243  ; assignment
  ; [sparrow-io-events.adb:217:7]
  ; ASSIGN Old_Terminate :=
  ; apply C_Signal (function)
  %t23 = ptrtoint ptr @sparrow__io__events__on_termination_s3720965720 to i64  ; 'On_Termination'ADDRESS (subprogram)
  %t24 = call i64 @signal(i32 15, i64 %t23)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t24, ptr %old_terminate_s12244  ; assignment
  ret void
}


; Package body elaboration
define void @sparrow__io__events___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__io__events__is_open_s2328689388.elab  ; Is_Open body elaborated
  store i1 true, ptr @sparrow__io__events__is_open_s2185952772.elab  ; Is_Open body elaborated
  store i1 true, ptr @sparrow__io__events__watched_end_s3761727197.elab  ; Watched_End body elaborated
  ; elaborate Packed
  store i8 1, ptr @sparrow__io__events__packed
  ; elaborate Stride
  ; [sparrow-io-events.adb:31:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t7 = icmp ne i8 1, 0
  br i1 %t7, label %L150, label %L151  ; IF expression condition
L150:
  %t8 = add i32 0, 3
  br label %L152
L152:
  br label %L149
L151:
  %t9 = add i32 0, 4
  br label %L153
L153:
  br label %L149
L149:
  %t10 = phi i32 [ %t8, %L152 ], [ %t9, %L153 ]
  store i32 %t10, ptr @sparrow__io__events__stride
  ; elaborate Data_Word
  ; [sparrow-io-events.adb:32:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t12 = icmp ne i8 1, 0
  br i1 %t12, label %L155, label %L156  ; IF expression condition
L155:
  %t13 = add i32 0, 1
  br label %L157
L157:
  br label %L154
L156:
  %t14 = add i32 0, 2
  br label %L158
L158:
  br label %L154
L154:
  %t15 = phi i32 [ %t13, %L157 ], [ %t14, %L158 ]
  store i32 %t15, ptr @sparrow__io__events__data_word
  store i1 true, ptr @sparrow__io__events__reports_changes_s2215151940.elab  ; Reports_Changes body elaborated
  store i1 true, ptr @sparrow__io__events__open_s4208701908.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__io__events__close_s3182161995.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__io__events__watch_s4249713511.elab  ; Watch body elaborated
  store i1 true, ptr @sparrow__io__events__rewatch_s4249713511.elab  ; Rewatch body elaborated
  store i1 true, ptr @sparrow__io__events__unwatch_s3236235319.elab  ; Unwatch body elaborated
  store i1 true, ptr @sparrow__io__events__wait_s3675926517.elab  ; Wait body elaborated
  store i1 true, ptr @sparrow__io__events__open_s2973086156.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__io__events__close_s3294666273.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__io__events__signal_s3294666273.elab  ; Signal body elaborated
  store i1 true, ptr @sparrow__io__events__drain_s3294666273.elab  ; Drain body elaborated
  ; elaborate Termination_File
  %t16 = add i32 0, 1
  %t19 = sub nsw i32 0, %t16  ; wrapping here is erroneous or impossible
  store i32 %t19, ptr @sparrow__io__events__termination_file
  store i1 true, ptr @sparrow__io__events__on_termination_s3720965720.elab  ; On_Termination body elaborated
  store i1 true, ptr @sparrow__io__events__signal_on_termination_s3294666273.elab  ; Signal_On_Termination body elaborated
  store i1 true, ptr @sparrow__io__events.elab  ; Events body elaborated
  ret void
}

declare i32 @epoll_create1(i32)
declare i32 @epoll_ctl(i32, i32, i32, i64)
declare i32 @epoll_wait(i32, i64, i32, i32)
declare i32 @eventfd(i32, i32)

; String constants
@sparrow__io__events.elab = linkonce_odr global i1 false
@sparrow__io__events__reports_changes_s2215151940.elab = linkonce_odr global i1 false
@sparrow__io__events__is_open_s2328689388.elab = linkonce_odr global i1 false
@sparrow__io__events__open_s4208701908.elab = linkonce_odr global i1 false
@sparrow__io__events__close_s3182161995.elab = linkonce_odr global i1 false
@sparrow__io__events__watch_s4249713511.elab = linkonce_odr global i1 false
@sparrow__io__events__rewatch_s4249713511.elab = linkonce_odr global i1 false
@sparrow__io__events__unwatch_s3236235319.elab = linkonce_odr global i1 false
@sparrow__io__events__wait_s3675926517.elab = linkonce_odr global i1 false
@sparrow__io__events__is_open_s2185952772.elab = linkonce_odr global i1 false
@sparrow__io__events__open_s2973086156.elab = linkonce_odr global i1 false
@sparrow__io__events__close_s3294666273.elab = linkonce_odr global i1 false
@sparrow__io__events__watched_end_s3761727197.elab = linkonce_odr global i1 false
@sparrow__io__events__signal_s3294666273.elab = linkonce_odr global i1 false
@sparrow__io__events__drain_s3294666273.elab = linkonce_odr global i1 false
@sparrow__io__events__signal_on_termination_s3294666273.elab = linkonce_odr global i1 false
@sparrow__io__events__control_s2359002000.elab = linkonce_odr global i1 false
@sparrow__io__events__raise_counter_s3720965720.elab = linkonce_odr global i1 false
@sparrow__io__events__on_termination_s3720965720.elab = linkonce_odr global i1 false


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
  br i1 %stack.fits, label %L859, label %L858, !prof !1  ; stack extent probe
L858:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L859
L859:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L861, label %L860, !prof !1
L860:
  br label %L862
L862:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L861:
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
@sparrow__io__no_error = external global [5 x i8]  ; SEPARATE-boundary data
declare void @sparrow__io__close_s2769315645(i64)  ; SEPARATE-boundary callee
!7 = !{i64 -1, i64 -9223372036854775808}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 -128}
!10 = !{i8 0, i8 2}
!11 = !{i32 1, i32 -2147483648}
!12 = !{i8 0, i8 3}
