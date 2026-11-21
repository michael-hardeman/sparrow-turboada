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
declare void @free (ptr)
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @syscall (i64, ...)
declare i64 @sysconf (i32)
declare i32 @getrlimit (i32, ptr)
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_join (ptr, ptr)
declare i32 @pthread_mutex_lock (ptr)
declare i32 @pthread_mutex_trylock (ptr)
declare i32 @pthread_mutex_unlock (ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
; ---- integer'VALUE: based literals, underlines, exponent ----
define linkonce_odr i64 @__ada_integer_value({ptr, ptr} %str) uwtable {
entry:
  %buf = extractvalue {ptr, ptr} %str, 0
  %str_bptr = extractvalue {ptr, ptr} %str, 1
  %low_bt_gep = getelementptr { i32, i32 }, ptr %str_bptr, i32 0, i32 0
  %low_bt = load i32, ptr %low_bt_gep
  %high_bt_gep = getelementptr { i32, i32 }, ptr %str_bptr, i32 0, i32 1
  %high_bt = load i32, ptr %high_bt_gep
  %span_bt = sub i32 %high_bt, %low_bt
  %length_bt = add i32 %span_bt, 1
  %lead = call i32 @__ada_count_leading_spaces(ptr %buf, i32 %length_bt)
  %trail = call i32 @__ada_count_trailing_spaces(ptr %buf, i32 %length_bt)
  %end = sub i32 %length_bt, %trail
  %blank = icmp sge i32 %lead, %end
  br i1 %blank, label %bad, label %trimmed
trimmed:
  %sign_at = getelementptr inbounds i8, ptr %buf, i32 %lead
  %sign_c = load i8, ptr %sign_at
  %is_neg = icmp eq i8 %sign_c, 45
  %is_pos = icmp eq i8 %sign_c, 43
  %signed_lit = or i1 %is_neg, %is_pos
  %after_sign = add nsw i32 %lead, 1
  %first = select i1 %signed_lit, i32 %after_sign, i32 %lead
  br label %d1loop
d1loop:
  %d1_i = phi i32 [ %first, %trimmed ], [ %d1_step_i, %d1_step ]
  %d1_val = phi i128 [ 0, %trimmed ], [ %d1_step_val, %d1_step ]
  %d1_dig = phi i1 [ false, %trimmed ], [ true, %d1_step ]
  %d1_u = phi i1 [ false, %trimmed ], [ %d1_step_u, %d1_step ]
  %d1_done = icmp sge i32 %d1_i, %end
  br i1 %d1_done, label %d1_end, label %d1_body
d1_body:
  %d1_at = getelementptr inbounds i8, ptr %buf, i32 %d1_i
  %d1_c = load i8, ptr %d1_at
  %d1_decimal = sub i8 %d1_c, 48
  %d1_is_decimal = icmp ult i8 %d1_decimal, 10
  br i1 %d1_is_decimal, label %d1_take, label %d1_exit0
d1_exit0:
  %d1_at0 = icmp eq i8 %d1_c, 35
  %d1_or0 = icmp eq i8 %d1_c, 58
  %d1_reached0 = or i1 %d1_at0, %d1_or0
  br i1 %d1_reached0, label %d1_based, label %d1_exit1
d1_exit1:
  %d1_at1 = icmp eq i8 %d1_c, 69
  %d1_or1 = icmp eq i8 %d1_c, 101
  %d1_reached1 = or i1 %d1_at1, %d1_or1
  br i1 %d1_reached1, label %d1_exponent, label %d1_exit2
d1_exit2:
  %d1_is_under = icmp eq i8 %d1_c, 95
  %d1_after_dig = and i1 %d1_is_under, %d1_dig
  %d1_not_under = xor i1 %d1_u, true
  %d1_under_ok = and i1 %d1_after_dig, %d1_not_under
  br i1 %d1_under_ok, label %d1_step, label %bad
d1_take:
  %d1_wide = zext i8 %d1_decimal to i128
  %d1_scaled_mul = mul i128 %d1_val, 10
  %d1_scaled_sum = add i128 %d1_scaled_mul, %d1_wide
  %d1_scaled_over = icmp ugt i128 %d1_scaled_sum, 18446744073709551615
  %d1_scaled = select i1 %d1_scaled_over, i128 18446744073709551616, i128 %d1_scaled_sum
  br label %d1_step
d1_step:
  %d1_step_val = phi i128 [ %d1_scaled, %d1_take ], [ %d1_val, %d1_exit2 ]
  %d1_step_u = phi i1 [ false, %d1_take ], [ true, %d1_exit2 ]
  %d1_step_i = add nsw i32 %d1_i, 1
  br label %d1loop
d1_end:
  %d1_no_trail = xor i1 %d1_u, true
  %d1_literal = and i1 %d1_dig, %d1_no_trail
  br i1 %d1_literal, label %d1_return, label %bad
d1_return:
  %limit_d1 = select i1 %is_neg, i128 9223372036854775808, i128 9223372036854775807
  %unrep_d1 = icmp ugt i128 %d1_val, %limit_d1
  br i1 %unrep_d1, label %bad, label %fits_d1
fits_d1:
  %neg_d1 = sub i128 0, %d1_val
  %sgn_d1 = select i1 %is_neg, i128 %neg_d1, i128 %d1_val
  %ret_d1 = trunc i128 %sgn_d1 to i64
  ret i64 %ret_d1
d1_based:
  %base_no_trail = xor i1 %d1_u, true
  %base_literal = and i1 %d1_dig, %base_no_trail
  br i1 %base_literal, label %base_range, label %bad
base_range:
  %base_low = icmp slt i128 %d1_val, 2
  %base_high = icmp sgt i128 %d1_val, 16
  %base_bad = or i1 %base_low, %base_high
  br i1 %base_bad, label %bad, label %based
based:
  %b_first = add nsw i32 %d1_i, 1
  br label %bloop
bloop:
  %b_i = phi i32 [ %b_first, %based ], [ %b_step_i, %b_step ]
  %b_val = phi i128 [ 0, %based ], [ %b_step_val, %b_step ]
  %b_dig = phi i1 [ false, %based ], [ true, %b_step ]
  %b_u = phi i1 [ false, %based ], [ %b_step_u, %b_step ]
  %b_done = icmp sge i32 %b_i, %end
  br i1 %b_done, label %bad, label %b_body
b_body:
  %b_at = getelementptr inbounds i8, ptr %buf, i32 %b_i
  %b_c = load i8, ptr %b_at
  %b_decimal = sub i8 %b_c, 48
  %b_is_decimal = icmp ult i8 %b_decimal, 10
  %b_upper = sub i8 %b_c, 55
  %b_from_upper = sub i8 %b_c, 65
  %b_is_upper = icmp ult i8 %b_from_upper, 6
  %b_lower = sub i8 %b_c, 87
  %b_from_lower = sub i8 %b_c, 97
  %b_is_lower = icmp ult i8 %b_from_lower, 6
  %b_letter = select i1 %b_is_upper, i8 %b_upper, i8 %b_lower
  %b_is_letter = or i1 %b_is_upper, %b_is_lower
  %b_digit = select i1 %b_is_decimal, i8 %b_decimal, i8 %b_letter
  %b_is_digit = or i1 %b_is_decimal, %b_is_letter
  br i1 %b_is_digit, label %b_take, label %b_exit0
b_exit0:
  %b_at0 = icmp eq i8 %b_c, %d1_c
  br i1 %b_at0, label %b_close, label %b_exit1
b_exit1:
  %b_is_under = icmp eq i8 %b_c, 95
  %b_after_dig = and i1 %b_is_under, %b_dig
  %b_not_under = xor i1 %b_u, true
  %b_under_ok = and i1 %b_after_dig, %b_not_under
  br i1 %b_under_ok, label %b_step, label %bad
b_take:
  %b_wide = zext i8 %b_digit to i128
  %b_in_base = icmp ult i128 %b_wide, %d1_val
  br i1 %b_in_base, label %b_accum, label %bad
b_accum:
  %b_scaled_mul = mul i128 %b_val, %d1_val
  %b_scaled_sum = add i128 %b_scaled_mul, %b_wide
  %b_scaled_over = icmp ugt i128 %b_scaled_sum, 18446744073709551615
  %b_scaled = select i1 %b_scaled_over, i128 18446744073709551616, i128 %b_scaled_sum
  br label %b_step
b_step:
  %b_step_val = phi i128 [ %b_scaled, %b_accum ], [ %b_val, %b_exit1 ]
  %b_step_u = phi i1 [ false, %b_accum ], [ true, %b_exit1 ]
  %b_step_i = add nsw i32 %b_i, 1
  br label %bloop
b_close:
  %b_no_trail = xor i1 %b_u, true
  %b_literal = and i1 %b_dig, %b_no_trail
  br i1 %b_literal, label %b_closed, label %bad
b_closed:
  %b_after = add nsw i32 %b_i, 1
  %b_more = icmp slt i32 %b_after, %end
  br i1 %b_more, label %b_tail, label %b_return
b_tail:
  %b_tail_at = getelementptr inbounds i8, ptr %buf, i32 %b_after
  %b_tail_c = load i8, ptr %b_tail_at
  %b_tail_upper = icmp eq i8 %b_tail_c, 69
  %b_tail_lower = icmp eq i8 %b_tail_c, 101
  %b_tail_exp = or i1 %b_tail_upper, %b_tail_lower
  br i1 %b_tail_exp, label %based_exponent, label %bad
b_return:
  %limit_b = select i1 %is_neg, i128 9223372036854775808, i128 9223372036854775807
  %unrep_b = icmp ugt i128 %b_val, %limit_b
  br i1 %unrep_b, label %bad, label %fits_b
fits_b:
  %neg_b = sub i128 0, %b_val
  %sgn_b = select i1 %is_neg, i128 %neg_b, i128 %b_val
  %ret_b = trunc i128 %sgn_b to i64
  ret i64 %ret_b
based_exponent:
  %eb_first = add nsw i32 %b_after, 1
  %eb_absent = icmp sge i32 %eb_first, %end
  br i1 %eb_absent, label %bad, label %eb_sign
eb_sign:
  %eb_sign_at = getelementptr inbounds i8, ptr %buf, i32 %eb_first
  %eb_sign_c = load i8, ptr %eb_sign_at
  %eb_minus = icmp eq i8 %eb_sign_c, 45
  br i1 %eb_minus, label %bad, label %eb_start
eb_start:
  %eb_plus = icmp eq i8 %eb_sign_c, 43
  %eb_after_plus = add nsw i32 %eb_first, 1
  %eb_from = select i1 %eb_plus, i32 %eb_after_plus, i32 %eb_first
  br label %ebloop
ebloop:
  %eb_i = phi i32 [ %eb_from, %eb_start ], [ %eb_step_i, %eb_step ]
  %eb_val = phi i128 [ 0, %eb_start ], [ %eb_step_val, %eb_step ]
  %eb_dig = phi i1 [ false, %eb_start ], [ true, %eb_step ]
  %eb_u = phi i1 [ false, %eb_start ], [ %eb_step_u, %eb_step ]
  %eb_done = icmp sge i32 %eb_i, %end
  br i1 %eb_done, label %eb_end, label %eb_body
eb_body:
  %eb_at = getelementptr inbounds i8, ptr %buf, i32 %eb_i
  %eb_c = load i8, ptr %eb_at
  %eb_decimal = sub i8 %eb_c, 48
  %eb_is_decimal = icmp ult i8 %eb_decimal, 10
  br i1 %eb_is_decimal, label %eb_take, label %eb_exit0
eb_exit0:
  %eb_is_under = icmp eq i8 %eb_c, 95
  %eb_after_dig = and i1 %eb_is_under, %eb_dig
  %eb_not_under = xor i1 %eb_u, true
  %eb_under_ok = and i1 %eb_after_dig, %eb_not_under
  br i1 %eb_under_ok, label %eb_step, label %bad
eb_take:
  %eb_wide = zext i8 %eb_decimal to i128
  %eb_scaled_mul = mul i128 %eb_val, 10
  %eb_scaled_sum = add i128 %eb_scaled_mul, %eb_wide
  %eb_scaled_over = icmp ugt i128 %eb_scaled_sum, 18446744073709551615
  %eb_scaled = select i1 %eb_scaled_over, i128 18446744073709551616, i128 %eb_scaled_sum
  br label %eb_step
eb_step:
  %eb_step_val = phi i128 [ %eb_scaled, %eb_take ], [ %eb_val, %eb_exit0 ]
  %eb_step_u = phi i1 [ false, %eb_take ], [ true, %eb_exit0 ]
  %eb_step_i = add nsw i32 %eb_i, 1
  br label %ebloop
eb_end:
  %eb_no_trail = xor i1 %eb_u, true
  %eb_literal = and i1 %eb_dig, %eb_no_trail
  br i1 %eb_literal, label %eb_apply, label %bad
eb_apply:
  br label %eb_power_loop
eb_power_loop:
  %eb_power = phi i128 [ 1, %eb_apply ], [ %eb_power_next, %eb_power_body ]
  %eb_left = phi i128 [ %eb_val, %eb_apply ], [ %eb_down, %eb_power_body ]
  %eb_spent = icmp sle i128 %eb_left, 0
  %eb_pinned = icmp ugt i128 %eb_power, 18446744073709551615
  %eb_stop = or i1 %eb_spent, %eb_pinned
  br i1 %eb_stop, label %eb_scale, label %eb_power_body
eb_power_body:
  %eb_power_next_mul = mul i128 %eb_power, %d1_val
  %eb_power_next_over = icmp ugt i128 %eb_power_next_mul, 18446744073709551615
  %eb_power_next = select i1 %eb_power_next_over, i128 18446744073709551616, i128 %eb_power_next_mul
  %eb_down = sub i128 %eb_left, 1
  br label %eb_power_loop
eb_scale:
  %eb_total_mul = mul i128 %b_val, %eb_power
  %eb_total_over = icmp ugt i128 %eb_total_mul, 18446744073709551615
  %eb_total = select i1 %eb_total_over, i128 18446744073709551616, i128 %eb_total_mul
  %limit_eb = select i1 %is_neg, i128 9223372036854775808, i128 9223372036854775807
  %unrep_eb = icmp ugt i128 %eb_total, %limit_eb
  br i1 %unrep_eb, label %bad, label %fits_eb
fits_eb:
  %neg_eb = sub i128 0, %eb_total
  %sgn_eb = select i1 %is_neg, i128 %neg_eb, i128 %eb_total
  %ret_eb = trunc i128 %sgn_eb to i64
  ret i64 %ret_eb
d1_exponent:
  %mantissa_no_trail = xor i1 %d1_u, true
  %mantissa_literal = and i1 %d1_dig, %mantissa_no_trail
  br i1 %mantissa_literal, label %decimal_exponent, label %bad
decimal_exponent:
  %ed_first = add nsw i32 %d1_i, 1
  %ed_absent = icmp sge i32 %ed_first, %end
  br i1 %ed_absent, label %bad, label %ed_sign
ed_sign:
  %ed_sign_at = getelementptr inbounds i8, ptr %buf, i32 %ed_first
  %ed_sign_c = load i8, ptr %ed_sign_at
  %ed_minus = icmp eq i8 %ed_sign_c, 45
  br i1 %ed_minus, label %bad, label %ed_start
ed_start:
  %ed_plus = icmp eq i8 %ed_sign_c, 43
  %ed_after_plus = add nsw i32 %ed_first, 1
  %ed_from = select i1 %ed_plus, i32 %ed_after_plus, i32 %ed_first
  br label %edloop
edloop:
  %ed_i = phi i32 [ %ed_from, %ed_start ], [ %ed_step_i, %ed_step ]
  %ed_val = phi i128 [ 0, %ed_start ], [ %ed_step_val, %ed_step ]
  %ed_dig = phi i1 [ false, %ed_start ], [ true, %ed_step ]
  %ed_u = phi i1 [ false, %ed_start ], [ %ed_step_u, %ed_step ]
  %ed_done = icmp sge i32 %ed_i, %end
  br i1 %ed_done, label %ed_end, label %ed_body
ed_body:
  %ed_at = getelementptr inbounds i8, ptr %buf, i32 %ed_i
  %ed_c = load i8, ptr %ed_at
  %ed_decimal = sub i8 %ed_c, 48
  %ed_is_decimal = icmp ult i8 %ed_decimal, 10
  br i1 %ed_is_decimal, label %ed_take, label %ed_exit0
ed_exit0:
  %ed_is_under = icmp eq i8 %ed_c, 95
  %ed_after_dig = and i1 %ed_is_under, %ed_dig
  %ed_not_under = xor i1 %ed_u, true
  %ed_under_ok = and i1 %ed_after_dig, %ed_not_under
  br i1 %ed_under_ok, label %ed_step, label %bad
ed_take:
  %ed_wide = zext i8 %ed_decimal to i128
  %ed_scaled_mul = mul i128 %ed_val, 10
  %ed_scaled_sum = add i128 %ed_scaled_mul, %ed_wide
  %ed_scaled_over = icmp ugt i128 %ed_scaled_sum, 18446744073709551615
  %ed_scaled = select i1 %ed_scaled_over, i128 18446744073709551616, i128 %ed_scaled_sum
  br label %ed_step
ed_step:
  %ed_step_val = phi i128 [ %ed_scaled, %ed_take ], [ %ed_val, %ed_exit0 ]
  %ed_step_u = phi i1 [ false, %ed_take ], [ true, %ed_exit0 ]
  %ed_step_i = add nsw i32 %ed_i, 1
  br label %edloop
ed_end:
  %ed_no_trail = xor i1 %ed_u, true
  %ed_literal = and i1 %ed_dig, %ed_no_trail
  br i1 %ed_literal, label %ed_apply, label %bad
ed_apply:
  br label %ed_power_loop
ed_power_loop:
  %ed_power = phi i128 [ 1, %ed_apply ], [ %ed_power_next, %ed_power_body ]
  %ed_left = phi i128 [ %ed_val, %ed_apply ], [ %ed_down, %ed_power_body ]
  %ed_spent = icmp sle i128 %ed_left, 0
  %ed_pinned = icmp ugt i128 %ed_power, 18446744073709551615
  %ed_stop = or i1 %ed_spent, %ed_pinned
  br i1 %ed_stop, label %ed_scale, label %ed_power_body
ed_power_body:
  %ed_power_next_mul = mul i128 %ed_power, 10
  %ed_power_next_over = icmp ugt i128 %ed_power_next_mul, 18446744073709551615
  %ed_power_next = select i1 %ed_power_next_over, i128 18446744073709551616, i128 %ed_power_next_mul
  %ed_down = sub i128 %ed_left, 1
  br label %ed_power_loop
ed_scale:
  %ed_total_mul = mul i128 %d1_val, %ed_power
  %ed_total_over = icmp ugt i128 %ed_total_mul, 18446744073709551615
  %ed_total = select i1 %ed_total_over, i128 18446744073709551616, i128 %ed_total_mul
  %limit_ed = select i1 %is_neg, i128 9223372036854775808, i128 9223372036854775807
  %unrep_ed = icmp ugt i128 %ed_total, %limit_ed
  br i1 %unrep_ed, label %bad, label %fits_ed
fits_ed:
  %neg_ed = sub i128 0, %ed_total
  %sgn_ed = select i1 %is_neg, i128 %neg_ed, i128 %ed_total
  %ret_ed = trunc i128 %sgn_ed to i64
  ret i64 %ret_ed
bad:
  %bad_value = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %bad_value)
  unreachable
}

; ---- 'VALUE ignores the spaces around its argument ----
define linkonce_odr i32 @__ada_count_leading_spaces(ptr nocapture readonly %d, i32 %len) nounwind willreturn memory(argmem: read) {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %ni, %cont ]
  %spent = icmp sge i32 %i, %len
  br i1 %spent, label %exit, label %body
body:
  %p = getelementptr inbounds i8, ptr %d, i32 %i
  %c = load i8, ptr %p
  %blank = icmp eq i8 %c, 32
  br i1 %blank, label %cont, label %exit
cont:
  %ni = add nsw i32 %i, 1
  br label %loop
exit:
  ret i32 %i
}

define linkonce_odr i32 @__ada_count_trailing_spaces(ptr nocapture readonly %d, i32 %len) nounwind willreturn memory(argmem: read) {
entry:
  %last = sub i32 %len, 1
  br label %loop
loop:
  %i = phi i32 [ %last, %entry ], [ %ni, %cont ]
  %spent = icmp slt i32 %i, 0
  br i1 %spent, label %exit, label %body
body:
  %p = getelementptr inbounds i8, ptr %d, i32 %i
  %c = load i8, ptr %p
  %blank = icmp eq i8 %c, 32
  br i1 %blank, label %cont, label %exit
cont:
  %ni = sub nsw i32 %i, 1
  br label %loop
exit:
  %count = sub i32 %last, %i
  ret i32 %count
}

; Runtime globals; no thread-local here is general-dynamic, so none
; of them costs a __tls_get_addr call
@__all_tasks = linkonce_odr global ptr null
; online cores as __ada_tasking_init found them, 0 where the host
; does not say; spun task threads, raised once a thread is running
; and lowered by whichever join claims its identifier.  Both are
; advice to __ada_spin_budget and nothing reads them for a decision
; that has to be right, so a stale read only mistunes one spin.
@__ada_spin_cores = linkonce_odr global i32 0
@__ada_task_threads = linkonce_odr global i32 0
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
; a Finalize that propagated leaves its mark here; the finalization
; that invoked it carries on, and turns the mark into PROGRAM_ERROR
; once every object it owes has been finalized
@__finalize_failed = linkonce_odr thread_local(initialexec) global i8 0
@__master_chain = linkonce_odr thread_local(initialexec) global ptr null
; retired master records, reusable by this thread; enter and release
; both run on the owning task's thread, so no lock guards this list
@__master_free = linkonce_odr thread_local(initialexec) global ptr null
; retired task control blocks, reusable by this thread; created and
; reclaimed by the master's owner, so no lock guards this list either
@__tcb_free = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr void @__ada_rt_thread_join(ptr %tid) {
  %_j = call i32 @pthread_join(ptr %tid, ptr null)
  ret void
}
define linkonce_odr i64 @__ada_rt_now_us() nounwind willreturn {
  %ts = alloca [16 x i8], align 8
  %_r = call i32 @clock_gettime(i32 0, ptr %ts)
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  %sec = load i64, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  %ns = load i64, ptr %nsp
  %s_us = mul i64 %sec, 1000000
  %ns_us = sdiv i64 %ns, 1000
  %us = add i64 %s_us, %ns_us
  ret i64 %us
}
; RM 13.2: what a collection no length clause bounds may hold -- a
; sixty-fourth of the memory the machine says it has, so sixty-four
; such collections fit it, or 256 MiB where the machine will not say
define linkonce_odr i64 @__ada_collection_default_bytes() nounwind noinline cold {
entry:
  %pages = call i64 @sysconf(i32 85)  ; _SC_PHYS_PAGES
  %page = call i64 @sysconf(i32 30)  ; _SC_PAGESIZE
  %counted = icmp sgt i64 %pages, 0
  %sized = icmp sgt i64 %page, 0
  %told = and i1 %counted, %sized
  %product = mul i64 %pages, %page
  %total = select i1 %told, i64 %product, i64 0
  %known = icmp sgt i64 %total, 0
  %share = sdiv i64 %total, 64
  %default = select i1 %known, i64 %share, i64 268435456
  ret i64 %default
}
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
; ---- What a collection may hold (RM 11.1, RM 13.2) ----
; the reservation is what the collection may hold: what its length
; clause states, or the machine's default, settled on the first ask.
; A stated -1 less what is taken is a number no collection reaches
define linkonce_odr i64 @__ada_collection_spare(ptr %pool) nounwind {
entry:
  %reservation = getelementptr inbounds i8, ptr %pool, i64 560
  %stated = load i64, ptr %reservation
  %unset = icmp eq i64 %stated, 0
  br i1 %unset, label %settle, label %measure
settle:
  %default = call i64 @__ada_collection_default_bytes()
  store i64 %default, ptr %reservation
  br label %measure
measure:
  %bound = phi i64 [ %stated, %entry ], [ %default, %settle ]
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %spare = sub i64 %bound, %taken
  ret i64 %spare
}

define linkonce_odr void @__ada_collection_adjust(ptr %pool, i64 %delta) nounwind {
entry:
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %after = add i64 %taken, %delta
  store i64 %after, ptr %held
  ret void
}

; ---- Collection pools (RM 4.8): size classes, a chain of chunks ----
@__ada_tasks_started = linkonce_odr global i8 0
; every byte a pool holds stays reachable from the chunk chain, so a
; pool that grows is a pool that is being used, never one that leaks --
; and the chunk is the only granularity the collection is counted at,
; which is why the count can afford to ask the machine how large it is
define linkonce_odr ptr @__ada_pool_extend(ptr %pool, i64 %block) nounwind {
entry:
  %least = add i64 %block, 16
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %short = icmp ult i64 %spare, %least
  br i1 %short, label %none, label %room
room:
  %plan = getelementptr inbounds i8, ptr %pool, i64 536
  %planned = load i64, ptr %plan
  %fresh = icmp eq i64 %planned, 0
  %seeded = select i1 %fresh, i64 4096, i64 %planned
  %over = icmp ugt i64 %seeded, 1048576
  %capped = select i1 %over, i64 1048576, i64 %seeded
  %tight = icmp ult i64 %capped, %least
  %sized = select i1 %tight, i64 %least, i64 %capped
  %greedy = icmp ugt i64 %sized, %spare
  %wanted = select i1 %greedy, i64 %spare, i64 %sized
  %chunk = call ptr @malloc (i64 %wanted)
  %refused = icmp eq ptr %chunk, null
  br i1 %refused, label %retry, label %adopt
retry:
  %minimal = call ptr @malloc (i64 %least)
  %exhausted = icmp eq ptr %minimal, null
  br i1 %exhausted, label %none, label %adopt
none:
  ret ptr null
adopt:
  %taken = phi ptr [ %chunk, %room ], [ %minimal, %retry ]
  %span = phi i64 [ %wanted, %room ], [ %least, %retry ]
  call void @__ada_collection_adjust(ptr %pool, i64 %span)
  %chain = getelementptr inbounds i8, ptr %pool, i64 528
  %older = load ptr, ptr %chain
  store ptr %older, ptr %taken  ; chunk header: the chunk before it
  store ptr %taken, ptr %chain
  %payload = getelementptr inbounds i8, ptr %taken, i64 16
  %second = getelementptr inbounds i8, ptr %payload, i64 %block
  %bump = getelementptr inbounds i8, ptr %pool, i64 512
  store ptr %second, ptr %bump
  %limit = getelementptr inbounds i8, ptr %taken, i64 %span
  %edge = getelementptr inbounds i8, ptr %pool, i64 520
  store ptr %limit, ptr %edge
  %doubled = shl i64 %span, 1
  store i64 %doubled, ptr %plan
  ret ptr %payload
}

; The slow half, kept out of line so the fast half needs no frame: one
; more chunk, or the RM 11.1 STORAGE_ERROR for a collection that cannot
; grow.  Two tasks that arrive here together each get a chunk and the
; loser's remainder is only unused, never unreachable -- it is chained.
define linkonce_odr noalias ptr @__ada_pool_grow(ptr %pool, i64 %block) uwtable noinline cold {
entry:
  %lock.grow = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.grow = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.grow = icmp ne i8 %shared.grow, 0
  br i1 %guarded.grow, label %spin.grow, label %held.grow
spin.grow:
  %was.grow = atomicrmw xchg ptr %lock.grow, i32 1 acquire, align 4
  %busy.grow = icmp ne i32 %was.grow, 0
  br i1 %busy.grow, label %spin.grow, label %held.grow
held.grow:
  %made = call ptr @__ada_pool_extend(ptr %pool, i64 %block)
  br i1 %guarded.grow, label %unlock.grow, label %answer
unlock.grow:
  store atomic i32 0, ptr %lock.grow release, align 4
  br label %answer
answer:
  %refused = icmp eq ptr %made, null
  br i1 %refused, label %exhausted, label %done
done:
  ret ptr %made
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; A request up to the largest class takes a block of its class, from
; the free list of the class or carved from the chunk; a larger one
; is its own malloc on the pool list of large blocks, so every byte
; of the collection stays reachable from the pool that reclaims it.
; The caller gives free the size it gave here, so the class is found
; again without a header on the block.
define linkonce_odr noalias ptr @__ada_pool_allocate(ptr %pool, i64 %size) uwtable {
entry:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %classed, label %large
classed:
  %none = icmp eq i64 %size, 0
  %least = select i1 %none, i64 1, i64 %size
  %under = sub i64 %least, 1
  %class = lshr i64 %under, 4
  %list = getelementptr inbounds ptr, ptr %pool, i64 %class  ; the free list of the class
  %steps = add i64 %class, 1
  %block = shl i64 %steps, 4  ; the class block
  %lock.get = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.get = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.get = icmp ne i8 %shared.get, 0
  br i1 %guarded.get, label %spin.get, label %held.get
spin.get:
  %was.get = atomicrmw xchg ptr %lock.get, i32 1 acquire, align 4
  %busy.get = icmp ne i32 %was.get, 0
  br i1 %busy.get, label %spin.get, label %held.get
held.get:
  %head = load ptr, ptr %list
  %recycled = icmp ne ptr %head, null
  br i1 %recycled, label %reuse, label %carve
reuse:
  %behind = load ptr, ptr %head  ; the link lives in the free block
  %live = getelementptr inbounds i8, ptr %head, i64 8
  store i64 0, ptr %live  ; recycled: no longer a free block
  store ptr %behind, ptr %list
  br label %release
carve:
  %at = getelementptr inbounds i8, ptr %pool, i64 512
  %here = load ptr, ptr %at
  %end = getelementptr inbounds i8, ptr %pool, i64 520
  %stop = load ptr, ptr %end
  %past = getelementptr i8, ptr %here, i64 %block
  %room = icmp ule ptr %past, %stop
  br i1 %room, label %take, label %spent
take:
  store ptr %past, ptr %at
  br label %release
release:
  %got = phi ptr [ %head, %reuse ], [ %here, %take ]
  br i1 %guarded.get, label %unlock.get, label %done
unlock.get:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %done
done:
  ret ptr %got
spent:
  br i1 %guarded.get, label %unlock.spent, label %empty
unlock.spent:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %empty
empty:
  %grown = call ptr @__ada_pool_grow(ptr %pool, i64 %block)
  ret ptr %grown
large:
  %whole = call ptr @__ada_pool_allocate_large(ptr %pool, i64 %size)
  ret ptr %whole
}

define linkonce_odr noalias ptr @__ada_pool_allocate_large(ptr %pool, i64 %size) uwtable noinline {
entry:
  %whole = add i64 %size, 16
  %node = call ptr @malloc (i64 %whole)
  %refused = icmp eq ptr %node, null
  br i1 %refused, label %exhausted, label %weigh
weigh:
  %lock.link = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.link = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.link = icmp ne i8 %shared.link, 0
  br i1 %guarded.link, label %spin.link, label %held.link
spin.link:
  %was.link = atomicrmw xchg ptr %lock.link, i32 1 acquire, align 4
  %busy.link = icmp ne i32 %was.link, 0
  br i1 %busy.link, label %spin.link, label %held.link
held.link:
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %over = icmp ugt i64 %whole, %spare
  br i1 %over, label %refuse, label %charge
charge:
  call void @__ada_collection_adjust(ptr %pool, i64 %whole)
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  %first = load ptr, ptr %large
  store ptr %first, ptr %node  ; the next large block
  %back = getelementptr inbounds i8, ptr %node, i64 8
  store ptr null, ptr %back  ; the one before it
  %some = icmp ne ptr %first, null
  br i1 %some, label %point, label %head
point:
  %behind = getelementptr inbounds i8, ptr %first, i64 8
  store ptr %node, ptr %behind
  br label %head
head:
  store ptr %node, ptr %large
  br i1 %guarded.link, label %unlock.link, label %linked
unlock.link:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %linked
linked:
  %payload = getelementptr inbounds i8, ptr %node, i64 16
  ret ptr %payload
refuse:
  br i1 %guarded.link, label %unlock.refuse, label %refused.large
unlock.refuse:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %refused.large
refused.large:
  call void @free (ptr %node)
  br label %exhausted
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free(ptr %pool, ptr %block, i64 %size) uwtable {
entry:
  %absent = icmp eq ptr %block, null
  br i1 %absent, label %done, label %sized
sized:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %guard, label %large
guard:
  %mark = getelementptr inbounds i8, ptr %block, i64 8
  %stale = load i64, ptr %mark
  %twice = icmp eq i64 %stale, -5933422213868888189
  br i1 %twice, label %erroneous, label %push
push:
  %none.put = icmp eq i64 %size, 0
  %least.put = select i1 %none.put, i64 1, i64 %size
  %under.put = sub i64 %least.put, 1
  %class.put = lshr i64 %under.put, 4
  %list.put = getelementptr inbounds ptr, ptr %pool, i64 %class.put  ; the free list of the class
  %steps.put = add i64 %class.put, 1
  %block.put = shl i64 %steps.put, 4  ; the class block
  %lock.put = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.put = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.put = icmp ne i8 %shared.put, 0
  br i1 %guarded.put, label %spin.put, label %held.put
spin.put:
  %was.put = atomicrmw xchg ptr %lock.put, i32 1 acquire, align 4
  %busy.put = icmp ne i32 %was.put, 0
  br i1 %busy.put, label %spin.put, label %held.put
held.put:
  %head = load ptr, ptr %list.put
  store ptr %head, ptr %block
  store i64 -5933422213868888189, ptr %mark  ; freed
  store ptr %block, ptr %list.put
  br i1 %guarded.put, label %unlock.put, label %pushed
unlock.put:
  store atomic i32 0, ptr %lock.put release, align 4
  br label %pushed
pushed:
  ret void
large:
  call void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size)
  br label %done
done:
  ret void
erroneous:
  %e = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size) nounwind noinline {
entry:
  %node = getelementptr inbounds i8, ptr %block, i64 -16
  %whole = add i64 %size, 16
  %lock.cut = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.cut = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.cut = icmp ne i8 %shared.cut, 0
  br i1 %guarded.cut, label %spin.cut, label %held.cut
spin.cut:
  %was.cut = atomicrmw xchg ptr %lock.cut, i32 1 acquire, align 4
  %busy.cut = icmp ne i32 %was.cut, 0
  br i1 %busy.cut, label %spin.cut, label %held.cut
held.cut:
  %next = load ptr, ptr %node
  %back = getelementptr inbounds i8, ptr %node, i64 8
  %prev = load ptr, ptr %back
  %leading = icmp eq ptr %prev, null
  br i1 %leading, label %behead, label %bridge
behead:
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  store ptr %next, ptr %large
  br label %rejoin
bridge:
  store ptr %next, ptr %prev
  br label %rejoin
rejoin:
  %trailing = icmp ne ptr %next, null
  br i1 %trailing, label %relink, label %credit
relink:
  %ahead = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %prev, ptr %ahead
  br label %credit
credit:
  %refund = sub i64 0, %whole
  call void @__ada_collection_adjust(ptr %pool, i64 %refund)
  br i1 %guarded.cut, label %unlock.cut, label %cut.done
unlock.cut:
  store atomic i32 0, ptr %lock.cut release, align 4
  br label %cut.done
cut.done:
  call void @free (ptr %node)
  ret void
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

; sized for the largest host pthread objects (macOS: mutex 64, cond 48);
; zeroed storage is not a valid mutex or condition everywhere, so main
; initialises them through __ada_tasking_init before elaboration
@__rv_mutex = linkonce_odr global [64 x i8] zeroinitializer, align 8
define linkonce_odr void @__ada_rt_lock() {
entry:
  %rc_fast = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_fast = icmp eq i32 %rc_fast, 0
  br i1 %got_fast, label %out, label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ]
  call void @__ada_cpu_relax()
  %rc_spun = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_spun = icmp eq i32 %rc_spun, 0
  br i1 %got_spun, label %out, label %more
more:
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, 48
  br i1 %keep, label %again, label %block
again:
  br label %spin
block:
  %_l = call i32 @pthread_mutex_lock(ptr @__rv_mutex)
  br label %out
out:
  ret void
}
define linkonce_odr void @__ada_rt_unlock() {
  %_u = call i32 @pthread_mutex_unlock(ptr @__rv_mutex)
  ret void
}
; FUTEX_WAIT_BITSET (9) private (128) on the realtime clock (256),
; so the deadline is the absolute one __ada_rt_now_us reads, and
; FUTEX_WAKE (1) private wakes every bit set
; the one park in the runtime: spin while the word still reads
; %expected, then sleep on it until it changes or the absolute
; deadline passes; the spin is spent once, so a wait
; that has parked goes straight back to sleep on a spurious wake
define linkonce_odr i32 @__ada_wait_word(ptr %w, i32 %expected, ptr %parked, i32 %budget, i64 %deadline) {
entry:
  %ts = alloca [16 x i8], align 8
  br label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ %budget, %leave ]
  %v = load atomic i32, ptr %w acquire, align 4
  %done = icmp ne i32 %v, %expected
  br i1 %done, label %out, label %pause
pause:
  %i2 = add i32 %i, 1
  %more = icmp ult i32 %i2, %budget
  br i1 %more, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %spin
park:
  %now = call i64 @__ada_rt_now_us()
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %past = icmp sge i64 %now, %deadline
  br i1 %past, label %expired, label %arm
arm:
  %_up = atomicrmw add ptr %parked, i32 1 seq_cst
  %recheck = load atomic i32, ptr %w seq_cst, align 4
  %moved = icmp ne i32 %recheck, %expected
  br i1 %moved, label %leave, label %sleep
sleep:
  br i1 %timed, label %clocked, label %wait
clocked:
  %sec = sdiv i64 %deadline, 1000000
  %rem = srem i64 %deadline, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %wait
wait:
  %tsp = phi ptr [ %ts, %clocked ], [ null, %sleep ]
  %exp64 = sext i32 %expected to i64
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 393, i64 %exp64, ptr %tsp, ptr null, i64 4294967295)
  br label %leave
