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

@__ss_chunk = linkonce_odr thread_local(initialexec) global ptr null
@__ss_top   = linkonce_odr thread_local(initialexec) global i64 0
@__ss_limit = linkonce_odr thread_local(initialexec) global i64 0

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

  ; [sparrow-http-route_patterns.ads:11:4]
  ; CONST Max_Captures : i32
  ; [sparrow-http-route_patterns.ads:14:4]
  ; CONST Max_Index : i32
@sparrow__http__route_patterns__max_index = global i32 0

; ============================================================
; FUNCTION Segment_End
  ; [sparrow-http-route_patterns.adb:6:4]
; ============================================================
define i32 @sparrow__http__route_patterns__segment_end_s2920819091({ptr, ptr} %p0, i32 %p1) {
entry:
  %text_s12293 = alloca {ptr, ptr}
  %first_s12294 = alloca i32
  %last_s12295 = alloca i32
  store {ptr, ptr} %p0, ptr %text_s12293
  store i32 %p1, ptr %first_s12294
  ; [sparrow-http-route_patterns.adb:8:7]
  ; VAR Last : i32
  %t5 = load i32, ptr %first_s12294, !range !7
  %t6 = add i32 0, 1
  %t8 = sub nsw i32 %t5, %t6  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %last_s12295
  ; [sparrow-http-route_patterns.adb:10:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3
  ; -- loop header (L3)
L3:
  ; -- WHILE condition
  %t10 = load i32, ptr %last_s12295, !range !8
  %t12 = load {ptr, ptr}, ptr %text_s12293
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp slt i32 %t10, %a1.last
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_check8
Landthen_check8:
  br i1 %t18, label %Landthen_right6, label %Landthen_done7
Landthen_right6:
  ; apply Text (symbol)
  %t19 = load {ptr, ptr}, ptr %text_s12293
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds.21 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.21, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.24 = getelementptr inbounds i32, ptr %a.bounds.21, i32 1
  %a1.last.25 = load i32, ptr %a1.last.addr.24
  %t26 = load i32, ptr %last_s12295, !range !8
  %t27 = add i32 0, 1
  %t29 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t26, i32 %t27)
  %t30 = extractvalue {i32, i1} %t29, 0
  %t31 = extractvalue {i32, i1} %t29, 1
  br i1 %t31, label %L9, label %L10, !prof !0
L9:
  br label %L11
L11:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; arithmetic overflow
  unreachable
L10:
  %a.last = sext i32 %t30 to i64
  %t34 = sext i32 %a1.first to i64
  %t35 = sext i32 %a1.last.25 to i64
  %index.offset = sub i64 %a.last, %t34  ; index - first
  %t37 = sub i64 %t35, %t34
  %t38 = add i64 %t37, 1
  %t39 = icmp slt i64 %t38, 1
  %index.room = select i1 %t39, i64 0, i64 %t38  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L12, label %L13, !prof !0
L12:
  br label %L11  ; index check failed
L13:
  %t42 = sext i32 %t30 to i64
  %t43 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t42, %t43  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t47 = add i8 0, 47
  %t48 = icmp ne i8 %a.elt, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Landthen_merge14
Landthen_merge14:
  br label %Landthen_done7
Landthen_done7:
  %t51 = phi i1 [ false, %Landthen_check8 ], [ %t50, %Landthen_merge14 ]
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L4, label %L5  ; WHILE cond -> body/exit
  ; -- loop body (L4)
L4:
  ; [sparrow-http-route_patterns.adb:11:10]
  ; ASSIGN Last :=
  %t54 = load i32, ptr %last_s12295, !range !8
  %t55 = add i32 0, 1
  %t57 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t54, i32 %t55)
  %t58 = extractvalue {i32, i1} %t57, 0
  %t59 = extractvalue {i32, i1} %t57, 1
  br i1 %t59, label %L15, label %L16, !prof !0
L15:
  br label %L11  ; arithmetic overflow
L16:
  %t63 = icmp sge i32 %t58, 0
  %t64 = icmp sle i32 %t58, 2147483647
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L18, label %L17, !prof !1
L17:
  br label %L11  ; bound check
L18:
  store i32 %t58, ptr %last_s12295  ; assignment
  ; -- back to loop header
  br label %L3
  ; -- END LOOP (L5)
L5:
  ; [sparrow-http-route_patterns.adb:13:7]
  ; RETURN from Segment_End
  %t66 = load i32, ptr %last_s12295, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t66
}


; ============================================================
; FUNCTION Check
  ; [sparrow-http-route_patterns.adb:16:4]
; ============================================================
define i8 @sparrow__http__route_patterns__check_s3638679388({ptr, ptr} %p0) {
entry:
  %pattern_s12296 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %names_s12297 = alloca [8 x [8 x i8]], align 4
  %count_s12298 = alloca i32
  %first_s12299 = alloca i32
  %last_s12300 = alloca i32
  %ss.mark.96 = alloca { ptr, i64, i64 }
  %ss.mark.107 = alloca { ptr, i64, i64 }
  %t140 = alloca i1  ; membership choices
  %index_s12301 = alloca i32  ; loop parameter
  %ss.mark.229 = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t299 = alloca i1  ; whether the elements agree
  %t331 = alloca [8 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L20, label %L19, !prof !1  ; stack extent probe
L19:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L20
L20:
  store {ptr, ptr} %p0, ptr %pattern_s12296
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-route_patterns.adb:17:7]
  ; VAR Names : ptr
  %t9 = getelementptr i8, ptr %names_s12297, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t11 = getelementptr i8, ptr %names_s12297, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %t11, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t13 = getelementptr i8, ptr %names_s12297, i64 16
  call void @llvm.memcpy.p0.p0.i64(ptr %t13, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t15 = getelementptr i8, ptr %names_s12297, i64 24
  call void @llvm.memcpy.p0.p0.i64(ptr %t15, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t17 = getelementptr i8, ptr %names_s12297, i64 32
  call void @llvm.memcpy.p0.p0.i64(ptr %t17, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t19 = getelementptr i8, ptr %names_s12297, i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr %t19, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t21 = getelementptr i8, ptr %names_s12297, i64 48
  call void @llvm.memcpy.p0.p0.i64(ptr %t21, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t23 = getelementptr i8, ptr %names_s12297, i64 56
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr @sparrow__encoding__empty, i64 8, i1 false)
  ; [sparrow-http-route_patterns.adb:18:7]
  ; VAR Count : i32
  %t24 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t24, ptr %count_s12298
  ; [sparrow-http-route_patterns.adb:19:7]
  ; VAR First : i32
  ; [sparrow-http-route_patterns.adb:20:7]
  ; VAR Last : i32
  ; [sparrow-http-route_patterns.adb:22:7]
  ; IF statement
  ; -- evaluate condition
  %t26 = load {ptr, ptr}, ptr %pattern_s12296
  %a.bounds = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t32 = sext i32 %a1.first to i64
  %t33 = sext i32 %a1.last to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = add i32 0, 0
  %t40 = sext i32 %t38 to i64
  %t39 = icmp eq i64 %t37, %t40
  %t41 = zext i1 %t39 to i8
  %t42 = icmp ne i8 %t41, 0
  br label %Lorelse_check24
Lorelse_check24:
  br i1 %t42, label %Lorelse_done23, label %Lorelse_right22
Lorelse_right22:
  ; apply Pattern (symbol)
  %t43 = load {ptr, ptr}, ptr %pattern_s12296
  %a.data = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t51 = load {ptr, ptr}, ptr %pattern_s12296
  %a.bounds.52 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a.last = sext i32 %a1.first.54 to i64
  %t56 = sext i32 %a1.first.47 to i64
  %t57 = sext i32 %a1.last.49 to i64
  %index.offset = sub i64 %a.last, %t56  ; index - first
  %t59 = sub i64 %t57, %t56
  %t60 = add i64 %t59, 1
  %t61 = icmp slt i64 %t60, 1
  %index.room = select i1 %t61, i64 0, i64 %t60  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L25, label %L26, !prof !0
L25:
  br label %L27
L27:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; index check failed
  unreachable
L26:
  %t65 = sext i32 %a1.first.54 to i64
  %t66 = sext i32 %a1.first.47 to i64
  %elt.offset = sub nsw i64 %t65, %t66  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t70 = add i8 0, 47
  %t71 = icmp ne i8 %a.elt, %t70
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br label %Lorelse_merge28
Lorelse_merge28:
  br label %Lorelse_done23
Lorelse_done23:
  %t74 = phi i1 [ true, %Lorelse_check24 ], [ %t73, %Lorelse_merge28 ]
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L29, label %L30  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L29:
  ; [sparrow-http-route_patterns.adb:23:10]
  ; RETURN from Check
  ; bound check omitted: the operands confine the value to Problem
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 1
L30:
  br label %L21
  ; -- END IF
L21:
  ; [sparrow-http-route_patterns.adb:25:7]
  ; ASSIGN First :=
  %t80 = load {ptr, ptr}, ptr %pattern_s12296
  %a.bounds.81 = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %t84 = add i32 0, 1
  %t86 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.83, i32 %t84)
  %t87 = extractvalue {i32, i1} %t86, 0
  %t88 = extractvalue {i32, i1} %t86, 1
  br i1 %t88, label %L31, label %L32, !prof !0
L31:
  br label %L27  ; arithmetic overflow
L32:
  %t92 = icmp sge i32 %t87, 1
  %t93 = icmp sle i32 %t87, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L34, label %L33, !prof !1
L33:
  br label %L27  ; bound check
L34:
  store i32 %t87, ptr %first_s12299  ; assignment
  ; [sparrow-http-route_patterns.adb:26:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L35
  ; -- loop header (L35)
L35:
  %ss.mark.entry.97 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.97, ptr %ss.mark.96
  ; -- WHILE condition
  %t98 = load i32, ptr %first_s12299, !range !7
  %t100 = load {ptr, ptr}, ptr %pattern_s12296
  %a.bounds.101 = extractvalue {ptr, ptr} %t100, 1
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = icmp sle i32 %t98, %a1.last.103
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br i1 %t106, label %L36, label %L37  ; WHILE cond -> body/exit
  ; -- loop body (L36)
L36:
  %ss.mark.entry.108 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.108, ptr %ss.mark.107
  ; [sparrow-http-route_patterns.adb:27:10]
  ; ASSIGN Last :=
  ; apply Segment_End (function)
  %t109 = load {ptr, ptr}, ptr %pattern_s12296
  %t110 = load i32, ptr %first_s12299, !range !7
  %t111 = call i32 @sparrow__http__route_patterns__segment_end_s2920819091({ptr, ptr} %t109, i32 %t110)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t111, ptr %last_s12300  ; assignment
  ; [sparrow-http-route_patterns.adb:28:10]
  ; IF statement
  ; -- evaluate condition
  %t113 = load i32, ptr %last_s12300, !range !8
  %t114 = load i32, ptr %first_s12299, !range !7
  %t115 = icmp sge i32 %t113, %t114
  %t116 = zext i1 %t115 to i8
  %t117 = icmp ne i8 %t116, 0
  br label %Landthen_check41
Landthen_check41:
  br i1 %t117, label %Landthen_right39, label %Landthen_done40
Landthen_right39:
  ; apply Pattern (symbol)
  %t118 = load {ptr, ptr}, ptr %pattern_s12296
  %a.data.119 = extractvalue {ptr, ptr} %t118, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %t118, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %t125 = load i32, ptr %first_s12299, !range !7
  %a.last.126 = sext i32 %t125 to i64
  %t127 = sext i32 %a1.first.122 to i64
  %t128 = sext i32 %a1.last.124 to i64
  %index.offset.129 = sub i64 %a.last.126, %t127  ; index - first
  %t130 = sub i64 %t128, %t127
  %t131 = add i64 %t130, 1
  %t132 = icmp slt i64 %t131, 1
  %index.room.133 = select i1 %t132, i64 0, i64 %t131  ; the elements
  %index.outside.134 = icmp uge i64 %index.offset.129, %index.room.133
  br i1 %index.outside.134, label %L42, label %L43, !prof !0
L42:
  br label %L27  ; index check failed
L43:
  %t135 = sext i32 %t125 to i64
  %t136 = sext i32 %a1.first.122 to i64
  %elt.offset.137 = sub nsw i64 %t135, %t136  ; index - A'FIRST
  %a.elt.addr.138 = getelementptr inbounds i8, ptr %a.data.119, i64 %elt.offset.137  ; &A (I)
  %a.elt.139 = load i8, ptr %a.elt.addr.138  ; A (I)
  store i1 true, ptr %t140
  %t141 = add i8 0, 58
  %t142 = icmp eq i8 %a.elt.139, %t141
  %t143 = xor i1 %t142, 1
  %t144 = load i1, ptr %t140
  %t145 = and i1 %t144, %t143
  store i1 %t145, ptr %t140
  %t146 = load i1, ptr %t140
  br i1 %t146, label %L45, label %L44  ; try the next choice while none has matched
L45:
  %t147 = add i8 0, 42
  %t148 = icmp eq i8 %a.elt.139, %t147
  %t149 = xor i1 %t148, 1
  %t150 = load i1, ptr %t140
  %t151 = and i1 %t150, %t149
  store i1 %t151, ptr %t140
  br label %L44
L44:
  %t152 = load i1, ptr %t140
  %t153 = xor i1 %t152, 1
  %t154 = zext i1 %t153 to i8
  %t155 = icmp ne i8 %t154, 0
  br label %Landthen_merge46
Landthen_merge46:
  br label %Landthen_done40
Landthen_done40:
  %t156 = phi i1 [ false, %Landthen_check41 ], [ %t155, %Landthen_merge46 ]
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br i1 %t158, label %L47, label %L48  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L47:
  ; [sparrow-http-route_patterns.adb:29:13]
  ; IF statement
  ; -- evaluate condition
  %t159 = load i32, ptr %last_s12300, !range !8
  %t160 = load i32, ptr %first_s12299, !range !7
  %t161 = icmp eq i32 %t159, %t160
  %t162 = zext i1 %t161 to i8
  %t163 = icmp ne i8 %t162, 0
  br label %Lorelse_check52
Lorelse_check52:
  br i1 %t163, label %Lorelse_done51, label %Lorelse_right50
Lorelse_right50:
  %t164 = load i32, ptr %last_s12300, !range !8
  %t165 = load i32, ptr %first_s12299, !range !7
  %t167 = sub nsw i32 %t164, %t165  ; wrapping here is erroneous or impossible
  %t168 = add i32 0, 32
  %t169 = icmp sgt i32 %t167, %t168
  %t170 = zext i1 %t169 to i8
  %t171 = icmp ne i8 %t170, 0
  br label %Lorelse_merge53
Lorelse_merge53:
  br label %Lorelse_done51
Lorelse_done51:
  %t172 = phi i1 [ true, %Lorelse_check52 ], [ %t171, %Lorelse_merge53 ]
  %t173 = zext i1 %t172 to i8
  %t174 = icmp ne i8 %t173, 0
  br i1 %t174, label %L54, label %L55  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L54:
  ; [sparrow-http-route_patterns.adb:30:16]
  ; RETURN from Check
  ; bound check omitted: the operands confine the value to Problem
  %ss.mark.held.176 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.176)  ; leaving every secondary stack master
  ret i8 2

  ; -- ELSIF #1
  ; [sparrow-http-route_patterns.adb:31:13]
L55:
  ; apply Pattern (symbol)
  %t177 = load {ptr, ptr}, ptr %pattern_s12296
  %a.data.178 = extractvalue {ptr, ptr} %t177, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %t177, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %t184 = load i32, ptr %first_s12299, !range !7
  %a.last.185 = sext i32 %t184 to i64
  %t186 = sext i32 %a1.first.181 to i64
  %t187 = sext i32 %a1.last.183 to i64
  %index.offset.188 = sub i64 %a.last.185, %t186  ; index - first
  %t189 = sub i64 %t187, %t186
  %t190 = add i64 %t189, 1
  %t191 = icmp slt i64 %t190, 1
  %index.room.192 = select i1 %t191, i64 0, i64 %t190  ; the elements
  %index.outside.193 = icmp uge i64 %index.offset.188, %index.room.192
  br i1 %index.outside.193, label %L56, label %L57, !prof !0
L56:
  br label %L27  ; index check failed
L57:
  %t194 = sext i32 %t184 to i64
  %t195 = sext i32 %a1.first.181 to i64
  %elt.offset.196 = sub nsw i64 %t194, %t195  ; index - A'FIRST
  %a.elt.addr.197 = getelementptr inbounds i8, ptr %a.data.178, i64 %elt.offset.196  ; &A (I)
  %a.elt.198 = load i8, ptr %a.elt.addr.197  ; A (I)
  %t199 = add i8 0, 42
  %t200 = icmp eq i8 %a.elt.198, %t199
  %t201 = zext i1 %t200 to i8
  %t202 = icmp ne i8 %t201, 0
  br label %Landthen_check60
Landthen_check60:
  br i1 %t202, label %Landthen_right58, label %Landthen_done59
Landthen_right58:
  %t203 = load i32, ptr %last_s12300, !range !8
  %t205 = load {ptr, ptr}, ptr %pattern_s12296
  %a.bounds.206 = extractvalue {ptr, ptr} %t205, 1
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.206, i32 1
  %a1.last.208 = load i32, ptr %a1.last.addr.207
  %t209 = icmp ne i32 %t203, %a1.last.208
  %t210 = zext i1 %t209 to i8
  %t211 = icmp ne i8 %t210, 0
  br label %Landthen_merge61
Landthen_merge61:
  br label %Landthen_done59
Landthen_done59:
  %t212 = phi i1 [ false, %Landthen_check60 ], [ %t211, %Landthen_merge61 ]
  %t213 = zext i1 %t212 to i8
  %t214 = icmp ne i8 %t213, 0
  br i1 %t214, label %L62, label %L63  ; ELSIF cond
L62:
  ; [sparrow-http-route_patterns.adb:32:16]
  ; RETURN from Check
  ; bound check omitted: the operands confine the value to Problem
  %ss.mark.held.216 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.216)  ; leaving every secondary stack master
  ret i8 3

  ; -- ELSIF #2
  ; [sparrow-http-route_patterns.adb:33:13]
L63:
  %t217 = load i32, ptr %count_s12298, !range !8
  %t219 = icmp eq i32 %t217, 8
  %t220 = zext i1 %t219 to i8
  %t221 = icmp ne i8 %t220, 0
  br i1 %t221, label %L64, label %L65  ; ELSIF cond
L64:
  ; [sparrow-http-route_patterns.adb:34:16]
  ; RETURN from Check
  ; bound check omitted: the operands confine the value to Problem
  %ss.mark.held.223 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.223)  ; leaving every secondary stack master
  ret i8 4
L65:
  br label %L49
  ; -- END IF
L49:
  ; [sparrow-http-route_patterns.adb:36:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t224 = add i32 0, 1
  %t225 = load i32, ptr %count_s12298, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t224, %t225
  br i1 %Index.range.null, label %L69, label %L66, !prof !5  ; -> loop.exit / loop.init
L66:
  store i32 %t224, ptr %index_s12301
  %iteration.mark.227 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L67
L67:
  %t228 = load i32, ptr %index_s12301
  %ss.mark.entry.230 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.230, ptr %ss.mark.229
  ; [sparrow-http-route_patterns.adb:37:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Slice (function)
  %t231 = load {ptr, ptr}, ptr %pattern_s12296
  ; apply Names (symbol)
  %t233 = load i32, ptr %index_s12301, !range !8
  %index.below.first = icmp slt i32 %t233, 1
  %index.above.last = icmp sgt i32 %t233, 8
  %t236 = or i1 %index.below.first, %index.above.last
  br i1 %t236, label %L71, label %L72, !prof !0
L71:
  br label %L27  ; index check failed
L72:
  %t237 = zext i32 %t233 to i64
  %elt.offset.238 = sub nsw i64 %t237, 1  ; index - A'FIRST
  %a.elt.addr.239 = getelementptr inbounds [8 x i8], ptr %names_s12297, i64 %elt.offset.238  ; &A (I) (composite component)
  %t240 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t231, ptr %a.elt.addr.239)
  ; apply Pattern (symbol)
  %t241 = load {ptr, ptr}, ptr %pattern_s12296
  %a.data.242 = extractvalue {ptr, ptr} %t241, 0
  %a.bounds.243 = extractvalue {ptr, ptr} %t241, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %t248 = load i32, ptr %first_s12299, !range !7
  %t249 = add i32 0, 1
  %t251 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t248, i32 %t249)
  %t252 = extractvalue {i32, i1} %t251, 0
  %t253 = extractvalue {i32, i1} %t251, 1
  br i1 %t253, label %L73, label %L74, !prof !0
L73:
  br label %L27  ; arithmetic overflow
L74:
  %t254 = load i32, ptr %last_s12300, !range !8
  %t255 = icmp slt i32 %t252, %a1.first.245
  %t256 = icmp sgt i32 %t252, %a1.last.247
  %t257 = or i1 %t255, %t256
  %t258 = icmp slt i32 %t254, %a1.first.245
  %t259 = or i1 %t257, %t258
  %t260 = icmp sgt i32 %t254, %a1.last.247
  %t261 = or i1 %t259, %t260
  %t262 = icmp sle i32 %t252, %t254
  %t263 = and i1 %t261, %t262
  br i1 %t263, label %L75, label %L76, !prof !0
L75:
  br label %L27  ; slice bound outside array
L76:
  %t264 = sub i32 %t252, %a1.first.245
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.242, i32 %t264  ; &A (slice'FIRST)
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t252, ptr %a1.first.addr.267
  %a1.last.addr.268 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t254, ptr %a1.last.addr.268
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.271 = extractvalue {ptr, ptr} %t240, 1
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
  %a.bounds.282 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.283 = getelementptr inbounds i32, ptr %a.bounds.282, i32 0
  %a1.first.284 = load i32, ptr %a1.first.addr.283
  %a1.last.addr.285 = getelementptr inbounds i32, ptr %a.bounds.282, i32 1
  %a1.last.286 = load i32, ptr %a1.last.addr.285
  %t287 = sext i32 %a1.first.284 to i64
  %t288 = sext i32 %a1.last.286 to i64
  %t289 = sub i64 %t288, %t287
  %t290 = add i64 %t289, 1
  %t291 = icmp sgt i64 %t287, %t288
  %t292 = select i1 %t291, i64 0, i64 %t290
  %t293 = icmp eq i64 %t281, %t292
  %a.data.294 = extractvalue {ptr, ptr} %t240, 0
  %a.data.295 = extractvalue {ptr, ptr} %fat, 0
  %t296 = icmp eq i64 %t281, 0
  %t297 = icmp eq i64 %t292, 0
  %t298 = and i1 %t296, %t297
  store i1 %t293, ptr %t299
  br i1 %t293, label %L77, label %L78
L77:
  %t300 = call i32 @memcmp (ptr %a.data.294, ptr %a.data.295, i64 %t281)
  %t301 = icmp eq i32 %t300, 0
  store i1 %t301, ptr %t299
  br label %L78
L78:
  %t302 = load i1, ptr %t299
  %t303 = or i1 %t298, %t302
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L79, label %L80  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L79:
  ; [sparrow-http-route_patterns.adb:38:19]
  ; RETURN from Check
  ; bound check omitted: the operands confine the value to Problem
  %ss.mark.held.307 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.307)  ; leaving every secondary stack master
  ret i8 5
L80:
  br label %L70
  ; -- END IF
L70:
  %ss.mark.held.308 = load { ptr, i64, i64 }, ptr %ss.mark.229
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.308)  ; secondary stack master left
  br label %L68