leave:
  %_down = atomicrmw sub ptr %parked, i32 1 seq_cst
  br label %spin
out:
  ret i32 0
expired:
  ret i32 1
}

; the fence orders the caller's store of the word before the read of
; the parked count, so no caller has to store it seq_cst itself
define linkonce_odr void @__ada_wake_word(ptr %w, ptr %parked) {
entry:
  fence seq_cst
  %asleep = load atomic i32, ptr %parked seq_cst, align 4
  %any = icmp ne i32 %asleep, 0
  br i1 %any, label %rouse, label %out
rouse:
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 129, i64 2147483647, ptr null)
  br label %out
out:
  ret void
}

; entered with the runtime lock held, which is why it may take the
; task's: that order is the one every path in the runtime keeps
define linkonce_odr void @__ada_release_callers(ptr %tcb) {
entry:
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %qhp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %svp = getelementptr i8, ptr %tcb, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  call void @__ada_task_lock(ptr %tcb)
  br label %qloop
qloop:
  %q = load ptr, ptr %qhp
  %qend = icmp eq ptr %q, null
  br i1 %qend, label %sloop, label %qrel
qrel:
  %qnxp = getelementptr i8, ptr %q, i64 32  ; Rendezvous_Record.NEXT
  %qnx = load ptr, ptr %qnxp
  store atomic ptr %qnx, ptr %qhp monotonic, align 8
  %qep = getelementptr i8, ptr %q, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %qep
  %qcp = getelementptr i8, ptr %q, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %qwp = getelementptr i8, ptr %q, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %qcp seq_cst, align 4
  call void @__ada_wake_word(ptr %qcp, ptr %qwp)
  br label %qloop
sloop:
  %s = load ptr, ptr %svp
  %send = icmp eq ptr %s, null
  br i1 %send, label %done, label %srel
srel:
  %snxp = getelementptr i8, ptr %s, i64 32  ; Rendezvous_Record.NEXT
  %snx = load ptr, ptr %snxp
  store ptr %snx, ptr %svp
  %sep = getelementptr i8, ptr %s, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %sep
  %scp = getelementptr i8, ptr %s, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %swp = getelementptr i8, ptr %s, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %scp seq_cst, align 4
  call void @__ada_wake_word(ptr %scp, ptr %swp)
  br label %sloop
done:
  call void @__ada_task_unlock(ptr %tcb)
  ret void
}

; completion (RM 9.4): the task accepts no more calls, so every caller
; queued or served is released with TASKING_ERROR, and whoever waits
; on this block's word -- an activator, a caller awaiting its
; teardown, a dependent at a terminate alternative -- is told.  Run
; under the runtime lock
define linkonce_odr void @__ada_task_complete(ptr %tcb, i8 %terminated) {
entry:
  %cp = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  store i8 1, ptr %cp
  %dead = icmp ne i8 %terminated, 0
  br i1 %dead, label %mark, label %release
mark:
  %tp = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  store atomic i8 1, ptr %tp release, align 1
  br label %release
release:
  call void @__ada_release_callers(ptr %tcb)
  call void @__ada_task_signal(ptr %tcb)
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

define linkonce_odr void @__ada_reraise() uwtable noinline cold {
  %exc = call i64 @__ada_current_exception()
  %detail = load ptr, ptr @__reported_detail
  store ptr %detail, ptr @__pending_detail
  tail call void @__ada_raise(i64 %exc)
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
define linkonce_odr i64 @__ada_current_exception() nounwind willreturn {
  %idp = load ptr, ptr @__current_exception
  %exc = ptrtoint ptr %idp to i64
  ret i64 %exc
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

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
}

; ---- One mutual-exclusion word, 0 free and -1 held, over a parked
;      count beside it: a task's entry queue and a protected object
;      each keep one in their own storage, and each takes it through
;      here.  A thread that holds one never asks for the runtime
;      lock: the order is always runtime lock first, own lock second
define linkonce_odr void @__ada_lock_word(ptr %lw, ptr %lp) {
entry:
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %got = cmpxchg ptr %lw, i32 0, i32 -1 acquire monotonic
  %ok = extractvalue { i32, i1 } %got, 1
  br i1 %ok, label %out, label %busy
busy:
  %fresh = icmp slt i32 %b, 0
  br i1 %fresh, label %ask, label %have
ask:
  %asked = call i32 @__ada_spin_budget()
  br label %have
have:
  %budget = phi i32 [ %asked, %ask ], [ %b, %busy ]
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, %budget
  br i1 %keep, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %try
park:
  %held = extractvalue { i32, i1 } %got, 0
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 %held, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_unlock_word(ptr %lw, ptr %lp) {
  store atomic i32 0, ptr %lw release, align 4
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_lock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_unlock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; ---- What a spin is worth right now: one unit of budget per online
;      core, never more than the cap, nothing at all on a uniprocessor
;      where the holder cannot be running beside us, and only a token
;      when the task threads already outnumber the cores
define linkonce_odr i32 @__ada_spin_budget() nounwind willreturn {
entry:
  %cores = load atomic i32, ptr @__ada_spin_cores monotonic, align 4
  %unknown = icmp slt i32 %cores, 1
  br i1 %unknown, label %flat, label %known
flat:
  ret i32 16384
known:
  %alone = icmp eq i32 %cores, 1
  br i1 %alone, label %cold, label %share
share:
  %threads = load atomic i32, ptr @__ada_task_threads monotonic, align 4
  %runnable = add i32 %threads, 1
  %crowded = icmp sgt i32 %runnable, %cores
  br i1 %crowded, label %token, label %room
token:
  ret i32 64
room:
  %wide = icmp sgt i32 %cores, 8
  %spread = select i1 %wide, i32 8, i32 %cores
  %budget = mul i32 %spread, 2048
  ret i32 %budget
cold:
  ret i32 0
}

define linkonce_odr void @__ada_master_disown(ptr %rec) {
entry:
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %walk
walk:
  %oh = getelementptr i8, ptr %owner, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  br label %loop
loop:
  %slot = phi ptr [ %oh, %walk ], [ %np, %step ]
  %node = load ptr, ptr %slot
  %end = icmp eq ptr %node, null
  br i1 %end, label %done, label %chk
chk:
  %hit = icmp eq ptr %node, %rec
  br i1 %hit, label %unlink, label %step
unlink:
  %np2 = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  %next = load ptr, ptr %np2
  store ptr %next, ptr %slot
  br label %done
step:
  %np = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  br label %loop
done:
  ret void
}

define linkonce_odr void @__ada_all_tasks_unlink(ptr %tcb) {
entry:
  %nxp = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %restart
restart:
  %head = load atomic ptr, ptr @__all_tasks acquire, align 8
  %ishead = icmp eq ptr %head, %tcb
  br i1 %ishead, label %pophead, label %walkstart
pophead:
  %nx = load ptr, ptr %nxp
  %swap = cmpxchg ptr @__all_tasks, ptr %tcb, ptr %nx acq_rel monotonic
  %won = extractvalue { ptr, i1 } %swap, 1
  br i1 %won, label %out, label %restart  ; a push made this interior
walkstart:
  %none = icmp eq ptr %head, null
  br i1 %none, label %out, label %walk
walk:
  %prev = phi ptr [ %head, %walkstart ], [ %cur, %step ]
  %pnp = getelementptr i8, ptr %prev, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %cur = load ptr, ptr %pnp
  %atend = icmp eq ptr %cur, null
  br i1 %atend, label %out, label %chk
chk:
  %hit = icmp eq ptr %cur, %tcb
  br i1 %hit, label %unlink, label %step
step:
  br label %walk
unlink:
  %nx2 = load ptr, ptr %nxp
  store ptr %nx2, ptr %pnp
  br label %out
out:
  ret void
}

define linkonce_odr void @__ada_master_release(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  call void @__ada_master_disown(ptr %rec)
  %headp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  %rp = getelementptr i8, ptr %rec, i64 49  ; Master_Record.RECLAIM_DEPENDENTS
  %rd = load i8, ptr %rp
  %reclaim = icmp ne i8 %rd, 0
  br i1 %reclaim, label %uloop, label %keep
keep:
  call void @__ada_rt_unlock()
  br label %pop
uloop:
  %ut = phi ptr [ %head, %entry ], [ %unext, %ubody ]
  %uend = icmp eq ptr %ut, null
  br i1 %uend, label %unlocked, label %ubody
ubody:
  call void @__ada_all_tasks_unlink(ptr %ut)
  %unp = getelementptr i8, ptr %ut, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %unext = load ptr, ptr %unp
  br label %uloop
unlocked:
  call void @__ada_rt_unlock()
  br label %floop
floop:
  %ft = phi ptr [ %head, %unlocked ], [ %fnext, %fbody ]
  %fend = icmp eq ptr %ft, null
  br i1 %fend, label %pop, label %fbody
fbody:
  %fnp = getelementptr i8, ptr %ft, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %fnext = load ptr, ptr %fnp
  %fdp = getelementptr i8, ptr %ft, i64 144  ; Task_Control_Block.DISCRIMINANT_BLOCK
  %fdb = load ptr, ptr %fdp
  call void @free(ptr %fdb)
  %fal = getelementptr i8, ptr %ft, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %ffh = load ptr, ptr @__tcb_free
  store ptr %ffh, ptr %fal  ; RM 9.4: dies with its master, block reused
  store ptr %ft, ptr @__tcb_free
  br label %floop
pop:
  %pp = getelementptr i8, ptr %rec, i64 8  ; Master_Record.ENCLOSING_MASTER
  %prev = load ptr, ptr %pp
  store ptr %prev, ptr @__master_chain
  %flh = load ptr, ptr @__master_free
  store ptr %flh, ptr %pp  ; freelist threads the enclosing link
  store ptr %rec, ptr @__master_free
  ret void
}

; the dependents of a master re-test their terminate condition when
; the master's state moves: at its completion, and when its awake
; count reaches zero
define linkonce_odr void @__ada_master_signal_dependents(ptr %rec) {
entry:
  %hp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load atomic ptr, ptr %hp acquire, align 8
  br label %loop
loop:
  %dep = phi ptr [ %head, %entry ], [ %next, %body ]
  %end = icmp eq ptr %dep, null
  br i1 %end, label %out, label %body
body:
  call void @__ada_task_signal(ptr %dep)
  %np = getelementptr i8, ptr %dep, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %next = load ptr, ptr %np
  br label %loop
out:
  ret void
}

define linkonce_odr void @__ada_master_complete(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  %fp = getelementptr i8, ptr %rec, i64 48  ; Master_Record.DONE
  store i8 1, ptr %fp
  call void @__ada_master_signal_dependents(ptr %rec)
  call void @__ada_rt_unlock()
  ret void
}

define linkonce_odr ptr @__ada_master_current() {
entry:
  %rec = load ptr, ptr @__master_chain
  ret ptr %rec
}

define linkonce_odr void @__ada_master_unwind(ptr %saved) {
entry:
  br label %check
check:
  %cur = call ptr @__ada_master_current()
  %atsaved = icmp eq ptr %cur, %saved
  br i1 %atsaved, label %done, label %chknull
chknull:
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %done, label %flag
flag:
  call void @__ada_master_complete(ptr %cur)  ; master complete (unwind)
  br label %complete_pass
complete_pass:
  call void @__ada_rt_lock()
  %headp = getelementptr i8, ptr %cur, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  br label %cloop
cloop:
  %ctcb = phi ptr [ %head, %complete_pass ], [ %cnext, %cstep ]
  %cdone = icmp eq ptr %ctcb, null
  br i1 %cdone, label %join_pass, label %cbody
cbody:
  %ctid_slot = getelementptr i8, ptr %ctcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %ctid = load ptr, ptr %ctid_slot
  %unactivated = icmp eq ptr %ctid, null
  br i1 %unactivated, label %cmark, label %cstep
cmark:
  call void @__ada_task_complete(ptr %ctcb, i8 1)  ; completed without activation, hence terminated
  br label %cstep
cstep:
  %cnp = getelementptr i8, ptr %ctcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %cnext = load ptr, ptr %cnp
  br label %cloop
join_pass:
  call void @__ada_rt_unlock()
  br label %jloop
jloop:
  %jtcb = phi ptr [ %head, %join_pass ], [ %jnext, %jbody ]
  %jdone = icmp eq ptr %jtcb, null
  br i1 %jdone, label %pop, label %jbody
jbody:
  call void @__ada_task_join(ptr %jtcb)
  %jnp = getelementptr i8, ptr %jtcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %jnext = load ptr, ptr %jnp
  br label %jloop
pop:
  call void @__ada_master_release(ptr %cur)
  br label %check
done:
  ret void
}

define linkonce_odr void @__ada_task_join(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %peek = load ptr, ptr %tid_slot
  %pn = icmp eq ptr %peek, null
  br i1 %pn, label %done, label %claim
claim:
  call void @__ada_rt_lock()
  %tid = load ptr, ptr %tid_slot
  store ptr null, ptr %tid_slot  ; claimed
  call void @__ada_rt_unlock()
  %tn = icmp eq ptr %tid, null
  br i1 %tn, label %done, label %join
join:
  %_thdn = atomicrmw sub ptr @__ada_task_threads, i32 1 monotonic
  call void @__ada_rt_thread_join(ptr %tid)
  br label %done
done:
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

; ---- Integer'IMAGE and Modular'IMAGE: a sign or a leading blank, then the digits ----
define linkonce_odr {ptr, ptr} @__ada_integer_image(i64 %val) uwtable {
entry:
  %buf = call ptr @__ada_sec_stack_alloc(i64 24)
  %neg = icmp slt i64 %val, 0
  %negated = sub i64 0, %val
  %mag = select i1 %neg, i64 %negated, i64 %val  ; magnitude, read unsigned
  br label %digit
digit:
  %rest = phi i64 [ %mag, %entry ], [ %quotient, %digit ]
  %above = phi i64 [ 24, %entry ], [ %at, %digit ]
  %at = sub i64 %above, 1
  %digit_value = urem i64 %rest, 10
  %quotient = udiv i64 %rest, 10
  %digit_byte = trunc i64 %digit_value to i8
  %digit_char = add i8 %digit_byte, 48  ; '0'
  %digit_slot = getelementptr inbounds i8, ptr %buf, i64 %at
  store i8 %digit_char, ptr %digit_slot
  %last_digit = icmp eq i64 %quotient, 0
  br i1 %last_digit, label %sign, label %digit
sign:
  %start_at = sub i64 %at, 1
  %sign_char = select i1 %neg, i8 45, i8 32  ; '-' or ' '
  %start = getelementptr inbounds i8, ptr %buf, i64 %start_at
  store i8 %sign_char, ptr %start
  %len64 = sub i64 24, %start_at
  %len_bt = trunc i64 %len64 to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %start, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



; ============================================================
; FUNCTION Is_Digit
  ; [sparrow-strings.ads:33:3]
; ============================================================
define i8 @sparrow__strings__is_digit_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s11880 = alloca i8
  store i8 %p0, ptr %item_s11880
  ; [sparrow-strings.ads:33:71]
  ; RETURN from Is_Digit
  %t5 = load i8, ptr %item_s11880
  %t6 = add i8 0, 48
  %t7 = add i8 0, 57
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}


; ============================================================
; FUNCTION Is_Upper
  ; [sparrow-strings.ads:34:3]
; ============================================================
define i8 @sparrow__strings__is_upper_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s11882 = alloca i8
  store i8 %p0, ptr %item_s11882
  ; [sparrow-strings.ads:34:71]
  ; RETURN from Is_Upper
  %t5 = load i8, ptr %item_s11882
  %t6 = add i8 0, 65
  %t7 = add i8 0, 90
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}


; ============================================================
; FUNCTION Is_Lower
  ; [sparrow-strings.ads:35:3]
; ============================================================
define i8 @sparrow__strings__is_lower_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s11884 = alloca i8
  store i8 %p0, ptr %item_s11884
  ; [sparrow-strings.ads:35:71]
  ; RETURN from Is_Lower
  %t5 = load i8, ptr %item_s11884
  %t6 = add i8 0, 97
  %t7 = add i8 0, 122
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}


; ============================================================
; FUNCTION Is_Letter
  ; [sparrow-strings.ads:36:3]
; ============================================================
define i8 @sparrow__strings__is_letter_s3819386617(i8 %p0) inlinehint {
entry:
  %item_s11886 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L8, label %L7, !prof !1  ; stack extent probe
L7:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L8
L8:
  store i8 %p0, ptr %item_s11886
  ; [sparrow-strings.ads:36:82]
  ; RETURN from Is_Letter
  ; apply Is_Upper (function)
  %t5 = load i8, ptr %item_s11886
  %t8 = zext i8 %t5 to i32
  %t9 = icmp sge i32 %t8, 0
  %t10 = icmp sle i32 %t8, 255
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L10, label %L9, !prof !1
L9:
  br label %L11
L11:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L10:
  %t13 = call i8 @sparrow__strings__is_upper_s3819386617(i8 %t5)
  ; apply Is_Lower (function)
  %t14 = load i8, ptr %item_s11886
  %t17 = zext i8 %t14 to i32
  %t18 = icmp sge i32 %t17, 0
  %t19 = icmp sle i32 %t17, 255
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L13, label %L12, !prof !1
L12:
  br label %L11  ; bound check
L13:
  %t21 = call i8 @sparrow__strings__is_lower_s3819386617(i8 %t14)
  %t23 = icmp ne i8 %t13, 0
  %t24 = icmp ne i8 %t21, 0
  %t22 = or i1 %t23, %t24
  %t25 = zext i1 %t22 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t25
}


; ============================================================
; FUNCTION Is_Alphanumeric
  ; [sparrow-strings.ads:37:3]
; ============================================================
define i8 @sparrow__strings__is_alphanumeric_s3819386617(i8 %p0) inlinehint {
entry:
  %item_s11888 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L15, label %L14, !prof !1  ; stack extent probe
L14:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L15
L15:
  store i8 %p0, ptr %item_s11888
  ; [sparrow-strings.ads:37:83]
  ; RETURN from Is_Alphanumeric
  ; apply Is_Letter (function)
  %t5 = load i8, ptr %item_s11888
  %t8 = zext i8 %t5 to i32
  %t9 = icmp sge i32 %t8, 0
  %t10 = icmp sle i32 %t8, 255
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L17, label %L16, !prof !1
L16:
  br label %L18
L18:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L17:
  %t13 = call i8 @sparrow__strings__is_letter_s3819386617(i8 %t5)
  ; apply Is_Digit (function)
  %t14 = load i8, ptr %item_s11888
  %t17 = zext i8 %t14 to i32
  %t18 = icmp sge i32 %t17, 0
  %t19 = icmp sle i32 %t17, 255
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L20, label %L19, !prof !1
L19:
  br label %L18  ; bound check
L20:
  %t21 = call i8 @sparrow__strings__is_digit_s3819386617(i8 %t14)
  %t23 = icmp ne i8 %t13, 0
  %t24 = icmp ne i8 %t21, 0
  %t22 = or i1 %t23, %t24
  %t25 = zext i1 %t22 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t25
}


; ============================================================
; FUNCTION Is_Hexadecimal_Digit
  ; [sparrow-strings.ads:38:3]
; ============================================================
define i8 @sparrow__strings__is_hexadecimal_digit_s3819386617(i8 %p0) inlinehint {
entry:
  %item_s11890 = alloca i8
  %t15 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L22, label %L21, !prof !1  ; stack extent probe
L21:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L22
L22:
  store i8 %p0, ptr %item_s11890
  ; [sparrow-strings.ads:38:82]
  ; RETURN from Is_Hexadecimal_Digit
  ; apply Is_Digit (function)
  %t5 = load i8, ptr %item_s11890
  %t8 = zext i8 %t5 to i32
  %t9 = icmp sge i32 %t8, 0
  %t10 = icmp sle i32 %t8, 255
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L24, label %L23, !prof !1
L23:
  br label %L25
L25:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L24:
  %t13 = call i8 @sparrow__strings__is_digit_s3819386617(i8 %t5)
  %t14 = load i8, ptr %item_s11890
  store i1 true, ptr %t15
  %t16 = add i8 0, 97
  %t17 = add i8 0, 102
  %t18 = zext i8 %t14 to i32
  %t19 = zext i8 %t16 to i32
  %t20 = zext i8 %t17 to i32
  %t21 = icmp sge i32 %t18, %t19
  %t22 = icmp sle i32 %t18, %t20
  %t23 = and i1 %t21, %t22
  %t24 = xor i1 %t23, 1
  %t25 = load i1, ptr %t15
  %t26 = and i1 %t25, %t24
  store i1 %t26, ptr %t15
  %t27 = load i1, ptr %t15
  br i1 %t27, label %L27, label %L26  ; try the next choice while none has matched
L27:
  %t28 = add i8 0, 65
  %t29 = add i8 0, 70
  %t30 = zext i8 %t14 to i32
  %t31 = zext i8 %t28 to i32
  %t32 = zext i8 %t29 to i32
  %t33 = icmp sge i32 %t30, %t31
  %t34 = icmp sle i32 %t30, %t32
  %t35 = and i1 %t33, %t34
  %t36 = xor i1 %t35, 1
  %t37 = load i1, ptr %t15
  %t38 = and i1 %t37, %t36
  store i1 %t38, ptr %t15
  br label %L26
L26:
  %t39 = load i1, ptr %t15
  %t40 = xor i1 %t39, 1
  %t41 = zext i1 %t40 to i8
  %t43 = icmp ne i8 %t13, 0
  %t44 = icmp ne i8 %t41, 0
  %t42 = or i1 %t43, %t44
  %t45 = zext i1 %t42 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t45
}


; ============================================================
; FUNCTION Is_Space
  ; [sparrow-strings.ads:39:3]
; ============================================================
define i8 @sparrow__strings__is_space_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s11892 = alloca i8
  store i8 %p0, ptr %item_s11892
  ; [sparrow-strings.ads:39:71]
  ; RETURN from Is_Space
  %t5 = load i8, ptr %item_s11892
  %t6 = add i8 0, 32
  %t7 = icmp eq i8 %t5, %t6
  %t8 = zext i1 %t7 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t8
}


; ============================================================
; FUNCTION Is_Control
  ; [sparrow-strings.ads:40:3]
; ============================================================
define i8 @sparrow__strings__is_control_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s11894 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %item_s11894
  ; [sparrow-strings.ads:40:71]
  ; RETURN from Is_Control
  %t5 = load i8, ptr %item_s11894
  store i1 true, ptr %t6
  %t9 = zext i8 %t5 to i32
  %t10 = zext i8 0 to i32
  %t11 = zext i8 31 to i32
  %t12 = icmp sge i32 %t9, %t10
  %t13 = icmp sle i32 %t9, %t11
  %t14 = and i1 %t12, %t13
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t6
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t6
  %t18 = load i1, ptr %t6
  br i1 %t18, label %L33, label %L32  ; try the next choice while none has matched
L33:
  %t20 = icmp eq i8 %t5, 127
  %t21 = xor i1 %t20, 1
  %t22 = load i1, ptr %t6
  %t23 = and i1 %t22, %t21
  store i1 %t23, ptr %t6
  br label %L32
L32:
  %t24 = load i1, ptr %t6
  %t25 = xor i1 %t24, 1
  %t26 = zext i1 %t25 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t26
}


; ============================================================
; FUNCTION Is_Graphic
  ; [sparrow-strings.ads:41:3]
; ============================================================
define i8 @sparrow__strings__is_graphic_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s11896 = alloca i8
  store i8 %p0, ptr %item_s11896
  ; [sparrow-strings.ads:41:71]
  ; RETURN from Is_Graphic
  %t5 = load i8, ptr %item_s11896
  %t6 = add i8 0, 32
  %t7 = add i8 0, 126
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}

  ; [sparrow-strings.ads:70:3]
  ; [sparrow-strings.ads:109:3]
  ; CONST Null_Str_Unbound : ptr
@sparrow__strings__null_str_unbound = global [24 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION To_Str
  ; [sparrow-strings.adb:14:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %p0) {
entry:
  %item_s11959 = alloca {ptr, ptr}
  %result_s11960 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %i_s11961 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %item_s11959
  ; [sparrow-strings.adb:15:5]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %item_s11959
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
  br i1 %t26, label %L38, label %L39, !prof !0
L38:
  br label %L40
L40:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L39:
  %t29 = trunc i64 %t17 to i32
  %t30 = sext i32 1 to i64
  %t31 = sext i32 %t29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %t37 = icmp ugt i64 %t36, 2147483647
  br i1 %t37, label %L41, label %L42, !prof !0
L41:
  br label %L43
L43:
  %t38 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t38)  ; array object size exceeds INTEGER range
  unreachable
L42:
  %stack.now.39 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.40 = ptrtoint ptr %stack.now.39 to i64
  %frame.reaches = sub i64 %stack.now.addr.40, %t36  ; where this frame reaches
  %stack.floor.42 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.43 = icmp ugt i64 %frame.reaches, %stack.floor.42
  br i1 %stack.fits.43, label %L45, label %L44, !prof !1  ; stack extent probe
L44:
  call void @__ada_stack_check(i64 %t36)  ; storage exhaustion check
  br label %L45
L45:
  %t44 = alloca i8, i64 %t36, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t44)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s11960
  ; [sparrow-strings.adb:17:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t50 = load {ptr, ptr}, ptr %item_s11959
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.53, %a1.last.55
  br i1 %I.range.null, label %L49, label %L46, !prof !5  ; -> loop.exit / loop.init
L46:
  store i32 %a1.first.53, ptr %i_s11961
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L47
L47:
  %t58 = load i32, ptr %i_s11961
  ; [sparrow-strings.adb:18:9]
  ; ASSIGN indexed/slice :=
  %t59 = load {ptr, ptr}, ptr %result_s11960
  %a.data = extractvalue {ptr, ptr} %t59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = load i32, ptr %i_s11961
  %t68 = load {ptr, ptr}, ptr %item_s11959
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t73 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t66, i32 %a1.first.71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L50, label %L51, !prof !0
L50:
  br label %L40  ; arithmetic overflow
L51:
  %t76 = add i32 0, 1
  %t78 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t74, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L52, label %L53, !prof !0
L52:
  br label %L40  ; arithmetic overflow
L53:
  %a.last = sext i32 %t79 to i64
  %t82 = sext i32 %a1.first.63 to i64
  %t83 = sext i32 %a1.last.65 to i64
  %index.offset = sub i64 %a.last, %t82  ; index - first
  %t85 = sub i64 %t83, %t82
  %t86 = add i64 %t85, 1
  %t87 = icmp slt i64 %t86, 1
  %index.room = select i1 %t87, i64 0, i64 %t86  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L54, label %L55, !prof !0
L54:
  br label %L40  ; index check failed
L55:
  %t90 = sext i32 %t79 to i64
  %t91 = sext i32 %a1.first.63 to i64
  %elt.offset = sub nsw i64 %t90, %t91  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; apply Item (symbol)
  %t96 = load {ptr, ptr}, ptr %item_s11959
  %a.data.97 = extractvalue {ptr, ptr} %t96, 0
  %a.bounds.98 = extractvalue {ptr, ptr} %t96, 1
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %t103 = load i32, ptr %i_s11961
  %t104 = sext i32 %t103 to i64
  %t105 = sext i32 %a1.first.100 to i64
  %elt.offset.106 = sub nsw i64 %t104, %t105  ; index - A'FIRST
  %a.elt.addr.107 = getelementptr inbounds i8, ptr %a.data.97, i64 %elt.offset.106  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.107  ; A (I)
  %t109 = sext i8 %a.elt to i32
  %t110 = icmp slt i32 %t109, 0
  br i1 %t110, label %L58, label %L56, !prof !0
L56:
  %t111 = icmp sgt i32 %t109, 255
  br i1 %t111, label %L58, label %L57, !prof !0
L58:
  br label %L40  ; 'VAL
L57:
  %t112 = trunc i32 %t109 to i8
  %t115 = zext i8 %t112 to i32
  %t116 = icmp sge i32 %t115, 0
  %t117 = icmp sle i32 %t115, 255
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L60, label %L59, !prof !1
L59:
  br label %L40  ; bound check
L60:
  store i8 %t112, ptr %a.elt.addr  ; assignment
  br label %L48
L48:
  %I.at.last = icmp eq i32 %t58, %a1.last.55
  br i1 %I.at.last, label %L49, label %L61  ; -> loop.exit / loop.inc
L61:
  %t120 = add nsw i32 %t58, 1
  store i32 %t120, ptr %i_s11961
  br label %L47
L49:
  ; [sparrow-strings.adb:20:7]
  ; RETURN from To_Str
  %t121 = load {ptr, ptr}, ptr %result_s11960
  %a.data.122 = extractvalue {ptr, ptr} %t121, 0
  %a.bounds.123 = extractvalue {ptr, ptr} %t121, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %t128 = sext i32 %a1.first.125 to i64
  %t129 = sext i32 %a1.last.127 to i64
  %t130 = sub i64 %t129, %t128
  %t131 = add i64 %t130, 1
  %t132 = icmp sgt i64 %t128, %t129
  %t133 = select i1 %t132, i64 0, i64 %t131
  %t134 = mul i64 %t133, 1
  %a.block.bytes = add i64 %t134, 8  ; bounds and elements together
  %a.bounds.136 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.137 = getelementptr i8, ptr %a.bounds.136, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.136, ptr %a.bounds.123, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.137, ptr %a.data.122, i64 %t134, i1 false)
  %fat.data.138 = insertvalue {ptr, ptr} undef, ptr %a.data.137, 0
  %fat.139 = insertvalue {ptr, ptr} %fat.data.138, ptr %a.bounds.136, 1
  ret {ptr, ptr} %fat.139
}