L68:
  %Index.at.last = icmp eq i32 %t228, %t225
  br i1 %Index.at.last, label %L69, label %L81  ; -> loop.exit / loop.inc
L81:
  %t310 = add nsw i32 %t228, 1
  store i32 %t310, ptr %index_s12301
  br label %L67
L69:
  ; [sparrow-http-route_patterns.adb:41:13]
  ; ASSIGN Count :=
  %t311 = load i32, ptr %count_s12298, !range !8
  %t312 = add i32 0, 1
  %t314 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t311, i32 %t312)
  %t315 = extractvalue {i32, i1} %t314, 0
  %t316 = extractvalue {i32, i1} %t314, 1
  br i1 %t316, label %L82, label %L83, !prof !0
L82:
  br label %L27  ; arithmetic overflow
L83:
  %t320 = icmp sge i32 %t315, 0
  %t321 = icmp sle i32 %t315, 2147483647
  %t322 = and i1 %t320, %t321
  br i1 %t322, label %L85, label %L84, !prof !1
L84:
  br label %L27  ; bound check
L85:
  store i32 %t315, ptr %count_s12298  ; assignment
  ; [sparrow-http-route_patterns.adb:42:13]
  ; ASSIGN indexed/slice :=
  %t324 = load i32, ptr %count_s12298, !range !8
  %index.below.first.325 = icmp slt i32 %t324, 1
  %index.above.last.326 = icmp sgt i32 %t324, 8
  %t327 = or i1 %index.below.first.325, %index.above.last.326
  br i1 %t327, label %L86, label %L87, !prof !0
L86:
  br label %L27  ; index check failed
L87:
  %t328 = zext i32 %t324 to i64
  %elt.offset.329 = sub nsw i64 %t328, 1  ; index - A'FIRST
  %a.elt.addr.330 = getelementptr inbounds [8 x i8], ptr %names_s12297, i64 %elt.offset.329  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %t331, i64 0  ; field
  %t333 = load i32, ptr %first_s12299, !range !7
  %t334 = add i32 0, 1
  %t336 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t333, i32 %t334)
  %t337 = extractvalue {i32, i1} %t336, 0
  %t338 = extractvalue {i32, i1} %t336, 1
  br i1 %t338, label %L88, label %L89, !prof !0
L88:
  br label %L27  ; arithmetic overflow
L89:
  store i32 %t337, ptr %t332
  %t339 = getelementptr i8, ptr %t331, i64 4  ; field
  %t340 = load i32, ptr %last_s12300, !range !8
  store i32 %t340, ptr %t339
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.330, ptr %t331, i64 8, i1 false)
  br label %L38
L48:
  br label %L38
  ; -- END IF
L38:
  ; [sparrow-http-route_patterns.adb:44:10]
  ; ASSIGN First :=
  %t342 = load i32, ptr %last_s12300, !range !8
  %t343 = add i32 0, 2
  %t345 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t342, i32 %t343)
  %t346 = extractvalue {i32, i1} %t345, 0
  %t347 = extractvalue {i32, i1} %t345, 1
  br i1 %t347, label %L90, label %L91, !prof !0
L90:
  br label %L27  ; arithmetic overflow
L91:
  %t351 = icmp sge i32 %t346, 1
  %t352 = icmp sle i32 %t346, 2147483647
  %t353 = and i1 %t351, %t352
  br i1 %t353, label %L93, label %L92, !prof !1
L92:
  br label %L27  ; bound check
L93:
  store i32 %t346, ptr %first_s12299  ; assignment
  %ss.mark.held.354 = load { ptr, i64, i64 }, ptr %ss.mark.107
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.354)  ; secondary stack master left
  %ss.mark.held.355 = load { ptr, i64, i64 }, ptr %ss.mark.96
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.355)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L35
  ; -- END LOOP (L37)
L37:
  %ss.mark.held.356 = load { ptr, i64, i64 }, ptr %ss.mark.96
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.356)  ; secondary stack master left
  ; [sparrow-http-route_patterns.adb:46:7]
  ; RETURN from Check
  ; bound check omitted: the operands confine the value to Problem
  %ss.mark.held.358 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.358)  ; leaving every secondary stack master
  ret i8 0
}


; ============================================================
; FUNCTION Matches
  ; [sparrow-http-route_patterns.adb:49:4]
; ============================================================
define i8 @sparrow__http__route_patterns__matches_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %pattern_s12302 = alloca {ptr, ptr}
  %path_s12303 = alloca {ptr, ptr}
  %pattern_first_s12304 = alloca i32
  %path_first_s12305 = alloca i32
  %pattern_last_s12306 = alloca i32
  %path_last_s12307 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.287 = alloca [2 x i32]  ; bounds for 1 dims
  %t320 = alloca i1  ; whether the elements agree
  store {ptr, ptr} %p0, ptr %pattern_s12302
  store {ptr, ptr} %p1, ptr %path_s12303
  ; [sparrow-http-route_patterns.adb:50:7]
  ; VAR Pattern_First : i32
  %t6 = load {ptr, ptr}, ptr %pattern_s12302
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %pattern_first_s12304
  ; [sparrow-http-route_patterns.adb:51:7]
  ; VAR Path_First : i32
  %t11 = load {ptr, ptr}, ptr %path_s12303
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.13 = getelementptr inbounds i32, ptr %a.bounds.12, i32 0
  %a1.first.14 = load i32, ptr %a1.first.addr.13
  store i32 %a1.first.14, ptr %path_first_s12305
  ; [sparrow-http-route_patterns.adb:52:7]
  ; VAR Pattern_Last : i32
  ; [sparrow-http-route_patterns.adb:53:7]
  ; VAR Path_Last : i32
  ; [sparrow-http-route_patterns.adb:55:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L96
  ; -- loop header (L96)
L96:
  br label %L97
  ; -- loop body (L97)
L97:
  ; [sparrow-http-route_patterns.adb:57:10]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i32, ptr %pattern_first_s12304, !range !7
  %t18 = load {ptr, ptr}, ptr %pattern_s12302
  %a.bounds.19 = extractvalue {ptr, ptr} %t18, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp sgt i32 %t16, %a1.last
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check102
Lorelse_check102:
  br i1 %t24, label %Lorelse_done101, label %Lorelse_right100
Lorelse_right100:
  %t25 = load i32, ptr %path_first_s12305, !range !7
  %t27 = load {ptr, ptr}, ptr %path_s12303
  %a.bounds.28 = extractvalue {ptr, ptr} %t27, 1
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %t31 = icmp sgt i32 %t25, %a1.last.30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Lorelse_merge103
Lorelse_merge103:
  br label %Lorelse_done101
Lorelse_done101:
  %t34 = phi i1 [ true, %Lorelse_check102 ], [ %t33, %Lorelse_merge103 ]
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L104, label %L105  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L104:
  ; [sparrow-http-route_patterns.adb:58:13]
  ; RETURN from Matches
  %t37 = load i32, ptr %pattern_first_s12304, !range !7
  %t39 = load {ptr, ptr}, ptr %pattern_s12302
  %a.bounds.40 = extractvalue {ptr, ptr} %t39, 1
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = icmp sgt i32 %t37, %a1.last.42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_check108
Landthen_check108:
  br i1 %t45, label %Landthen_right106, label %Landthen_done107
Landthen_right106:
  %t46 = load i32, ptr %path_first_s12305, !range !7
  %t48 = load {ptr, ptr}, ptr %path_s12303
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = icmp sgt i32 %t46, %a1.last.51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br label %Landthen_merge109
Landthen_merge109:
  br label %Landthen_done107
Landthen_done107:
  %t55 = phi i1 [ false, %Landthen_check108 ], [ %t54, %Landthen_merge109 ]
  %t56 = zext i1 %t55 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t56

  ; -- ELSIF #1
  ; [sparrow-http-route_patterns.adb:59:10]
L105:
  ; apply Path (symbol)
  %t57 = load {ptr, ptr}, ptr %path_s12303
  %a.data = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = load i32, ptr %path_first_s12305, !range !7
  %a.last = sext i32 %t64 to i64
  %t66 = sext i32 %a1.first.61 to i64
  %t67 = sext i32 %a1.last.63 to i64
  %index.offset = sub i64 %a.last, %t66  ; index - first
  %t69 = sub i64 %t67, %t66
  %t70 = add i64 %t69, 1
  %t71 = icmp slt i64 %t70, 1
  %index.room = select i1 %t71, i64 0, i64 %t70  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L110, label %L111, !prof !0
L110:
  br label %L112
L112:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t74)  ; index check failed
  unreachable
L111:
  %t75 = sext i32 %t64 to i64
  %t76 = sext i32 %a1.first.61 to i64
  %elt.offset = sub nsw i64 %t75, %t76  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t80 = add i8 0, 47
  %t81 = icmp ne i8 %a.elt, %t80
  %t82 = zext i1 %t81 to i8
  %t83 = icmp ne i8 %t82, 0
  br label %Lorelse_check115
Lorelse_check115:
  br i1 %t83, label %Lorelse_done114, label %Lorelse_right113
Lorelse_right113:
  ; apply Pattern (symbol)
  %t84 = load {ptr, ptr}, ptr %pattern_s12302
  %a.data.85 = extractvalue {ptr, ptr} %t84, 0
  %a.bounds.86 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = load i32, ptr %pattern_first_s12304, !range !7
  %a.last.92 = sext i32 %t91 to i64
  %t93 = sext i32 %a1.first.88 to i64
  %t94 = sext i32 %a1.last.90 to i64
  %index.offset.95 = sub i64 %a.last.92, %t93  ; index - first
  %t96 = sub i64 %t94, %t93
  %t97 = add i64 %t96, 1
  %t98 = icmp slt i64 %t97, 1
  %index.room.99 = select i1 %t98, i64 0, i64 %t97  ; the elements
  %index.outside.100 = icmp uge i64 %index.offset.95, %index.room.99
  br i1 %index.outside.100, label %L116, label %L117, !prof !0
L116:
  br label %L112  ; index check failed
L117:
  %t101 = sext i32 %t91 to i64
  %t102 = sext i32 %a1.first.88 to i64
  %elt.offset.103 = sub nsw i64 %t101, %t102  ; index - A'FIRST
  %a.elt.addr.104 = getelementptr inbounds i8, ptr %a.data.85, i64 %elt.offset.103  ; &A (I)
  %a.elt.105 = load i8, ptr %a.elt.addr.104  ; A (I)
  %t106 = add i8 0, 47
  %t107 = icmp ne i8 %a.elt.105, %t106
  %t108 = zext i1 %t107 to i8
  %t109 = icmp ne i8 %t108, 0
  br label %Lorelse_merge118
Lorelse_merge118:
  br label %Lorelse_done114
Lorelse_done114:
  %t110 = phi i1 [ true, %Lorelse_check115 ], [ %t109, %Lorelse_merge118 ]
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L119, label %L120  ; ELSIF cond
L119:
  ; [sparrow-http-route_patterns.adb:60:13]
  ; RETURN from Matches
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L120:
  br label %L99
  ; -- END IF
L99:
  ; [sparrow-http-route_patterns.adb:63:10]
  ; ASSIGN Pattern_Last :=
  ; apply Segment_End (function)
  %t114 = load {ptr, ptr}, ptr %pattern_s12302
  %t115 = load i32, ptr %pattern_first_s12304, !range !7
  %t116 = add i32 0, 1
  %t118 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t115, i32 %t116)
  %t119 = extractvalue {i32, i1} %t118, 0
  %t120 = extractvalue {i32, i1} %t118, 1
  br i1 %t120, label %L121, label %L122, !prof !0
L121:
  br label %L112  ; arithmetic overflow
L122:
  %t121 = call i32 @sparrow__http__route_patterns__segment_end_s2920819091({ptr, ptr} %t114, i32 %t119)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t121, ptr %pattern_last_s12306  ; assignment
  ; [sparrow-http-route_patterns.adb:64:10]
  ; ASSIGN Path_Last :=
  ; apply Segment_End (function)
  %t123 = load {ptr, ptr}, ptr %path_s12303
  %t124 = load i32, ptr %path_first_s12305, !range !7
  %t125 = add i32 0, 1
  %t127 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t124, i32 %t125)
  %t128 = extractvalue {i32, i1} %t127, 0
  %t129 = extractvalue {i32, i1} %t127, 1
  br i1 %t129, label %L123, label %L124, !prof !0
L123:
  br label %L112  ; arithmetic overflow