; ============================================================
; FUNCTION To_String
  ; [sparrow-strings.adb:27:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %p0) {
entry:
  %item_s11962 = alloca {ptr, ptr}
  %result_s11963 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %i_s11964 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %item_s11962
  ; [sparrow-strings.adb:28:5]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %item_s11962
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
  br i1 %t26, label %L64, label %L65, !prof !0
L64:
  br label %L66
L66:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L65:
  %t29 = trunc i64 %t17 to i32
  %t30 = sext i32 1 to i64
  %t31 = sext i32 %t29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %t37 = icmp ugt i64 %t36, 2147483647
  br i1 %t37, label %L67, label %L68, !prof !0
L67:
  br label %L69
L69:
  %t38 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t38)  ; array object size exceeds INTEGER range
  unreachable
L68:
  %stack.now.39 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.40 = ptrtoint ptr %stack.now.39 to i64
  %frame.reaches = sub i64 %stack.now.addr.40, %t36  ; where this frame reaches
  %stack.floor.42 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.43 = icmp ugt i64 %frame.reaches, %stack.floor.42
  br i1 %stack.fits.43, label %L71, label %L70, !prof !1  ; stack extent probe
L70:
  call void @__ada_stack_check(i64 %t36)  ; storage exhaustion check
  br label %L71
L71:
  %t44 = alloca i8, i64 %t36, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t44)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s11963
  ; [sparrow-strings.adb:30:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t50 = load {ptr, ptr}, ptr %item_s11962
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.53, %a1.last.55
  br i1 %I.range.null, label %L75, label %L72, !prof !5  ; -> loop.exit / loop.init
L72:
  store i32 %a1.first.53, ptr %i_s11964
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L73
L73:
  %t58 = load i32, ptr %i_s11964
  ; [sparrow-strings.adb:31:9]
  ; ASSIGN indexed/slice :=
  %t59 = load {ptr, ptr}, ptr %result_s11963
  %a.data = extractvalue {ptr, ptr} %t59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = load i32, ptr %i_s11964, !range !7
  %t68 = load {ptr, ptr}, ptr %item_s11962
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t73 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t66, i32 %a1.first.71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L76, label %L77, !prof !0
L76:
  br label %L66  ; arithmetic overflow
L77:
  %t76 = add i32 0, 1
  %t78 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t74, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L78, label %L79, !prof !0
L78:
  br label %L66  ; arithmetic overflow
L79:
  %a.last = sext i32 %t79 to i64
  %t82 = sext i32 %a1.first.63 to i64
  %t83 = sext i32 %a1.last.65 to i64
  %index.offset = sub i64 %a.last, %t82  ; index - first
  %t85 = sub i64 %t83, %t82
  %t86 = add i64 %t85, 1
  %t87 = icmp slt i64 %t86, 1
  %index.room = select i1 %t87, i64 0, i64 %t86  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L80, label %L81, !prof !0
L80:
  br label %L66  ; index check failed
L81:
  %t90 = sext i32 %t79 to i64
  %t91 = sext i32 %a1.first.63 to i64
  %elt.offset = sub nsw i64 %t90, %t91  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; [sparrow-strings.adb:31:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Item (symbol)
  %t95 = load {ptr, ptr}, ptr %item_s11962
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = load i32, ptr %i_s11964, !range !7
  %t103 = sext i32 %t102 to i64
  %t104 = sext i32 %a1.first.99 to i64
  %elt.offset.105 = sub nsw i64 %t103, %t104  ; index - A'FIRST
  %a.elt.addr.106 = getelementptr inbounds i8, ptr %a.data.96, i64 %elt.offset.105  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.106  ; A (I)
  %t108 = zext i8 %a.elt to i32
  %t109 = add i32 0, 128
  %t110 = icmp slt i32 %t108, %t109
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L83, label %L84  ; IF expression condition
L83:
  ; apply Item (symbol)
  %t115 = load {ptr, ptr}, ptr %item_s11962
  %a.data.116 = extractvalue {ptr, ptr} %t115, 0
  %a.bounds.117 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t122 = load i32, ptr %i_s11964, !range !7
  %t123 = sext i32 %t122 to i64
  %t124 = sext i32 %a1.first.119 to i64
  %elt.offset.125 = sub nsw i64 %t123, %t124  ; index - A'FIRST
  %a.elt.addr.126 = getelementptr inbounds i8, ptr %a.data.116, i64 %elt.offset.125  ; &A (I)
  %a.elt.127 = load i8, ptr %a.elt.addr.126  ; A (I)
  %t128 = zext i8 %a.elt.127 to i32
  %t129 = icmp slt i32 %t128, 0
  br i1 %t129, label %L87, label %L85, !prof !0
L85:
  %t130 = icmp sgt i32 %t128, 127
  br i1 %t130, label %L87, label %L86, !prof !0
L87:
  br label %L66  ; 'VAL
L86:
  %t131 = trunc i32 %t128 to i8
  br label %L88
L88:
  br label %L82
L84:
  %t132 = add i8 0, 63
  br label %L89
L89:
  br label %L82
L82:
  %t133 = phi i8 [ %t131, %L88 ], [ %t132, %L89 ]
  store i8 %t133, ptr %a.elt.addr  ; assignment
  br label %L74
L74:
  %I.at.last = icmp eq i32 %t58, %a1.last.55
  br i1 %I.at.last, label %L75, label %L90  ; -> loop.exit / loop.inc
L90:
  %t135 = add nsw i32 %t58, 1
  store i32 %t135, ptr %i_s11964
  br label %L73
L75:
  ; [sparrow-strings.adb:33:7]
  ; RETURN from To_String
  %t136 = load {ptr, ptr}, ptr %result_s11963
  %a.data.137 = extractvalue {ptr, ptr} %t136, 0
  %a.bounds.138 = extractvalue {ptr, ptr} %t136, 1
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
  %t149 = mul i64 %t148, 1
  %a.block.bytes = add i64 %t149, 8  ; bounds and elements together
  %a.bounds.151 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.152 = getelementptr i8, ptr %a.bounds.151, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.151, ptr %a.bounds.138, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.152, ptr %a.data.137, i64 %t149, i1 false)
  %fat.data.153 = insertvalue {ptr, ptr} undef, ptr %a.data.152, 0
  %fat.154 = insertvalue {ptr, ptr} %fat.data.153, ptr %a.bounds.151, 1
  ret {ptr, ptr} %fat.154
}


; ============================================================
; FUNCTION Image
  ; [sparrow-strings.adb:40:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %p0) {
entry:
  %item_s11965 = alloca i64
  %text_s11966 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %item_s11965
  ; [sparrow-strings.adb:41:5]
  ; CONST Text : {ptr, ptr}
  %t6 = load i64, ptr %item_s11965
  %t7 = call {ptr, ptr} @__ada_integer_image(i64 %t6)  ; 'IMAGE
  store {ptr, ptr} %t7, ptr %text_s11966  ; the object IS the result
  ; [sparrow-strings.adb:43:7]
  ; RETURN from Image
  ; apply To_Str (function)
  ; [sparrow-strings.adb:43:22]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Text (symbol)
  %t8 = load {ptr, ptr}, ptr %text_s11966
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = load {ptr, ptr}, ptr %text_s11966
  %a.bounds.17 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a.last = sext i32 %a1.first.19 to i64
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t21  ; index - first
  %t24 = sub i64 %t22, %t21
  %t25 = add i64 %t24, 1
  %t26 = icmp slt i64 %t25, 1
  %index.room = select i1 %t26, i64 0, i64 %t25  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L94, label %L95, !prof !0
L94:
  br label %L96
L96:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; index check failed
  unreachable
L95:
  %t30 = sext i32 %a1.first.19 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t35 = add i8 0, 32
  %t36 = icmp eq i8 %a.elt, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L97, label %L98  ; IF expression condition
L97:
  ; apply Text (symbol)
  %t39 = load {ptr, ptr}, ptr %text_s11966
  %a.data.40 = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t47 = load {ptr, ptr}, ptr %text_s11966
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %t51 = add i32 0, 1
  %t53 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.50, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L99, label %L100, !prof !0
L99:
  br label %L96  ; arithmetic overflow
L100:
  %t57 = load {ptr, ptr}, ptr %text_s11966
  %a.bounds.58 = extractvalue {ptr, ptr} %t57, 1
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = icmp slt i32 %t54, %a1.first.43
  %t62 = icmp sgt i32 %t54, %a1.last.45
  %t63 = or i1 %t61, %t62
  %t64 = icmp slt i32 %a1.last.60, %a1.first.43
  %t65 = or i1 %t63, %t64
  %t66 = icmp sgt i32 %a1.last.60, %a1.last.45
  %t67 = or i1 %t65, %t66
  %t68 = icmp sle i32 %t54, %a1.last.60
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L101, label %L102, !prof !0
L101:
  br label %L96  ; slice bound outside array
L102:
  %t70 = sub i32 %t54, %a1.first.43
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.40, i32 %t70  ; &A (slice'FIRST)
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t54, ptr %a1.first.addr.73
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.60, ptr %a1.last.addr.74
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L103
L103:
  br label %L93
L98:
  %t77 = load {ptr, ptr}, ptr %text_s11966
  br label %L104
L104:
  br label %L93
L93:
  %t78 = phi {ptr, ptr} [ %fat, %L103 ], [ %t77, %L104 ]
  %t79 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t78)
  %a.data.80 = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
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
  %a.block.bytes = add i64 %t92, 8  ; bounds and elements together
  %a.bounds.94 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.95 = getelementptr i8, ptr %a.bounds.94, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.94, ptr %a.bounds.81, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.95, ptr %a.data.80, i64 %t92, i1 false)
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %a.data.95, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.94, 1
  ret {ptr, ptr} %fat.97
}


; ============================================================
; FUNCTION Image
  ; [sparrow-strings.adb:46:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__image_s4000210170(i32 %p0) inlinehint {
entry:
  %item_s11967 = alloca i32
  store i32 %p0, ptr %item_s11967
  ; [sparrow-strings.adb:46:56]
  ; RETURN from Image
  ; apply Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %item_s11967
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  %t7 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t6)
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
; FUNCTION Value
  ; [sparrow-strings.adb:52:3]
; ============================================================
define i64 @sparrow__strings__value_s3864825756({ptr, ptr} %p0) inlinehint {
entry:
  %item_s11968 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  store {ptr, ptr} %p0, ptr %item_s11968
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:52:51]
  ; RETURN from Value
  ; apply To_String (function)
  %t8 = load {ptr, ptr}, ptr %item_s11968
  %t9 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t8)
  %t10 = call i64 @__ada_integer_value({ptr, ptr} %t9)
  %t11 = icmp slt i64 %t10, -9223372036854775808
  br i1 %t11, label %L111, label %L109, !prof !0
L109:
  %t12 = icmp sgt i64 %t10, 9223372036854775807
  br i1 %t12, label %L111, label %L110, !prof !0
L111:
  br label %L112
L112:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; 'VALUE
  unreachable
L110:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t10
}


; ============================================================
; FUNCTION To_C
  ; [sparrow-strings.adb:63:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %item_s11971 = alloca {ptr, ptr}
  %t13 = alloca i8
  store {ptr, ptr} %p0, ptr %item_s11971
  ; [sparrow-strings.adb:63:50]
  ; RETURN from To_C
  %t5 = load {ptr, ptr}, ptr %item_s11971
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t5, 0
  store i8 0, ptr %t13
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds.16 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %a.data.21 = extractvalue {ptr, ptr} %fat, 0
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 %a1.first.18 to i64
  %t29 = sext i32 %a1.last.20 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = add i64 %t27, %t33
  %t35 = icmp eq i64 %t27, 0
  %t36 = select i1 %t35, i32 %a1.first.18, i32 %a1.first  ; result low (null-left → right's low)
  %t37 = sext i32 %t36 to i64
  %t38 = add i64 %t37, %t34
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = sext i32 %a1.last.20 to i64
  %t41 = select i1 %t35, i64 %t40, i64 %t39  ; result high (null-left → right's high)
  %t42 = icmp ne i64 %t34, 0
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sgt i64 %t41, %t44
  %t46 = and i1 %t45, %t42  ; upper-bound check (non-null result)
  br i1 %t46, label %L115, label %L116, !prof !0
L115:
  br label %L117
L117:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L116:
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %a.bounds.49 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.50 = getelementptr i8, ptr %a.bounds.49, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.50, ptr %a.data, i64 %t27, i1 false)
  %t51 = getelementptr i8, ptr %a.data.50, i64 %t27
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.21, i64 %t33, i1 false)
  %t52 = trunc i64 %t41 to i32
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  store i32 %t36, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  store i32 %t52, ptr %a1.last.addr.54
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %a.data.50, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr %a.bounds.49, 1
  ret {ptr, ptr} %fat.56
}


; ============================================================
; FUNCTION From_C
  ; [sparrow-strings.adb:65:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64 %p0, i32 %p1) {
entry:
  %item_s11972 = alloca i64
  %length_s11973 = alloca i32
  %result_s11976 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  store i64 %p0, ptr %item_s11972
  store i32 %p1, ptr %length_s11973
  ; [sparrow-strings.adb:67:5]
  ; VAR Result : {ptr, ptr}
  %t5 = load i32, ptr %length_s11973, !range !8
  %t9 = icmp slt i32 1, 1
  %t10 = icmp sgt i32 %t5, 2147483647
  %t11 = or i1 %t9, %t10
  %t12 = icmp sle i32 1, %t5
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L120, label %L121, !prof !0
L120:
  br label %L122
L122:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index range not compatible with index subtype
  unreachable
L121:
  %t16 = sext i32 1 to i64
  %t17 = sext i32 %t5 to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = mul i64 %t21, 1
  %t23 = icmp ugt i64 %t22, 2147483647
  br i1 %t23, label %L123, label %L124, !prof !0
L123:
  br label %L125
L125:
  %t24 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t24)  ; array object size exceeds INTEGER range
  unreachable
L124:
  %stack.now.25 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.26 = ptrtoint ptr %stack.now.25 to i64
  %frame.reaches = sub i64 %stack.now.addr.26, %t22  ; where this frame reaches
  %stack.floor.28 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.29 = icmp ugt i64 %frame.reaches, %stack.floor.28
  br i1 %stack.fits.29, label %L127, label %L126, !prof !1  ; stack extent probe
L126:
  call void @__ada_stack_check(i64 %t22)  ; storage exhaustion check
  br label %L127
L127:
  %t30 = alloca i8, i64 %t22, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t30)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t5, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s11976
  ; [sparrow-strings.adb:69:7]
  ; IF statement
  ; -- evaluate condition
  %t36 = load i64, ptr %item_s11972
  %t38 = icmp eq i64 %t36, 0
  %t39 = zext i1 %t38 to i8
  %t40 = load i32, ptr %length_s11973, !range !8
  %t41 = add i32 0, 0
  %t42 = icmp eq i32 %t40, %t41
  %t43 = zext i1 %t42 to i8
  %t45 = icmp ne i8 %t39, 0
  %t46 = icmp ne i8 %t43, 0
  %t44 = or i1 %t45, %t46
  %t47 = zext i1 %t44 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L129, label %L130  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L129:
  ; [sparrow-strings.adb:69:56]
  ; RETURN from From_C
  %t49 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.50 = insertvalue {ptr, ptr} undef, ptr %t49, 0
  %fat.51 = insertvalue {ptr, ptr} %fat.data.50, ptr @.bnd2, 1
  %a.data = extractvalue {ptr, ptr} %fat.51, 0
  %a.bounds = extractvalue {ptr, ptr} %fat.51, 1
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
  %t64 = mul i64 %t63, 1
  %a.block.bytes = add i64 %t64, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.66, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t64, i1 false)
  %fat.data.68 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.69 = insertvalue {ptr, ptr} %fat.data.68, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.69
L130:
  br label %L128
  ; -- END IF
L128:
  ; [sparrow-strings.adb:70:7]
  ; CALL C_Memcpy
  ; apply C_Memcpy (procedure)
  %t71 = load {ptr, ptr}, ptr %result_s11976
  %a.data.72 = extractvalue {ptr, ptr} %t71, 0
  %t70 = ptrtoint ptr %a.data.72 to i64  ; 'ADDRESS (array data)
  %t73 = load i64, ptr %item_s11972
  ; apply size_t (type conversion)
  %t74 = load i32, ptr %length_s11973, !range !8
  ; bound check omitted: the operands confine the value to size_t
  %t75 = zext i32 %t74 to i64
  call void @memcpy(i64 %t70, i64 %t73, i64 %t75)
  ; [sparrow-strings.adb:71:7]
  ; RETURN from From_C
  %t76 = load {ptr, ptr}, ptr %result_s11976
  %a.data.77 = extractvalue {ptr, ptr} %t76, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = sext i32 %a1.first.80 to i64
  %t84 = sext i32 %a1.last.82 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = mul i64 %t88, 1
  %a.block.bytes.90 = add i64 %t89, 8  ; bounds and elements together
  %a.bounds.91 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.90)
  %a.data.92 = getelementptr i8, ptr %a.bounds.91, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.91, ptr %a.bounds.78, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.92, ptr %a.data.77, i64 %t89, i1 false)
  %fat.data.93 = insertvalue {ptr, ptr} undef, ptr %a.data.92, 0
  %fat.94 = insertvalue {ptr, ptr} %fat.data.93, ptr %a.bounds.91, 1
  ret {ptr, ptr} %fat.94
}


; ============================================================
; FUNCTION From_C
  ; [sparrow-strings.adb:74:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %p0) {
entry:
  %item_s11977 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L132, label %L131, !prof !1  ; stack extent probe
L131:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L132
L132:
  store i64 %p0, ptr %item_s11977
  ; [sparrow-strings.adb:77:7]
  ; RETURN from From_C
  ; [sparrow-strings.adb:77:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i64, ptr %item_s11977
  %t7 = icmp eq i64 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L134, label %L135  ; IF expression condition
L134:
  %t10 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  br label %L136
L136:
  br label %L133
L135:
  ; apply From_C (function)
  %t13 = load i64, ptr %item_s11977
  ; apply NATURAL (type conversion)
  ; apply C_Strlen (function)
  %t14 = load i64, ptr %item_s11977
  %t15 = call i64 @strlen(i64 %t14)
  %t18 = zext i64 %t15 to i128
  %t19 = sext i32 0 to i128
  %t20 = sext i32 2147483647 to i128
  %t21 = icmp sge i128 %t18, %t19
  %t22 = icmp sle i128 %t18, %t20
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L138, label %L137, !prof !1
L137:
  br label %L139
L139:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L138:
  %t25 = trunc i64 %t15 to i32
  %t26 = call {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64 %t13, i32 %t25)
  br label %L140
L140:
  br label %L133
L133:
  %t27 = phi {ptr, ptr} [ %fat, %L136 ], [ %t26, %L140 ]
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = sext i32 %a1.first to i64
  %t35 = sext i32 %a1.last to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = mul i64 %t39, 1
  %a.block.bytes = add i64 %t40, 8  ; bounds and elements together
  %a.bounds.42 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.43 = getelementptr i8, ptr %a.bounds.42, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.42, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.43, ptr %a.data, i64 %t40, i1 false)
  %fat.data.44 = insertvalue {ptr, ptr} undef, ptr %a.data.43, 0
  %fat.45 = insertvalue {ptr, ptr} %fat.data.44, ptr %a.bounds.42, 1
  ret {ptr, ptr} %fat.45
}


; ============================================================
; FUNCTION To_Lower
  ; [sparrow-strings.adb:84:3]
; ============================================================
define i8 @sparrow__strings__to_lower_s3252237061(i8 %p0) inlinehint {
entry:
  %item_s11980 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L142, label %L141, !prof !1  ; stack extent probe
L141:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L142
L142:
  store i8 %p0, ptr %item_s11980
  ; [sparrow-strings.adb:84:51]
  ; RETURN from To_Lower
  ; [sparrow-strings.adb:84:51]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Upper (function)
  %t5 = load i8, ptr %item_s11980
  %t8 = zext i8 %t5 to i32
  %t9 = icmp sge i32 %t8, 0
  %t10 = icmp sle i32 %t8, 255
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L145, label %L144, !prof !1
L144:
  br label %L146
L146:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L145:
  %t13 = call i8 @sparrow__strings__is_upper_s3819386617(i8 %t5)
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L147, label %L148  ; IF expression condition
L147:
  %t17 = load i8, ptr %item_s11980
  %t18 = zext i8 %t17 to i32
  %t19 = add i32 0, 32
  %t21 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t18, i32 %t19)
  %t22 = extractvalue {i32, i1} %t21, 0
  %t23 = extractvalue {i32, i1} %t21, 1
  br i1 %t23, label %L149, label %L150, !prof !0
L149:
  br label %L146  ; arithmetic overflow
L150:
  %t24 = icmp slt i32 %t22, 0
  br i1 %t24, label %L153, label %L151, !prof !0
L151:
  %t25 = icmp sgt i32 %t22, 255
  br i1 %t25, label %L153, label %L152, !prof !0
L153:
  br label %L146  ; 'VAL
L152:
  %t26 = trunc i32 %t22 to i8
  br label %L154
L154:
  br label %L143
L148:
  %t27 = load i8, ptr %item_s11980
  br label %L155
L155:
  br label %L143
L143:
  %t28 = phi i8 [ %t26, %L154 ], [ %t27, %L155 ]
  %t31 = zext i8 %t28 to i32
  %t32 = icmp sge i32 %t31, 0
  %t33 = icmp sle i32 %t31, 255
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L157, label %L156, !prof !1
L156:
  br label %L146  ; bound check
L157:
  ret i8 %t28
}


; ============================================================
; FUNCTION To_Upper
  ; [sparrow-strings.adb:85:3]
; ============================================================
define i8 @sparrow__strings__to_upper_s3252237061(i8 %p0) inlinehint {
entry:
  %item_s11981 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L159, label %L158, !prof !1  ; stack extent probe
L158:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L159
L159:
  store i8 %p0, ptr %item_s11981
  ; [sparrow-strings.adb:85:51]
  ; RETURN from To_Upper
  ; [sparrow-strings.adb:85:51]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Lower (function)
  %t5 = load i8, ptr %item_s11981
  %t8 = zext i8 %t5 to i32
  %t9 = icmp sge i32 %t8, 0
  %t10 = icmp sle i32 %t8, 255
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L162, label %L161, !prof !1
L161:
  br label %L163
L163:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L162:
  %t13 = call i8 @sparrow__strings__is_lower_s3819386617(i8 %t5)
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L164, label %L165  ; IF expression condition
L164:
  %t17 = load i8, ptr %item_s11981
  %t18 = zext i8 %t17 to i32
  %t19 = add i32 0, 32
  %t21 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t18, i32 %t19)
  %t22 = extractvalue {i32, i1} %t21, 0
  %t23 = extractvalue {i32, i1} %t21, 1
  br i1 %t23, label %L166, label %L167, !prof !0
L166:
  br label %L163  ; arithmetic overflow
L167:
  %t24 = icmp slt i32 %t22, 0
  br i1 %t24, label %L170, label %L168, !prof !0
L168:
  %t25 = icmp sgt i32 %t22, 255
  br i1 %t25, label %L170, label %L169, !prof !0
L170:
  br label %L163  ; 'VAL
L169:
  %t26 = trunc i32 %t22 to i8
  br label %L171
L171:
  br label %L160
L165:
  %t27 = load i8, ptr %item_s11981
  br label %L172
L172:
  br label %L160
L160:
  %t28 = phi i8 [ %t26, %L171 ], [ %t27, %L172 ]
  %t31 = zext i8 %t28 to i32
  %t32 = icmp sge i32 %t31, 0
  %t33 = icmp sle i32 %t31, 255
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L174, label %L173, !prof !1
L173:
  br label %L163  ; bound check
L174:
  ret i8 %t28
}


; ============================================================
; FUNCTION To_Lower
  ; [sparrow-strings.adb:87:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %p0) {
entry:
  %item_s11982 = alloca {ptr, ptr}
  %result_s11983 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %i_s11984 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L176, label %L175, !prof !1  ; stack extent probe
L175:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L176
L176:
  store {ptr, ptr} %p0, ptr %item_s11982
  ; [sparrow-strings.adb:88:5]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %item_s11982
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t11 = load {ptr, ptr}, ptr %item_s11982
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp slt i32 %a1.first, 1
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %a1.first, %a1.last
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; index range not compatible with index subtype
  unreachable
L178:
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 1
  %t30 = icmp ugt i64 %t29, 2147483647
  br i1 %t30, label %L180, label %L181, !prof !0
L180:
  br label %L182
L182:
  %t31 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t31)  ; array object size exceeds INTEGER range
  unreachable
L181:
  %stack.now.32 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.33 = ptrtoint ptr %stack.now.32 to i64
  %frame.reaches = sub i64 %stack.now.addr.33, %t29  ; where this frame reaches
  %stack.floor.35 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.36 = icmp ugt i64 %frame.reaches, %stack.floor.35
  br i1 %stack.fits.36, label %L184, label %L183, !prof !1  ; stack extent probe
L183:
  call void @__ada_stack_check(i64 %t29)  ; storage exhaustion check
  br label %L184
L184:
  %t37 = alloca i8, i64 %t29, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t37)
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.39
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.40
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s11983
  ; [sparrow-strings.adb:90:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t43 = load {ptr, ptr}, ptr %item_s11982
  %a.bounds.44 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.46, %a1.last.48
  br i1 %I.range.null, label %L188, label %L185, !prof !5  ; -> loop.exit / loop.init
L185:
  store i32 %a1.first.46, ptr %i_s11984
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L186
L186:
  %t51 = load i32, ptr %i_s11984
  ; [sparrow-strings.adb:90:32]
  ; ASSIGN indexed/slice :=
  %t52 = load {ptr, ptr}, ptr %result_s11983
  %a.data = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = load i32, ptr %i_s11984, !range !7
  %a.last = sext i32 %t59 to i64
  %t61 = sext i32 %a1.first.56 to i64
  %t62 = sext i32 %a1.last.58 to i64
  %index.offset = sub i64 %a.last, %t61  ; index - first
  %t64 = sub i64 %t62, %t61
  %t65 = add i64 %t64, 1
  %t66 = icmp slt i64 %t65, 1
  %index.room = select i1 %t66, i64 0, i64 %t65  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L189, label %L190, !prof !0
L189:
  br label %L179  ; index check failed
L190:
  %t69 = sext i32 %t59 to i64
  %t70 = sext i32 %a1.first.56 to i64
  %elt.offset = sub nsw i64 %t69, %t70  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; apply To_Lower (function)
  ; apply Item (symbol)
  %t73 = load {ptr, ptr}, ptr %item_s11982
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = load i32, ptr %i_s11984, !range !7
  %t81 = sext i32 %t80 to i64
  %t82 = sext i32 %a1.first.77 to i64
  %elt.offset.83 = sub nsw i64 %t81, %t82  ; index - A'FIRST
  %a.elt.addr.84 = getelementptr inbounds i8, ptr %a.data.74, i64 %elt.offset.83  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.84  ; A (I)
  %t88 = zext i8 %a.elt to i32
  %t89 = icmp sge i32 %t88, 0
  %t90 = icmp sle i32 %t88, 255
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L192, label %L191, !prof !1
L191:
  br label %L179  ; bound check
L192:
  %t92 = call i8 @sparrow__strings__to_lower_s3252237061(i8 %a.elt)
  ; bound check omitted: the operands confine the value to Char
  store i8 %t92, ptr %a.elt.addr  ; assignment
  br label %L187
L187:
  %I.at.last = icmp eq i32 %t51, %a1.last.48
  br i1 %I.at.last, label %L188, label %L193  ; -> loop.exit / loop.inc
L193:
  %t94 = add nsw i32 %t51, 1
  store i32 %t94, ptr %i_s11984
  br label %L186
L188:
  ; [sparrow-strings.adb:91:7]
  ; RETURN from To_Lower
  %t95 = load {ptr, ptr}, ptr %result_s11983
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = sext i32 %a1.first.99 to i64
  %t103 = sext i32 %a1.last.101 to i64
  %t104 = sub i64 %t103, %t102
  %t105 = add i64 %t104, 1
  %t106 = icmp sgt i64 %t102, %t103
  %t107 = select i1 %t106, i64 0, i64 %t105
  %t108 = mul i64 %t107, 1
  %a.block.bytes = add i64 %t108, 8  ; bounds and elements together
  %a.bounds.110 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.111 = getelementptr i8, ptr %a.bounds.110, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.110, ptr %a.bounds.97, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.111, ptr %a.data.96, i64 %t108, i1 false)
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %a.data.111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr %a.bounds.110, 1
  ret {ptr, ptr} %fat.113
}


; ============================================================
; FUNCTION To_Upper
  ; [sparrow-strings.adb:94:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__to_upper_s2511072277({ptr, ptr} %p0) {
entry:
  %item_s11985 = alloca {ptr, ptr}
  %result_s11986 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %i_s11987 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L195, label %L194, !prof !1  ; stack extent probe
L194:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L195
L195:
  store {ptr, ptr} %p0, ptr %item_s11985
  ; [sparrow-strings.adb:95:5]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %item_s11985
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t11 = load {ptr, ptr}, ptr %item_s11985
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp slt i32 %a1.first, 1
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %a1.first, %a1.last
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L196, label %L197, !prof !0
L196:
  br label %L198
L198:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; index range not compatible with index subtype
  unreachable
L197:
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 1
  %t30 = icmp ugt i64 %t29, 2147483647
  br i1 %t30, label %L199, label %L200, !prof !0
L199:
  br label %L201
L201:
  %t31 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t31)  ; array object size exceeds INTEGER range
  unreachable
L200:
  %stack.now.32 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.33 = ptrtoint ptr %stack.now.32 to i64
  %frame.reaches = sub i64 %stack.now.addr.33, %t29  ; where this frame reaches
  %stack.floor.35 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.36 = icmp ugt i64 %frame.reaches, %stack.floor.35
  br i1 %stack.fits.36, label %L203, label %L202, !prof !1  ; stack extent probe
L202:
  call void @__ada_stack_check(i64 %t29)  ; storage exhaustion check
  br label %L203
L203:
  %t37 = alloca i8, i64 %t29, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t37)
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.39
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.40
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s11986
  ; [sparrow-strings.adb:97:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t43 = load {ptr, ptr}, ptr %item_s11985
  %a.bounds.44 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.46, %a1.last.48
  br i1 %I.range.null, label %L207, label %L204, !prof !5  ; -> loop.exit / loop.init
L204:
  store i32 %a1.first.46, ptr %i_s11987
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L205
L205:
  %t51 = load i32, ptr %i_s11987
  ; [sparrow-strings.adb:97:32]
  ; ASSIGN indexed/slice :=
  %t52 = load {ptr, ptr}, ptr %result_s11986
  %a.data = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = load i32, ptr %i_s11987, !range !7
  %a.last = sext i32 %t59 to i64
  %t61 = sext i32 %a1.first.56 to i64
  %t62 = sext i32 %a1.last.58 to i64
  %index.offset = sub i64 %a.last, %t61  ; index - first
  %t64 = sub i64 %t62, %t61
  %t65 = add i64 %t64, 1
  %t66 = icmp slt i64 %t65, 1
  %index.room = select i1 %t66, i64 0, i64 %t65  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L208, label %L209, !prof !0
L208:
  br label %L198  ; index check failed
L209:
  %t69 = sext i32 %t59 to i64
  %t70 = sext i32 %a1.first.56 to i64
  %elt.offset = sub nsw i64 %t69, %t70  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; apply To_Upper (function)
  ; apply Item (symbol)
  %t73 = load {ptr, ptr}, ptr %item_s11985
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = load i32, ptr %i_s11987, !range !7
  %t81 = sext i32 %t80 to i64
  %t82 = sext i32 %a1.first.77 to i64
  %elt.offset.83 = sub nsw i64 %t81, %t82  ; index - A'FIRST
  %a.elt.addr.84 = getelementptr inbounds i8, ptr %a.data.74, i64 %elt.offset.83  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.84  ; A (I)
  %t88 = zext i8 %a.elt to i32
  %t89 = icmp sge i32 %t88, 0
  %t90 = icmp sle i32 %t88, 255
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L211, label %L210, !prof !1
L210:
  br label %L198  ; bound check
L211:
  %t92 = call i8 @sparrow__strings__to_upper_s3252237061(i8 %a.elt)
  ; bound check omitted: the operands confine the value to Char
  store i8 %t92, ptr %a.elt.addr  ; assignment
  br label %L206
L206:
  %I.at.last = icmp eq i32 %t51, %a1.last.48
  br i1 %I.at.last, label %L207, label %L212  ; -> loop.exit / loop.inc
L212:
  %t94 = add nsw i32 %t51, 1
  store i32 %t94, ptr %i_s11987
  br label %L205
L207:
  ; [sparrow-strings.adb:98:7]
  ; RETURN from To_Upper
  %t95 = load {ptr, ptr}, ptr %result_s11986
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = sext i32 %a1.first.99 to i64
  %t103 = sext i32 %a1.last.101 to i64
  %t104 = sub i64 %t103, %t102
  %t105 = add i64 %t104, 1
  %t106 = icmp sgt i64 %t102, %t103
  %t107 = select i1 %t106, i64 0, i64 %t105
  %t108 = mul i64 %t107, 1
  %a.block.bytes = add i64 %t108, 8  ; bounds and elements together
  %a.bounds.110 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.111 = getelementptr i8, ptr %a.bounds.110, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.110, ptr %a.bounds.97, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.111, ptr %a.data.96, i64 %t108, i1 false)
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %a.data.111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr %a.bounds.110, 1
  ret {ptr, ptr} %fat.113
}