L124:
  %t130 = call i32 @sparrow__http__route_patterns__segment_end_s2920819091({ptr, ptr} %t123, i32 %t128)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t130, ptr %path_last_s12307  ; assignment
  ; [sparrow-http-route_patterns.adb:65:10]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i32, ptr %pattern_last_s12306, !range !8
  %t133 = load i32, ptr %pattern_first_s12304, !range !7
  %t134 = add i32 0, 1
  %t136 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t133, i32 %t134)
  %t137 = extractvalue {i32, i1} %t136, 0
  %t138 = extractvalue {i32, i1} %t136, 1
  br i1 %t138, label %L126, label %L127, !prof !0
L126:
  br label %L112  ; arithmetic overflow
L127:
  %t139 = icmp sge i32 %t132, %t137
  %t140 = zext i1 %t139 to i8
  %t141 = icmp ne i8 %t140, 0
  br label %Landthen_check130
Landthen_check130:
  br i1 %t141, label %Landthen_right128, label %Landthen_done129
Landthen_right128:
  ; apply Pattern (symbol)
  %t142 = load {ptr, ptr}, ptr %pattern_s12302
  %a.data.143 = extractvalue {ptr, ptr} %t142, 0
  %a.bounds.144 = extractvalue {ptr, ptr} %t142, 1
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 0
  %a1.first.146 = load i32, ptr %a1.first.addr.145
  %a1.last.addr.147 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.148 = load i32, ptr %a1.last.addr.147
  %t149 = load i32, ptr %pattern_first_s12304, !range !7
  %t150 = add i32 0, 1
  %t152 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t149, i32 %t150)
  %t153 = extractvalue {i32, i1} %t152, 0
  %t154 = extractvalue {i32, i1} %t152, 1
  br i1 %t154, label %L131, label %L132, !prof !0
L131:
  br label %L112  ; arithmetic overflow
L132:
  %a.last.155 = sext i32 %t153 to i64
  %t156 = sext i32 %a1.first.146 to i64
  %t157 = sext i32 %a1.last.148 to i64
  %index.offset.158 = sub i64 %a.last.155, %t156  ; index - first
  %t159 = sub i64 %t157, %t156
  %t160 = add i64 %t159, 1
  %t161 = icmp slt i64 %t160, 1
  %index.room.162 = select i1 %t161, i64 0, i64 %t160  ; the elements
  %index.outside.163 = icmp uge i64 %index.offset.158, %index.room.162
  br i1 %index.outside.163, label %L133, label %L134, !prof !0
L133:
  br label %L112  ; index check failed
L134:
  %t164 = sext i32 %t153 to i64
  %t165 = sext i32 %a1.first.146 to i64
  %elt.offset.166 = sub nsw i64 %t164, %t165  ; index - A'FIRST
  %a.elt.addr.167 = getelementptr inbounds i8, ptr %a.data.143, i64 %elt.offset.166  ; &A (I)
  %a.elt.168 = load i8, ptr %a.elt.addr.167  ; A (I)
  %t169 = add i8 0, 42
  %t170 = icmp eq i8 %a.elt.168, %t169
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br label %Landthen_merge135
Landthen_merge135:
  br label %Landthen_done129
Landthen_done129:
  %t173 = phi i1 [ false, %Landthen_check130 ], [ %t172, %Landthen_merge135 ]
  %t174 = zext i1 %t173 to i8
  %t175 = icmp ne i8 %t174, 0
  br i1 %t175, label %L136, label %L137  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L136:
  ; [sparrow-http-route_patterns.adb:66:13]
  ; RETURN from Matches
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1

  ; -- ELSIF #1
  ; [sparrow-http-route_patterns.adb:67:10]
L137:
  %t177 = load i32, ptr %pattern_last_s12306, !range !8
  %t178 = load i32, ptr %pattern_first_s12304, !range !7
  %t179 = add i32 0, 1
  %t181 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t178, i32 %t179)
  %t182 = extractvalue {i32, i1} %t181, 0
  %t183 = extractvalue {i32, i1} %t181, 1
  br i1 %t183, label %L138, label %L139, !prof !0
L138:
  br label %L112  ; arithmetic overflow
L139:
  %t184 = icmp sge i32 %t177, %t182
  %t185 = zext i1 %t184 to i8
  %t186 = icmp ne i8 %t185, 0
  br label %Landthen_check142
Landthen_check142:
  br i1 %t186, label %Landthen_right140, label %Landthen_done141
Landthen_right140:
  ; apply Pattern (symbol)
  %t187 = load {ptr, ptr}, ptr %pattern_s12302
  %a.data.188 = extractvalue {ptr, ptr} %t187, 0
  %a.bounds.189 = extractvalue {ptr, ptr} %t187, 1
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds.189, i32 0
  %a1.first.191 = load i32, ptr %a1.first.addr.190
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds.189, i32 1
  %a1.last.193 = load i32, ptr %a1.last.addr.192
  %t194 = load i32, ptr %pattern_first_s12304, !range !7
  %t195 = add i32 0, 1
  %t197 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t194, i32 %t195)
  %t198 = extractvalue {i32, i1} %t197, 0
  %t199 = extractvalue {i32, i1} %t197, 1
  br i1 %t199, label %L143, label %L144, !prof !0
L143:
  br label %L112  ; arithmetic overflow
L144:
  %a.last.200 = sext i32 %t198 to i64
  %t201 = sext i32 %a1.first.191 to i64
  %t202 = sext i32 %a1.last.193 to i64
  %index.offset.203 = sub i64 %a.last.200, %t201  ; index - first
  %t204 = sub i64 %t202, %t201
  %t205 = add i64 %t204, 1
  %t206 = icmp slt i64 %t205, 1
  %index.room.207 = select i1 %t206, i64 0, i64 %t205  ; the elements
  %index.outside.208 = icmp uge i64 %index.offset.203, %index.room.207
  br i1 %index.outside.208, label %L145, label %L146, !prof !0
L145:
  br label %L112  ; index check failed
L146:
  %t209 = sext i32 %t198 to i64
  %t210 = sext i32 %a1.first.191 to i64
  %elt.offset.211 = sub nsw i64 %t209, %t210  ; index - A'FIRST
  %a.elt.addr.212 = getelementptr inbounds i8, ptr %a.data.188, i64 %elt.offset.211  ; &A (I)
  %a.elt.213 = load i8, ptr %a.elt.addr.212  ; A (I)
  %t214 = add i8 0, 58
  %t215 = icmp eq i8 %a.elt.213, %t214
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br label %Landthen_merge147
Landthen_merge147:
  br label %Landthen_done141
Landthen_done141:
  %t218 = phi i1 [ false, %Landthen_check142 ], [ %t217, %Landthen_merge147 ]
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L148, label %L149  ; ELSIF cond
L148:
  ; [sparrow-http-route_patterns.adb:68:13]
  ; IF statement
  ; -- evaluate condition
  %t221 = load i32, ptr %path_last_s12307, !range !8
  %t222 = load i32, ptr %path_first_s12305, !range !7
  %t223 = add i32 0, 1
  %t225 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t222, i32 %t223)
  %t226 = extractvalue {i32, i1} %t225, 0
  %t227 = extractvalue {i32, i1} %t225, 1
  br i1 %t227, label %L151, label %L152, !prof !0
L151:
  br label %L112  ; arithmetic overflow
L152:
  %t228 = icmp slt i32 %t221, %t226
  %t229 = zext i1 %t228 to i8
  %t230 = icmp ne i8 %t229, 0
  br i1 %t230, label %L153, label %L154  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L153:
  ; [sparrow-http-route_patterns.adb:69:16]
  ; RETURN from Matches
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L154:
  br label %L150
  ; -- END IF
L150:
  br label %L125

  ; -- ELSIF #2
  ; [sparrow-http-route_patterns.adb:71:10]
L149:
  ; apply Pattern (symbol)
  %t232 = load {ptr, ptr}, ptr %pattern_s12302
  %a.data.233 = extractvalue {ptr, ptr} %t232, 0
  %a.bounds.234 = extractvalue {ptr, ptr} %t232, 1
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %t239 = load i32, ptr %pattern_first_s12304, !range !7
  %t240 = add i32 0, 1
  %t242 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t239, i32 %t240)
  %t243 = extractvalue {i32, i1} %t242, 0
  %t244 = extractvalue {i32, i1} %t242, 1
  br i1 %t244, label %L155, label %L156, !prof !0
L155:
  br label %L112  ; arithmetic overflow
L156:
  %t245 = load i32, ptr %pattern_last_s12306, !range !8
  %t246 = icmp slt i32 %t243, %a1.first.236
  %t247 = icmp sgt i32 %t243, %a1.last.238
  %t248 = or i1 %t246, %t247
  %t249 = icmp slt i32 %t245, %a1.first.236
  %t250 = or i1 %t248, %t249
  %t251 = icmp sgt i32 %t245, %a1.last.238
  %t252 = or i1 %t250, %t251
  %t253 = icmp sle i32 %t243, %t245
  %t254 = and i1 %t252, %t253
  br i1 %t254, label %L157, label %L158, !prof !0