; ============================================================
; FUNCTION Index
  ; [sparrow-strings.adb:105:3]
; ============================================================
define i32 @sparrow__strings__index_s3792999481({ptr, ptr} %p0, {ptr, ptr} %p1, i8 %p2) {
entry:
  %source_s11988 = alloca {ptr, ptr}
  %pattern_s11989 = alloca {ptr, ptr}
  %going_s11990 = alloca i8
  %i_s11991 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t154 = alloca i1  ; whether the elements agree
  %i_s11992 = alloca i32  ; loop parameter
  %a.bounds.slot.254 = alloca [2 x i32]  ; bounds for 1 dims
  %t288 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L214, label %L213, !prof !1  ; stack extent probe
L213:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L214
L214:
  store {ptr, ptr} %p0, ptr %source_s11988
  store {ptr, ptr} %p1, ptr %pattern_s11989
  store i8 %p2, ptr %going_s11990
  ; [sparrow-strings.adb:107:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %pattern_s11989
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
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L216, label %L217  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L216:
  ; [sparrow-strings.adb:107:34]
  ; RAISE constraint_error
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; raise statement
  unreachable
L217:
  br label %L215
  ; -- END IF
L215:
  ; [sparrow-strings.adb:108:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load i8, ptr %going_s11990, !range !9
  %t26 = icmp eq i8 %t24, 0
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L219, label %L220  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L219:
  ; [sparrow-strings.adb:109:9]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t30 = load {ptr, ptr}, ptr %source_s11988
  %a.bounds.31 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %t35 = load {ptr, ptr}, ptr %source_s11988
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t40 = load {ptr, ptr}, ptr %pattern_s11989
  %a.bounds.41 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = sext i32 %a1.first.43 to i64
  %t47 = sext i32 %a1.last.45 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t53 = sext i32 %a1.last.38 to i64
  %t54 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t53, i64 %t51)
  %t55 = extractvalue {i64, i1} %t54, 0
  %t56 = extractvalue {i64, i1} %t54, 1
  br i1 %t56, label %L221, label %L222, !prof !0
L221:
  br label %L223
L223:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t57)  ; arithmetic overflow
  unreachable
L222:
  %t58 = add i32 0, 1
  %t60 = sext i32 %t58 to i64
  %t61 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t55, i64 %t60)
  %t62 = extractvalue {i64, i1} %t61, 0
  %t63 = extractvalue {i64, i1} %t61, 1
  br i1 %t63, label %L224, label %L225, !prof !0
L224:
  br label %L223  ; arithmetic overflow
L225:
  %t66 = sext i32 -2147483648 to i64
  %t67 = sext i32 2147483647 to i64
  %t68 = icmp sge i64 %t62, %t66
  %t69 = icmp sle i64 %t62, %t67
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L227, label %L226, !prof !1
L226:
  br label %L223  ; bound check
L227:
  %t71 = trunc i64 %t62 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.33, %t71
  br i1 %I.range.null, label %L231, label %L228, !prof !5  ; -> loop.exit / loop.init
L228:
  store i32 %a1.first.33, ptr %i_s11991
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L229
L229:
  %t74 = load i32, ptr %i_s11991
  ; [sparrow-strings.adb:110:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t75 = load {ptr, ptr}, ptr %source_s11988
  %a.data = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = load i32, ptr %i_s11991, !range !7
  %t83 = load i32, ptr %i_s11991, !range !7
  %t85 = load {ptr, ptr}, ptr %pattern_s11989
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t98 = sext i32 %t83 to i64
  %t99 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t98, i64 %t96)
  %t100 = extractvalue {i64, i1} %t99, 0
  %t101 = extractvalue {i64, i1} %t99, 1
  br i1 %t101, label %L233, label %L234, !prof !0
L233:
  br label %L223  ; arithmetic overflow
L234:
  %t102 = add i32 0, 1
  %t104 = sext i32 %t102 to i64
  %t105 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t100, i64 %t104)
  %t106 = extractvalue {i64, i1} %t105, 0
  %t107 = extractvalue {i64, i1} %t105, 1
  br i1 %t107, label %L235, label %L236, !prof !0
L235:
  br label %L223  ; arithmetic overflow
L236:
  %t108 = trunc i64 %t106 to i32
  %t109 = icmp slt i32 %t82, %a1.first.79
  %t110 = icmp sgt i32 %t82, %a1.last.81
  %t111 = or i1 %t109, %t110
  %t112 = icmp slt i32 %t108, %a1.first.79
  %t113 = or i1 %t111, %t112
  %t114 = icmp sgt i32 %t108, %a1.last.81
  %t115 = or i1 %t113, %t114
  %t116 = icmp sle i32 %t82, %t108
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L237, label %L238, !prof !0
L237:
  br label %L223  ; slice bound outside array
L238:
  %t118 = sub i32 %t82, %a1.first.79
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t118  ; &A (slice'FIRST)
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t82, ptr %a1.first.addr.121
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t108, ptr %a1.last.addr.122
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t125 = load {ptr, ptr}, ptr %pattern_s11989
  %a.bounds.126 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %t131 = sext i32 %a1.first.128 to i64
  %t132 = sext i32 %a1.last.130 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %a.bounds.137 = extractvalue {ptr, ptr} %t125, 1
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
  %t148 = icmp eq i64 %t136, %t147
  %a.data.149 = extractvalue {ptr, ptr} %fat, 0
  %a.data.150 = extractvalue {ptr, ptr} %t125, 0
  %t151 = icmp eq i64 %t136, 0
  %t152 = icmp eq i64 %t147, 0
  %t153 = and i1 %t151, %t152
  store i1 %t148, ptr %t154
  br i1 %t148, label %L239, label %L240
L239:
  %t155 = call i32 @memcmp (ptr %a.data.149, ptr %a.data.150, i64 %t136)
  %t156 = icmp eq i32 %t155, 0
  store i1 %t156, ptr %t154
  br label %L240
L240:
  %t157 = load i1, ptr %t154
  %t158 = or i1 %t153, %t157
  %t159 = zext i1 %t158 to i8
  %t160 = icmp ne i8 %t159, 0
  br i1 %t160, label %L241, label %L242  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L241:
  ; [sparrow-strings.adb:110:64]
  ; RETURN from Index
  %t161 = load i32, ptr %i_s11991, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t161
L242:
  br label %L232
  ; -- END IF
L232:
  br label %L230
L230:
  %I.at.last = icmp eq i32 %t74, %t71
  br i1 %I.at.last, label %L231, label %L243  ; -> loop.exit / loop.inc
L243:
  %t163 = add nsw i32 %t74, 1
  store i32 %t163, ptr %i_s11991
  br label %L229
L231:
  br label %L218
L220:
  ; -- ELSE branch
  ; [sparrow-strings.adb:113:9]
  ; FOR I IN REVERSE ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t165 = load {ptr, ptr}, ptr %source_s11988
  %a.bounds.166 = extractvalue {ptr, ptr} %t165, 1
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %t170 = load {ptr, ptr}, ptr %source_s11988
  %a.bounds.171 = extractvalue {ptr, ptr} %t170, 1
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  %a1.last.173 = load i32, ptr %a1.last.addr.172
  %t175 = load {ptr, ptr}, ptr %pattern_s11989
  %a.bounds.176 = extractvalue {ptr, ptr} %t175, 1
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %a.bounds.176, i32 0
  %a1.first.178 = load i32, ptr %a1.first.addr.177
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.176, i32 1
  %a1.last.180 = load i32, ptr %a1.last.addr.179
  %t181 = sext i32 %a1.first.178 to i64
  %t182 = sext i32 %a1.last.180 to i64
  %t183 = sub i64 %t182, %t181
  %t184 = add i64 %t183, 1
  %t185 = icmp sgt i64 %t181, %t182
  %t186 = select i1 %t185, i64 0, i64 %t184
  %t188 = sext i32 %a1.last.173 to i64
  %t189 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t188, i64 %t186)
  %t190 = extractvalue {i64, i1} %t189, 0
  %t191 = extractvalue {i64, i1} %t189, 1
  br i1 %t191, label %L244, label %L245, !prof !0
L244:
  br label %L223  ; arithmetic overflow
L245:
  %t192 = add i32 0, 1
  %t194 = sext i32 %t192 to i64
  %t195 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t190, i64 %t194)
  %t196 = extractvalue {i64, i1} %t195, 0
  %t197 = extractvalue {i64, i1} %t195, 1
  br i1 %t197, label %L246, label %L247, !prof !0
L246:
  br label %L223  ; arithmetic overflow
L247:
  %t200 = sext i32 -2147483648 to i64
  %t201 = sext i32 2147483647 to i64
  %t202 = icmp sge i64 %t196, %t200
  %t203 = icmp sle i64 %t196, %t201
  %t204 = and i1 %t202, %t203
  br i1 %t204, label %L249, label %L248, !prof !1
L248:
  br label %L223  ; bound check
L249:
  %t205 = trunc i64 %t196 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null.206 = icmp sgt i32 %a1.first.168, %t205
  br i1 %I.range.null.206, label %L253, label %L250, !prof !5  ; -> loop.exit / loop.init
L250:
  store i32 %t205, ptr %i_s11992
  %iteration.mark.207 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L251
L251:
  %t208 = load i32, ptr %i_s11992
  ; [sparrow-strings.adb:114:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t209 = load {ptr, ptr}, ptr %source_s11988
  %a.data.210 = extractvalue {ptr, ptr} %t209, 0
  %a.bounds.211 = extractvalue {ptr, ptr} %t209, 1
  %a1.first.addr.212 = getelementptr inbounds i32, ptr %a.bounds.211, i32 0
  %a1.first.213 = load i32, ptr %a1.first.addr.212
  %a1.last.addr.214 = getelementptr inbounds i32, ptr %a.bounds.211, i32 1
  %a1.last.215 = load i32, ptr %a1.last.addr.214
  %t216 = load i32, ptr %i_s11992, !range !7
  %t217 = load i32, ptr %i_s11992, !range !7
  %t219 = load {ptr, ptr}, ptr %pattern_s11989
  %a.bounds.220 = extractvalue {ptr, ptr} %t219, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.224 = load i32, ptr %a1.last.addr.223
  %t225 = sext i32 %a1.first.222 to i64
  %t226 = sext i32 %a1.last.224 to i64
  %t227 = sub i64 %t226, %t225
  %t228 = add i64 %t227, 1
  %t229 = icmp sgt i64 %t225, %t226
  %t230 = select i1 %t229, i64 0, i64 %t228
  %t232 = sext i32 %t217 to i64
  %t233 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t232, i64 %t230)
  %t234 = extractvalue {i64, i1} %t233, 0
  %t235 = extractvalue {i64, i1} %t233, 1
  br i1 %t235, label %L255, label %L256, !prof !0
L255:
  br label %L223  ; arithmetic overflow
L256:
  %t236 = add i32 0, 1
  %t238 = sext i32 %t236 to i64
  %t239 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t234, i64 %t238)
  %t240 = extractvalue {i64, i1} %t239, 0
  %t241 = extractvalue {i64, i1} %t239, 1
  br i1 %t241, label %L257, label %L258, !prof !0
L257:
  br label %L223  ; arithmetic overflow
L258:
  %t242 = trunc i64 %t240 to i32
  %t243 = icmp slt i32 %t216, %a1.first.213
  %t244 = icmp sgt i32 %t216, %a1.last.215
  %t245 = or i1 %t243, %t244
  %t246 = icmp slt i32 %t242, %a1.first.213
  %t247 = or i1 %t245, %t246
  %t248 = icmp sgt i32 %t242, %a1.last.215
  %t249 = or i1 %t247, %t248
  %t250 = icmp sle i32 %t216, %t242
  %t251 = and i1 %t249, %t250
  br i1 %t251, label %L259, label %L260, !prof !0
L259:
  br label %L223  ; slice bound outside array
L260:
  %t252 = sub i32 %t216, %a1.first.213
  %slice.data.253 = getelementptr inbounds [1 x i8], ptr %a.data.210, i32 %t252  ; &A (slice'FIRST)
  %a1.first.addr.255 = getelementptr inbounds i32, ptr %a.bounds.slot.254, i32 0
  store i32 %t216, ptr %a1.first.addr.255
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds.slot.254, i32 1
  store i32 %t242, ptr %a1.last.addr.256
  %fat.data.257 = insertvalue {ptr, ptr} undef, ptr %slice.data.253, 0
  %fat.258 = insertvalue {ptr, ptr} %fat.data.257, ptr %a.bounds.slot.254, 1
  %t259 = load {ptr, ptr}, ptr %pattern_s11989
  %a.bounds.260 = extractvalue {ptr, ptr} %fat.258, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %t265 = sext i32 %a1.first.262 to i64
  %t266 = sext i32 %a1.last.264 to i64
  %t267 = sub i64 %t266, %t265
  %t268 = add i64 %t267, 1
  %t269 = icmp sgt i64 %t265, %t266
  %t270 = select i1 %t269, i64 0, i64 %t268
  %a.bounds.271 = extractvalue {ptr, ptr} %t259, 1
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
  %t282 = icmp eq i64 %t270, %t281
  %a.data.283 = extractvalue {ptr, ptr} %fat.258, 0
  %a.data.284 = extractvalue {ptr, ptr} %t259, 0
  %t285 = icmp eq i64 %t270, 0
  %t286 = icmp eq i64 %t281, 0
  %t287 = and i1 %t285, %t286
  store i1 %t282, ptr %t288
  br i1 %t282, label %L261, label %L262
L261:
  %t289 = call i32 @memcmp (ptr %a.data.283, ptr %a.data.284, i64 %t270)
  %t290 = icmp eq i32 %t289, 0
  store i1 %t290, ptr %t288
  br label %L262
L262:
  %t291 = load i1, ptr %t288
  %t292 = or i1 %t287, %t291
  %t293 = zext i1 %t292 to i8
  %t294 = icmp ne i8 %t293, 0
  br i1 %t294, label %L263, label %L264  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L263:
  ; [sparrow-strings.adb:114:64]
  ; RETURN from Index
  %t295 = load i32, ptr %i_s11992, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t295
L264:
  br label %L254
  ; -- END IF
L254:
  br label %L252
L252:
  %I.at.last.296 = icmp eq i32 %t208, %a1.first.168
  br i1 %I.at.last.296, label %L253, label %L265  ; -> loop.exit / loop.inc
L265:
  %t297 = sub nsw i32 %t208, 1
  store i32 %t297, ptr %i_s11992
  br label %L251
L253:
  br label %L218
  ; -- END IF
L218:
  ; [sparrow-strings.adb:117:7]
  ; RETURN from Index
  %t298 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t298
}


; ============================================================
; FUNCTION Index
  ; [sparrow-strings.adb:120:3]