L157:
  br label %L112  ; slice bound outside array
L158:
  %t255 = sub i32 %t243, %a1.first.236
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.233, i32 %t255  ; &A (slice'FIRST)
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t243, ptr %a1.first.addr.258
  %a1.last.addr.259 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t245, ptr %a1.last.addr.259
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  ; apply Path (symbol)
  %t262 = load {ptr, ptr}, ptr %path_s12303
  %a.data.263 = extractvalue {ptr, ptr} %t262, 0
  %a.bounds.264 = extractvalue {ptr, ptr} %t262, 1
  %a1.first.addr.265 = getelementptr inbounds i32, ptr %a.bounds.264, i32 0
  %a1.first.266 = load i32, ptr %a1.first.addr.265
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.264, i32 1
  %a1.last.268 = load i32, ptr %a1.last.addr.267
  %t269 = load i32, ptr %path_first_s12305, !range !7
  %t270 = add i32 0, 1
  %t272 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t269, i32 %t270)
  %t273 = extractvalue {i32, i1} %t272, 0
  %t274 = extractvalue {i32, i1} %t272, 1
  br i1 %t274, label %L159, label %L160, !prof !0
L159:
  br label %L112  ; arithmetic overflow
L160:
  %t275 = load i32, ptr %path_last_s12307, !range !8
  %t276 = icmp slt i32 %t273, %a1.first.266
  %t277 = icmp sgt i32 %t273, %a1.last.268
  %t278 = or i1 %t276, %t277
  %t279 = icmp slt i32 %t275, %a1.first.266
  %t280 = or i1 %t278, %t279
  %t281 = icmp sgt i32 %t275, %a1.last.268
  %t282 = or i1 %t280, %t281
  %t283 = icmp sle i32 %t273, %t275
  %t284 = and i1 %t282, %t283
  br i1 %t284, label %L161, label %L162, !prof !0
L161:
  br label %L112  ; slice bound outside array
L162:
  %t285 = sub i32 %t273, %a1.first.266
  %slice.data.286 = getelementptr inbounds [1 x i8], ptr %a.data.263, i32 %t285  ; &A (slice'FIRST)
  %a1.first.addr.288 = getelementptr inbounds i32, ptr %a.bounds.slot.287, i32 0
  store i32 %t273, ptr %a1.first.addr.288
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %a.bounds.slot.287, i32 1
  store i32 %t275, ptr %a1.last.addr.289
  %fat.data.290 = insertvalue {ptr, ptr} undef, ptr %slice.data.286, 0
  %fat.291 = insertvalue {ptr, ptr} %fat.data.290, ptr %a.bounds.slot.287, 1
  %a.bounds.292 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.293 = getelementptr inbounds i32, ptr %a.bounds.292, i32 0
  %a1.first.294 = load i32, ptr %a1.first.addr.293
  %a1.last.addr.295 = getelementptr inbounds i32, ptr %a.bounds.292, i32 1
  %a1.last.296 = load i32, ptr %a1.last.addr.295
  %t297 = sext i32 %a1.first.294 to i64
  %t298 = sext i32 %a1.last.296 to i64
  %t299 = sub i64 %t298, %t297
  %t300 = add i64 %t299, 1
  %t301 = icmp sgt i64 %t297, %t298
  %t302 = select i1 %t301, i64 0, i64 %t300
  %a.bounds.303 = extractvalue {ptr, ptr} %fat.291, 1
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.303, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.303, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %t308 = sext i32 %a1.first.305 to i64
  %t309 = sext i32 %a1.last.307 to i64
  %t310 = sub i64 %t309, %t308
  %t311 = add i64 %t310, 1
  %t312 = icmp sgt i64 %t308, %t309
  %t313 = select i1 %t312, i64 0, i64 %t311
  %t314 = icmp eq i64 %t302, %t313
  %a.data.315 = extractvalue {ptr, ptr} %fat, 0
  %a.data.316 = extractvalue {ptr, ptr} %fat.291, 0
  %t317 = icmp eq i64 %t302, 0
  %t318 = icmp eq i64 %t313, 0
  %t319 = and i1 %t317, %t318
  store i1 %t314, ptr %t320
  br i1 %t314, label %L163, label %L164
L163:
  %t321 = call i32 @memcmp (ptr %a.data.315, ptr %a.data.316, i64 %t302)
  %t322 = icmp eq i32 %t321, 0
  store i1 %t322, ptr %t320
  br label %L164
L164:
  %t323 = load i1, ptr %t320
  %t324 = or i1 %t319, %t323
  %t325 = xor i1 %t324, 1
  %t326 = zext i1 %t325 to i8
  %t327 = icmp ne i8 %t326, 0
  br i1 %t327, label %L165, label %L166  ; ELSIF cond
L165:
  ; [sparrow-http-route_patterns.adb:72:13]
  ; RETURN from Matches
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L166:
  br label %L125
  ; -- END IF
L125:
  ; [sparrow-http-route_patterns.adb:74:10]
  ; ASSIGN Pattern_First :=
  %t329 = load i32, ptr %pattern_last_s12306, !range !8
  %t330 = add i32 0, 1
  %t332 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t329, i32 %t330)
  %t333 = extractvalue {i32, i1} %t332, 0
  %t334 = extractvalue {i32, i1} %t332, 1
  br i1 %t334, label %L167, label %L168, !prof !0
L167:
  br label %L112  ; arithmetic overflow
L168:
  %t338 = icmp sge i32 %t333, 1
  %t339 = icmp sle i32 %t333, 2147483647
  %t340 = and i1 %t338, %t339
  br i1 %t340, label %L170, label %L169, !prof !1
L169:
  br label %L112  ; bound check
L170:
  store i32 %t333, ptr %pattern_first_s12304  ; assignment
  ; [sparrow-http-route_patterns.adb:75:10]
  ; ASSIGN Path_First :=
  %t341 = load i32, ptr %path_last_s12307, !range !8
  %t342 = add i32 0, 1
  %t344 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t341, i32 %t342)
  %t345 = extractvalue {i32, i1} %t344, 0
  %t346 = extractvalue {i32, i1} %t344, 1
  br i1 %t346, label %L171, label %L172, !prof !0
L171:
  br label %L112  ; arithmetic overflow
L172:
  %t350 = icmp sge i32 %t345, 1
  %t351 = icmp sle i32 %t345, 2147483647
  %t352 = and i1 %t350, %t351
  br i1 %t352, label %L174, label %L173, !prof !1
L173:
  br label %L112  ; bound check
L174:
  store i32 %t345, ptr %path_first_s12305  ; assignment
  ; -- back to loop header
  br label %L96
  ; -- END LOOP (L98)
L98:
  br label %L175
L175:
  %t353 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t353)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Find_Captures
  ; [sparrow-http-route_patterns.adb:79:4]
; ============================================================
define void @sparrow__http__route_patterns__find_captures_s3453090291({ptr, ptr} %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(128) %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3) {
entry:
  %pattern_s12308 = alloca {ptr, ptr}
  %path_s12309 = alloca {ptr, ptr}
  %pattern_first_s12312 = alloca i32
  %path_first_s12313 = alloca i32
  %pattern_last_s12314 = alloca i32
  %path_last_s12315 = alloca i32
  %t15 = alloca [128 x i8]  ; array aggregate (composite elems)
  %t16 = alloca [16 x i8]  ; record aggregate
  %t22 = alloca [16 x i8]  ; record aggregate
  %t28 = alloca [16 x i8]  ; record aggregate
  %t34 = alloca [16 x i8]  ; record aggregate
  %t40 = alloca [16 x i8]  ; record aggregate
  %t46 = alloca [16 x i8]  ; record aggregate
  %t52 = alloca [16 x i8]  ; record aggregate
  %t58 = alloca [16 x i8]  ; record aggregate
  %t162 = alloca i1  ; membership choices
  %t243 = alloca [16 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %pattern_s12308
  store {ptr, ptr} %p1, ptr %path_s12309
  %captures_s12310 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %count_s12311 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-route_patterns.adb:80:7]
  ; VAR Pattern_First : i32
  %t6 = load {ptr, ptr}, ptr %pattern_s12308
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %pattern_first_s12312
  ; [sparrow-http-route_patterns.adb:81:7]
  ; VAR Path_First : i32
  %t11 = load {ptr, ptr}, ptr %path_s12309
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.13 = getelementptr inbounds i32, ptr %a.bounds.12, i32 0
  %a1.first.14 = load i32, ptr %a1.first.addr.13
  store i32 %a1.first.14, ptr %path_first_s12313
  ; [sparrow-http-route_patterns.adb:82:7]
  ; VAR Pattern_Last : i32
  ; [sparrow-http-route_patterns.adb:83:7]
  ; VAR Path_Last : i32
  ; [sparrow-http-route_patterns.adb:85:7]
  ; ASSIGN Captures :=
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t17, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t19 = getelementptr i8, ptr %t16, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t19, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t21 = getelementptr i8, ptr %t15, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t21, ptr %t16, i64 16, i1 false)
  %t23 = getelementptr i8, ptr %t22, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t25 = getelementptr i8, ptr %t22, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t25, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t27 = getelementptr i8, ptr %t15, i64 16
  call void @llvm.memcpy.p0.p0.i64(ptr %t27, ptr %t22, i64 16, i1 false)
  %t29 = getelementptr i8, ptr %t28, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t31 = getelementptr i8, ptr %t28, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t31, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t33 = getelementptr i8, ptr %t15, i64 32
  call void @llvm.memcpy.p0.p0.i64(ptr %t33, ptr %t28, i64 16, i1 false)
  %t35 = getelementptr i8, ptr %t34, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t35, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t37 = getelementptr i8, ptr %t34, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t37, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t39 = getelementptr i8, ptr %t15, i64 48
  call void @llvm.memcpy.p0.p0.i64(ptr %t39, ptr %t34, i64 16, i1 false)
  %t41 = getelementptr i8, ptr %t40, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t41, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t43 = getelementptr i8, ptr %t40, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t43, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t45 = getelementptr i8, ptr %t15, i64 64
  call void @llvm.memcpy.p0.p0.i64(ptr %t45, ptr %t40, i64 16, i1 false)
  %t47 = getelementptr i8, ptr %t46, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t47, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t49 = getelementptr i8, ptr %t46, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t49, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t51 = getelementptr i8, ptr %t15, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %t46, i64 16, i1 false)
  %t53 = getelementptr i8, ptr %t52, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t53, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t55 = getelementptr i8, ptr %t52, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t57 = getelementptr i8, ptr %t15, i64 96
  call void @llvm.memcpy.p0.p0.i64(ptr %t57, ptr %t52, i64 16, i1 false)
  %t59 = getelementptr i8, ptr %t58, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t59, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t61 = getelementptr i8, ptr %t58, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t61, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t63 = getelementptr i8, ptr %t15, i64 112
  call void @llvm.memcpy.p0.p0.i64(ptr %t63, ptr %t58, i64 16, i1 false)
  %t66 = sext i32 1 to i64
  %t67 = sext i32 8 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t74 = sext i32 1 to i64
  %t75 = sext i32 8 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = icmp ne i64 %t79, %t71
  br i1 %t80, label %L178, label %L179, !prof !0