; ============================================================
define i32 @sparrow__strings__index_s4229855066({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2, i8 %p3) {
entry:
  %source_s11993 = alloca {ptr, ptr}
  %pattern_s11994 = alloca {ptr, ptr}
  %from_s11995 = alloca i32
  %going_s11996 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.100 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %source_s11993
  store {ptr, ptr} %p1, ptr %pattern_s11994
  store i32 %p2, ptr %from_s11995
  store i8 %p3, ptr %going_s11996
  ; [sparrow-strings.adb:122:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %source_s11993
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
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L269, label %L270  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L269:
  ; [sparrow-strings.adb:122:33]
  ; RETURN from Index
  %t23 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t23
L270:
  br label %L268
  ; -- END IF
L268:
  ; [sparrow-strings.adb:123:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load i32, ptr %from_s11995, !range !7
  %t25 = load {ptr, ptr}, ptr %source_s11993
  %a.bounds.26 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %t31 = icmp sge i32 %t24, %a1.first.28
  %t32 = icmp sle i32 %t24, %a1.last.30
  %t33 = and i1 %t31, %t32
  %t34 = xor i1 %t33, 1
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L272, label %L273  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L272:
  ; [sparrow-strings.adb:123:40]
  ; RAISE constraint_error
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; raise statement
  unreachable
L273:
  br label %L271
  ; -- END IF
L271:
  ; [sparrow-strings.adb:124:7]
  ; RETURN from Index
  ; [sparrow-strings.adb:124:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t38 = load i8, ptr %going_s11996, !range !9
  %t40 = icmp eq i8 %t38, 0
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L275, label %L276  ; IF expression condition
L275:
  ; apply Index (function)
  ; apply Source (symbol)
  %t43 = load {ptr, ptr}, ptr %source_s11993
  %a.data = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = load i32, ptr %from_s11995, !range !7
  %t52 = load {ptr, ptr}, ptr %source_s11993
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  %t56 = icmp slt i32 %t50, %a1.first.47
  %t57 = icmp sgt i32 %t50, %a1.last.49
  %t58 = or i1 %t56, %t57
  %t59 = icmp slt i32 %a1.last.55, %a1.first.47
  %t60 = or i1 %t58, %t59
  %t61 = icmp sgt i32 %a1.last.55, %a1.last.49
  %t62 = or i1 %t60, %t61
  %t63 = icmp sle i32 %t50, %a1.last.55
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L277, label %L278, !prof !0
L277:
  br label %L279
L279:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; slice bound outside array
  unreachable
L278:
  %t66 = sub i32 %t50, %a1.first.47
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t66  ; &A (slice'FIRST)
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t50, ptr %a1.first.addr.69
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.55, ptr %a1.last.addr.70
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t73 = load {ptr, ptr}, ptr %pattern_s11994
  %t75 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %fat, {ptr, ptr} %t73, i8 0)
  br label %L280
L280:
  br label %L274
L276:
  ; apply Index (function)
  ; apply Source (symbol)
  %t76 = load {ptr, ptr}, ptr %source_s11993
  %a.data.77 = extractvalue {ptr, ptr} %t76, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t84 = load {ptr, ptr}, ptr %source_s11993
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %t88 = load i32, ptr %from_s11995, !range !7
  %t89 = icmp slt i32 %a1.first.87, %a1.first.80
  %t90 = icmp sgt i32 %a1.first.87, %a1.last.82
  %t91 = or i1 %t89, %t90
  %t92 = icmp slt i32 %t88, %a1.first.80
  %t93 = or i1 %t91, %t92
  %t94 = icmp sgt i32 %t88, %a1.last.82
  %t95 = or i1 %t93, %t94
  %t96 = icmp sle i32 %a1.first.87, %t88
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L281, label %L282, !prof !0
L281:
  br label %L279  ; slice bound outside array
L282:
  %t98 = sub i32 %a1.first.87, %a1.first.80
  %slice.data.99 = getelementptr inbounds [1 x i8], ptr %a.data.77, i32 %t98  ; &A (slice'FIRST)
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.slot.100, i32 0
  store i32 %a1.first.87, ptr %a1.first.addr.101
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.slot.100, i32 1
  store i32 %t88, ptr %a1.last.addr.102
  %fat.data.103 = insertvalue {ptr, ptr} undef, ptr %slice.data.99, 0
  %fat.104 = insertvalue {ptr, ptr} %fat.data.103, ptr %a.bounds.slot.100, 1
  %t105 = load {ptr, ptr}, ptr %pattern_s11994
  %t107 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %fat.104, {ptr, ptr} %t105, i8 1)
  br label %L283
L283:
  br label %L274
L274:
  %t108 = phi i32 [ %t75, %L280 ], [ %t107, %L283 ]
  ret i32 %t108
}


; ============================================================
; FUNCTION Index
  ; [sparrow-strings.adb:128:3]
; ============================================================
define i32 @sparrow__strings__index_s2386504720({ptr, ptr} %p0, i8 %p1, i8 %p2) nounwind uwtable {
entry:
  %source_s11997 = alloca {ptr, ptr}
  %item_s11998 = alloca i8
  %going_s11999 = alloca i8
  %i_s12000 = alloca i32  ; loop parameter
  %i_s12001 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %source_s11997
  store i8 %p1, ptr %item_s11998
  store i8 %p2, ptr %going_s11999
  ; [sparrow-strings.adb:130:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr %going_s11999, !range !9
  %t7 = icmp eq i8 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L287, label %L288  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L287:
  ; [sparrow-strings.adb:131:9]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t10 = load {ptr, ptr}, ptr %source_s11997
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %I.range.null, label %L292, label %L289, !prof !5  ; -> loop.exit / loop.init
L289:
  store i32 %a1.first, ptr %i_s12000
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L290
L290:
  %t18 = load i32, ptr %i_s12000
  ; [sparrow-strings.adb:132:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t19 = load {ptr, ptr}, ptr %source_s11997
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds.21 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr.22 = getelementptr inbounds i32, ptr %a.bounds.21, i32 0
  %a1.first.23 = load i32, ptr %a1.first.addr.22
  %a1.last.addr.24 = getelementptr inbounds i32, ptr %a.bounds.21, i32 1
  %a1.last.25 = load i32, ptr %a1.last.addr.24
  %t26 = load i32, ptr %i_s12000, !range !7
  %t27 = sext i32 %t26 to i64
  %t28 = sext i32 %a1.first.23 to i64
  %elt.offset = sub nsw i64 %t27, %t28  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t32 = load i8, ptr %item_s11998
  %t33 = icmp eq i8 %a.elt, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L294, label %L295  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L294:
  ; [sparrow-strings.adb:132:37]
  ; RETURN from Index
  %t36 = load i32, ptr %i_s12000, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t36
L295:
  br label %L293
  ; -- END IF
L293:
  br label %L291
L291:
  %I.at.last = icmp eq i32 %t18, %a1.last
  br i1 %I.at.last, label %L292, label %L296  ; -> loop.exit / loop.inc
L296:
  %t38 = add nsw i32 %t18, 1
  store i32 %t38, ptr %i_s12000
  br label %L290
L292:
  br label %L286
L288:
  ; -- ELSE branch
  ; [sparrow-strings.adb:135:9]
  ; FOR I IN REVERSE ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t39 = load {ptr, ptr}, ptr %source_s11997
  %a.bounds.40 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null.45 = icmp sgt i32 %a1.first.42, %a1.last.44
  br i1 %I.range.null.45, label %L300, label %L297, !prof !5  ; -> loop.exit / loop.init
L297:
  store i32 %a1.last.44, ptr %i_s12001
  %iteration.mark.46 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L298
L298:
  %t47 = load i32, ptr %i_s12001
  ; [sparrow-strings.adb:136:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t48 = load {ptr, ptr}, ptr %source_s11997
  %a.data.49 = extractvalue {ptr, ptr} %t48, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %t55 = load i32, ptr %i_s12001, !range !7
  %t56 = sext i32 %t55 to i64
  %t57 = sext i32 %a1.first.52 to i64
  %elt.offset.58 = sub nsw i64 %t56, %t57  ; index - A'FIRST
  %a.elt.addr.59 = getelementptr inbounds i8, ptr %a.data.49, i64 %elt.offset.58  ; &A (I)
  %a.elt.60 = load i8, ptr %a.elt.addr.59  ; A (I)
  %t61 = load i8, ptr %item_s11998
  %t62 = icmp eq i8 %a.elt.60, %t61
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L302, label %L303  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L302:
  ; [sparrow-strings.adb:136:37]
  ; RETURN from Index
  %t65 = load i32, ptr %i_s12001, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t65
L303:
  br label %L301
  ; -- END IF
L301:
  br label %L299
L299:
  %I.at.last.66 = icmp eq i32 %t47, %a1.first.42
  br i1 %I.at.last.66, label %L300, label %L304  ; -> loop.exit / loop.inc
L304:
  %t67 = sub nsw i32 %t47, 1
  store i32 %t67, ptr %i_s12001
  br label %L298
L300:
  br label %L286
  ; -- END IF
L286:
  ; [sparrow-strings.adb:139:7]
  ; RETURN from Index
  %t68 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t68
}


; ============================================================
; FUNCTION Count
  ; [sparrow-strings.adb:146:3]
; ============================================================
define i32 @sparrow__strings__count_s3374516824({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %source_s12002 = alloca {ptr, ptr}
  %pattern_s12003 = alloca {ptr, ptr}
  %result_s12004 = alloca i32
  %pos_s12005 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t145 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L306, label %L305, !prof !1  ; stack extent probe
L305:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L306
L306:
  store {ptr, ptr} %p0, ptr %source_s12002
  store {ptr, ptr} %p1, ptr %pattern_s12003
  ; [sparrow-strings.adb:147:5]
  ; VAR Result : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %result_s12004
  ; [sparrow-strings.adb:148:5]
  ; VAR Pos : i32
  %t7 = load {ptr, ptr}, ptr %source_s12002
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %pos_s12005
  ; [sparrow-strings.adb:150:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load {ptr, ptr}, ptr %pattern_s12003
  %a.bounds.13 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.14 = getelementptr inbounds i32, ptr %a.bounds.13, i32 0
  %a1.first.15 = load i32, ptr %a1.first.addr.14
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.13, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first.15 to i64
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
  br i1 %t28, label %L308, label %L309  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L308:
  ; [sparrow-strings.adb:150:34]
  ; RAISE constraint_error
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; raise statement
  unreachable
L309:
  br label %L307
  ; -- END IF
L307:
  ; [sparrow-strings.adb:151:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L310
  ; -- loop header (L310)
L310:
  ; -- WHILE condition
  %t31 = load i32, ptr %pos_s12005, !range !8
  %t33 = load {ptr, ptr}, ptr %source_s12002
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t38 = load {ptr, ptr}, ptr %pattern_s12003
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %t44 = sext i32 %a1.first.41 to i64
  %t45 = sext i32 %a1.last.43 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t51 = sext i32 %a1.last.36 to i64
  %t52 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t51, i64 %t49)
  %t53 = extractvalue {i64, i1} %t52, 0
  %t54 = extractvalue {i64, i1} %t52, 1
  br i1 %t54, label %L313, label %L314, !prof !0
L313:
  br label %L315
L315:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t55)  ; arithmetic overflow
  unreachable
L314:
  %t56 = add i32 0, 1
  %t58 = sext i32 %t56 to i64
  %t59 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t53, i64 %t58)
  %t60 = extractvalue {i64, i1} %t59, 0
  %t61 = extractvalue {i64, i1} %t59, 1
  br i1 %t61, label %L316, label %L317, !prof !0
L316:
  br label %L315  ; arithmetic overflow
L317:
  %t63 = sext i32 %t31 to i64
  %t62 = icmp sle i64 %t63, %t60
  %t64 = zext i1 %t62 to i8
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L311, label %L312  ; WHILE cond -> body/exit
  ; -- loop body (L311)
L311:
  ; [sparrow-strings.adb:152:9]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t66 = load {ptr, ptr}, ptr %source_s12002
  %a.data = extractvalue {ptr, ptr} %t66, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t73 = load i32, ptr %pos_s12005, !range !8
  %t74 = load i32, ptr %pos_s12005, !range !8
  %t76 = load {ptr, ptr}, ptr %pattern_s12003
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = sext i32 %a1.first.79 to i64
  %t83 = sext i32 %a1.last.81 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %t89 = sext i32 %t74 to i64
  %t90 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t89, i64 %t87)
  %t91 = extractvalue {i64, i1} %t90, 0
  %t92 = extractvalue {i64, i1} %t90, 1
  br i1 %t92, label %L319, label %L320, !prof !0
L319:
  br label %L315  ; arithmetic overflow
L320:
  %t93 = add i32 0, 1
  %t95 = sext i32 %t93 to i64
  %t96 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t91, i64 %t95)
  %t97 = extractvalue {i64, i1} %t96, 0
  %t98 = extractvalue {i64, i1} %t96, 1
  br i1 %t98, label %L321, label %L322, !prof !0
L321:
  br label %L315  ; arithmetic overflow
L322:
  %t99 = trunc i64 %t97 to i32
  %t100 = icmp slt i32 %t73, %a1.first.70
  %t101 = icmp sgt i32 %t73, %a1.last.72
  %t102 = or i1 %t100, %t101
  %t103 = icmp slt i32 %t99, %a1.first.70
  %t104 = or i1 %t102, %t103
  %t105 = icmp sgt i32 %t99, %a1.last.72
  %t106 = or i1 %t104, %t105
  %t107 = icmp sle i32 %t73, %t99
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L323, label %L324, !prof !0
L323:
  br label %L315  ; slice bound outside array
L324:
  %t109 = sub i32 %t73, %a1.first.70
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t109  ; &A (slice'FIRST)
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t73, ptr %a1.first.addr.112
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t99, ptr %a1.last.addr.113
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t116 = load {ptr, ptr}, ptr %pattern_s12003
  %a.bounds.117 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t122 = sext i32 %a1.first.119 to i64
  %t123 = sext i32 %a1.last.121 to i64
  %t124 = sub i64 %t123, %t122
  %t125 = add i64 %t124, 1
  %t126 = icmp sgt i64 %t122, %t123
  %t127 = select i1 %t126, i64 0, i64 %t125
  %a.bounds.128 = extractvalue {ptr, ptr} %t116, 1
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.128, i32 0
  %a1.first.130 = load i32, ptr %a1.first.addr.129
  %a1.last.addr.131 = getelementptr inbounds i32, ptr %a.bounds.128, i32 1
  %a1.last.132 = load i32, ptr %a1.last.addr.131
  %t133 = sext i32 %a1.first.130 to i64
  %t134 = sext i32 %a1.last.132 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = icmp eq i64 %t127, %t138
  %a.data.140 = extractvalue {ptr, ptr} %fat, 0
  %a.data.141 = extractvalue {ptr, ptr} %t116, 0
  %t142 = icmp eq i64 %t127, 0
  %t143 = icmp eq i64 %t138, 0
  %t144 = and i1 %t142, %t143
  store i1 %t139, ptr %t145
  br i1 %t139, label %L325, label %L326
L325:
  %t146 = call i32 @memcmp (ptr %a.data.140, ptr %a.data.141, i64 %t127)
  %t147 = icmp eq i32 %t146, 0
  store i1 %t147, ptr %t145
  br label %L326
L326:
  %t148 = load i1, ptr %t145
  %t149 = or i1 %t144, %t148
  %t150 = zext i1 %t149 to i8
  %t151 = icmp ne i8 %t150, 0
  br i1 %t151, label %L327, label %L328  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L327:
  ; [sparrow-strings.adb:153:11]
  ; ASSIGN Result :=
  %t152 = load i32, ptr %result_s12004, !range !8
  %t153 = add i32 0, 1
  %t155 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t152, i32 %t153)
  %t156 = extractvalue {i32, i1} %t155, 0
  %t157 = extractvalue {i32, i1} %t155, 1
  br i1 %t157, label %L329, label %L330, !prof !0
L329:
  br label %L315  ; arithmetic overflow
L330:
  %t161 = icmp sge i32 %t156, 0
  %t162 = icmp sle i32 %t156, 2147483647
  %t163 = and i1 %t161, %t162
  br i1 %t163, label %L332, label %L331, !prof !1
L331:
  br label %L315  ; bound check
L332:
  store i32 %t156, ptr %result_s12004  ; assignment
  ; [sparrow-strings.adb:154:11]
  ; ASSIGN Pos :=
  %t164 = load i32, ptr %pos_s12005, !range !8
  %t166 = load {ptr, ptr}, ptr %pattern_s12003
  %a.bounds.167 = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %t172 = sext i32 %a1.first.169 to i64
  %t173 = sext i32 %a1.last.171 to i64
  %t174 = sub i64 %t173, %t172
  %t175 = add i64 %t174, 1
  %t176 = icmp sgt i64 %t172, %t173
  %t177 = select i1 %t176, i64 0, i64 %t175
  %t179 = sext i32 %t164 to i64
  %t180 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t179, i64 %t177)
  %t181 = extractvalue {i64, i1} %t180, 0
  %t182 = extractvalue {i64, i1} %t180, 1
  br i1 %t182, label %L333, label %L334, !prof !0
L333:
  br label %L315  ; arithmetic overflow
L334:
  %t186 = sext i32 0 to i64
  %t187 = sext i32 2147483647 to i64
  %t188 = icmp sge i64 %t181, %t186
  %t189 = icmp sle i64 %t181, %t187
  %t190 = and i1 %t188, %t189
  br i1 %t190, label %L336, label %L335, !prof !1
L335:
  br label %L315  ; bound check
L336:
  %t191 = trunc i64 %t181 to i32
  store i32 %t191, ptr %pos_s12005  ; assignment
  br label %L318
L328:
  ; -- ELSE branch
  ; [sparrow-strings.adb:156:11]
  ; ASSIGN Pos :=
  %t192 = load i32, ptr %pos_s12005, !range !8
  %t193 = add i32 0, 1
  %t195 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t192, i32 %t193)
  %t196 = extractvalue {i32, i1} %t195, 0
  %t197 = extractvalue {i32, i1} %t195, 1
  br i1 %t197, label %L337, label %L338, !prof !0
L337:
  br label %L315  ; arithmetic overflow
L338:
  %t201 = icmp sge i32 %t196, 0
  %t202 = icmp sle i32 %t196, 2147483647
  %t203 = and i1 %t201, %t202
  br i1 %t203, label %L340, label %L339, !prof !1
L339:
  br label %L315  ; bound check
L340:
  store i32 %t196, ptr %pos_s12005  ; assignment
  br label %L318
  ; -- END IF
L318:
  ; -- back to loop header
  br label %L310
  ; -- END LOOP (L312)
L312:
  ; [sparrow-strings.adb:159:7]
  ; RETURN from Count
  %t204 = load i32, ptr %result_s12004, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t204
}


; ============================================================
; FUNCTION Trim
  ; [sparrow-strings.adb:166:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %p0, i8 %p1) {
entry:
  %source_s12006 = alloca {ptr, ptr}
  %side_s12007 = alloca i8
  %first_s12008 = alloca i32
  %last_s12009 = alloca i32
  %result_s12010 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.216 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %source_s12006
  store i8 %p1, ptr %side_s12007
  ; [sparrow-strings.adb:167:5]
  ; VAR First : i32
  %t6 = load {ptr, ptr}, ptr %source_s12006
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12008
  ; [sparrow-strings.adb:168:5]
  ; VAR Last : i32
  %t11 = load {ptr, ptr}, ptr %source_s12006
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12009
  ; [sparrow-strings.adb:170:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load i8, ptr %side_s12007, !range !10
  %t17 = icmp ne i8 %t15, 1
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L344, label %L345  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L344:
  ; [sparrow-strings.adb:171:9]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L346
  ; -- loop header (L346)
L346:
  ; -- WHILE condition
  %t21 = load i32, ptr %first_s12008, !range !7
  %t22 = load i32, ptr %last_s12009, !range !8
  %t23 = icmp sle i32 %t21, %t22
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_check351
Landthen_check351:
  br i1 %t25, label %Landthen_right349, label %Landthen_done350
Landthen_right349:
  ; apply Source (symbol)
  %t26 = load {ptr, ptr}, ptr %source_s12006
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = load i32, ptr %first_s12008, !range !7
  %a.last = sext i32 %t33 to i64
  %t35 = sext i32 %a1.first.30 to i64
  %t36 = sext i32 %a1.last.32 to i64
  %index.offset = sub i64 %a.last, %t35  ; index - first
  %t38 = sub i64 %t36, %t35
  %t39 = add i64 %t38, 1
  %t40 = icmp slt i64 %t39, 1
  %index.room = select i1 %t40, i64 0, i64 %t39  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L352, label %L353, !prof !0
L352:
  br label %L354
L354:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t43)  ; index check failed
  unreachable
L353:
  %t44 = sext i32 %t33 to i64
  %t45 = sext i32 %a1.first.30 to i64
  %elt.offset = sub nsw i64 %t44, %t45  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t49 = add i8 0, 32
  %t50 = icmp eq i8 %a.elt, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Landthen_merge355
Landthen_merge355:
  br label %Landthen_done350
Landthen_done350:
  %t53 = phi i1 [ false, %Landthen_check351 ], [ %t52, %Landthen_merge355 ]
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L347, label %L348  ; WHILE cond -> body/exit
  ; -- loop body (L347)
L347:
  ; [sparrow-strings.adb:171:64]
  ; ASSIGN First :=
  %t56 = load i32, ptr %first_s12008, !range !7
  %t57 = add i32 0, 1
  %t59 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t56, i32 %t57)
  %t60 = extractvalue {i32, i1} %t59, 0
  %t61 = extractvalue {i32, i1} %t59, 1
  br i1 %t61, label %L356, label %L357, !prof !0
L356:
  br label %L354  ; arithmetic overflow
L357:
  %t65 = icmp sge i32 %t60, 1
  %t66 = icmp sle i32 %t60, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L359, label %L358, !prof !1
L358:
  br label %L354  ; bound check
L359:
  store i32 %t60, ptr %first_s12008  ; assignment
  ; -- back to loop header
  br label %L346
  ; -- END LOOP (L348)
L348:
  br label %L343
L345:
  br label %L343
  ; -- END IF
L343:
  ; [sparrow-strings.adb:173:7]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %side_s12007, !range !10
  %t70 = icmp ne i8 %t68, 0
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L361, label %L362  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L361:
  ; [sparrow-strings.adb:174:9]
  ; LOOP (anonymous)
  %iteration.mark.73 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L363
  ; -- loop header (L363)
L363:
  ; -- WHILE condition
  %t74 = load i32, ptr %last_s12009, !range !8
  %t75 = load i32, ptr %first_s12008, !range !7
  %t76 = icmp sge i32 %t74, %t75
  %t77 = zext i1 %t76 to i8
  %t78 = icmp ne i8 %t77, 0
  br label %Landthen_check368
Landthen_check368:
  br i1 %t78, label %Landthen_right366, label %Landthen_done367
Landthen_right366:
  ; apply Source (symbol)
  %t79 = load {ptr, ptr}, ptr %source_s12006
  %a.data.80 = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = load i32, ptr %last_s12009, !range !8
  %a.last.87 = sext i32 %t86 to i64
  %t88 = sext i32 %a1.first.83 to i64
  %t89 = sext i32 %a1.last.85 to i64
  %index.offset.90 = sub i64 %a.last.87, %t88  ; index - first
  %t91 = sub i64 %t89, %t88
  %t92 = add i64 %t91, 1
  %t93 = icmp slt i64 %t92, 1
  %index.room.94 = select i1 %t93, i64 0, i64 %t92  ; the elements
  %index.outside.95 = icmp uge i64 %index.offset.90, %index.room.94
  br i1 %index.outside.95, label %L369, label %L370, !prof !0
L369:
  br label %L354  ; index check failed
L370:
  %t96 = sext i32 %t86 to i64
  %t97 = sext i32 %a1.first.83 to i64
  %elt.offset.98 = sub nsw i64 %t96, %t97  ; index - A'FIRST
  %a.elt.addr.99 = getelementptr inbounds i8, ptr %a.data.80, i64 %elt.offset.98  ; &A (I)
  %a.elt.100 = load i8, ptr %a.elt.addr.99  ; A (I)
  %t101 = add i8 0, 32
  %t102 = icmp eq i8 %a.elt.100, %t101
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br label %Landthen_merge371
Landthen_merge371:
  br label %Landthen_done367
Landthen_done367:
  %t105 = phi i1 [ false, %Landthen_check368 ], [ %t104, %Landthen_merge371 ]
  %t106 = zext i1 %t105 to i8
  %t107 = icmp ne i8 %t106, 0
  br i1 %t107, label %L364, label %L365  ; WHILE cond -> body/exit
  ; -- loop body (L364)
L364:
  ; [sparrow-strings.adb:174:63]
  ; ASSIGN Last :=
  %t108 = load i32, ptr %last_s12009, !range !8
  %t109 = add i32 0, 1
  %t111 = sub nsw i32 %t108, %t109  ; wrapping here is erroneous or impossible
  %t115 = icmp sge i32 %t111, 0
  %t116 = icmp sle i32 %t111, 2147483647
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L373, label %L372, !prof !1
L372:
  br label %L354  ; bound check
L373:
  store i32 %t111, ptr %last_s12009  ; assignment
  ; -- back to loop header
  br label %L363
  ; -- END LOOP (L365)
L365:
  br label %L360
L362:
  br label %L360
  ; -- END IF
L360:
  ; [sparrow-strings.adb:176:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-strings.adb:176:14]
  ; CONST Result : {ptr, ptr}
  %t118 = load i32, ptr %last_s12009, !range !8
  %t119 = load i32, ptr %first_s12008, !range !7
  %t121 = sub nsw i32 %t118, %t119  ; wrapping here is erroneous or impossible
  %t122 = add i32 0, 1
  %t124 = add nsw i32 %t121, %t122  ; wrapping here is erroneous or impossible
  %t128 = icmp slt i32 1, 1
  %t129 = icmp sgt i32 %t124, 2147483647
  %t130 = or i1 %t128, %t129
  %t131 = icmp sle i32 1, %t124
  %t132 = and i1 %t130, %t131
  br i1 %t132, label %L374, label %L375, !prof !0
L374:
  br label %L354  ; index range not compatible with index subtype
L375:
  ; apply Source (symbol)
  %t133 = load {ptr, ptr}, ptr %source_s12006
  %a.data.134 = extractvalue {ptr, ptr} %t133, 0
  %a.bounds.135 = extractvalue {ptr, ptr} %t133, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t140 = load i32, ptr %first_s12008, !range !7
  %t141 = load i32, ptr %last_s12009, !range !8
  %t142 = icmp slt i32 %t140, %a1.first.137
  %t143 = icmp sgt i32 %t140, %a1.last.139
  %t144 = or i1 %t142, %t143
  %t145 = icmp slt i32 %t141, %a1.first.137
  %t146 = or i1 %t144, %t145
  %t147 = icmp sgt i32 %t141, %a1.last.139
  %t148 = or i1 %t146, %t147
  %t149 = icmp sle i32 %t140, %t141
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L376, label %L377, !prof !0
L376:
  br label %L354  ; slice bound outside array
L377:
  %t151 = sub i32 %t140, %a1.first.137
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.134, i32 %t151  ; &A (slice'FIRST)
  %a1.first.addr.154 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t140, ptr %a1.first.addr.154
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t141, ptr %a1.last.addr.155
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t159 = sext i32 1 to i64
  %t160 = sext i32 %t124 to i64
  %t161 = sub i64 %t160, %t159
  %t162 = add i64 %t161, 1
  %t163 = icmp sgt i64 %t159, %t160
  %t164 = select i1 %t163, i64 0, i64 %t162
  %a.bounds.165 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.169 = load i32, ptr %a1.last.addr.168
  %t170 = sext i32 %a1.first.167 to i64
  %t171 = sext i32 %a1.last.169 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.177 = load i32, ptr %a1.first.addr.176
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.179 = load i32, ptr %a1.last.addr.178
  %t180 = sext i32 %a1.first.177 to i64
  %t181 = sext i32 %a1.last.179 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %t186 = sext i32 1 to i64
  %t187 = sext i32 %t124 to i64
  %t188 = sub i64 %t187, %t186
  %t189 = add i64 %t188, 1
  %t190 = icmp sgt i64 %t186, %t187
  %t191 = select i1 %t190, i64 0, i64 %t189
  %t192 = icmp ne i64 %t185, 0
  %t193 = icmp ne i64 %t164, 0
  %t194 = or i1 %t192, %t193
  %t195 = icmp ne i64 %t175, %t191
  %t196 = and i1 %t195, %t194
  br i1 %t196, label %L378, label %L379, !prof !0
L378:
  br label %L354  ; length check failed
L379:
  %a.data.197 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.198 = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.209 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.210 = ptrtoint ptr %stack.now.209 to i64
  %frame.reaches = sub i64 %stack.now.addr.210, %t208  ; where this frame reaches
  %stack.floor.212 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.213 = icmp ugt i64 %frame.reaches, %stack.floor.212
  br i1 %stack.fits.213, label %L381, label %L380, !prof !1  ; stack extent probe
L380:
  call void @__ada_stack_check(i64 %t208)  ; storage exhaustion check
  br label %L381
L381:
  %t214 = alloca i8, i64 %t208, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t214)
  call void @llvm.memcpy.p0.p0.i64(ptr %t214, ptr %a.data.197, i64 %t208, i1 false)
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 0
  store i32 1, ptr %a1.first.addr.217
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 1
  store i32 %t124, ptr %a1.last.addr.218
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %t214, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr %a.bounds.slot.216, 1
  store {ptr, ptr} %fat.220, ptr %result_s12010
  ; [sparrow-strings.adb:176:7]
  ; RETURN from Trim
  %t221 = load {ptr, ptr}, ptr %result_s12010
  %a.data.222 = extractvalue {ptr, ptr} %t221, 0
  %a.bounds.223 = extractvalue {ptr, ptr} %t221, 1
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
  %t234 = mul i64 %t233, 1
  %a.block.bytes = add i64 %t234, 8  ; bounds and elements together
  %a.bounds.236 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.237 = getelementptr i8, ptr %a.bounds.236, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.236, ptr %a.bounds.223, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.237, ptr %a.data.222, i64 %t234, i1 false)
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %a.data.237, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr %a.bounds.236, 1
  ret {ptr, ptr} %fat.239
}


; ============================================================
; FUNCTION Head
  ; [sparrow-strings.adb:183:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__head_s2408407475({ptr, ptr} %p0, i32 %p1, i8 %p2) {
entry:
  %source_s12011 = alloca {ptr, ptr}
  %count_s12012 = alloca i32
  %pad_s12013 = alloca i8
  %result_s12014 = alloca {ptr, ptr}
  %t33 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.55 = alloca [2 x i32]  ; bounds for 1 dims
  %taken_s12015 = alloca i32
  store {ptr, ptr} %p0, ptr %source_s12011
  store i32 %p1, ptr %count_s12012
  store i8 %p2, ptr %pad_s12013
  ; [sparrow-strings.adb:184:5]
  ; VAR Result : {ptr, ptr}
  %t5 = load i32, ptr %count_s12012, !range !8
  %t9 = icmp slt i32 1, 1
  %t10 = icmp sgt i32 %t5, 2147483647
  %t11 = or i1 %t9, %t10
  %t12 = icmp sle i32 1, %t5
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L384, label %L385, !prof !0
L384:
  br label %L386
L386:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index range not compatible with index subtype
  unreachable
L385:
  %t16 = sext i32 1 to i64
  %t17 = sext i32 %t5 to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = mul i64 %t21, 1
  %t23 = icmp slt i64 %t22, 0
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = icmp ugt i64 %t24, 2147483647
  br i1 %t25, label %L387, label %L388, !prof !0
L387:
  br label %L389
L389:
  %t26 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t26)  ; aggregate size exceeds INTEGER range
  unreachable
L388:
  %stack.now.27 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.28 = ptrtoint ptr %stack.now.27 to i64
  %frame.reaches = sub i64 %stack.now.addr.28, %t24  ; where this frame reaches
  %stack.floor.30 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.31 = icmp ugt i64 %frame.reaches, %stack.floor.30
  br i1 %stack.fits.31, label %L391, label %L390, !prof !1  ; stack extent probe
L390:
  call void @__ada_stack_check(i64 %t24)  ; storage exhaustion check
  br label %L391
L391:
  %t32 = alloca i8, i64 %t24, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t32)
  %t34 = icmp sgt i32 1, %t5
  br i1 %t34, label %L395, label %L392, !prof !5  ; -> loop.exit / loop.init
L392:
  store i32 1, ptr %t33
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L393
L393:
  %t36 = load i32, ptr %t33
  %t37 = sub i32 %t36, 1
  %t38 = load i8, ptr %pad_s12013
  %t41 = zext i8 %t38 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 255
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L397, label %L396, !prof !1
L396:
  br label %L386  ; bound check
L397:
  %t45 = getelementptr i8, ptr %t32, i32 %t37
  store i8 %t38, ptr %t45
  br label %L394
L394:
  %t46 = icmp eq i32 %t36, %t5
  br i1 %t46, label %L395, label %L398  ; -> loop.exit / loop.inc
L398:
  %t47 = add nsw i32 %t36, 1
  store i32 %t47, ptr %t33
  br label %L393
L395:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t5, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot.55, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot.55, i32 1
  store i32 %t5, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.slot.55, 1
  store {ptr, ptr} %fat.59, ptr %result_s12014
  ; [sparrow-strings.adb:185:5]
  ; CONST Taken : i32
  %t61 = load i32, ptr %count_s12012, !range !8
  %t63 = load {ptr, ptr}, ptr %source_s12011
  %a.bounds = extractvalue {ptr, ptr} %t63, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.65
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.67
  %t69 = sext i32 %a1.first to i64
  %t70 = sext i32 %a1.last to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = trunc i64 %t74 to i32
  %t76 = icmp slt i32 %t61, %t75
  %t60 = select i1 %t76, i32 %t61, i32 %t75  ; 'MIN
  %t79 = icmp sge i32 %t60, 0
  %t80 = icmp sle i32 %t60, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L400, label %L399, !prof !1
L399:
  br label %L386  ; bound check
L400:
  store i32 %t60, ptr %taken_s12015
  ; [sparrow-strings.adb:187:7]
  ; ASSIGN indexed/slice :=
  %t82 = load {ptr, ptr}, ptr %result_s12014
  %a.data.83 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = add i32 0, 1
  %t90 = load i32, ptr %taken_s12015, !range !8
  %t91 = sext i32 %t89 to i64
  %t92 = sext i32 %t90 to i64
  %t93 = sext i32 %a1.first.86 to i64
  %t94 = sext i32 %a1.last.88 to i64
  %t95 = icmp slt i64 %t91, %t93
  %t96 = icmp sgt i64 %t91, %t94
  %t97 = or i1 %t95, %t96
  %t98 = icmp slt i64 %t92, %t93
  %t99 = or i1 %t97, %t98
  %t100 = icmp sgt i64 %t92, %t94
  %t101 = or i1 %t99, %t100
  %t102 = icmp sle i64 %t91, %t92
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L401, label %L402, !prof !0
L401:
  br label %L386  ; slice bound outside array
L402:
  %t104 = sub i64 %t91, %t93  ; slice start - array low
  %t105 = sext i64 %t91 to i128
  %t106 = sext i64 %t92 to i128
  %t107 = sub i128 %t106, %t105
  %t108 = add i128 %t107, 1
  %t109 = icmp sgt i128 %t105, %t106
  %t110 = select i1 %t109, i128 0, i128 %t108
  %t111 = trunc i128 %t110 to i64
  %t112 = load {ptr, ptr}, ptr %source_s12011
  %a.data.113 = extractvalue {ptr, ptr} %t112, 0
  %a.bounds.114 = extractvalue {ptr, ptr} %t112, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.114, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %t120 = load {ptr, ptr}, ptr %source_s12011
  %a.bounds.121 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  %a1.first.123 = load i32, ptr %a1.first.addr.122
  %t125 = load {ptr, ptr}, ptr %source_s12011
  %a.bounds.126 = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %t129 = load i32, ptr %taken_s12015, !range !8
  %t131 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.128, i32 %t129)
  %t132 = extractvalue {i32, i1} %t131, 0
  %t133 = extractvalue {i32, i1} %t131, 1
  br i1 %t133, label %L403, label %L404, !prof !0
L403:
  br label %L386  ; arithmetic overflow
L404:
  %t134 = add i32 0, 1
  %t136 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t132, i32 %t134)
  %t137 = extractvalue {i32, i1} %t136, 0
  %t138 = extractvalue {i32, i1} %t136, 1
  br i1 %t138, label %L405, label %L406, !prof !0
L405:
  br label %L386  ; arithmetic overflow
L406:
  %t139 = sext i32 %a1.first.123 to i64
  %t140 = sext i32 %t137 to i64
  %t141 = sext i32 %a1.first.116 to i64
  %t142 = sext i32 %a1.last.118 to i64
  %t143 = icmp slt i64 %t139, %t141
  %t144 = icmp sgt i64 %t139, %t142
  %t145 = or i1 %t143, %t144
  %t146 = icmp slt i64 %t140, %t141
  %t147 = or i1 %t145, %t146
  %t148 = icmp sgt i64 %t140, %t142
  %t149 = or i1 %t147, %t148
  %t150 = icmp sle i64 %t139, %t140
  %t151 = and i1 %t149, %t150
  br i1 %t151, label %L407, label %L408, !prof !0
L407:
  br label %L386  ; slice bound outside array
L408:
  %t152 = sub i64 %t139, %t141  ; slice start - array low
  %t153 = sext i64 %t139 to i128
  %t154 = sext i64 %t140 to i128
  %t155 = sub i128 %t154, %t153
  %t156 = add i128 %t155, 1
  %t157 = icmp sgt i128 %t153, %t154
  %t158 = select i1 %t157, i128 0, i128 %t156
  %t159 = trunc i128 %t158 to i64
  %t160 = icmp ne i64 %t159, %t111
  br i1 %t160, label %L409, label %L410, !prof !0
L409:
  br label %L386  ; length check failed
L410:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data.83, i64 %t104  ; &A (component)
  %a.elt.addr.162 = getelementptr inbounds [1 x i8], ptr %a.data.113, i64 %t152  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.162, i64 %t111, i1 false)
  ; [sparrow-strings.adb:188:7]
  ; RETURN from Head
  %t163 = load {ptr, ptr}, ptr %result_s12014
  %a.data.164 = extractvalue {ptr, ptr} %t163, 0
  %a.bounds.165 = extractvalue {ptr, ptr} %t163, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.169 = load i32, ptr %a1.last.addr.168
  %t170 = sext i32 %a1.first.167 to i64
  %t171 = sext i32 %a1.last.169 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = mul i64 %t175, 1
  %a.block.bytes = add i64 %t176, 8  ; bounds and elements together
  %a.bounds.178 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.179 = getelementptr i8, ptr %a.bounds.178, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.178, ptr %a.bounds.165, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.179, ptr %a.data.164, i64 %t176, i1 false)
  %fat.data.180 = insertvalue {ptr, ptr} undef, ptr %a.data.179, 0
  %fat.181 = insertvalue {ptr, ptr} %fat.data.180, ptr %a.bounds.178, 1
  ret {ptr, ptr} %fat.181
}


; ============================================================
; FUNCTION Tail
  ; [sparrow-strings.adb:195:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__tail_s2408407475({ptr, ptr} %p0, i32 %p1, i8 %p2) {
entry:
  %source_s12016 = alloca {ptr, ptr}
  %count_s12017 = alloca i32
  %pad_s12018 = alloca i8
  %result_s12019 = alloca {ptr, ptr}
  %t33 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.55 = alloca [2 x i32]  ; bounds for 1 dims
  %taken_s12020 = alloca i32
  store {ptr, ptr} %p0, ptr %source_s12016
  store i32 %p1, ptr %count_s12017
  store i8 %p2, ptr %pad_s12018
  ; [sparrow-strings.adb:196:5]
  ; VAR Result : {ptr, ptr}
  %t5 = load i32, ptr %count_s12017, !range !8
  %t9 = icmp slt i32 1, 1
  %t10 = icmp sgt i32 %t5, 2147483647
  %t11 = or i1 %t9, %t10
  %t12 = icmp sle i32 1, %t5
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L413, label %L414, !prof !0
L413:
  br label %L415
L415:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index range not compatible with index subtype
  unreachable
L414:
  %t16 = sext i32 1 to i64
  %t17 = sext i32 %t5 to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = mul i64 %t21, 1
  %t23 = icmp slt i64 %t22, 0
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = icmp ugt i64 %t24, 2147483647
  br i1 %t25, label %L416, label %L417, !prof !0
L416:
  br label %L418
L418:
  %t26 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t26)  ; aggregate size exceeds INTEGER range
  unreachable
L417:
  %stack.now.27 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.28 = ptrtoint ptr %stack.now.27 to i64
  %frame.reaches = sub i64 %stack.now.addr.28, %t24  ; where this frame reaches
  %stack.floor.30 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.31 = icmp ugt i64 %frame.reaches, %stack.floor.30
  br i1 %stack.fits.31, label %L420, label %L419, !prof !1  ; stack extent probe
L419:
  call void @__ada_stack_check(i64 %t24)  ; storage exhaustion check
  br label %L420
L420:
  %t32 = alloca i8, i64 %t24, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t32)
  %t34 = icmp sgt i32 1, %t5
  br i1 %t34, label %L424, label %L421, !prof !5  ; -> loop.exit / loop.init
L421:
  store i32 1, ptr %t33
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L422
L422:
  %t36 = load i32, ptr %t33
  %t37 = sub i32 %t36, 1
  %t38 = load i8, ptr %pad_s12018
  %t41 = zext i8 %t38 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 255
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L426, label %L425, !prof !1
L425:
  br label %L415  ; bound check
L426:
  %t45 = getelementptr i8, ptr %t32, i32 %t37
  store i8 %t38, ptr %t45
  br label %L423
L423:
  %t46 = icmp eq i32 %t36, %t5
  br i1 %t46, label %L424, label %L427  ; -> loop.exit / loop.inc
L427:
  %t47 = add nsw i32 %t36, 1
  store i32 %t47, ptr %t33
  br label %L422
L424:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t5, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot.55, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot.55, i32 1
  store i32 %t5, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.slot.55, 1
  store {ptr, ptr} %fat.59, ptr %result_s12019
  ; [sparrow-strings.adb:197:5]
  ; CONST Taken : i32
  %t61 = load i32, ptr %count_s12017, !range !8
  %t63 = load {ptr, ptr}, ptr %source_s12016
  %a.bounds = extractvalue {ptr, ptr} %t63, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.65
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.67
  %t69 = sext i32 %a1.first to i64
  %t70 = sext i32 %a1.last to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = trunc i64 %t74 to i32
  %t76 = icmp slt i32 %t61, %t75
  %t60 = select i1 %t76, i32 %t61, i32 %t75  ; 'MIN
  %t79 = icmp sge i32 %t60, 0
  %t80 = icmp sle i32 %t60, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L429, label %L428, !prof !1
L428:
  br label %L415  ; bound check
L429:
  store i32 %t60, ptr %taken_s12020
  ; [sparrow-strings.adb:199:7]
  ; ASSIGN indexed/slice :=
  %t82 = load {ptr, ptr}, ptr %result_s12019
  %a.data.83 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = load i32, ptr %count_s12017, !range !8
  %t90 = load i32, ptr %taken_s12020, !range !8
  %t92 = sub nsw i32 %t89, %t90  ; wrapping here is erroneous or impossible
  %t93 = add i32 0, 1
  %t95 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t92, i32 %t93)
  %t96 = extractvalue {i32, i1} %t95, 0
  %t97 = extractvalue {i32, i1} %t95, 1
  br i1 %t97, label %L430, label %L431, !prof !0
L430:
  br label %L415  ; arithmetic overflow
L431:
  %t98 = load i32, ptr %count_s12017, !range !8
  %t99 = sext i32 %t96 to i64
  %t100 = sext i32 %t98 to i64
  %t101 = sext i32 %a1.first.86 to i64
  %t102 = sext i32 %a1.last.88 to i64
  %t103 = icmp slt i64 %t99, %t101
  %t104 = icmp sgt i64 %t99, %t102
  %t105 = or i1 %t103, %t104
  %t106 = icmp slt i64 %t100, %t101
  %t107 = or i1 %t105, %t106
  %t108 = icmp sgt i64 %t100, %t102
  %t109 = or i1 %t107, %t108
  %t110 = icmp sle i64 %t99, %t100
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L432, label %L433, !prof !0
L432:
  br label %L415  ; slice bound outside array
L433:
  %t112 = sub i64 %t99, %t101  ; slice start - array low
  %t113 = sext i64 %t99 to i128
  %t114 = sext i64 %t100 to i128
  %t115 = sub i128 %t114, %t113
  %t116 = add i128 %t115, 1
  %t117 = icmp sgt i128 %t113, %t114
  %t118 = select i1 %t117, i128 0, i128 %t116
  %t119 = trunc i128 %t118 to i64
  %t120 = load {ptr, ptr}, ptr %source_s12016
  %a.data.121 = extractvalue {ptr, ptr} %t120, 0
  %a.bounds.122 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  %a1.first.124 = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  %a1.last.126 = load i32, ptr %a1.last.addr.125
  %t128 = load {ptr, ptr}, ptr %source_s12016
  %a.bounds.129 = extractvalue {ptr, ptr} %t128, 1
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %t132 = load i32, ptr %taken_s12020, !range !8
  %t134 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.131, i32 %t132)
  %t135 = extractvalue {i32, i1} %t134, 0
  %t136 = extractvalue {i32, i1} %t134, 1
  br i1 %t136, label %L434, label %L435, !prof !0
L434:
  br label %L415  ; arithmetic overflow
L435:
  %t137 = add i32 0, 1
  %t139 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t135, i32 %t137)
  %t140 = extractvalue {i32, i1} %t139, 0
  %t141 = extractvalue {i32, i1} %t139, 1
  br i1 %t141, label %L436, label %L437, !prof !0
L436:
  br label %L415  ; arithmetic overflow
L437:
  %t143 = load {ptr, ptr}, ptr %source_s12016
  %a.bounds.144 = extractvalue {ptr, ptr} %t143, 1
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = sext i32 %t140 to i64
  %t148 = sext i32 %a1.last.146 to i64
  %t149 = sext i32 %a1.first.124 to i64
  %t150 = sext i32 %a1.last.126 to i64
  %t151 = icmp slt i64 %t147, %t149
  %t152 = icmp sgt i64 %t147, %t150
  %t153 = or i1 %t151, %t152
  %t154 = icmp slt i64 %t148, %t149
  %t155 = or i1 %t153, %t154
  %t156 = icmp sgt i64 %t148, %t150
  %t157 = or i1 %t155, %t156
  %t158 = icmp sle i64 %t147, %t148
  %t159 = and i1 %t157, %t158
  br i1 %t159, label %L438, label %L439, !prof !0
L438:
  br label %L415  ; slice bound outside array
L439:
  %t160 = sub i64 %t147, %t149  ; slice start - array low
  %t161 = sext i64 %t147 to i128
  %t162 = sext i64 %t148 to i128
  %t163 = sub i128 %t162, %t161
  %t164 = add i128 %t163, 1
  %t165 = icmp sgt i128 %t161, %t162
  %t166 = select i1 %t165, i128 0, i128 %t164
  %t167 = trunc i128 %t166 to i64
  %t168 = icmp ne i64 %t167, %t119
  br i1 %t168, label %L440, label %L441, !prof !0
L440:
  br label %L415  ; length check failed
L441:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data.83, i64 %t112  ; &A (component)
  %a.elt.addr.170 = getelementptr inbounds [1 x i8], ptr %a.data.121, i64 %t160  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.170, i64 %t119, i1 false)
  ; [sparrow-strings.adb:200:7]
  ; RETURN from Tail
  %t171 = load {ptr, ptr}, ptr %result_s12019
  %a.data.172 = extractvalue {ptr, ptr} %t171, 0
  %a.bounds.173 = extractvalue {ptr, ptr} %t171, 1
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
  %t184 = mul i64 %t183, 1
  %a.block.bytes = add i64 %t184, 8  ; bounds and elements together
  %a.bounds.186 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.187 = getelementptr i8, ptr %a.bounds.186, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.186, ptr %a.bounds.173, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.187, ptr %a.data.172, i64 %t184, i1 false)
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %a.data.187, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr %a.bounds.186, 1
  ret {ptr, ptr} %fat.189
}


; ============================================================
; FUNCTION Hash
  ; [sparrow-strings.adb:208:3]
; ============================================================
define i32 @sparrow__strings__hash_s2236311633({ptr, ptr} %p0) {
entry:
  %key_s12021 = alloca {ptr, ptr}
  %result_s12022 = alloca i32
  %item__component_s12023 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %key_s12021
  ; [sparrow-strings.adb:209:5]
  ; VAR Result : i32
  %t5 = add i64 0, 2166136261
  ; bound check omitted: the operands confine the value to Hash_Type
  %t6 = trunc i64 %t5 to i32
  store i32 %t6, ptr %result_s12022
  ; [sparrow-strings.adb:211:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %key_s12021
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %Item.last = sub i64 %t20, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t20, 0
  br i1 %Item.none, label %L447, label %L444, !prof !5  ; -> loop.exit / loop.init
L444:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L445
L445:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %item__component_s12023  ; the component this iteration names
  ; [sparrow-strings.adb:212:9]
  ; ASSIGN Result :=
  %t27 = load i32, ptr %result_s12022
  ; apply Hash_Type (type conversion)
  %t30 = load ptr, ptr %item__component_s12023  ; renamed address
  %t29 = load i8, ptr %t30
  %t31 = zext i8 %t29 to i32
  %t34 = icmp uge i32 %t31, 0
  %t35 = icmp sge i32 %t31, 0
  %t36 = and i1 %t35, %t34
  %t37 = icmp ule i32 %t31, 4294967295
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L449, label %L448, !prof !1
L448:
  br label %L450
L450:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; bound check
  unreachable
L449:
  %t40 = xor i32 %t27, %t31
  %t41 = add i32 0, 16777619
  %t43 = mul i32 %t40, %t41
  store i32 %t43, ptr %result_s12022  ; assignment
  br label %L446
L446:
  %t45 = icmp eq i64 %t25, %Item.last
  br i1 %t45, label %L447, label %L451  ; -> loop.exit / loop.inc
L451:
  %t46 = add nsw i64 %t25, 1
  store i64 %t46, ptr %t7
  br label %L445
L447:
  ; [sparrow-strings.adb:214:7]
  ; RETURN from Hash
  %t47 = load i32, ptr %result_s12022
  ; bound check omitted: the operands confine the value to Hash_Type
  ret i32 %t47
}


; ============================================================
; FUNCTION Hash_Case_Insensitive
  ; [sparrow-strings.adb:217:3]
; ============================================================
define i32 @sparrow__strings__hash_case_insensitive_s2236311633({ptr, ptr} %p0) inlinehint {
entry:
  %key_s12025 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L453, label %L452, !prof !1  ; stack extent probe
L452:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L453
L453:
  store {ptr, ptr} %p0, ptr %key_s12025
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:217:96]
  ; RETURN from Hash_Case_Insensitive
  ; apply Hash (function)
  ; apply To_Lower (function)
  %t7 = load {ptr, ptr}, ptr %key_s12025
  %t8 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t7)
  %t9 = call i32 @sparrow__strings__hash_s2236311633({ptr, ptr} %t8)
  ; bound check omitted: the operands confine the value to Hash_Type
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t9
}


; ============================================================
; FUNCTION Equal_Case_Insensitive
  ; [sparrow-strings.adb:218:3]
; ============================================================
define i8 @sparrow__strings__equal_case_insensitive_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %left_s12026 = alloca {ptr, ptr}
  %right_s12027 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t39 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L455, label %L454, !prof !1  ; stack extent probe
L454:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L455
L455:
  store {ptr, ptr} %p0, ptr %left_s12026
  store {ptr, ptr} %p1, ptr %right_s12027
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:218:107]
  ; RETURN from Equal_Case_Insensitive
  ; apply To_Lower (function)
  %t7 = load {ptr, ptr}, ptr %left_s12026
  %t8 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t7)
  ; apply To_Lower (function)
  %t9 = load {ptr, ptr}, ptr %right_s12027
  %t10 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t9)
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %a.bounds.22 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %t27 = sext i32 %a1.first.24 to i64
  %t28 = sext i32 %a1.last.26 to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = icmp eq i64 %t21, %t32
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.data.35 = extractvalue {ptr, ptr} %t10, 0
  %t36 = icmp eq i64 %t21, 0
  %t37 = icmp eq i64 %t32, 0
  %t38 = and i1 %t36, %t37
  store i1 %t33, ptr %t39
  br i1 %t33, label %L456, label %L457
L456:
  %t40 = call i32 @memcmp (ptr %a.data, ptr %a.data.35, i64 %t21)
  %t41 = icmp eq i32 %t40, 0
  store i1 %t41, ptr %t39
  br label %L457
L457:
  %t42 = load i1, ptr %t39
  %t43 = or i1 %t38, %t42
  %t44 = zext i1 %t43 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t44
}


; ============================================================
; PROCEDURE Reserve
  ; [sparrow-strings.adb:224:3]
; ============================================================
define void @sparrow__strings__reserve_s3614036170(ptr nonnull noalias nocapture dereferenceable(24) %p0, i32 %p1) {
entry:
  %capacity_s12030 = alloca i32
  %old_s12031 = alloca {ptr, ptr}
  %item_s12029 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %capacity_s12030
  ; [sparrow-strings.adb:225:5]
  ; VAR Old : {ptr, ptr}
  %t6 = getelementptr i8, ptr %item_s12029, i64 4  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Data
  store {ptr, ptr} %t7, ptr %old_s12031
  ; [sparrow-strings.adb:227:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load {ptr, ptr}, ptr %old_s12031
  %t9 = inttoptr i64 0 to ptr
  %t11 = extractvalue {ptr, ptr} %t8, 0
  %t10 = icmp eq ptr %t11, %t9
  %t12 = zext i1 %t10 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check463
Lorelse_check463:
  br i1 %t13, label %Lorelse_done462, label %Lorelse_right461
Lorelse_right461:
  %t14 = load i32, ptr %capacity_s12030, !range !8
  %t16 = load {ptr, ptr}, ptr %old_s12031
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L464, label %L465, !prof !0
L464:
  br label %L466
L466:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access-to-object attribute prefix is null
  unreachable
L465:
  %t20 = load {ptr, ptr}, ptr %old_s12031
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t33 = sext i32 %t14 to i64
  %t32 = icmp sgt i64 %t33, %t31
  %t34 = zext i1 %t32 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge467
Lorelse_merge467:
  br label %Lorelse_done462
Lorelse_done462:
  %t36 = phi i1 [ true, %Lorelse_check463 ], [ %t35, %Lorelse_merge467 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L468, label %L469  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L468:
  ; [sparrow-strings.adb:228:9]
  ; ASSIGN .Data :=
  %t40 = getelementptr i8, ptr %item_s12029, i64 4  ; field
  %t43 = load i32, ptr %capacity_s12030, !range !8
  %t44 = add i32 0, 2
  ; [sparrow-strings.adb:228:62]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t45 = load {ptr, ptr}, ptr %old_s12031
  %t46 = inttoptr i64 0 to ptr
  %t48 = extractvalue {ptr, ptr} %t45, 0
  %t47 = icmp eq ptr %t48, %t46
  %t49 = zext i1 %t47 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L471, label %L472  ; IF expression condition
L471:
  %t51 = add i32 0, 8
  br label %L473
L473:
  br label %L470
L472:
  %t53 = load {ptr, ptr}, ptr %old_s12031
  %a.data.54 = extractvalue {ptr, ptr} %t53, 0
  %t55 = icmp eq ptr %a.data.54, null
  br i1 %t55, label %L474, label %L475, !prof !0
L474:
  br label %L466  ; access-to-object attribute prefix is null
L475:
  %t56 = load {ptr, ptr}, ptr %old_s12031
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
  %t68 = trunc i64 %t67 to i32
  br label %L476
L476:
  br label %L470
L470:
  %t69 = phi i32 [ %t51, %L473 ], [ %t68, %L476 ]
  %t71 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t44, i32 %t69)
  %t72 = extractvalue {i32, i1} %t71, 0
  %t73 = extractvalue {i32, i1} %t71, 1
  br i1 %t73, label %L477, label %L478, !prof !0
L477:
  br label %L466  ; arithmetic overflow
L478:
  %t74 = icmp sgt i32 %t43, %t72
  %t42 = select i1 %t74, i32 %t43, i32 %t72  ; 'MAX
  %t75 = icmp sgt i32 1, %t42
  br i1 %t75, label %L479, label %L480
L480:
  %t78 = icmp sge i32 1, 1
  %t79 = icmp sle i32 1, 2147483647
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L482, label %L481, !prof !1
L481:
  br label %L466  ; bound check
L482:
  %t83 = icmp sge i32 %t42, 1
  %t84 = icmp sle i32 %t42, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L484, label %L483, !prof !1
L483:
  br label %L466  ; bound check
L484:
  br label %L479
L479:
  %t86 = sext i32 1 to i64
  %t87 = sext i32 %t42 to i64
  %t88 = sub i64 %t87, %t86
  %t89 = add i64 %t88, 1
  %t90 = icmp sgt i64 %t86, %t87
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = add i64 %t91, 8  ; the bounds lead the elements
  %t93 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__strings__ptr_str, i64 %t92)  ; collection pool
  %t94 = getelementptr i8, ptr %t93, i64 8  ; past the bounds
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %t93, i32 0
  store i32 1, ptr %a1.first.addr.95
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %t93, i32 1
  store i32 %t42, ptr %a1.last.addr.96
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t93, 1
  store {ptr, ptr} %fat, ptr %t40  ; assignment
  ; [sparrow-strings.adb:229:9]
  ; IF statement
  ; -- evaluate condition
  %t99 = load {ptr, ptr}, ptr %old_s12031
  %t100 = inttoptr i64 0 to ptr
  %t102 = extractvalue {ptr, ptr} %t99, 0
  %t101 = icmp ne ptr %t102, %t100
  %t103 = zext i1 %t101 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L486, label %L487  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L486:
  ; [sparrow-strings.adb:230:11]
  ; ASSIGN indexed/slice :=
  %t106 = getelementptr i8, ptr %item_s12029, i64 4  ; field
  %t107 = load {ptr, ptr}, ptr %t106  ; .Data
  %a.data.108 = extractvalue {ptr, ptr} %t107, 0
  %a.bounds.109 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = icmp eq ptr %a.data.108, null
  br i1 %t114, label %L488, label %L489, !prof !0
L488:
  br label %L466  ; access check (null dereference)
L489:
  %t115 = add i32 0, 1
  %t117 = getelementptr i8, ptr %item_s12029, i64 20  ; field
  %t118 = load i32, ptr %t117  ; .Last
  %t119 = sext i32 %t115 to i64
  %t120 = sext i32 %t118 to i64
  %t121 = sext i32 %a1.first.111 to i64
  %t122 = sext i32 %a1.last.113 to i64
  %t123 = icmp slt i64 %t119, %t121
  %t124 = icmp sgt i64 %t119, %t122
  %t125 = or i1 %t123, %t124
  %t126 = icmp slt i64 %t120, %t121
  %t127 = or i1 %t125, %t126
  %t128 = icmp sgt i64 %t120, %t122
  %t129 = or i1 %t127, %t128
  %t130 = icmp sle i64 %t119, %t120
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L490, label %L491, !prof !0
L490:
  br label %L466  ; slice bound outside array
L491:
  %t132 = sub i64 %t119, %t121  ; slice start - array low
  %t133 = sext i64 %t119 to i128
  %t134 = sext i64 %t120 to i128
  %t135 = sub i128 %t134, %t133
  %t136 = add i128 %t135, 1
  %t137 = icmp sgt i128 %t133, %t134
  %t138 = select i1 %t137, i128 0, i128 %t136
  %t139 = trunc i128 %t138 to i64
  %t140 = load {ptr, ptr}, ptr %old_s12031
  %a.data.141 = extractvalue {ptr, ptr} %t140, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = icmp eq ptr %a.data.141, null
  br i1 %t147, label %L492, label %L493, !prof !0
L492:
  br label %L466  ; access check (null dereference)
L493:
  %t148 = add i32 0, 1
  %t150 = getelementptr i8, ptr %item_s12029, i64 20  ; field
  %t151 = load i32, ptr %t150  ; .Last
  %t152 = sext i32 %t148 to i64
  %t153 = sext i32 %t151 to i64
  %t154 = sext i32 %a1.first.144 to i64
  %t155 = sext i32 %a1.last.146 to i64
  %t156 = icmp slt i64 %t152, %t154
  %t157 = icmp sgt i64 %t152, %t155
  %t158 = or i1 %t156, %t157
  %t159 = icmp slt i64 %t153, %t154
  %t160 = or i1 %t158, %t159
  %t161 = icmp sgt i64 %t153, %t155
  %t162 = or i1 %t160, %t161
  %t163 = icmp sle i64 %t152, %t153
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L494, label %L495, !prof !0
L494:
  br label %L466  ; slice bound outside array
L495:
  %t165 = sub i64 %t152, %t154  ; slice start - array low
  %t166 = sext i64 %t152 to i128
  %t167 = sext i64 %t153 to i128
  %t168 = sub i128 %t167, %t166
  %t169 = add i128 %t168, 1
  %t170 = icmp sgt i128 %t166, %t167
  %t171 = select i1 %t170, i128 0, i128 %t169
  %t172 = trunc i128 %t171 to i64
  %t173 = icmp ne i64 %t172, %t139
  br i1 %t173, label %L496, label %L497, !prof !0
L496:
  br label %L466  ; length check failed
L497:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data.108, i64 %t132  ; &A (component)
  %a.elt.addr.175 = getelementptr inbounds [1 x i8], ptr %a.data.141, i64 %t165  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.175, i64 %t139, i1 false)
  ; [sparrow-strings.adb:231:11]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.177 = load {ptr, ptr}, ptr %old_s12031
  %a.data.178 = extractvalue {ptr, ptr} %fat.177, 0
  %t179 = icmp eq ptr %a.data.178, null
  br i1 %t179, label %L498, label %L499
L499:
  %a.bounds.180 = extractvalue {ptr, ptr} %fat.177, 1
  %a1.first.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 0
  %a1.first.182 = load i32, ptr %a1.first.addr.181
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.184 = load i32, ptr %a1.last.addr.183
  %t185 = sext i32 %a1.first.182 to i64
  %t186 = sext i32 %a1.last.184 to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t191 = icmp slt i64 %t190, 0
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = add i64 %t192, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__strings__ptr_str, ptr %a.bounds.180, i64 %t193)
  br label %L498
L498:
  store {ptr, ptr} zeroinitializer, ptr %old_s12031
  br label %L485
L487:
  br label %L485
  ; -- END IF
L485:
  br label %L460
L469:
  br label %L460
  ; -- END IF
L460:
  ret void
}


; ============================================================
; PROCEDURE Adjust
  ; [sparrow-strings.adb:236:3]
; ============================================================
define void @sparrow__strings__adjust_s3860621379(ptr nonnull noalias nocapture dereferenceable(24) %p0) {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %item_s12032 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-strings.adb:238:7]
  ; ASSIGN .Data :=
  %t6 = getelementptr i8, ptr %item_s12032, i64 4  ; field
  ; [sparrow-strings.adb:238:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = getelementptr i8, ptr %item_s12032, i64 20  ; field
  %t9 = load i32, ptr %t8  ; .Last
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L503, label %L504  ; IF expression condition
L503:
  %t14 = inttoptr i64 0 to ptr
  %t15 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  br label %L505
L505:
  br label %L502
L504:
  %t17 = getelementptr i8, ptr %item_s12032, i64 4  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Data
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp eq ptr %a.data, null
  br i1 %t25, label %L506, label %L507, !prof !0
L506:
  br label %L508
L508:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; access check (null dereference)
  unreachable
L507:
  %t27 = add i32 0, 1
  %t29 = getelementptr i8, ptr %item_s12032, i64 20  ; field
  %t30 = load i32, ptr %t29  ; .Last
  %t31 = icmp slt i32 %t27, %a1.first
  %t32 = icmp sgt i32 %t27, %a1.last
  %t33 = or i1 %t31, %t32
  %t34 = icmp slt i32 %t30, %a1.first
  %t35 = or i1 %t33, %t34
  %t36 = icmp sgt i32 %t30, %a1.last
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 %t27, %t30
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L509, label %L510, !prof !0
L509:
  br label %L508  ; slice bound outside array
L510:
  %t40 = sub i32 %t27, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t40  ; &A (slice'FIRST)
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t27, ptr %a1.first.addr.43
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t30, ptr %a1.last.addr.44
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.47 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = icmp sgt i32 %a1.first.49, %a1.last.51
  br i1 %t52, label %L511, label %L512
L512:
  %t55 = icmp sge i32 %a1.first.49, 1
  %t56 = icmp sle i32 %a1.first.49, 2147483647
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L514, label %L513, !prof !1
L513:
  br label %L508  ; bound check
L514:
  %t60 = icmp sge i32 %a1.last.51, 1
  %t61 = icmp sle i32 %a1.last.51, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L516, label %L515, !prof !1
L515:
  br label %L508  ; bound check
L516:
  br label %L511
L511:
  %t63 = sext i32 %a1.first.49 to i64
  %t64 = sext i32 %a1.last.51 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %a.data.69 = extractvalue {ptr, ptr} %fat, 0
  %t70 = add i64 %t68, 8  ; the bounds lead the elements
  %t71 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__strings__ptr_str, i64 %t70)  ; collection pool
  %t72 = getelementptr i8, ptr %t71, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.69, i64 %t68, i1 false)
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %t71, i32 0
  store i32 %a1.first.49, ptr %a1.first.addr.73
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %t71, i32 1
  store i32 %a1.last.51, ptr %a1.last.addr.74
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr %t71, 1
  br label %L517
L517:
  br label %L502
L502:
  %t77 = phi {ptr, ptr} [ %t15, %L505 ], [ %fat.76, %L517 ]
  store {ptr, ptr} %t77, ptr %t6  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-strings.adb:241:3]
; ============================================================
define void @sparrow__strings__finalize_s3860621379(ptr nonnull noalias dereferenceable(24) %p0) {
entry:
  %item_s12033 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-strings.adb:243:7]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %item_s12033, i64 4  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t6
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t9 = icmp eq ptr %a.data, null
  br i1 %t9, label %L520, label %L521
L521:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %t21 = icmp slt i64 %t20, 0
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = add i64 %t22, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__strings__ptr_str, ptr %a.bounds, i64 %t23)
  br label %L520
L520:
  store {ptr, ptr} zeroinitializer, ptr %t6
  ; [sparrow-strings.adb:244:7]
  ; ASSIGN .Last :=
  %t25 = getelementptr i8, ptr %item_s12033, i64 20  ; field
  %t26 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t26, ptr %t25  ; assignment
  ret void
}


; ============================================================
; FUNCTION To_Str
  ; [sparrow-strings.adb:247:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr nonnull readonly nocapture dereferenceable(24) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %item_s12034 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-strings.adb:247:55]
  ; RETURN from To_Str
  ; [sparrow-strings.adb:247:55]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %item_s12034, i64 4  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Data
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L525, label %L526  ; IF expression condition
L525:
  %t13 = getelementptr [0 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  br label %L527
L527:
  br label %L524
L526:
  %t17 = getelementptr i8, ptr %item_s12034, i64 4  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Data
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp eq ptr %a.data, null
  br i1 %t25, label %L528, label %L529, !prof !0
L528:
  br label %L530
L530:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; access check (null dereference)
  unreachable
L529:
  %t27 = add i32 0, 1
  %t29 = getelementptr i8, ptr %item_s12034, i64 20  ; field
  %t30 = load i32, ptr %t29  ; .Last
  %t31 = icmp slt i32 %t27, %a1.first
  %t32 = icmp sgt i32 %t27, %a1.last
  %t33 = or i1 %t31, %t32
  %t34 = icmp slt i32 %t30, %a1.first
  %t35 = or i1 %t33, %t34
  %t36 = icmp sgt i32 %t30, %a1.last
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 %t27, %t30
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L531, label %L532, !prof !0
L531:
  br label %L530  ; slice bound outside array
L532:
  %t40 = sub i32 %t27, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t40  ; &A (slice'FIRST)
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t27, ptr %a1.first.addr.43
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t30, ptr %a1.last.addr.44
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr %a.bounds.slot, 1
  br label %L533
L533:
  br label %L524
L524:
  %t47 = phi {ptr, ptr} [ %fat, %L527 ], [ %fat.46, %L533 ]
  %a.data.48 = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.49 = extractvalue {ptr, ptr} %t47, 1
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
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.63, ptr %a.data.48, i64 %t60, i1 false)
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %a.data.63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.62, 1
  ret {ptr, ptr} %fat.65
}


; ============================================================
; FUNCTION Length
  ; [sparrow-strings.adb:248:3]
; ============================================================
define i32 @sparrow__strings__length_s4131204560(ptr nonnull readonly nocapture dereferenceable(24) %p0) inlinehint nounwind uwtable {
entry:
  %item_s12035 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-strings.adb:248:63]
  ; RETURN from Length
  %t6 = getelementptr i8, ptr %item_s12035, i64 20  ; field
  %t7 = load i32, ptr %t6  ; .Last
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t7
}


; ============================================================
; FUNCTION To_Str_Unbound
  ; [sparrow-strings.adb:250:3]
; ============================================================
define ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %item_s12036 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %result_s12037 = alloca [24 x i8], align 8  ; record type
  %t33 = alloca ptr
  %t45 = alloca ptr
  %t55 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L537, label %L536, !prof !1  ; stack extent probe
L536:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L537
L537:
  store {ptr, ptr} %p0, ptr %item_s12036
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L538
L540:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L539
L538:
  ; [sparrow-strings.adb:251:5]
  ; VAR Result : ptr
  %t9 = getelementptr i8, ptr %result_s12037, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 24, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %result_s12037, i64 0
  %t11 = inttoptr i64 0 to ptr
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Data default
  %t14 = icmp eq ptr %t11, null
  br i1 %t14, label %L543, label %L542
L542:
  %t15 = load {ptr, ptr}, ptr %t11
  br label %L544
L543:
  br label %L544
L544:
  %t13 = phi {ptr, ptr} [ %t15, %L542 ], [ zeroinitializer, %L543 ]
  store {ptr, ptr} %t13, ptr %t12
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L546, label %L545, !prof !1
L545:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L540
L546:
  %t25 = getelementptr i8, ptr %t10, i64 20  ; Last default
  store i32 %t16, ptr %t25
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12037)
          to label %L547 unwind label %L541
L547:
  store i32 1, ptr %t5
  ; [sparrow-strings.adb:253:7]
  ; CALL Append
  ; apply Append (procedure)
  %t28 = load {ptr, ptr}, ptr %item_s12036
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12037, {ptr, ptr} %t28)
          to label %L548 unwind label %L541
L548:
  ; [sparrow-strings.adb:254:7]
  ; RETURN from To_Str_Unbound
  %t29 = invoke ptr @__ada_sec_stack_alloc(i64 24)  ; the result, built where it is returned
          to label %L549 unwind label %L541
L549:
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %result_s12037, i64 24, i1 false)  ; record return copy
  %t32 = call ptr @__ada_master_current()
  store ptr %t32, ptr %t33
  br label %L550
L552:
  %t34 = load ptr, ptr %t33
  call void @__ada_master_unwind(ptr %t34)
  br label %L551
L550:
  br label %L554
L554:
  %t35 = load i32, ptr %t5
  switch i32 %t35, label %L555 [ i32 1, label %L556 ]
L556:
  store i32 0, ptr %t5
  br label %L554
L551:
  store i8 1, ptr @__finalize_failed
  br label %L554
L555:
  %t36 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t37 = icmp ne i8 %t36, 0
  br i1 %t37, label %L557, label %L558, !prof !0
L557:
  %t38 = ptrtoint ptr @__exc.program_error to i64
  %t39 = inttoptr i64 %t38 to ptr
  store ptr %t39, ptr @__current_exception  ; a Finalize propagated an exception
  %t40 = load ptr, ptr @__pending_detail
  store ptr %t40, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L540
L558:
  ret ptr %t29
L541:
  %t41 = landingpad { ptr, i32 }
          cleanup
  br label %L540
L539:
  %t42 = call i64 @__ada_current_exception()
  %t43 = load ptr, ptr @__reported_detail
  %t44 = call ptr @__ada_master_current()
  store ptr %t44, ptr %t45
  br label %L560
L562:
  %t46 = load ptr, ptr %t45
  call void @__ada_master_unwind(ptr %t46)
  br label %L561
L560:
  br label %L564
L564:
  %t47 = load i32, ptr %t5
  switch i32 %t47, label %L565 [ i32 1, label %L566 ]
L566:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12037)
          to label %L567 unwind label %L563
L567:
  br label %L564
L563:
  %t50 = landingpad { ptr, i32 }
          cleanup
  br label %L562
L561:
  store i8 1, ptr @__finalize_failed
  br label %L564
L565:
  %t51 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L568, label %L569, !prof !0
L568:
  br label %L570
L570:
  %t53 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t53)  ; a Finalize propagated an exception
  unreachable
L569:
  store ptr %t43, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t42)  ; propagates after finalization
  unreachable
L559:
  %t54 = call ptr @__ada_master_current()
  store ptr %t54, ptr %t55
  br label %L571
L573:
  %t56 = load ptr, ptr %t55
  call void @__ada_master_unwind(ptr %t56)
  br label %L572
L571:
  br label %L575
L575:
  %t57 = load i32, ptr %t5
  switch i32 %t57, label %L576 [ i32 1, label %L577 ]
L577:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12037)
          to label %L578 unwind label %L574
L578:
  br label %L575
L574:
  %t60 = landingpad { ptr, i32 }
          cleanup
  br label %L573
L572:
  store i8 1, ptr @__finalize_failed
  br label %L575
L576:
  %t61 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L579, label %L580, !prof !0
L579:
  br label %L570  ; a Finalize propagated an exception
L580:
  br label %L570  ; missing return
}


; ============================================================
; FUNCTION Element
  ; [sparrow-strings.adb:257:3]
; ============================================================
define i8 @sparrow__strings__element_s3832266087(ptr nonnull readonly nocapture dereferenceable(24) %p0, i32 %p1) {
entry:
  %pos_s12039 = alloca i32
  %item_s12038 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %pos_s12039
  ; [sparrow-strings.adb:259:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %pos_s12039, !range !7
  %t7 = getelementptr i8, ptr %item_s12038, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Last
  %t9 = icmp sgt i32 %t5, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L584, label %L585  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L584:
  ; [sparrow-strings.adb:259:31]
  ; RAISE constraint_error
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L585:
  br label %L583
  ; -- END IF
L583:
  ; [sparrow-strings.adb:260:7]
  ; RETURN from Element
  %t14 = getelementptr i8, ptr %item_s12038, i64 4  ; field
  %t15 = load {ptr, ptr}, ptr %t14  ; .Data
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp eq ptr %a.data, null
  br i1 %t22, label %L586, label %L587, !prof !0
L586:
  br label %L588
L588:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; access check (null dereference)
  unreachable
L587:
  %t24 = load i32, ptr %pos_s12039, !range !7
  %a.last = sext i32 %t24 to i64
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t26  ; index - first
  %t29 = sub i64 %t27, %t26
  %t30 = add i64 %t29, 1
  %t31 = icmp slt i64 %t30, 1
  %index.room = select i1 %t31, i64 0, i64 %t30  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L589, label %L590, !prof !0
L589:
  br label %L588  ; index check failed
L590:
  %t34 = sext i32 %t24 to i64
  %t35 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t34, %t35  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  ret i8 %a.elt
}


; ============================================================
; FUNCTION Slice
  ; [sparrow-strings.adb:263:3]
; ============================================================
define {ptr, ptr} @sparrow__strings__slice_s2760011317(ptr nonnull readonly nocapture dereferenceable(24) %p0, i32 %p1, i32 %p2) {
entry:
  %low_s12041 = alloca i32
  %high_s12042 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %result_s12043 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.118 = alloca [2 x i32]  ; bounds for 1 dims
  %item_s12040 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %low_s12041
  store i32 %p2, ptr %high_s12042
  ; [sparrow-strings.adb:265:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %high_s12042, !range !8
  %t7 = getelementptr i8, ptr %item_s12040, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Last
  %t9 = icmp sgt i32 %t5, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L594, label %L595  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L594:
  ; [sparrow-strings.adb:265:32]
  ; RAISE constraint_error
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L595:
  br label %L593
  ; -- END IF
L593:
  ; [sparrow-strings.adb:266:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:266:14]
  ; CONST Result : {ptr, ptr}
  %t16 = add i32 0, 0
  %t17 = load i32, ptr %high_s12042, !range !8
  %t18 = load i32, ptr %low_s12041, !range !7
  %t20 = sub nsw i32 %t17, %t18  ; wrapping here is erroneous or impossible
  %t21 = add i32 0, 1
  %t23 = add nsw i32 %t20, %t21  ; wrapping here is erroneous or impossible
  %t24 = icmp sgt i32 %t16, %t23
  %t15 = select i1 %t24, i32 %t16, i32 %t23  ; 'MAX
  %t28 = icmp slt i32 1, 1
  %t29 = icmp sgt i32 %t15, 2147483647
  %t30 = or i1 %t28, %t29
  %t31 = icmp sle i32 1, %t15
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L596, label %L597, !prof !0
L596:
  br label %L598
L598:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; index range not compatible with index subtype
  unreachable
L597:
  ; apply To_Str (function)
  ; apply To_Str (function)
  %t35 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %item_s12040)
  %a.data = extractvalue {ptr, ptr} %t35, 0
  %a.bounds = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t42 = load i32, ptr %low_s12041, !range !7
  %t43 = load i32, ptr %high_s12042, !range !8
  %t44 = icmp slt i32 %t42, %a1.first
  %t45 = icmp sgt i32 %t42, %a1.last
  %t46 = or i1 %t44, %t45
  %t47 = icmp slt i32 %t43, %a1.first
  %t48 = or i1 %t46, %t47
  %t49 = icmp sgt i32 %t43, %a1.last
  %t50 = or i1 %t48, %t49
  %t51 = icmp sle i32 %t42, %t43
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L599, label %L600, !prof !0
L599:
  br label %L598  ; slice bound outside array
L600:
  %t53 = sub i32 %t42, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t53  ; &A (slice'FIRST)
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t42, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t43, ptr %a1.last.addr.57
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t61 = sext i32 1 to i64
  %t62 = sext i32 %t15 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %a.bounds.67 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = sext i32 %a1.first.69 to i64
  %t73 = sext i32 %a1.last.71 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = sext i32 %a1.first.79 to i64
  %t83 = sext i32 %a1.last.81 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %t88 = sext i32 1 to i64
  %t89 = sext i32 %t15 to i64
  %t90 = sub i64 %t89, %t88
  %t91 = add i64 %t90, 1
  %t92 = icmp sgt i64 %t88, %t89
  %t93 = select i1 %t92, i64 0, i64 %t91
  %t94 = icmp ne i64 %t87, 0
  %t95 = icmp ne i64 %t66, 0
  %t96 = or i1 %t94, %t95
  %t97 = icmp ne i64 %t77, %t93
  %t98 = and i1 %t97, %t96
  br i1 %t98, label %L601, label %L602, !prof !0
L601:
  br label %L598  ; length check failed
L602:
  %a.data.99 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.111 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.112 = ptrtoint ptr %stack.now.111 to i64
  %frame.reaches = sub i64 %stack.now.addr.112, %t110  ; where this frame reaches
  %stack.floor.114 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.115 = icmp ugt i64 %frame.reaches, %stack.floor.114
  br i1 %stack.fits.115, label %L604, label %L603, !prof !1  ; stack extent probe
L603:
  call void @__ada_stack_check(i64 %t110)  ; storage exhaustion check
  br label %L604
L604:
  %t116 = alloca i8, i64 %t110, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t116)
  call void @llvm.memcpy.p0.p0.i64(ptr %t116, ptr %a.data.99, i64 %t110, i1 false)
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.slot.118, i32 0
  store i32 1, ptr %a1.first.addr.119
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.slot.118, i32 1
  store i32 %t15, ptr %a1.last.addr.120
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %t116, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr %a.bounds.slot.118, 1
  store {ptr, ptr} %fat.122, ptr %result_s12043
  ; [sparrow-strings.adb:266:7]
  ; RETURN from Slice
  %t123 = load {ptr, ptr}, ptr %result_s12043
  %a.data.124 = extractvalue {ptr, ptr} %t123, 0
  %a.bounds.125 = extractvalue {ptr, ptr} %t123, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = sext i32 %a1.first.127 to i64
  %t131 = sext i32 %a1.last.129 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = mul i64 %t135, 1
  %a.block.bytes = add i64 %t136, 8  ; bounds and elements together
  %a.bounds.138 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.139 = getelementptr i8, ptr %a.bounds.138, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.138, ptr %a.bounds.125, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.139, ptr %a.data.124, i64 %t136, i1 false)
  %fat.data.140 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.141 = insertvalue {ptr, ptr} %fat.data.140, ptr %a.bounds.138, 1
  ret {ptr, ptr} %fat.141
}


; ============================================================
; FUNCTION Index
  ; [sparrow-strings.adb:269:3]
; ============================================================
define i32 @sparrow__strings__index_s3788277989(ptr nonnull readonly nocapture dereferenceable(24) %p0, {ptr, ptr} %p1, i32 %p2) inlinehint {
entry:
  %pattern_s12045 = alloca {ptr, ptr}
  %from_s12046 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %item_s12044 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %pattern_s12045
  store i32 %p2, ptr %from_s12046
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:270:6]
  ; RETURN from Index
  ; [sparrow-strings.adb:270:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = getelementptr i8, ptr %item_s12044, i64 20  ; field
  %t9 = load i32, ptr %t8  ; .Last
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L608, label %L609  ; IF expression condition
L608:
  %t14 = add i32 0, 0
  br label %L610
L610:
  br label %L607
L609:
  ; apply Index (function)
  ; apply To_Str (function)
  %t16 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %item_s12044)
  %t17 = load {ptr, ptr}, ptr %pattern_s12045
  %t18 = load i32, ptr %from_s12046, !range !7
  %t20 = call i32 @sparrow__strings__index_s4229855066({ptr, ptr} %t16, {ptr, ptr} %t17, i32 %t18, i8 0)
  br label %L611
L611:
  br label %L607
L607:
  %t21 = phi i32 [ %t14, %L610 ], [ %t20, %L611 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t21
}