L178:
  br label %L180
L180:
  %t81 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t81)  ; length check failed
  unreachable
L179:
  call void @llvm.memmove.p0.p0.i64(ptr %captures_s12310, ptr %t15, i64 128, i1 false)  ; array assignment
  ; [sparrow-http-route_patterns.adb:86:7]
  ; ASSIGN Count :=
  %t83 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t83, ptr %count_s12311  ; assignment
  ; [sparrow-http-route_patterns.adb:87:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L181
  ; -- loop header (L181)
L181:
  ; -- WHILE condition
  %t86 = load i32, ptr %pattern_first_s12312, !range !7
  %t88 = load {ptr, ptr}, ptr %pattern_s12308
  %a.bounds.89 = extractvalue {ptr, ptr} %t88, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t92 = icmp sle i32 %t86, %a1.last
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br label %Landthen_check186
Landthen_check186:
  br i1 %t94, label %Landthen_right184, label %Landthen_done185
Landthen_right184:
  %t95 = load i32, ptr %path_first_s12313, !range !7
  %t97 = load {ptr, ptr}, ptr %path_s12309
  %a.bounds.98 = extractvalue {ptr, ptr} %t97, 1
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %t101 = icmp sle i32 %t95, %a1.last.100
  %t102 = zext i1 %t101 to i8
  %t103 = icmp ne i8 %t102, 0
  br label %Landthen_merge187
Landthen_merge187:
  br label %Landthen_done185
Landthen_done185:
  %t104 = phi i1 [ false, %Landthen_check186 ], [ %t103, %Landthen_merge187 ]
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br i1 %t106, label %L182, label %L183  ; WHILE cond -> body/exit
  ; -- loop body (L182)
L182:
  ; [sparrow-http-route_patterns.adb:88:10]
  ; ASSIGN Pattern_Last :=
  ; apply Segment_End (function)
  %t107 = load {ptr, ptr}, ptr %pattern_s12308
  %t108 = load i32, ptr %pattern_first_s12312, !range !7
  %t109 = add i32 0, 1
  %t111 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t108, i32 %t109)
  %t112 = extractvalue {i32, i1} %t111, 0
  %t113 = extractvalue {i32, i1} %t111, 1
  br i1 %t113, label %L188, label %L189, !prof !0
L188:
  br label %L180  ; arithmetic overflow
L189:
  %t114 = call i32 @sparrow__http__route_patterns__segment_end_s2920819091({ptr, ptr} %t107, i32 %t112)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t114, ptr %pattern_last_s12314  ; assignment
  ; [sparrow-http-route_patterns.adb:89:10]
  ; ASSIGN Path_Last :=
  ; apply Segment_End (function)
  %t116 = load {ptr, ptr}, ptr %path_s12309
  %t117 = load i32, ptr %path_first_s12313, !range !7
  %t118 = add i32 0, 1
  %t120 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t117, i32 %t118)
  %t121 = extractvalue {i32, i1} %t120, 0
  %t122 = extractvalue {i32, i1} %t120, 1
  br i1 %t122, label %L190, label %L191, !prof !0
L190:
  br label %L180  ; arithmetic overflow
L191:
  %t123 = call i32 @sparrow__http__route_patterns__segment_end_s2920819091({ptr, ptr} %t116, i32 %t121)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t123, ptr %path_last_s12315  ; assignment
  ; [sparrow-http-route_patterns.adb:90:10]
  ; IF statement
  ; -- evaluate condition
  %t125 = load i32, ptr %pattern_last_s12314, !range !8
  %t126 = load i32, ptr %pattern_first_s12312, !range !7
  %t127 = add i32 0, 1
  %t129 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L193, label %L194, !prof !0
L193:
  br label %L180  ; arithmetic overflow
L194:
  %t132 = icmp sge i32 %t125, %t130
  %t133 = zext i1 %t132 to i8
  %t134 = icmp ne i8 %t133, 0
  br label %Landthen_check197
Landthen_check197:
  br i1 %t134, label %Landthen_right195, label %Landthen_done196
Landthen_right195:
  ; apply Pattern (symbol)
  %t135 = load {ptr, ptr}, ptr %pattern_s12308
  %a.data = extractvalue {ptr, ptr} %t135, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %t142 = load i32, ptr %pattern_first_s12312, !range !7
  %t143 = add i32 0, 1
  %t145 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t142, i32 %t143)
  %t146 = extractvalue {i32, i1} %t145, 0
  %t147 = extractvalue {i32, i1} %t145, 1
  br i1 %t147, label %L198, label %L199, !prof !0
L198:
  br label %L180  ; arithmetic overflow
L199:
  %a.last = sext i32 %t146 to i64
  %t149 = sext i32 %a1.first.139 to i64
  %t150 = sext i32 %a1.last.141 to i64
  %index.offset = sub i64 %a.last, %t149  ; index - first
  %t152 = sub i64 %t150, %t149
  %t153 = add i64 %t152, 1
  %t154 = icmp slt i64 %t153, 1
  %index.room = select i1 %t154, i64 0, i64 %t153  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L200, label %L201, !prof !0
L200:
  br label %L180  ; index check failed
L201:
  %t157 = sext i32 %t146 to i64
  %t158 = sext i32 %a1.first.139 to i64
  %elt.offset = sub nsw i64 %t157, %t158  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t162
  %t163 = add i8 0, 58
  %t164 = icmp eq i8 %a.elt, %t163
  %t165 = xor i1 %t164, 1
  %t166 = load i1, ptr %t162
  %t167 = and i1 %t166, %t165
  store i1 %t167, ptr %t162
  %t168 = load i1, ptr %t162
  br i1 %t168, label %L203, label %L202  ; try the next choice while none has matched
L203:
  %t169 = add i8 0, 42
  %t170 = icmp eq i8 %a.elt, %t169
  %t171 = xor i1 %t170, 1
  %t172 = load i1, ptr %t162
  %t173 = and i1 %t172, %t171
  store i1 %t173, ptr %t162
  br label %L202
L202:
  %t174 = load i1, ptr %t162
  %t175 = xor i1 %t174, 1
  %t176 = zext i1 %t175 to i8
  %t177 = icmp ne i8 %t176, 0
  br label %Landthen_merge204
Landthen_merge204:
  br label %Landthen_done196
Landthen_done196:
  %t178 = phi i1 [ false, %Landthen_check197 ], [ %t177, %Landthen_merge204 ]
  %t179 = zext i1 %t178 to i8
  %t180 = icmp ne i8 %t179, 0
  br i1 %t180, label %L205, label %L206  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L205:
  ; [sparrow-http-route_patterns.adb:91:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Pattern (symbol)
  %t181 = load {ptr, ptr}, ptr %pattern_s12308
  %a.data.182 = extractvalue {ptr, ptr} %t181, 0
  %a.bounds.183 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t188 = load i32, ptr %pattern_first_s12312, !range !7
  %t189 = add i32 0, 1
  %t191 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t188, i32 %t189)
  %t192 = extractvalue {i32, i1} %t191, 0
  %t193 = extractvalue {i32, i1} %t191, 1
  br i1 %t193, label %L208, label %L209, !prof !0