; ============================================================
; FUNCTION &
  ; [sparrow-strings.adb:272:3]
; ============================================================
define ptr @sparrow__strings___26_s2719742189(ptr nonnull readonly nocapture dereferenceable(24) %p0, ptr nonnull readonly nocapture dereferenceable(24) %p1) inlinehint personality ptr @__ada_personality {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t64 = alloca ptr  ; anonymous object
  store ptr null, ptr %t64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L613, label %L612, !prof !1  ; stack extent probe
L612:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L613
L613:
  %left_s12047 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s12048 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L614
L616:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L615
L614:
  ; [sparrow-strings.adb:272:88]
  ; RETURN from &
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 24)  ; the result, built where it is returned
          to label %L618 unwind label %L617
L618:
  ; apply To_Str_Unbound (function)
  ; apply To_Str (function)
  %t11 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %left_s12047)
          to label %L619 unwind label %L617
L619:
  ; apply To_Str (function)
  %t13 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %right_s12048)
          to label %L620 unwind label %L617
L620:
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds.20 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %a.data.25 = extractvalue {ptr, ptr} %t13, 0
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
  br i1 %t50, label %L621, label %L622, !prof !0
L621:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L616
L622:
  %a.block.bytes = add i64 %t38, 8  ; bounds and elements together
  %a.bounds.55 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L623 unwind label %L617
L623:
  %a.data.56 = getelementptr i8, ptr %a.bounds.55, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.56, ptr %a.data, i64 %t31, i1 false)
  %t57 = getelementptr i8, ptr %a.data.56, i64 %t31
  call void @llvm.memcpy.p0.p0.i64(ptr %t57, ptr %a.data.25, i64 %t37, i1 false)
  %t58 = trunc i64 %t45 to i32
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  store i32 %t40, ptr %a1.first.addr.59
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  store i32 %t58, ptr %a1.last.addr.60
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.55, 1
  %t63 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat)
          to label %L624 unwind label %L617
L624:
  store ptr %t63, ptr %t64
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t63, i64 24, i1 false)  ; record return copy
  store ptr null, ptr %t64
  store i32 0, ptr %t5
  ret ptr %t9
L617:
  %t66 = landingpad { ptr, i32 }
          cleanup
  br label %L616
L615:
  call void @__ada_reraise()
  unreachable
L625:
  br label %L626
L626:
  %t67 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t67)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION &
  ; [sparrow-strings.adb:273:3]
; ============================================================
define ptr @sparrow__strings___26_s2497048015(ptr nonnull readonly nocapture dereferenceable(24) %p0, {ptr, ptr} %p1) inlinehint personality ptr @__ada_personality {
entry:
  %right_s12050 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t63 = alloca ptr  ; anonymous object
  store ptr null, ptr %t63
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L628, label %L627, !prof !1  ; stack extent probe
L627:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L628
L628:
  %left_s12049 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %right_s12050
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L629
L631:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L630
L629:
  ; [sparrow-strings.adb:273:88]
  ; RETURN from &
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 24)  ; the result, built where it is returned
          to label %L633 unwind label %L632
L633:
  ; apply To_Str_Unbound (function)
  ; apply To_Str (function)
  %t11 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %left_s12049)
          to label %L634 unwind label %L632
L634:
  %t12 = load {ptr, ptr}, ptr %right_s12050
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds.19 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %a1.last.addr.22 = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last.23 = load i32, ptr %a1.last.addr.22
  %a.data.24 = extractvalue {ptr, ptr} %t12, 0
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = sext i32 %a1.first.21 to i64
  %t32 = sext i32 %a1.last.23 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = add i64 %t30, %t36
  %t38 = icmp eq i64 %t30, 0
  %t39 = select i1 %t38, i32 %a1.first.21, i32 %a1.first  ; result low (null-left → right's low)
  %t40 = sext i32 %t39 to i64
  %t41 = add i64 %t40, %t37
  %t42 = sub i64 %t41, 1  ; low + total_len - 1
  %t43 = sext i32 %a1.last.23 to i64
  %t44 = select i1 %t38, i64 %t43, i64 %t42  ; result high (null-left → right's high)
  %t45 = icmp ne i64 %t37, 0
  %t47 = sext i32 2147483647 to i64
  %t48 = icmp sgt i64 %t44, %t47
  %t49 = and i1 %t48, %t45  ; upper-bound check (non-null result)
  br i1 %t49, label %L635, label %L636, !prof !0
L635:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  %t51 = inttoptr i64 %t50 to ptr
  store ptr %t51, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t52 = load ptr, ptr @__pending_detail
  store ptr %t52, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L631
L636:
  %a.block.bytes = add i64 %t37, 8  ; bounds and elements together
  %a.bounds.54 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L637 unwind label %L632
L637:
  %a.data.55 = getelementptr i8, ptr %a.bounds.54, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t30, i1 false)
  %t56 = getelementptr i8, ptr %a.data.55, i64 %t30
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data.24, i64 %t36, i1 false)
  %t57 = trunc i64 %t44 to i32
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  store i32 %t39, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  store i32 %t57, ptr %a1.last.addr.59
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.54, 1
  %t62 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat)
          to label %L638 unwind label %L632
L638:
  store ptr %t62, ptr %t63
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t62, i64 24, i1 false)  ; record return copy
  store ptr null, ptr %t63
  store i32 0, ptr %t5
  ret ptr %t9
L632:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L631
L630:
  call void @__ada_reraise()
  unreachable
L639:
  br label %L640
L640:
  %t66 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t66)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION &
  ; [sparrow-strings.adb:274:3]
; ============================================================
define ptr @sparrow__strings___26_s3641713379({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(24) %p1) inlinehint personality ptr @__ada_personality {
entry:
  %left_s12051 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t63 = alloca ptr  ; anonymous object
  store ptr null, ptr %t63
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L642, label %L641, !prof !1  ; stack extent probe
L641:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L642
L642:
  store {ptr, ptr} %p0, ptr %left_s12051
  %right_s12052 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L643
L645:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L644
L643:
  ; [sparrow-strings.adb:274:88]
  ; RETURN from &
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 24)  ; the result, built where it is returned
          to label %L647 unwind label %L646
L647:
  ; apply To_Str_Unbound (function)
  %t10 = load {ptr, ptr}, ptr %left_s12051
  ; apply To_Str (function)
  %t12 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %right_s12052)
          to label %L648 unwind label %L646
L648:
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.19 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %a1.last.addr.22 = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last.23 = load i32, ptr %a1.last.addr.22
  %a.data.24 = extractvalue {ptr, ptr} %t12, 0
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = sext i32 %a1.first.21 to i64
  %t32 = sext i32 %a1.last.23 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = add i64 %t30, %t36
  %t38 = icmp eq i64 %t30, 0
  %t39 = select i1 %t38, i32 %a1.first.21, i32 %a1.first  ; result low (null-left → right's low)
  %t40 = sext i32 %t39 to i64
  %t41 = add i64 %t40, %t37
  %t42 = sub i64 %t41, 1  ; low + total_len - 1
  %t43 = sext i32 %a1.last.23 to i64
  %t44 = select i1 %t38, i64 %t43, i64 %t42  ; result high (null-left → right's high)
  %t45 = icmp ne i64 %t37, 0
  %t47 = sext i32 2147483647 to i64
  %t48 = icmp sgt i64 %t44, %t47
  %t49 = and i1 %t48, %t45  ; upper-bound check (non-null result)
  br i1 %t49, label %L649, label %L650, !prof !0
L649:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  %t51 = inttoptr i64 %t50 to ptr
  store ptr %t51, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t52 = load ptr, ptr @__pending_detail
  store ptr %t52, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L645
L650:
  %a.block.bytes = add i64 %t37, 8  ; bounds and elements together
  %a.bounds.54 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L651 unwind label %L646
L651:
  %a.data.55 = getelementptr i8, ptr %a.bounds.54, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t30, i1 false)
  %t56 = getelementptr i8, ptr %a.data.55, i64 %t30
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data.24, i64 %t36, i1 false)
  %t57 = trunc i64 %t44 to i32
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  store i32 %t39, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  store i32 %t57, ptr %a1.last.addr.59
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.54, 1
  %t62 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat)
          to label %L652 unwind label %L646
L652:
  store ptr %t62, ptr %t63
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t62, i64 24, i1 false)  ; record return copy
  store ptr null, ptr %t63
  store i32 0, ptr %t5
  ret ptr %t9
L646:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L645
L644:
  call void @__ada_reraise()
  unreachable
L653:
  br label %L654
L654:
  %t66 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t66)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION &
  ; [sparrow-strings.adb:276:3]
; ============================================================
define ptr @sparrow__strings___26_s3229269726(ptr nonnull readonly nocapture dereferenceable(24) %p0, i8 %p1) personality ptr @__ada_personality {
entry:
  %right_s12054 = alloca i8
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %result_s12055 = alloca [24 x i8], align 8  ; record type
  %t27 = alloca ptr
  %t39 = alloca ptr
  %t49 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L656, label %L655, !prof !1  ; stack extent probe
L655:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L656
L656:
  %left_s12053 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %right_s12054
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L657
L659:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L658
L657:
  ; [sparrow-strings.adb:277:5]
  ; VAR Result : ptr
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12055, ptr %left_s12053, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %result_s12055)
          to label %L661 unwind label %L660
L661:
  store i32 1, ptr %t5
  ; [sparrow-strings.adb:279:7]
  ; CALL Append
  ; apply Append (procedure)
  %t13 = load i8, ptr %right_s12054
  %t16 = zext i8 %t13 to i32
  %t17 = icmp sge i32 %t16, 0
  %t18 = icmp sle i32 %t16, 255
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L663, label %L662, !prof !1
L662:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  %t21 = inttoptr i64 %t20 to ptr
  store ptr %t21, ptr @__current_exception  ; bound check
  %t22 = load ptr, ptr @__pending_detail
  store ptr %t22, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L659
L663:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12055, i8 %t13)
          to label %L664 unwind label %L660
L664:
  ; [sparrow-strings.adb:280:7]
  ; RETURN from &
  %t23 = invoke ptr @__ada_sec_stack_alloc(i64 24)  ; the result, built where it is returned
          to label %L665 unwind label %L660
L665:
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %result_s12055, i64 24, i1 false)  ; record return copy
  %t26 = call ptr @__ada_master_current()
  store ptr %t26, ptr %t27
  br label %L666
L668:
  %t28 = load ptr, ptr %t27
  call void @__ada_master_unwind(ptr %t28)
  br label %L667
L666:
  br label %L670
L670:
  %t29 = load i32, ptr %t5
  switch i32 %t29, label %L671 [ i32 1, label %L672 ]
L672:
  store i32 0, ptr %t5
  br label %L670
L667:
  store i8 1, ptr @__finalize_failed
  br label %L670
L671:
  %t30 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L673, label %L674, !prof !0
L673:
  %t32 = ptrtoint ptr @__exc.program_error to i64
  %t33 = inttoptr i64 %t32 to ptr
  store ptr %t33, ptr @__current_exception  ; a Finalize propagated an exception
  %t34 = load ptr, ptr @__pending_detail
  store ptr %t34, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L659
L674:
  ret ptr %t23
L660:
  %t35 = landingpad { ptr, i32 }
          cleanup
  br label %L659
L658:
  %t36 = call i64 @__ada_current_exception()
  %t37 = load ptr, ptr @__reported_detail
  %t38 = call ptr @__ada_master_current()
  store ptr %t38, ptr %t39
  br label %L676
L678:
  %t40 = load ptr, ptr %t39
  call void @__ada_master_unwind(ptr %t40)
  br label %L677
L676:
  br label %L680
L680:
  %t41 = load i32, ptr %t5
  switch i32 %t41, label %L681 [ i32 1, label %L682 ]
L682:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12055)
          to label %L683 unwind label %L679
L683:
  br label %L680
L679:
  %t44 = landingpad { ptr, i32 }
          cleanup
  br label %L678
L677:
  store i8 1, ptr @__finalize_failed
  br label %L680
L681:
  %t45 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L684, label %L685, !prof !0
L684:
  br label %L686
L686:
  %t47 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t47)  ; a Finalize propagated an exception
  unreachable
L685:
  store ptr %t37, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t36)  ; propagates after finalization
  unreachable
L675:
  %t48 = call ptr @__ada_master_current()
  store ptr %t48, ptr %t49
  br label %L687
L689:
  %t50 = load ptr, ptr %t49
  call void @__ada_master_unwind(ptr %t50)
  br label %L688
L687:
  br label %L691
L691:
  %t51 = load i32, ptr %t5
  switch i32 %t51, label %L692 [ i32 1, label %L693 ]
L693:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12055)
          to label %L694 unwind label %L690
L694:
  br label %L691
L690:
  %t54 = landingpad { ptr, i32 }
          cleanup
  br label %L689
L688:
  store i8 1, ptr @__finalize_failed
  br label %L691
L692:
  %t55 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L695, label %L696, !prof !0
L695:
  br label %L686  ; a Finalize propagated an exception
L696:
  br label %L686  ; missing return
}


; ============================================================
; FUNCTION =
  ; [sparrow-strings.adb:283:3]
; ============================================================
define i8 @sparrow__strings___3d_s2478752434(ptr nonnull readonly nocapture dereferenceable(24) %p0, ptr nonnull readonly nocapture dereferenceable(24) %p1) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t39 = alloca i1  ; whether the elements agree
  %left_s12056 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s12057 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:283:83]
  ; RETURN from =
  ; apply To_Str (function)
  %t8 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %left_s12056)
  ; apply To_Str (function)
  %t10 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %right_s12057)
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %a.bounds.22 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %t27 = sext i32 %a1.first.24 to i64
  %t28 = sext i32 %a1.last.26 to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = icmp eq i64 %t21, %t32
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.data.35 = extractvalue {ptr, ptr} %t10, 0
  %t36 = icmp eq i64 %t21, 0
  %t37 = icmp eq i64 %t32, 0
  %t38 = and i1 %t36, %t37
  store i1 %t33, ptr %t39
  br i1 %t33, label %L699, label %L700
L699:
  %t40 = call i32 @memcmp (ptr %a.data, ptr %a.data.35, i64 %t21)
  %t41 = icmp eq i32 %t40, 0
  store i1 %t41, ptr %t39
  br label %L700
L700:
  %t42 = load i1, ptr %t39
  %t43 = or i1 %t38, %t42
  %t44 = zext i1 %t43 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t44
}


; ============================================================
; FUNCTION =
  ; [sparrow-strings.adb:284:3]
; ============================================================
define i8 @sparrow__strings___3d_s3858517824(ptr nonnull readonly nocapture dereferenceable(24) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %right_s12059 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t38 = alloca i1  ; whether the elements agree
  %left_s12058 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %right_s12059
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:284:83]
  ; RETURN from =
  ; apply To_Str (function)
  %t8 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %left_s12058)
  %t9 = load {ptr, ptr}, ptr %right_s12059
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %a.bounds.21 = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr.22 = getelementptr inbounds i32, ptr %a.bounds.21, i32 0
  %a1.first.23 = load i32, ptr %a1.first.addr.22
  %a1.last.addr.24 = getelementptr inbounds i32, ptr %a.bounds.21, i32 1
  %a1.last.25 = load i32, ptr %a1.last.addr.24
  %t26 = sext i32 %a1.first.23 to i64
  %t27 = sext i32 %a1.last.25 to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = icmp eq i64 %t20, %t31
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.data.34 = extractvalue {ptr, ptr} %t9, 0
  %t35 = icmp eq i64 %t20, 0
  %t36 = icmp eq i64 %t31, 0
  %t37 = and i1 %t35, %t36
  store i1 %t32, ptr %t38
  br i1 %t32, label %L703, label %L704
L703:
  %t39 = call i32 @memcmp (ptr %a.data, ptr %a.data.34, i64 %t20)
  %t40 = icmp eq i32 %t39, 0
  store i1 %t40, ptr %t38
  br label %L704
L704:
  %t41 = load i1, ptr %t38
  %t42 = or i1 %t37, %t41
  %t43 = zext i1 %t42 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t43
}


; ============================================================
; FUNCTION <
  ; [sparrow-strings.adb:285:3]
; ============================================================
define i8 @sparrow__strings___3c_s2478752434(ptr nonnull readonly nocapture dereferenceable(24) %p0, ptr nonnull readonly nocapture dereferenceable(24) %p1) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %left_s12060 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s12061 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:285:83]
  ; RETURN from <
  ; apply To_Str (function)
  %t8 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %left_s12060)
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  ; apply To_Str (function)
  %t22 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %right_s12061)
  %a.data.23 = extractvalue {ptr, ptr} %t22, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t29 = sext i32 %a1.first.26 to i64
  %t30 = sext i32 %a1.last.28 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = icmp slt i64 %t20, %t34
  %t36 = select i1 %t35, i64 %t20, i64 %t34  ; the elements both arrays hold
  %t37 = call i32 @memcmp (ptr %a.data, ptr %a.data.23, i64 %t36)
  %t38 = icmp eq i64 %t20, %t34
  %t39 = select i1 %t35, i32 -1, i32 1
  %t40 = select i1 %t38, i32 0, i32 %t39
  %t41 = icmp eq i32 %t37, 0
  %t42 = select i1 %t41, i32 %t40, i32 %t37  ; a common prefix orders by length
  %t43 = icmp slt i32 %t42, 0
  %t44 = zext i1 %t43 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t44
}


; ============================================================
; PROCEDURE Append
  ; [sparrow-strings.adb:287:3]
; ============================================================
define void @sparrow__strings__append_s2452381181(ptr nonnull noalias nocapture dereferenceable(24) %p0, {ptr, ptr} %p1) {
entry:
  %tail_s12063 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L708, label %L707, !prof !1  ; stack extent probe
L707:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L708
L708:
  %item_s12062 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %tail_s12063
  ; [sparrow-strings.adb:289:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t7 = getelementptr i8, ptr %item_s12062, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Last
  %t10 = load {ptr, ptr}, ptr %tail_s12063
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %t23 = sext i32 %t8 to i64
  %t24 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t23, i64 %t21)
  %t25 = extractvalue {i64, i1} %t24, 0
  %t26 = extractvalue {i64, i1} %t24, 1
  br i1 %t26, label %L709, label %L710, !prof !0
L709:
  br label %L711
L711:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L710:
  %t30 = sext i32 0 to i64
  %t31 = sext i32 2147483647 to i64
  %t32 = icmp sge i64 %t25, %t30
  %t33 = icmp sle i64 %t25, %t31
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L713, label %L712, !prof !1
L712:
  br label %L711  ; bound check
L713:
  %t35 = trunc i64 %t25 to i32
  call void @sparrow__strings__reserve_s3614036170(ptr %item_s12062, i32 %t35)
  ; [sparrow-strings.adb:290:7]
  ; ASSIGN indexed/slice :=
  %t37 = getelementptr i8, ptr %item_s12062, i64 4  ; field
  %t38 = load {ptr, ptr}, ptr %t37  ; .Data
  %a.data = extractvalue {ptr, ptr} %t38, 0
  %a.bounds.40 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %t45 = icmp eq ptr %a.data, null
  br i1 %t45, label %L714, label %L715, !prof !0
L714:
  br label %L711  ; access check (null dereference)
L715:
  %t47 = getelementptr i8, ptr %item_s12062, i64 20  ; field
  %t48 = load i32, ptr %t47  ; .Last
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L716, label %L717, !prof !0
L716:
  br label %L711  ; arithmetic overflow
L717:
  %t55 = getelementptr i8, ptr %item_s12062, i64 20  ; field
  %t56 = load i32, ptr %t55  ; .Last
  %t58 = load {ptr, ptr}, ptr %tail_s12063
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
  %t71 = sext i32 %t56 to i64
  %t72 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t71, i64 %t69)
  %t73 = extractvalue {i64, i1} %t72, 0
  %t74 = extractvalue {i64, i1} %t72, 1
  br i1 %t74, label %L718, label %L719, !prof !0
L718:
  br label %L711  ; arithmetic overflow
L719:
  %t75 = sext i32 %t52 to i64
  %t76 = sext i32 %a1.first.42 to i64
  %t77 = sext i32 %a1.last.44 to i64
  %t78 = icmp slt i64 %t75, %t76
  %t79 = icmp sgt i64 %t75, %t77
  %t80 = or i1 %t78, %t79
  %t81 = icmp slt i64 %t73, %t76
  %t82 = or i1 %t80, %t81
  %t83 = icmp sgt i64 %t73, %t77
  %t84 = or i1 %t82, %t83
  %t85 = icmp sle i64 %t75, %t73
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L720, label %L721, !prof !0
L720:
  br label %L711  ; slice bound outside array
L721:
  %t87 = sub i64 %t75, %t76  ; slice start - array low
  %t88 = sext i64 %t75 to i128
  %t89 = sext i64 %t73 to i128
  %t90 = sub i128 %t89, %t88
  %t91 = add i128 %t90, 1
  %t92 = icmp sgt i128 %t88, %t89
  %t93 = select i1 %t92, i128 0, i128 %t91
  %t94 = trunc i128 %t93 to i64
  %t95 = load {ptr, ptr}, ptr %tail_s12063
  %a.data.97 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %t95, 1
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
  %t110 = icmp ne i64 %t109, %t94
  br i1 %t110, label %L722, label %L723, !prof !0
L722:
  br label %L711  ; length check failed
L723:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t87  ; &A (component)
  %a.elt.addr.112 = getelementptr inbounds [1 x i8], ptr %a.data.97, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.112, i64 %t94, i1 false)
  ; [sparrow-strings.adb:291:7]
  ; ASSIGN .Last :=
  %t114 = getelementptr i8, ptr %item_s12062, i64 20  ; field
  %t116 = getelementptr i8, ptr %item_s12062, i64 20  ; field
  %t117 = load i32, ptr %t116  ; .Last
  %t119 = load {ptr, ptr}, ptr %tail_s12063
  %a.bounds.120 = extractvalue {ptr, ptr} %t119, 1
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
  %t132 = sext i32 %t117 to i64
  %t133 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t132, i64 %t130)
  %t134 = extractvalue {i64, i1} %t133, 0
  %t135 = extractvalue {i64, i1} %t133, 1
  br i1 %t135, label %L724, label %L725, !prof !0
L724:
  br label %L711  ; arithmetic overflow
L725:
  %t138 = sext i32 0 to i64
  %t139 = sext i32 2147483647 to i64
  %t140 = icmp sge i64 %t134, %t138
  %t141 = icmp sle i64 %t134, %t139
  %t142 = and i1 %t140, %t141
  br i1 %t142, label %L727, label %L726, !prof !1
L726:
  br label %L711  ; bound check
L727:
  %t143 = trunc i64 %t134 to i32
  store i32 %t143, ptr %t114  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Append
  ; [sparrow-strings.adb:294:3]
; ============================================================
define void @sparrow__strings__append_s3950783022(ptr nonnull noalias nocapture dereferenceable(24) %p0, i8 %p1) {
entry:
  %tail_s12065 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L729, label %L728, !prof !1  ; stack extent probe
L728:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L729
L729:
  %item_s12064 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %tail_s12065
  ; [sparrow-strings.adb:296:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t7 = getelementptr i8, ptr %item_s12064, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Last
  %t9 = add i32 0, 1
  %t11 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t8, i32 %t9)
  %t12 = extractvalue {i32, i1} %t11, 0
  %t13 = extractvalue {i32, i1} %t11, 1
  br i1 %t13, label %L730, label %L731, !prof !0
L730:
  br label %L732
L732:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; arithmetic overflow
  unreachable
L731:
  call void @sparrow__strings__reserve_s3614036170(ptr %item_s12064, i32 %t12)
  ; [sparrow-strings.adb:297:7]
  ; ASSIGN .Last :=
  %t16 = getelementptr i8, ptr %item_s12064, i64 20  ; field
  %t18 = getelementptr i8, ptr %item_s12064, i64 20  ; field
  %t19 = load i32, ptr %t18  ; .Last
  %t20 = add i32 0, 1
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L733, label %L734, !prof !0
L733:
  br label %L732  ; arithmetic overflow
L734:
  %t27 = icmp sge i32 %t23, 0
  %t28 = icmp sle i32 %t23, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L736, label %L735, !prof !1
L735:
  br label %L732  ; bound check
L736:
  store i32 %t23, ptr %t16  ; assignment
  ; [sparrow-strings.adb:298:7]
  ; ASSIGN indexed/slice :=
  %t31 = getelementptr i8, ptr %item_s12064, i64 4  ; field
  %t32 = load {ptr, ptr}, ptr %t31  ; .Data
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %a.bounds = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t39 = icmp eq ptr %a.data, null
  br i1 %t39, label %L737, label %L738, !prof !0
L737:
  br label %L732  ; access check (null dereference)
L738:
  %t41 = getelementptr i8, ptr %item_s12064, i64 20  ; field
  %t42 = load i32, ptr %t41  ; .Last
  %a.last = sext i32 %t42 to i64
  %t44 = sext i32 %a1.first to i64
  %t45 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t44  ; index - first
  %t47 = sub i64 %t45, %t44
  %t48 = add i64 %t47, 1
  %t49 = icmp slt i64 %t48, 1
  %index.room = select i1 %t49, i64 0, i64 %t48  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L739, label %L740, !prof !0
L739:
  br label %L732  ; index check failed
L740:
  %t52 = sext i32 %t42 to i64
  %t53 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t52, %t53  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t56 = load i8, ptr %tail_s12065
  ; bound check omitted: the operands confine the value to Char
  store i8 %t56, ptr %a.elt.addr  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Append
  ; [sparrow-strings.adb:301:3]
; ============================================================
define void @sparrow__strings__append_s2483277851(ptr nonnull noalias nocapture dereferenceable(24) %p0, ptr nonnull readonly nocapture dereferenceable(24) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L742, label %L741, !prof !1  ; stack extent probe
L741:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L742
L742:
  %item_s12066 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %tail_s12067 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:303:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply To_Str (function)
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %tail_s12067)
  call void @sparrow__strings__append_s2452381181(ptr %item_s12066, {ptr, ptr} %t9)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-strings.adb:306:3]
; ============================================================
define void @sparrow__strings__set_s2452381181(ptr nonnull noalias nocapture dereferenceable(24) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %val_s12069 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t14 = alloca ptr  ; anonymous object
  store ptr null, ptr %t14
  %t17 = alloca ptr
  %t29 = alloca ptr
  %t39 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L744, label %L743, !prof !1  ; stack extent probe
L743:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L744
L744:
  %item_s12068 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %val_s12069
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L745
L747:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L746
L745:
  ; [sparrow-strings.adb:308:7]
  ; ASSIGN Item :=
  ; apply To_Str_Unbound (function)
  %t12 = load {ptr, ptr}, ptr %val_s12069
  %t13 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t12)
          to label %L749 unwind label %L748
L749:
  store ptr %t13, ptr %t14
  store i32 1, ptr %t7
  %t16 = call ptr @__ada_master_current()
  store ptr %t16, ptr %t17
  br label %L750
L752:
  %t18 = load ptr, ptr %t17
  call void @__ada_master_unwind(ptr %t18)
  br label %L751
L750:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %item_s12068)
          to label %L754 unwind label %L753
L754:
  call void @llvm.memcpy.p0.p0.i64(ptr %item_s12068, ptr %t13, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %item_s12068)
          to label %L755 unwind label %L753
L755:
  br label %L756
L753:
  %t19 = landingpad { ptr, i32 }
          cleanup
  br label %L752
L751:
  store i8 1, ptr @__finalize_failed
  br label %L756
L756:
  %t20 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L757, label %L758, !prof !0
L757:
  %t22 = ptrtoint ptr @__exc.program_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L747
L758:
  br label %L759
L748:
  %t25 = landingpad { ptr, i32 }
          cleanup
  br label %L747
L746:
  %t26 = call i64 @__ada_current_exception()
  %t27 = load ptr, ptr @__reported_detail
  %t28 = call ptr @__ada_master_current()
  store ptr %t28, ptr %t29
  br label %L760
L762:
  %t30 = load ptr, ptr %t29
  call void @__ada_master_unwind(ptr %t30)
  br label %L761
L760:
  br label %L764
L764:
  %t31 = load i32, ptr %t7
  switch i32 %t31, label %L765 [ i32 1, label %L766 ]
L766:
  store i32 0, ptr %t7
  %t32 = load ptr, ptr %t14
  %t33 = icmp ne ptr %t32, null
  br i1 %t33, label %L767, label %L764
L767:
  store ptr null, ptr %t14
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t32)
          to label %L768 unwind label %L763
L768:
  br label %L764
L763:
  %t34 = landingpad { ptr, i32 }
          cleanup
  br label %L762
L761:
  store i8 1, ptr @__finalize_failed
  br label %L764
L765:
  %t35 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L769, label %L770, !prof !0
L769:
  br label %L771
L771:
  %t37 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t37)  ; a Finalize propagated an exception
  unreachable
L770:
  store ptr %t27, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t26)  ; propagates after finalization
  unreachable
L759:
  %t38 = call ptr @__ada_master_current()
  store ptr %t38, ptr %t39
  br label %L772
L774:
  %t40 = load ptr, ptr %t39
  call void @__ada_master_unwind(ptr %t40)
  br label %L773
L772:
  br label %L776
L776:
  %t41 = load i32, ptr %t7
  switch i32 %t41, label %L777 [ i32 1, label %L778 ]
L778:
  store i32 0, ptr %t7
  %t42 = load ptr, ptr %t14
  %t43 = icmp ne ptr %t42, null
  br i1 %t43, label %L779, label %L776
L779:
  store ptr null, ptr %t14
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t42)
          to label %L780 unwind label %L775
L780:
  br label %L776
L775:
  %t44 = landingpad { ptr, i32 }
          cleanup
  br label %L774
L773:
  store i8 1, ptr @__finalize_failed
  br label %L776
L777:
  %t45 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L781, label %L782, !prof !0
L781:
  br label %L771  ; a Finalize propagated an exception
L782:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Replace_Element
  ; [sparrow-strings.adb:311:3]