L208:
  br label %L180  ; arithmetic overflow
L209:
  %a.last.194 = sext i32 %t192 to i64
  %t195 = sext i32 %a1.first.185 to i64
  %t196 = sext i32 %a1.last.187 to i64
  %index.offset.197 = sub i64 %a.last.194, %t195  ; index - first
  %t198 = sub i64 %t196, %t195
  %t199 = add i64 %t198, 1
  %t200 = icmp slt i64 %t199, 1
  %index.room.201 = select i1 %t200, i64 0, i64 %t199  ; the elements
  %index.outside.202 = icmp uge i64 %index.offset.197, %index.room.201
  br i1 %index.outside.202, label %L210, label %L211, !prof !0
L210:
  br label %L180  ; index check failed
L211:
  %t203 = sext i32 %t192 to i64
  %t204 = sext i32 %a1.first.185 to i64
  %elt.offset.205 = sub nsw i64 %t203, %t204  ; index - A'FIRST
  %a.elt.addr.206 = getelementptr inbounds i8, ptr %a.data.182, i64 %elt.offset.205  ; &A (I)
  %a.elt.207 = load i8, ptr %a.elt.addr.206  ; A (I)
  %t208 = add i8 0, 42
  %t209 = icmp eq i8 %a.elt.207, %t208
  %t210 = zext i1 %t209 to i8
  %t211 = icmp ne i8 %t210, 0
  br i1 %t211, label %L212, label %L213  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L212:
  ; [sparrow-http-route_patterns.adb:92:16]
  ; ASSIGN Path_Last :=
  %t213 = load {ptr, ptr}, ptr %path_s12309
  %a.bounds.214 = extractvalue {ptr, ptr} %t213, 1
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.214, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  store i32 %a1.last.216, ptr %path_last_s12315  ; assignment
  br label %L207
L213:
  br label %L207
  ; -- END IF
L207:
  ; [sparrow-http-route_patterns.adb:94:13]
  ; IF statement
  ; -- evaluate condition
  %t218 = load i32, ptr %count_s12311, !range !8
  %t220 = icmp slt i32 %t218, 8
  %t221 = zext i1 %t220 to i8
  %t222 = icmp ne i8 %t221, 0
  br i1 %t222, label %L215, label %L216  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L215:
  ; [sparrow-http-route_patterns.adb:95:16]
  ; ASSIGN Count :=
  %t223 = load i32, ptr %count_s12311, !range !8
  %t224 = add i32 0, 1
  %t226 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t223, i32 %t224)
  %t227 = extractvalue {i32, i1} %t226, 0
  %t228 = extractvalue {i32, i1} %t226, 1
  br i1 %t228, label %L217, label %L218, !prof !0
L217:
  br label %L180  ; arithmetic overflow
L218:
  %t232 = icmp sge i32 %t227, 0
  %t233 = icmp sle i32 %t227, 2147483647
  %t234 = and i1 %t232, %t233
  br i1 %t234, label %L220, label %L219, !prof !1
L219:
  br label %L180  ; bound check
L220:
  store i32 %t227, ptr %count_s12311  ; assignment
  ; [sparrow-http-route_patterns.adb:96:16]
  ; ASSIGN indexed/slice :=
  %t236 = load i32, ptr %count_s12311, !range !8
  %index.below.first = icmp slt i32 %t236, 1
  %index.above.last = icmp sgt i32 %t236, 8
  %t239 = or i1 %index.below.first, %index.above.last
  br i1 %t239, label %L221, label %L222, !prof !0
L221:
  br label %L180  ; index check failed
L222:
  %t240 = zext i32 %t236 to i64
  %elt.offset.241 = sub nsw i64 %t240, 1  ; index - A'FIRST
  %a.elt.addr.242 = getelementptr inbounds [16 x i8], ptr %captures_s12310, i64 %elt.offset.241  ; &A (I) (composite component)
  %t244 = getelementptr i8, ptr %t243, i64 0  ; field
  %t245 = getelementptr i8, ptr %t244, i64 0  ; field
  %t246 = load i32, ptr %pattern_first_s12312, !range !7
  %t247 = add i32 0, 2
  %t249 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t246, i32 %t247)
  %t250 = extractvalue {i32, i1} %t249, 0
  %t251 = extractvalue {i32, i1} %t249, 1
  br i1 %t251, label %L223, label %L224, !prof !0
L223:
  br label %L180  ; arithmetic overflow
L224:
  store i32 %t250, ptr %t245
  %t252 = getelementptr i8, ptr %t244, i64 4  ; field
  %t253 = load i32, ptr %pattern_last_s12314, !range !8
  store i32 %t253, ptr %t252
  %t254 = getelementptr i8, ptr %t243, i64 8  ; field
  %t255 = getelementptr i8, ptr %t254, i64 0  ; field
  %t256 = load i32, ptr %path_first_s12313, !range !7
  %t257 = add i32 0, 1
  %t259 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t256, i32 %t257)
  %t260 = extractvalue {i32, i1} %t259, 0
  %t261 = extractvalue {i32, i1} %t259, 1
  br i1 %t261, label %L225, label %L226, !prof !0
L225:
  br label %L180  ; arithmetic overflow
L226:
  store i32 %t260, ptr %t255
  %t262 = getelementptr i8, ptr %t254, i64 4  ; field
  %t263 = load i32, ptr %path_last_s12315, !range !8
  store i32 %t263, ptr %t262
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.242, ptr %t243, i64 16, i1 false)
  br label %L214
L216:
  br label %L214
  ; -- END IF
L214:
  br label %L192
L206:
  br label %L192
  ; -- END IF
L192:
  ; [sparrow-http-route_patterns.adb:100:10]
  ; ASSIGN Pattern_First :=
  %t265 = load i32, ptr %pattern_last_s12314, !range !8
  %t266 = add i32 0, 1
  %t268 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t265, i32 %t266)
  %t269 = extractvalue {i32, i1} %t268, 0
  %t270 = extractvalue {i32, i1} %t268, 1
  br i1 %t270, label %L227, label %L228, !prof !0
L227:
  br label %L180  ; arithmetic overflow
L228:
  %t274 = icmp sge i32 %t269, 1
  %t275 = icmp sle i32 %t269, 2147483647
  %t276 = and i1 %t274, %t275
  br i1 %t276, label %L230, label %L229, !prof !1
L229:
  br label %L180  ; bound check
L230:
  store i32 %t269, ptr %pattern_first_s12312  ; assignment
  ; [sparrow-http-route_patterns.adb:101:10]
  ; ASSIGN Path_First :=
  %t277 = load i32, ptr %path_last_s12315, !range !8
  %t278 = add i32 0, 1
  %t280 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t277, i32 %t278)
  %t281 = extractvalue {i32, i1} %t280, 0
  %t282 = extractvalue {i32, i1} %t280, 1
  br i1 %t282, label %L231, label %L232, !prof !0
L231:
  br label %L180  ; arithmetic overflow
L232:
  %t286 = icmp sge i32 %t281, 1
  %t287 = icmp sle i32 %t281, 2147483647
  %t288 = and i1 %t286, %t287
  br i1 %t288, label %L234, label %L233, !prof !1
L233:
  br label %L180  ; bound check
L234:
  store i32 %t281, ptr %path_first_s12313  ; assignment
  ; -- back to loop header
  br label %L181
  ; -- END LOOP (L183)
L183:
  ret void
}


; Package body elaboration
define void @sparrow__http__route_patterns___elab() nounwind uwtable {
entry:
  ; elaborate Max_Index
  %t5 = add i32 0, 2147483647  ; Last'LAST
  %t6 = add i32 0, 2
  %t8 = sub nsw i32 %t5, %t6  ; wrapping here is erroneous or impossible
  store i32 %t8, ptr @sparrow__http__route_patterns__max_index
  store i1 true, ptr @sparrow__http__route_patterns__check_s3638679388.elab  ; Check body elaborated
  store i1 true, ptr @sparrow__http__route_patterns__matches_s3429916118.elab  ; Matches body elaborated
  store i1 true, ptr @sparrow__http__route_patterns__find_captures_s3453090291.elab  ; Find_Captures body elaborated
  store i1 true, ptr @sparrow__http__route_patterns.elab  ; Route_Patterns body elaborated
  ret void
}


; String constants
@sparrow__http__route_patterns.elab = linkonce_odr global i1 false
@sparrow__http__route_patterns__check_s3638679388.elab = linkonce_odr global i1 false
@sparrow__http__route_patterns__matches_s3429916118.elab = linkonce_odr global i1 false
@sparrow__http__route_patterns__find_captures_s3453090291.elab = linkonce_odr global i1 false
@sparrow__http__route_patterns__segment_end_s2920819091.elab = linkonce_odr global i1 false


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
  br i1 %stack.fits, label %L630, label %L629, !prof !1  ; stack extent probe
L629:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L630
L630:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L632, label %L631, !prof !1
L631:
  br label %L633
L633:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L632:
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
@sparrow__encoding__empty = external global [8 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