; ============================================================
define void @sparrow__strings__replace_element_s3385204551(ptr nonnull noalias nocapture dereferenceable(24) %p0, i32 %p1, i8 %p2) {
entry:
  %pos_s12071 = alloca i32
  %val_s12072 = alloca i8
  %item_s12070 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %pos_s12071
  store i8 %p2, ptr %val_s12072
  ; [sparrow-strings.adb:313:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %pos_s12071, !range !7
  %t7 = getelementptr i8, ptr %item_s12070, i64 20  ; field
  %t8 = load i32, ptr %t7  ; .Last
  %t9 = icmp sgt i32 %t5, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L786, label %L787  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L786:
  ; [sparrow-strings.adb:313:31]
  ; RAISE constraint_error
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L787:
  br label %L785
  ; -- END IF
L785:
  ; [sparrow-strings.adb:314:7]
  ; ASSIGN indexed/slice :=
  %t14 = getelementptr i8, ptr %item_s12070, i64 4  ; field
  %t15 = load {ptr, ptr}, ptr %t14  ; .Data
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp eq ptr %a.data, null
  br i1 %t22, label %L788, label %L789, !prof !0
L788:
  br label %L790
L790:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; access check (null dereference)
  unreachable
L789:
  %t24 = load i32, ptr %pos_s12071, !range !7
  %a.last = sext i32 %t24 to i64
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t26  ; index - first
  %t29 = sub i64 %t27, %t26
  %t30 = add i64 %t29, 1
  %t31 = icmp slt i64 %t30, 1
  %index.room = select i1 %t31, i64 0, i64 %t30  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L791, label %L792, !prof !0
L791:
  br label %L790  ; index check failed
L792:
  %t34 = sext i32 %t24 to i64
  %t35 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t34, %t35  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t38 = load i8, ptr %val_s12072
  ; bound check omitted: the operands confine the value to Char
  store i8 %t38, ptr %a.elt.addr  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Delete
  ; [sparrow-strings.adb:317:3]
; ============================================================
define void @sparrow__strings__delete_s3761450613(ptr nonnull noalias nocapture dereferenceable(24) %p0, i32 %p1, i32 %p2) personality ptr @__ada_personality {
entry:
  %from_s12074 = alloca i32
  %through_s12075 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %t21 = alloca i32  ; finalization cursor
  %t23 = alloca ptr
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.92 = alloca [2 x i32]  ; bounds for 1 dims
  %t147 = alloca ptr  ; anonymous object
  store ptr null, ptr %t147
  %t150 = alloca ptr
  %t162 = alloca ptr
  %t172 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L794, label %L793, !prof !1  ; stack extent probe
L793:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L794
L794:
  %item_s12073 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %from_s12074
  store i32 %p2, ptr %through_s12075
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:319:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr %through_s12075, !range !8
  %t8 = load i32, ptr %from_s12074, !range !7
  %t9 = icmp slt i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L796, label %L797  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L796:
  ; [sparrow-strings.adb:319:30]
  ; RETURN from Delete
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L797:
  br label %L795
  ; -- END IF
L795:
  ; [sparrow-strings.adb:320:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = load i32, ptr %through_s12075, !range !8
  %t15 = getelementptr i8, ptr %item_s12073, i64 20  ; field
  %t16 = load i32, ptr %t15  ; .Last
  %t17 = icmp sgt i32 %t13, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L799, label %L800  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L799:
  ; [sparrow-strings.adb:320:35]
  ; RAISE constraint_error
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; raise statement
  unreachable
L800:
  br label %L798
  ; -- END IF
L798:
  store i32 0, ptr %t21
  %t22 = call ptr @__ada_master_current()
  store ptr %t22, ptr %t23
  br label %L801
L803:
  %t24 = load ptr, ptr %t23
  call void @__ada_master_unwind(ptr %t24)
  br label %L802
L801:
  ; [sparrow-strings.adb:321:7]
  ; ASSIGN Item :=
  ; apply To_Str_Unbound (function)
  ; apply To_Str (function)
  ; apply To_Str (function)
  %t27 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %item_s12073)
          to label %L805 unwind label %L804
L805:
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = add i32 0, 1
  %t35 = load i32, ptr %from_s12074, !range !7
  %t36 = add i32 0, 1
  %t38 = sub nsw i32 %t35, %t36  ; wrapping here is erroneous or impossible
  %t39 = icmp slt i32 %t34, %a1.first
  %t40 = icmp sgt i32 %t34, %a1.last
  %t41 = or i1 %t39, %t40
  %t42 = icmp slt i32 %t38, %a1.first
  %t43 = or i1 %t41, %t42
  %t44 = icmp sgt i32 %t38, %a1.last
  %t45 = or i1 %t43, %t44
  %t46 = icmp sle i32 %t34, %t38
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L806, label %L807, !prof !0
L806:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  %t49 = inttoptr i64 %t48 to ptr
  store ptr %t49, ptr @__current_exception  ; slice bound outside array
  %t50 = load ptr, ptr @__pending_detail
  store ptr %t50, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L803
L807:
  %t51 = sub i32 %t34, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t51  ; &A (slice'FIRST)
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t34, ptr %a1.first.addr.54
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t38, ptr %a1.last.addr.55
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  ; apply To_Str (function)
  ; apply To_Str (function)
  %t59 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %item_s12073)
          to label %L808 unwind label %L804
L808:
  %a.data.60 = extractvalue {ptr, ptr} %t59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = load i32, ptr %through_s12075, !range !8
  %t67 = add i32 0, 1
  %t69 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t66, i32 %t67)
  %t70 = extractvalue {i32, i1} %t69, 0
  %t71 = extractvalue {i32, i1} %t69, 1
  br i1 %t71, label %L809, label %L810, !prof !0
L809:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  %t73 = inttoptr i64 %t72 to ptr
  store ptr %t73, ptr @__current_exception  ; arithmetic overflow
  %t74 = load ptr, ptr @__pending_detail
  store ptr %t74, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L803
L810:
  %t76 = getelementptr i8, ptr %item_s12073, i64 20  ; field
  %t77 = load i32, ptr %t76  ; .Last
  %t78 = icmp slt i32 %t70, %a1.first.63
  %t79 = icmp sgt i32 %t70, %a1.last.65
  %t80 = or i1 %t78, %t79
  %t81 = icmp slt i32 %t77, %a1.first.63
  %t82 = or i1 %t80, %t81
  %t83 = icmp sgt i32 %t77, %a1.last.65
  %t84 = or i1 %t82, %t83
  %t85 = icmp sle i32 %t70, %t77
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L811, label %L812, !prof !0
L811:
  %t87 = ptrtoint ptr @__exc.constraint_error to i64
  %t88 = inttoptr i64 %t87 to ptr
  store ptr %t88, ptr @__current_exception  ; slice bound outside array
  %t89 = load ptr, ptr @__pending_detail
  store ptr %t89, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L803
L812:
  %t90 = sub i32 %t70, %a1.first.63
  %slice.data.91 = getelementptr inbounds [1 x i8], ptr %a.data.60, i32 %t90  ; &A (slice'FIRST)
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.slot.92, i32 0
  store i32 %t70, ptr %a1.first.addr.93
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot.92, i32 1
  store i32 %t77, ptr %a1.last.addr.94
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %slice.data.91, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr %a.bounds.slot.92, 1
  %a.bounds.97 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %a.data.102 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.103 = extractvalue {ptr, ptr} %fat.96, 1
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  %a1.first.105 = load i32, ptr %a1.first.addr.104
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.103, i32 1
  %a1.last.107 = load i32, ptr %a1.last.addr.106
  %a.data.108 = extractvalue {ptr, ptr} %fat.96, 0
  %t109 = sext i32 %a1.first.99 to i64
  %t110 = sext i32 %a1.last.101 to i64
  %t111 = sub i64 %t110, %t109
  %t112 = add i64 %t111, 1
  %t113 = icmp sgt i64 %t109, %t110
  %t114 = select i1 %t113, i64 0, i64 %t112
  %t115 = sext i32 %a1.first.105 to i64
  %t116 = sext i32 %a1.last.107 to i64
  %t117 = sub i64 %t116, %t115
  %t118 = add i64 %t117, 1
  %t119 = icmp sgt i64 %t115, %t116
  %t120 = select i1 %t119, i64 0, i64 %t118
  %t121 = add i64 %t114, %t120
  %t122 = icmp eq i64 %t114, 0
  %t123 = select i1 %t122, i32 %a1.first.105, i32 %a1.first.99  ; result low (null-left → right's low)
  %t124 = sext i32 %t123 to i64
  %t125 = add i64 %t124, %t121
  %t126 = sub i64 %t125, 1  ; low + total_len - 1
  %t127 = sext i32 %a1.last.107 to i64
  %t128 = select i1 %t122, i64 %t127, i64 %t126  ; result high (null-left → right's high)
  %t129 = icmp ne i64 %t121, 0
  %t131 = sext i32 2147483647 to i64
  %t132 = icmp sgt i64 %t128, %t131
  %t133 = and i1 %t132, %t129  ; upper-bound check (non-null result)
  br i1 %t133, label %L813, label %L814, !prof !0
L813:
  %t134 = ptrtoint ptr @__exc.constraint_error to i64
  %t135 = inttoptr i64 %t134 to ptr
  store ptr %t135, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t136 = load ptr, ptr @__pending_detail
  store ptr %t136, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L803
L814:
  %a.block.bytes = add i64 %t121, 8  ; bounds and elements together
  %a.bounds.138 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L815 unwind label %L804
L815:
  %a.data.139 = getelementptr i8, ptr %a.bounds.138, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.139, ptr %a.data.102, i64 %t114, i1 false)
  %t140 = getelementptr i8, ptr %a.data.139, i64 %t114
  call void @llvm.memcpy.p0.p0.i64(ptr %t140, ptr %a.data.108, i64 %t120, i1 false)
  %t141 = trunc i64 %t128 to i32
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  store i32 %t123, ptr %a1.first.addr.142
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  store i32 %t141, ptr %a1.last.addr.143
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr %a.bounds.138, 1
  %t146 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.145)
          to label %L816 unwind label %L804
L816:
  store ptr %t146, ptr %t147
  store i32 1, ptr %t21
  %t149 = call ptr @__ada_master_current()
  store ptr %t149, ptr %t150
  br label %L817
L819:
  %t151 = load ptr, ptr %t150
  call void @__ada_master_unwind(ptr %t151)
  br label %L818
L817:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %item_s12073)
          to label %L821 unwind label %L820
L821:
  call void @llvm.memcpy.p0.p0.i64(ptr %item_s12073, ptr %t146, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %item_s12073)
          to label %L822 unwind label %L820
L822:
  br label %L823
L820:
  %t152 = landingpad { ptr, i32 }
          cleanup
  br label %L819
L818:
  store i8 1, ptr @__finalize_failed
  br label %L823
L823:
  %t153 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t154 = icmp ne i8 %t153, 0
  br i1 %t154, label %L824, label %L825, !prof !0
L824:
  %t155 = ptrtoint ptr @__exc.program_error to i64
  %t156 = inttoptr i64 %t155 to ptr
  store ptr %t156, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t157 = load ptr, ptr @__pending_detail
  store ptr %t157, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L803
L825:
  br label %L826
L804:
  %t158 = landingpad { ptr, i32 }
          cleanup
  br label %L803
L802:
  %t159 = call i64 @__ada_current_exception()
  %t160 = load ptr, ptr @__reported_detail
  %t161 = call ptr @__ada_master_current()
  store ptr %t161, ptr %t162
  br label %L827
L829:
  %t163 = load ptr, ptr %t162
  call void @__ada_master_unwind(ptr %t163)
  br label %L828
L827:
  br label %L831
L831:
  %t164 = load i32, ptr %t21
  switch i32 %t164, label %L832 [ i32 1, label %L833 ]
L833:
  store i32 0, ptr %t21
  %t165 = load ptr, ptr %t147
  %t166 = icmp ne ptr %t165, null
  br i1 %t166, label %L834, label %L831
L834:
  store ptr null, ptr %t147
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t165)
          to label %L835 unwind label %L830
L835:
  br label %L831
L830:
  %t167 = landingpad { ptr, i32 }
          cleanup
  br label %L829
L828:
  store i8 1, ptr @__finalize_failed
  br label %L831
L832:
  %t168 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t169 = icmp ne i8 %t168, 0
  br i1 %t169, label %L836, label %L837, !prof !0
L836:
  br label %L838
L838:
  %t170 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t170)  ; a Finalize propagated an exception
  unreachable
L837:
  store ptr %t160, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t159)  ; propagates after finalization
  unreachable
L826:
  %t171 = call ptr @__ada_master_current()
  store ptr %t171, ptr %t172
  br label %L839
L841:
  %t173 = load ptr, ptr %t172
  call void @__ada_master_unwind(ptr %t173)
  br label %L840
L839:
  br label %L843
L843:
  %t174 = load i32, ptr %t21
  switch i32 %t174, label %L844 [ i32 1, label %L845 ]
L845:
  store i32 0, ptr %t21
  %t175 = load ptr, ptr %t147
  %t176 = icmp ne ptr %t175, null
  br i1 %t176, label %L846, label %L843
L846:
  store ptr null, ptr %t147
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t175)
          to label %L847 unwind label %L842
L847:
  br label %L843
L842:
  %t177 = landingpad { ptr, i32 }
          cleanup
  br label %L841
L840:
  store i8 1, ptr @__finalize_failed
  br label %L843
L844:
  %t178 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t179 = icmp ne i8 %t178, 0
  br i1 %t179, label %L848, label %L849, !prof !0
L848:
  br label %L838  ; a Finalize propagated an exception
L849:
  %ss.mark.held.180 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.180)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Insert
  ; [sparrow-strings.adb:324:3]
; ============================================================
define void @sparrow__strings__insert_s2831483686(ptr nonnull noalias nocapture dereferenceable(24) %p0, i32 %p1, {ptr, ptr} %p2) personality ptr @__ada_personality {
entry:
  %before_s12077 = alloca i32
  %val_s12078 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t21 = alloca i32  ; finalization cursor
  %t23 = alloca ptr
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.85 = alloca [2 x i32]  ; bounds for 1 dims
  %t157 = alloca ptr  ; anonymous object
  store ptr null, ptr %t157
  %t160 = alloca ptr
  %t172 = alloca ptr
  %t182 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L851, label %L850, !prof !1  ; stack extent probe
L850:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L851
L851:
  %item_s12076 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %before_s12077
  store {ptr, ptr} %p2, ptr %val_s12078
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:326:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr %before_s12077, !range !7
  %t9 = getelementptr i8, ptr %item_s12076, i64 20  ; field
  %t10 = load i32, ptr %t9  ; .Last
  %t11 = add i32 0, 1
  %t13 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t10, i32 %t11)
  %t14 = extractvalue {i32, i1} %t13, 0
  %t15 = extractvalue {i32, i1} %t13, 1
  br i1 %t15, label %L853, label %L854, !prof !0
L853:
  br label %L855
L855:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; arithmetic overflow
  unreachable
L854:
  %t17 = icmp sgt i32 %t7, %t14
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L856, label %L857  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L856:
  ; [sparrow-strings.adb:326:38]
  ; RAISE constraint_error
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; raise statement
  unreachable
L857:
  br label %L852
  ; -- END IF
L852:
  store i32 0, ptr %t21
  %t22 = call ptr @__ada_master_current()
  store ptr %t22, ptr %t23
  br label %L858
L860:
  %t24 = load ptr, ptr %t23
  call void @__ada_master_unwind(ptr %t24)
  br label %L859
L858:
  ; [sparrow-strings.adb:327:7]
  ; ASSIGN Item :=
  ; apply To_Str_Unbound (function)
  ; apply To_Str (function)
  ; apply To_Str (function)
  %t27 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %item_s12076)
          to label %L862 unwind label %L861
L862:
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = add i32 0, 1
  %t35 = load i32, ptr %before_s12077, !range !7
  %t36 = add i32 0, 1
  %t38 = sub nsw i32 %t35, %t36  ; wrapping here is erroneous or impossible
  %t39 = icmp slt i32 %t34, %a1.first
  %t40 = icmp sgt i32 %t34, %a1.last
  %t41 = or i1 %t39, %t40
  %t42 = icmp slt i32 %t38, %a1.first
  %t43 = or i1 %t41, %t42
  %t44 = icmp sgt i32 %t38, %a1.last
  %t45 = or i1 %t43, %t44
  %t46 = icmp sle i32 %t34, %t38
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L863, label %L864, !prof !0
L863:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  %t49 = inttoptr i64 %t48 to ptr
  store ptr %t49, ptr @__current_exception  ; slice bound outside array
  %t50 = load ptr, ptr @__pending_detail
  store ptr %t50, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L860
L864:
  %t51 = sub i32 %t34, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t51  ; &A (slice'FIRST)
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t34, ptr %a1.first.addr.54
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t38, ptr %a1.last.addr.55
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t58 = load {ptr, ptr}, ptr %val_s12078
  ; apply To_Str (function)
  ; apply To_Str (function)
  %t60 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %item_s12076)
          to label %L865 unwind label %L861
L865:
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = load i32, ptr %before_s12077, !range !7
  %t69 = getelementptr i8, ptr %item_s12076, i64 20  ; field
  %t70 = load i32, ptr %t69  ; .Last
  %t71 = icmp slt i32 %t67, %a1.first.64
  %t72 = icmp sgt i32 %t67, %a1.last.66
  %t73 = or i1 %t71, %t72
  %t74 = icmp slt i32 %t70, %a1.first.64
  %t75 = or i1 %t73, %t74
  %t76 = icmp sgt i32 %t70, %a1.last.66
  %t77 = or i1 %t75, %t76
  %t78 = icmp sle i32 %t67, %t70
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L866, label %L867, !prof !0
L866:
  %t80 = ptrtoint ptr @__exc.constraint_error to i64
  %t81 = inttoptr i64 %t80 to ptr
  store ptr %t81, ptr @__current_exception  ; slice bound outside array
  %t82 = load ptr, ptr @__pending_detail
  store ptr %t82, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L860
L867:
  %t83 = sub i32 %t67, %a1.first.64
  %slice.data.84 = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t83  ; &A (slice'FIRST)
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot.85, i32 0
  store i32 %t67, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.slot.85, i32 1
  store i32 %t70, ptr %a1.last.addr.87
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %slice.data.84, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.slot.85, 1
  %a.bounds.90 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.91 = getelementptr inbounds i32, ptr %a.bounds.90, i32 0
  %a1.first.92 = load i32, ptr %a1.first.addr.91
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.94 = load i32, ptr %a1.last.addr.93
  %a.data.95 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.96 = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %a.data.101 = extractvalue {ptr, ptr} %t58, 0
  %a.bounds.102 = extractvalue {ptr, ptr} %fat.89, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %a.data.107 = extractvalue {ptr, ptr} %fat.89, 0
  %t108 = sext i32 %a1.first.92 to i64
  %t109 = sext i32 %a1.last.94 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = sext i32 %a1.first.98 to i64
  %t115 = sext i32 %a1.last.100 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t120 = add i64 %t113, %t119
  %t121 = sext i32 %a1.first.104 to i64
  %t122 = sext i32 %a1.last.106 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %t127 = add i64 %t120, %t126
  %t128 = icmp eq i64 %t113, 0
  %t129 = select i1 %t128, i32 %a1.first.98, i32 %a1.first.92  ; result low (null-left → right's low)
  %t130 = icmp eq i64 %t120, 0
  %t131 = select i1 %t130, i32 %a1.first.104, i32 %t129  ; result low (null-left → right's low)
  %t132 = sext i32 %t131 to i64
  %t133 = add i64 %t132, %t127
  %t134 = sub i64 %t133, 1  ; low + total_len - 1
  %t135 = sext i32 %a1.last.106 to i64
  %t136 = select i1 %t130, i64 %t135, i64 %t134  ; result high (null-left → right's high)
  %t137 = icmp ne i64 %t127, 0
  %t139 = sext i32 2147483647 to i64
  %t140 = icmp sgt i64 %t136, %t139
  %t141 = and i1 %t140, %t137  ; upper-bound check (non-null result)
  br i1 %t141, label %L868, label %L869, !prof !0
L868:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L860
L869:
  %a.block.bytes = add i64 %t127, 8  ; bounds and elements together
  %a.bounds.146 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L870 unwind label %L861
L870:
  %a.data.147 = getelementptr i8, ptr %a.bounds.146, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.147, ptr %a.data.95, i64 %t113, i1 false)
  %t148 = getelementptr i8, ptr %a.data.147, i64 %t113
  call void @llvm.memcpy.p0.p0.i64(ptr %t148, ptr %a.data.101, i64 %t119, i1 false)
  %t149 = add i64 %t113, %t119  ; past operand 2
  %t150 = getelementptr i8, ptr %a.data.147, i64 %t149
  call void @llvm.memcpy.p0.p0.i64(ptr %t150, ptr %a.data.107, i64 %t126, i1 false)
  %t151 = trunc i64 %t136 to i32
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  store i32 %t131, ptr %a1.first.addr.152
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  store i32 %t151, ptr %a1.last.addr.153
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %a.data.147, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr %a.bounds.146, 1
  %t156 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.155)
          to label %L871 unwind label %L861
L871:
  store ptr %t156, ptr %t157
  store i32 1, ptr %t21
  %t159 = call ptr @__ada_master_current()
  store ptr %t159, ptr %t160
  br label %L872
L874:
  %t161 = load ptr, ptr %t160
  call void @__ada_master_unwind(ptr %t161)
  br label %L873
L872:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %item_s12076)
          to label %L876 unwind label %L875
L876:
  call void @llvm.memcpy.p0.p0.i64(ptr %item_s12076, ptr %t156, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %item_s12076)
          to label %L877 unwind label %L875
L877:
  br label %L878
L875:
  %t162 = landingpad { ptr, i32 }
          cleanup
  br label %L874
L873:
  store i8 1, ptr @__finalize_failed
  br label %L878
L878:
  %t163 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t164 = icmp ne i8 %t163, 0
  br i1 %t164, label %L879, label %L880, !prof !0
L879:
  %t165 = ptrtoint ptr @__exc.program_error to i64
  %t166 = inttoptr i64 %t165 to ptr
  store ptr %t166, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t167 = load ptr, ptr @__pending_detail
  store ptr %t167, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L860
L880:
  br label %L881
L861:
  %t168 = landingpad { ptr, i32 }
          cleanup
  br label %L860
L859:
  %t169 = call i64 @__ada_current_exception()
  %t170 = load ptr, ptr @__reported_detail
  %t171 = call ptr @__ada_master_current()
  store ptr %t171, ptr %t172
  br label %L882
L884:
  %t173 = load ptr, ptr %t172
  call void @__ada_master_unwind(ptr %t173)
  br label %L883
L882:
  br label %L886
L886:
  %t174 = load i32, ptr %t21
  switch i32 %t174, label %L887 [ i32 1, label %L888 ]
L888:
  store i32 0, ptr %t21
  %t175 = load ptr, ptr %t157
  %t176 = icmp ne ptr %t175, null
  br i1 %t176, label %L889, label %L886
L889:
  store ptr null, ptr %t157
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t175)
          to label %L890 unwind label %L885
L890:
  br label %L886
L885:
  %t177 = landingpad { ptr, i32 }
          cleanup
  br label %L884
L883:
  store i8 1, ptr @__finalize_failed
  br label %L886
L887:
  %t178 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t179 = icmp ne i8 %t178, 0
  br i1 %t179, label %L891, label %L892, !prof !0
L891:
  br label %L893
L893:
  %t180 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t180)  ; a Finalize propagated an exception
  unreachable
L892:
  store ptr %t170, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t169)  ; propagates after finalization
  unreachable
L881:
  %t181 = call ptr @__ada_master_current()
  store ptr %t181, ptr %t182
  br label %L894
L896:
  %t183 = load ptr, ptr %t182
  call void @__ada_master_unwind(ptr %t183)
  br label %L895
L894:
  br label %L898
L898:
  %t184 = load i32, ptr %t21
  switch i32 %t184, label %L899 [ i32 1, label %L900 ]
L900:
  store i32 0, ptr %t21
  %t185 = load ptr, ptr %t157
  %t186 = icmp ne ptr %t185, null
  br i1 %t186, label %L901, label %L898
L901:
  store ptr null, ptr %t157
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t185)
          to label %L902 unwind label %L897
L902:
  br label %L898
L897:
  %t187 = landingpad { ptr, i32 }
          cleanup
  br label %L896
L895:
  store i8 1, ptr @__finalize_failed
  br label %L898
L899:
  %t188 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t189 = icmp ne i8 %t188, 0
  br i1 %t189, label %L903, label %L904, !prof !0
L903:
  br label %L893  ; a Finalize propagated an exception
L904:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Hash
  ; [sparrow-strings.adb:330:3]
; ============================================================
define i32 @sparrow__strings__hash_s2897655487(ptr nonnull readonly nocapture dereferenceable(24) %p0) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %key_s12079 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-strings.adb:330:78]
  ; RETURN from Hash
  ; apply Hash (function)
  ; apply To_Str (function)
  %t8 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %key_s12079)
  %t9 = call i32 @sparrow__strings__hash_s2236311633({ptr, ptr} %t8)
  ; bound check omitted: the operands confine the value to Hash_Type
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t9
}


; Package body elaboration
define void @sparrow__strings___elab() {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t23 = alloca i32  ; finalization cursor
  %t25 = alloca ptr
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L909
L911:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L910
L909:
  ; elaborate Null_Str_Unbound
  %t10 = getelementptr i8, ptr @sparrow__strings__null_str_unbound, i64 0
  %t11 = getelementptr i8, ptr %t10, i64 4  ; field
  %t12 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t12, ptr %t11
  %t13 = getelementptr i8, ptr %t10, i64 20  ; field
  %t14 = add i32 0, 0
  %t17 = icmp sge i32 %t14, 0
  %t18 = icmp sle i32 %t14, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L914, label %L913, !prof !1
L913:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  %t21 = inttoptr i64 %t20 to ptr
  store ptr %t21, ptr @__current_exception  ; bound check
  %t22 = load ptr, ptr @__pending_detail
  store ptr %t22, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L911
L914:
  store i32 %t14, ptr %t13
  br label %L915
L910:
  call void @__ada_reraise()
  unreachable
L915:
  store i32 0, ptr %t23
  %t24 = call ptr @__ada_master_current()
  store ptr %t24, ptr %t25
  br label %L916
L918:
  %t26 = load ptr, ptr %t25
  call void @__ada_master_unwind(ptr %t26)
  br label %L917
L916:
  ; controlled Null_Str_Unbound
  br label %L920
L917:
  call void @__ada_reraise()
  unreachable
L920:
  store i1 true, ptr @sparrow__strings__to_str_s3135785843.elab  ; To_Str body elaborated
  store i1 true, ptr @sparrow__strings__to_string_s3281039201.elab  ; To_String body elaborated
  store i1 true, ptr @sparrow__strings__image_s3903280918.elab  ; Image body elaborated
  store i1 true, ptr @sparrow__strings__image_s4000210170.elab  ; Image body elaborated
  store i1 true, ptr @sparrow__strings__value_s3864825756.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__strings__to_c_s2511072277.elab  ; To_C body elaborated
  store i1 true, ptr @sparrow__strings__from_c_s3378780558.elab  ; From_C body elaborated
  store i1 true, ptr @sparrow__strings__from_c_s3378204429.elab  ; From_C body elaborated
  store i1 true, ptr @sparrow__strings__to_lower_s3252237061.elab  ; To_Lower body elaborated
  store i1 true, ptr @sparrow__strings__to_upper_s3252237061.elab  ; To_Upper body elaborated
  store i1 true, ptr @sparrow__strings__to_lower_s2511072277.elab  ; To_Lower body elaborated
  store i1 true, ptr @sparrow__strings__to_upper_s2511072277.elab  ; To_Upper body elaborated
  store i1 true, ptr @sparrow__strings__index_s3792999481.elab  ; Index body elaborated
  store i1 true, ptr @sparrow__strings__index_s4229855066.elab  ; Index body elaborated
  store i1 true, ptr @sparrow__strings__index_s2386504720.elab  ; Index body elaborated
  store i1 true, ptr @sparrow__strings__count_s3374516824.elab  ; Count body elaborated
  store i1 true, ptr @sparrow__strings__trim_s2586365899.elab  ; Trim body elaborated
  store i1 true, ptr @sparrow__strings__head_s2408407475.elab  ; Head body elaborated
  store i1 true, ptr @sparrow__strings__tail_s2408407475.elab  ; Tail body elaborated
  store i1 true, ptr @sparrow__strings__hash_s2236311633.elab  ; Hash body elaborated
  store i1 true, ptr @sparrow__strings__hash_case_insensitive_s2236311633.elab  ; Hash_Case_Insensitive body elaborated
  store i1 true, ptr @sparrow__strings__equal_case_insensitive_s3429916118.elab  ; Equal_Case_Insensitive body elaborated
  store i1 true, ptr @sparrow__strings__adjust_s3860621379.elab  ; Adjust body elaborated
  store i1 true, ptr @sparrow__strings__finalize_s3860621379.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__strings__to_str_s3324130991.elab  ; To_Str body elaborated
  store i1 true, ptr @sparrow__strings__length_s4131204560.elab  ; Length body elaborated
  store i1 true, ptr @sparrow__strings__to_str_unbound_s3064125571.elab  ; To_Str_Unbound body elaborated
  store i1 true, ptr @sparrow__strings__element_s3832266087.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__strings__slice_s2760011317.elab  ; Slice body elaborated
  store i1 true, ptr @sparrow__strings__index_s3788277989.elab  ; Index body elaborated
  store i1 true, ptr @sparrow__strings___26_s2719742189.elab  ; & body elaborated
  store i1 true, ptr @sparrow__strings___26_s2497048015.elab  ; & body elaborated
  store i1 true, ptr @sparrow__strings___26_s3641713379.elab  ; & body elaborated
  store i1 true, ptr @sparrow__strings___26_s3229269726.elab  ; & body elaborated
  store i1 true, ptr @sparrow__strings___3d_s2478752434.elab  ; = body elaborated
  store i1 true, ptr @sparrow__strings___3d_s3858517824.elab  ; = body elaborated
  store i1 true, ptr @sparrow__strings___3c_s2478752434.elab  ; < body elaborated
  store i1 true, ptr @sparrow__strings__append_s2452381181.elab  ; Append body elaborated
  store i1 true, ptr @sparrow__strings__append_s3950783022.elab  ; Append body elaborated
  store i1 true, ptr @sparrow__strings__append_s2483277851.elab  ; Append body elaborated
  store i1 true, ptr @sparrow__strings__set_s2452381181.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__strings__replace_element_s3385204551.elab  ; Replace_Element body elaborated
  store i1 true, ptr @sparrow__strings__delete_s3761450613.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__strings__insert_s2831483686.elab  ; Insert body elaborated
  store i1 true, ptr @sparrow__strings__hash_s2897655487.elab  ; Hash body elaborated
  store i1 true, ptr @sparrow__strings.elab  ; Strings body elaborated
  ret void
}


define void @sparrow__strings___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L921
L923:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L922
L921:
  br label %L925
L925:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L926 [ i32 1, label %L927 ]
L927:
  store i32 0, ptr %t1
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__strings__null_str_unbound)
          to label %L928 unwind label %L924
L928:
  br label %L925
L924:
  %t8 = landingpad { ptr, i32 }
          cleanup
  br label %L923
L922:
  store i8 1, ptr @__finalize_failed
  br label %L925
L926:
  %t9 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L929, label %L930, !prof !0
L929:
  br label %L931
L931:
  %t11 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t11)  ; a Finalize propagated an exception
  unreachable
L930:
  ret void
}
declare void @memcpy(i64, i64, i64)

; String constants
@sparrow__strings.elab = linkonce_odr global i1 false
@sparrow__strings__to_str_s3135785843.elab = linkonce_odr global i1 false
@sparrow__strings__to_string_s3281039201.elab = linkonce_odr global i1 false
@sparrow__strings__image_s3903280918.elab = linkonce_odr global i1 false
@sparrow__strings__image_s4000210170.elab = linkonce_odr global i1 false
@sparrow__strings__value_s3864825756.elab = linkonce_odr global i1 false
@sparrow__strings__to_c_s2511072277.elab = linkonce_odr global i1 false
@sparrow__strings__from_c_s3378204429.elab = linkonce_odr global i1 false
@sparrow__strings__from_c_s3378780558.elab = linkonce_odr global i1 false
@sparrow__strings__is_digit_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_upper_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_lower_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_letter_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_alphanumeric_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_hexadecimal_digit_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_space_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_control_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__is_graphic_s3819386617.elab = linkonce_odr global i1 false
@sparrow__strings__to_lower_s3252237061.elab = linkonce_odr global i1 false
@sparrow__strings__to_upper_s3252237061.elab = linkonce_odr global i1 false
@sparrow__strings__to_lower_s2511072277.elab = linkonce_odr global i1 false
@sparrow__strings__to_upper_s2511072277.elab = linkonce_odr global i1 false
@sparrow__strings__index_s3792999481.elab = linkonce_odr global i1 false
@sparrow__strings__index_s4229855066.elab = linkonce_odr global i1 false
@sparrow__strings__index_s2386504720.elab = linkonce_odr global i1 false
@sparrow__strings__count_s3374516824.elab = linkonce_odr global i1 false
@sparrow__strings__trim_s2586365899.elab = linkonce_odr global i1 false
@sparrow__strings__head_s2408407475.elab = linkonce_odr global i1 false
@sparrow__strings__tail_s2408407475.elab = linkonce_odr global i1 false
@sparrow__strings__hash_s2236311633.elab = linkonce_odr global i1 false
@sparrow__strings__hash_case_insensitive_s2236311633.elab = linkonce_odr global i1 false
@sparrow__strings__equal_case_insensitive_s3429916118.elab = linkonce_odr global i1 false
@sparrow__strings__to_str_unbound_s3064125571.elab = linkonce_odr global i1 false
@sparrow__strings__to_str_s3324130991.elab = linkonce_odr global i1 false
@sparrow__strings__length_s4131204560.elab = linkonce_odr global i1 false
@sparrow__strings__element_s3832266087.elab = linkonce_odr global i1 false
@sparrow__strings__slice_s2760011317.elab = linkonce_odr global i1 false
@sparrow__strings__index_s3788277989.elab = linkonce_odr global i1 false
@sparrow__strings___26_s2719742189.elab = linkonce_odr global i1 false
@sparrow__strings___26_s2497048015.elab = linkonce_odr global i1 false
@sparrow__strings___26_s3641713379.elab = linkonce_odr global i1 false
@sparrow__strings___26_s3229269726.elab = linkonce_odr global i1 false
@sparrow__strings___3d_s2478752434.elab = linkonce_odr global i1 false
@sparrow__strings___3d_s3858517824.elab = linkonce_odr global i1 false
@sparrow__strings___3c_s2478752434.elab = linkonce_odr global i1 false
@sparrow__strings__append_s2452381181.elab = linkonce_odr global i1 false
@sparrow__strings__append_s3950783022.elab = linkonce_odr global i1 false
@sparrow__strings__append_s2483277851.elab = linkonce_odr global i1 false
@sparrow__strings__set_s2452381181.elab = linkonce_odr global i1 false
@sparrow__strings__replace_element_s3385204551.elab = linkonce_odr global i1 false
@sparrow__strings__delete_s3761450613.elab = linkonce_odr global i1 false
@sparrow__strings__insert_s2831483686.elab = linkonce_odr global i1 false
@sparrow__strings__hash_s2897655487.elab = linkonce_odr global i1 false
@sparrow__strings__adjust_s3860621379.elab = linkonce_odr global i1 false
@sparrow__strings__finalize_s3860621379.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__strings__reserve_s3614036170.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__strings__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__strings__ptr_str
@.str3 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1662, label %L1661, !prof !1  ; stack extent probe
L1661:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1662
L1662:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1664, label %L1663, !prof !1
L1663:
  br label %L1665
L1665:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1664:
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
define linkonce_odr void @sparrow__strings__str_unbound.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1700
L1702:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1701
L1700:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1704 unwind label %L1703
L1704:
  br label %L1705
L1703:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1702
L1701:
  store i8 1, ptr @__finalize_failed
  br label %L1705
L1705:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
!11 = !{i8 0, i8 -128}
