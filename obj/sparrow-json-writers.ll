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
declare void @free (ptr)
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare double @strtod (ptr readonly, ptr nocapture)
@stdin = external global ptr
@stdout = external global ptr
@stderr = external global ptr
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @syscall (i64, ...)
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
declare double @llvm.pow.f64 (double, double)
declare double @llvm.fabs.f64 (double)
declare double @llvm.round.f64 (double)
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

; ---- Float'VALUE: strip underlines, then strtod ----
define linkonce_odr double @__ada_float_value({ptr, ptr} %str) uwtable {
entry:
  %data = extractvalue {ptr, ptr} %str, 0
  %str_bptr = extractvalue {ptr, ptr} %str, 1
  %fv_low_gep = getelementptr { i32, i32 }, ptr %str_bptr, i32 0, i32 0
  %fv_low = load i32, ptr %fv_low_gep
  %fv_high_gep = getelementptr { i32, i32 }, ptr %str_bptr, i32 0, i32 1
  %fv_high = load i32, ptr %fv_high_gep
  %fv_span = sub i32 %fv_high, %fv_low
  %fv_len = add i32 %fv_span, 1
  %fv_len64 = sext i32 %fv_len to i64
  %fv_cap = add i64 %fv_len64, 1
  %fv_buf = alloca i8, i64 %fv_cap
  br label %fv_cl
fv_cl:
  %fv_i = phi i64 [ 0, %entry ], [ %fv_ni, %fv_cont ]
  %fv_j = phi i64 [ 0, %entry ], [ %fv_nj, %fv_cont ]
  %fv_d = icmp sge i64 %fv_i, %fv_len64
  br i1 %fv_d, label %fv_clend, label %fv_body
fv_body:
  %fv_sp = getelementptr inbounds i8, ptr %data, i64 %fv_i
  %fv_c = load i8, ptr %fv_sp
  %fv_us = icmp eq i8 %fv_c, 95
  br i1 %fv_us, label %fv_cont, label %fv_store
fv_store:
  %fv_dp = getelementptr inbounds i8, ptr %fv_buf, i64 %fv_j
  store i8 %fv_c, ptr %fv_dp
  %fv_j1 = add nuw nsw i64 %fv_j, 1
  br label %fv_cont
fv_cont:
  %fv_nj = phi i64 [ %fv_j1, %fv_store ], [ %fv_j, %fv_body ]
  %fv_ni = add nuw nsw i64 %fv_i, 1
  br label %fv_cl
fv_clend:
  %fv_tp = getelementptr inbounds i8, ptr %fv_buf, i64 %fv_j
  store i8 0, ptr %fv_tp
  %fv_ep = alloca ptr
  %result = call double @strtod(ptr %fv_buf, ptr %fv_ep)
  %fv_end = load ptr, ptr %fv_ep
  %fv_moved = icmp ne ptr %fv_end, %fv_buf
  br i1 %fv_moved, label %fv_trail, label %fv_bad
fv_trail:
  %fv_cur = phi ptr [ %fv_end, %fv_clend ], [ %fv_next, %fv_tadv ]
  %fv_tc = load i8, ptr %fv_cur
  %fv_nul = icmp eq i8 %fv_tc, 0
  br i1 %fv_nul, label %fv_good, label %fv_tsp
fv_tsp:
  %fv_sp2 = icmp eq i8 %fv_tc, 32
  %fv_ht = icmp eq i8 %fv_tc, 9
  %fv_bl = or i1 %fv_sp2, %fv_ht
  br i1 %fv_bl, label %fv_tadv, label %fv_bad
fv_tadv:
  %fv_next = getelementptr inbounds i8, ptr %fv_cur, i64 1
  br label %fv_trail
fv_bad:
  %fv_exc = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %fv_exc)
  unreachable
fv_good:
  ret double %result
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
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
@__exc.abort            = linkonce_odr constant [6 x i8] c"ABORT\00"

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

; ---- TEXT_IO: the three standard streams ----
define linkonce_odr i64 @__ada_stdin() nounwind willreturn memory(read) {
entry:
  %stream = load ptr, ptr @stdin
  %address = ptrtoint ptr %stream to i64
  ret i64 %address
}

define linkonce_odr i64 @__ada_stdout() nounwind willreturn memory(read) {
entry:
  %stream = load ptr, ptr @stdout
  %address = ptrtoint ptr %stream to i64
  ret i64 %address
}

define linkonce_odr i64 @__ada_stderr() nounwind willreturn memory(read) {
entry:
  %stream = load ptr, ptr @stderr
  %address = ptrtoint ptr %stream to i64
  ret i64 %address
}

; Exception identity globals
@__exc.text_io__status_error = linkonce_odr constant [21 x i8] c"TEXT_IO.STATUS_ERROR\00"
@__exc.text_io__mode_error = linkonce_odr constant [19 x i8] c"TEXT_IO.MODE_ERROR\00"
@__exc.text_io__name_error = linkonce_odr constant [19 x i8] c"TEXT_IO.NAME_ERROR\00"
@__exc.text_io__use_error = linkonce_odr constant [18 x i8] c"TEXT_IO.USE_ERROR\00"
@__exc.text_io__device_error = linkonce_odr constant [21 x i8] c"TEXT_IO.DEVICE_ERROR\00"
@__exc.text_io__end_error = linkonce_odr constant [18 x i8] c"TEXT_IO.END_ERROR\00"
@__exc.text_io__data_error = linkonce_odr constant [19 x i8] c"TEXT_IO.DATA_ERROR\00"
@__exc.text_io__layout_error = linkonce_odr constant [21 x i8] c"TEXT_IO.LAYOUT_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"


@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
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
; FUNCTION Well_Formed
  ; [sparrow-json-writers.ads:70:4]
; ============================================================
define i8 @sparrow__json__writers__well_formed_s3085649630(ptr nonnull readonly dereferenceable(195) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12872 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json-writers.ads:70:64]
  ; RETURN from Well_Formed
  %t6 = getelementptr i8, ptr %this_s12872, i64 194  ; field
  %t7 = load i8, ptr %t6  ; .Sound
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Complete
  ; [sparrow-json-writers.ads:71:4]
; ============================================================
define i8 @sparrow__json__writers__complete_s3085649630(ptr nonnull readonly dereferenceable(195) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12873 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json-writers.ads:71:67]
  ; RETURN from Complete
  %t6 = getelementptr i8, ptr %this_s12873, i64 193  ; field
  %t7 = load i8, ptr %t6  ; .Done
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check7
Landthen_check7:
  br i1 %t8, label %Landthen_right5, label %Landthen_done6
Landthen_right5:
  %t10 = getelementptr i8, ptr %this_s12873, i64 192  ; field
  %t11 = load i8, ptr %t10  ; .Current
  %t12 = add i32 0, 0
  %t14 = sext i8 %t11 to i32
  %t13 = icmp eq i32 %t14, %t12
  %t15 = zext i1 %t13 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Landthen_merge8
Landthen_merge8:
  br label %Landthen_done6
Landthen_done6:
  %t17 = phi i1 [ false, %Landthen_check7 ], [ %t16, %Landthen_merge8 ]
  %t18 = zext i1 %t17 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t18
}

  ; [sparrow-json-writers.adb:7:4]
  ; CONST Hex_Digits : ptr
@sparrow__json__writers__hex_digits = global [16 x i8] zeroinitializer, align 4

; ============================================================
; PROCEDURE Append_String
  ; [sparrow-json-writers.adb:13:4]
; ============================================================
define void @sparrow__json__writers__append_string_s3049062459(ptr nonnull dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %__frame_base = alloca i8, i64 56, align 16
  %start_s12877 = getelementptr i8, ptr %__frame_base, i64 40  ; Start in the activation record
  %index_s12880 = alloca i32  ; loop parameter
  %symbol_s12881 = alloca i8, align 2
  %t105 = alloca i1  ; membership choices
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
  ; Frame for nested function access
  %to_s12875 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  %text_s12876 = getelementptr i8, ptr %__frame_base, i64 24
  store {ptr, ptr} %p1, ptr %text_s12876
  ; [sparrow-json-writers.adb:14:7]
  ; VAR Start : i32
  %t7 = load {ptr, ptr}, ptr %text_s12876
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12877
  store i1 true, ptr @flush_s12878.elab  ; Flush body elaborated
  ; [sparrow-json-writers.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load {ptr, ptr}, ptr %text_s12876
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
  br i1 %t28, label %L12, label %L13  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L12:
  ; [sparrow-json-writers.adb:24:10]
  ; CALL Append
  ; apply Append (procedure)
  %t30 = add i8 0, 34
  %t33 = zext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 255
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L15, label %L14, !prof !1
L14:
  br label %L16
L16:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; bound check
  unreachable
L15:
  call void @sparrow__buffers__append_s2228589080(ptr %to_s12875, i8 %t30)
  ; [sparrow-json-writers.adb:25:10]
  ; CALL Append
  ; apply Append (procedure)
  %t39 = add i8 0, 34
  %t42 = zext i8 %t39 to i32
  %t43 = icmp sge i32 %t42, 0
  %t44 = icmp sle i32 %t42, 255
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L18, label %L17, !prof !1
L17:
  br label %L16  ; bound check
L18:
  call void @sparrow__buffers__append_s2228589080(ptr %to_s12875, i8 %t39)
  ; [sparrow-json-writers.adb:26:10]
  ; RETURN from Append_String
  ret void
L13:
  br label %L11
  ; -- END IF
L11:
  ; [sparrow-json-writers.adb:28:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t49 = load {ptr, ptr}, ptr %text_s12876
  %a.bounds.50 = extractvalue {ptr, ptr} %t49, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %t55 = sext i32 %a1.first.52 to i64
  %t56 = sext i32 %a1.last.54 to i64
  %t57 = sub i64 %t56, %t55
  %t58 = add i64 %t57, 1
  %t59 = icmp sgt i64 %t55, %t56
  %t60 = select i1 %t59, i64 0, i64 %t58
  %t61 = add i32 0, 1073741822
  %t62 = trunc i64 %t60 to i32
  %t63 = icmp slt i32 %t62, %t61
  %t47 = select i1 %t63, i32 %t62, i32 %t61  ; 'MIN
  %t64 = add i32 0, 2
  %t66 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t47, i32 %t64)
  %t67 = extractvalue {i32, i1} %t66, 0
  %t68 = extractvalue {i32, i1} %t66, 1
  br i1 %t68, label %L19, label %L20, !prof !0
L19:
  br label %L16  ; arithmetic overflow
L20:
  %t71 = icmp sge i32 %t67, 0
  %t72 = icmp sle i32 %t67, 2147483647
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L22, label %L21, !prof !1
L21:
  br label %L16  ; bound check
L22:
  call void @sparrow__buffers__reserve_s2906297748(ptr %to_s12875, i32 %t67)
  ; [sparrow-json-writers.adb:29:7]
  ; CALL Append
  ; apply Append (procedure)
  %t75 = add i8 0, 34
  %t78 = zext i8 %t75 to i32
  %t79 = icmp sge i32 %t78, 0
  %t80 = icmp sle i32 %t78, 255
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L24, label %L23, !prof !1
L23:
  br label %L16  ; bound check
L24:
  call void @sparrow__buffers__append_s2228589080(ptr %to_s12875, i8 %t75)
  ; [sparrow-json-writers.adb:31:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t82 = load {ptr, ptr}, ptr %text_s12876
  %a.bounds.83 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.85, %a1.last.87
  br i1 %Index.range.null, label %L28, label %L25, !prof !5  ; -> loop.exit / loop.init
L25:
  store i32 %a1.first.85, ptr %index_s12880
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L26
L26:
  %t90 = load i32, ptr %index_s12880
  ; [sparrow-json-writers.adb:32:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-json-writers.adb:33:13]
  ; CONST Symbol : i8
  ; apply Text (symbol)
  %t91 = load {ptr, ptr}, ptr %text_s12876
  %a.data = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t98 = load i32, ptr %index_s12880, !range !7
  %t99 = sext i32 %t98 to i64
  %t100 = sext i32 %a1.first.95 to i64
  %elt.offset = sub nsw i64 %t99, %t100  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt, ptr %symbol_s12881
  ; [sparrow-json-writers.adb:35:13]
  ; IF statement
  ; -- evaluate condition
  %t104 = load i8, ptr %symbol_s12881
  store i1 true, ptr %t105
  %t106 = add i8 0, 34
  %t107 = icmp eq i8 %t104, %t106
  %t108 = xor i1 %t107, 1
  %t109 = load i1, ptr %t105
  %t110 = and i1 %t109, %t108
  store i1 %t110, ptr %t105
  %t111 = load i1, ptr %t105
  br i1 %t111, label %L31, label %L30  ; try the next choice while none has matched
L31:
  %t112 = add i8 0, 92
  %t113 = icmp eq i8 %t104, %t112
  %t114 = xor i1 %t113, 1
  %t115 = load i1, ptr %t105
  %t116 = and i1 %t115, %t114
  store i1 %t116, ptr %t105
  %t117 = load i1, ptr %t105
  br i1 %t117, label %L32, label %L30  ; try the next choice while none has matched
L32:
  %t120 = zext i8 %t104 to i32
  %t121 = zext i8 0 to i32
  %t122 = zext i8 31 to i32
  %t123 = icmp sge i32 %t120, %t121
  %t124 = icmp sle i32 %t120, %t122
  %t125 = and i1 %t123, %t124
  %t126 = xor i1 %t125, 1
  %t127 = load i1, ptr %t105
  %t128 = and i1 %t127, %t126
  store i1 %t128, ptr %t105
  br label %L30
L30:
  %t129 = load i1, ptr %t105
  %t130 = xor i1 %t129, 1
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L33, label %L34  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L33:
  ; [sparrow-json-writers.adb:36:16]
  ; CALL Flush
  ; apply Flush (procedure)
  %t133 = load i32, ptr %index_s12880, !range !7
  call void @flush_s12878(ptr %__frame_base, i32 %t133)
  ; [sparrow-json-writers.adb:37:16]
  ; ASSIGN Start :=
  %t134 = load i32, ptr %index_s12880, !range !7
  %t135 = add i32 0, 1
  %t137 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t134, i32 %t135)
  %t138 = extractvalue {i32, i1} %t137, 0
  %t139 = extractvalue {i32, i1} %t137, 1
  br i1 %t139, label %L35, label %L36, !prof !0
L35:
  br label %L16  ; arithmetic overflow
L36:
  store i32 %t138, ptr %start_s12877  ; assignment
  ; [sparrow-json-writers.adb:38:16]
  ; CASE statement
  ; -- evaluate selector expression
  %t141 = load i8, ptr %symbol_s12881
  ; -- dispatch 6 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t141, label %L43 [ i8 34, label %L38 i8 92, label %L39 i8 10, label %L40 i8 13, label %L41 i8 9, label %L42 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L38)
L38:
  ; [sparrow-json-writers.adb:39:36]
  ; CALL Append
  ; apply Append (procedure)
  %t143 = getelementptr [2 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12875, {ptr, ptr} %fat)
  br label %L37
  ; -- alternative #2 body (L39)
L39:
  ; [sparrow-json-writers.adb:40:36]
  ; CALL Append
  ; apply Append (procedure)
  %t147 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.148 = insertvalue {ptr, ptr} undef, ptr %t147, 0
  %fat.149 = insertvalue {ptr, ptr} %fat.data.148, ptr @.bnd2, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12875, {ptr, ptr} %fat.149)
  br label %L37
  ; -- alternative #3 body (L40)
L40:
  ; [sparrow-json-writers.adb:41:30]
  ; CALL Append
  ; apply Append (procedure)
  %t151 = getelementptr [2 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd3, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12875, {ptr, ptr} %fat.153)
  br label %L37
  ; -- alternative #4 body (L41)
L41:
  ; [sparrow-json-writers.adb:42:30]
  ; CALL Append
  ; apply Append (procedure)
  %t155 = getelementptr [2 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr @.bnd4, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12875, {ptr, ptr} %fat.157)
  br label %L37
  ; -- alternative #5 body (L42)
L42:
  ; [sparrow-json-writers.adb:43:30]
  ; CALL Append
  ; apply Append (procedure)
  %t159 = getelementptr [2 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.160 = insertvalue {ptr, ptr} undef, ptr %t159, 0
  %fat.161 = insertvalue {ptr, ptr} %fat.data.160, ptr @.bnd5, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12875, {ptr, ptr} %fat.161)
  br label %L37
  ; -- alternative #6 body (L43)
L43:
  ; [sparrow-json-writers.adb:45:22]
  ; CALL Append
  ; apply Append (procedure)
  %t163 = getelementptr [4 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.164 = insertvalue {ptr, ptr} undef, ptr %t163, 0
  %fat.165 = insertvalue {ptr, ptr} %fat.data.164, ptr @.bnd6, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12875, {ptr, ptr} %fat.165)
  ; [sparrow-json-writers.adb:46:22]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Hex_Digits (symbol)
  %t169 = load i8, ptr %symbol_s12881
  %t170 = zext i8 %t169 to i32
  %t171 = add i32 0, 16
  %t172 = sdiv i32 %t170, %t171
  %t173 = add i32 0, 1
  %t175 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t172, i32 %t173)
  %t176 = extractvalue {i32, i1} %t175, 0
  %t177 = extractvalue {i32, i1} %t175, 1
  br i1 %t177, label %L44, label %L45, !prof !0
L44:
  br label %L16  ; arithmetic overflow
L45:
  %index.below.first = icmp slt i32 %t176, 1
  %index.above.last = icmp sgt i32 %t176, 16
  %t180 = or i1 %index.below.first, %index.above.last
  br i1 %t180, label %L46, label %L47, !prof !0
L46:
  br label %L16  ; index check failed
L47:
  %t181 = zext i32 %t176 to i64
  %elt.offset.182 = sub nsw i64 %t181, 1  ; index - A'FIRST
  %a.elt.addr.183 = getelementptr inbounds i8, ptr @sparrow__json__writers__hex_digits, i64 %elt.offset.182  ; &A (I)
  %a.elt.184 = load i8, ptr %a.elt.addr.183  ; A (I)
  %t187 = zext i8 %a.elt.184 to i32
  %t188 = icmp sge i32 %t187, 0
  %t189 = icmp sle i32 %t187, 255
  %t190 = and i1 %t188, %t189
  br i1 %t190, label %L49, label %L48, !prof !1
L48:
  br label %L16  ; bound check
L49:
  call void @sparrow__buffers__append_s2228589080(ptr %to_s12875, i8 %a.elt.184)
  ; [sparrow-json-writers.adb:47:22]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Hex_Digits (symbol)
  %t194 = load i8, ptr %symbol_s12881
  %t195 = zext i8 %t194 to i32
  %t196 = add i32 0, 16
  %t197 = and i32 %t195, 15  ; mod a power of two
  %t198 = add i32 0, 1
  %t200 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t197, i32 %t198)
  %t201 = extractvalue {i32, i1} %t200, 0
  %t202 = extractvalue {i32, i1} %t200, 1
  br i1 %t202, label %L50, label %L51, !prof !0
L50:
  br label %L16  ; arithmetic overflow
L51:
  %index.below.first.203 = icmp slt i32 %t201, 1
  %index.above.last.204 = icmp sgt i32 %t201, 16
  %t205 = or i1 %index.below.first.203, %index.above.last.204
  br i1 %t205, label %L52, label %L53, !prof !0
L52:
  br label %L16  ; index check failed
L53:
  %t206 = zext i32 %t201 to i64
  %elt.offset.207 = sub nsw i64 %t206, 1  ; index - A'FIRST
  %a.elt.addr.208 = getelementptr inbounds i8, ptr @sparrow__json__writers__hex_digits, i64 %elt.offset.207  ; &A (I)
  %a.elt.209 = load i8, ptr %a.elt.addr.208  ; A (I)
  %t212 = zext i8 %a.elt.209 to i32
  %t213 = icmp sge i32 %t212, 0
  %t214 = icmp sle i32 %t212, 255
  %t215 = and i1 %t213, %t214
  br i1 %t215, label %L55, label %L54, !prof !1
L54:
  br label %L16  ; bound check
L55:
  call void @sparrow__buffers__append_s2228589080(ptr %to_s12875, i8 %a.elt.209)
  br label %L37
  ; -- END CASE (L37)
L37:
  br label %L29
L34:
  br label %L29
  ; -- END IF
L29:
  br label %L27
L27:
  %Index.at.last = icmp eq i32 %t90, %a1.last.87
  br i1 %Index.at.last, label %L28, label %L56  ; -> loop.exit / loop.inc
L56:
  %t217 = add nsw i32 %t90, 1
  store i32 %t217, ptr %index_s12880
  br label %L26
L28:
  ; [sparrow-json-writers.adb:53:7]
  ; CALL Flush
  ; apply Flush (procedure)
  %t219 = load {ptr, ptr}, ptr %text_s12876
  %a.bounds.220 = extractvalue {ptr, ptr} %t219, 1
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = add i32 0, 1
  %t225 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.222, i32 %t223)
  %t226 = extractvalue {i32, i1} %t225, 0
  %t227 = extractvalue {i32, i1} %t225, 1
  br i1 %t227, label %L57, label %L58, !prof !0
L57:
  br label %L16  ; arithmetic overflow
L58:
  call void @flush_s12878(ptr %__frame_base, i32 %t226)
  ; [sparrow-json-writers.adb:54:7]
  ; CALL Append
  ; apply Append (procedure)
  %t229 = add i8 0, 34
  %t232 = zext i8 %t229 to i32
  %t233 = icmp sge i32 %t232, 0
  %t234 = icmp sle i32 %t232, 255
  %t235 = and i1 %t233, %t234
  br i1 %t235, label %L60, label %L59, !prof !1
L59:
  br label %L16  ; bound check
L60:
  call void @sparrow__buffers__append_s2228589080(ptr %to_s12875, i8 %t229)
  ret void
}


; ============================================================
; PROCEDURE Flush (nested)
  ; [sparrow-json-writers.adb:16:7]
; ============================================================
define internal void @flush_s12878(ptr %__parent_frame, i32 %p0) {
entry:
  %before_s12879 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.to_s12875 = load ptr, ptr %t5
  %__frame.text_s12876 = getelementptr i8, ptr %__parent_frame, i64 24
  %__frame.start_s12877 = getelementptr i8, ptr %__parent_frame, i64 40
  store i32 %p0, ptr %before_s12879
  ; [sparrow-json-writers.adb:18:10]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i32, ptr %before_s12879
  %t7 = load i32, ptr %__frame.start_s12877
  %t8 = icmp sgt i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L64, label %L65  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L64:
  ; [sparrow-json-writers.adb:19:13]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Str (type conversion)
  ; apply Text (symbol)
  %t12 = load {ptr, ptr}, ptr %__frame.text_s12876
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = load i32, ptr %__frame.start_s12877
  %t20 = load i32, ptr %before_s12879
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L66, label %L67, !prof !0
L66:
  br label %L68
L68:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L67:
  %t27 = icmp slt i32 %t19, %a1.first
  %t28 = icmp sgt i32 %t19, %a1.last
  %t29 = or i1 %t27, %t28
  %t30 = icmp slt i32 %t24, %a1.first
  %t31 = or i1 %t29, %t30
  %t32 = icmp sgt i32 %t24, %a1.last
  %t33 = or i1 %t31, %t32
  %t34 = icmp sle i32 %t19, %t24
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L69, label %L70, !prof !0
L69:
  br label %L68  ; slice bound outside array
L70:
  %t36 = sub i32 %t19, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t36  ; &A (slice'FIRST)
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t19, ptr %a1.first.addr.39
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t24, ptr %a1.last.addr.40
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.43 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t50 = icmp sle i32 %a1.first.45, %a1.last.47
  %t51 = icmp slt i32 %a1.first.45, 1
  %t52 = icmp sgt i32 %a1.first.45, 2147483647
  %t53 = or i1 %t51, %t52  ; low bound outside index subtype
  %t54 = icmp slt i32 %a1.last.47, 1
  %t55 = icmp sgt i32 %a1.last.47, 2147483647
  %t56 = or i1 %t54, %t55  ; high bound outside index subtype
  %t57 = or i1 %t53, %t56
  %t58 = and i1 %t50, %t57  ; non-null dim bound outside index subtype
  br i1 %t58, label %L71, label %L72, !prof !0
L71:
  br label %L68  ; array bound outside target index subtype
L72:
  call void @sparrow__buffers__append_s3228682939(ptr %__frame.to_s12875, {ptr, ptr} %fat)
  br label %L63
L65:
  br label %L63
  ; -- END IF
L63:
  ret void
}


; ============================================================
; PROCEDURE Begin_Value
  ; [sparrow-json-writers.adb:63:4]
; ============================================================
define void @sparrow__json__writers__begin_value_s2426169516(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %top_s12886 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L74, label %L73, !prof !1  ; stack extent probe
L73:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L74
L74:
  %this_s12883 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12884 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %fits_s12885 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:65:7]
  ; ASSIGN Fits :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %fits_s12885  ; assignment
  ; [sparrow-json-writers.adb:66:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12883, i64 194  ; field
  %t9 = load i8, ptr %t8  ; .Sound
  %t11 = icmp ne i8 %t9, 0
  %t12 = xor i1 %t11, 1
  %t10 = zext i1 %t12 to i8
  %t13 = icmp ne i8 %t10, 0
  br label %Lorelse_check78
Lorelse_check78:
  br i1 %t13, label %Lorelse_done77, label %Lorelse_right76
Lorelse_right76:
  %t15 = getelementptr i8, ptr %this_s12883, i64 193  ; field
  %t16 = load i8, ptr %t15  ; .Done
  %t17 = icmp ne i8 %t16, 0
  br label %Lorelse_merge79
Lorelse_merge79:
  br label %Lorelse_done77
Lorelse_done77:
  %t18 = phi i1 [ true, %Lorelse_check78 ], [ %t17, %Lorelse_merge79 ]
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L80, label %L81  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L80:
  ; [sparrow-json-writers.adb:67:10]
  ; ASSIGN .Sound :=
  %t22 = getelementptr i8, ptr %this_s12883, i64 194  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t22  ; assignment
  br label %L75

  ; -- ELSIF #1
  ; [sparrow-json-writers.adb:68:7]
L81:
  %t25 = getelementptr i8, ptr %this_s12883, i64 192  ; field
  %t26 = load i8, ptr %t25  ; .Current
  %t27 = add i32 0, 0
  %t29 = sext i8 %t26 to i32
  %t28 = icmp eq i32 %t29, %t27
  %t30 = zext i1 %t28 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L82, label %L83  ; ELSIF cond
L82:
  ; [sparrow-json-writers.adb:69:10]
  ; ASSIGN Fits :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %fits_s12885  ; assignment
  br label %L75
L83:
  ; -- ELSE branch
  ; [sparrow-json-writers.adb:71:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-json-writers.adb:72:13]
  ; CONST Top : i8
  %t35 = getelementptr i8, ptr %this_s12883, i64 192  ; field
  %t36 = load i8, ptr %t35  ; .Current
  ; bound check omitted: the operands confine the value to Depth
  store i8 %t36, ptr %top_s12886
  ; [sparrow-json-writers.adb:74:13]
  ; IF statement
  ; -- evaluate condition
  %t38 = getelementptr i8, ptr %this_s12883, i64 0  ; field
  %t39 = load i8, ptr %top_s12886, !range !8
  %t40 = sext i8 %t39 to i32
  %index.below.first = icmp slt i32 %t40, 1
  %index.above.last = icmp sgt i32 %t40, 64
  %t43 = or i1 %index.below.first, %index.above.last
  br i1 %t43, label %L85, label %L86, !prof !0
L85:
  br label %L87
L87:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L86:
  %t45 = zext i32 %t40 to i64
  %elt.offset = sub nsw i64 %t45, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [3 x i8], ptr %t38, i64 %elt.offset  ; &A (I) (composite component)
  %t48 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t49 = load i8, ptr %t48  ; .In_Object
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L88, label %L89  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L88:
  ; [sparrow-json-writers.adb:75:16]
  ; IF statement
  ; -- evaluate condition
  %t52 = getelementptr i8, ptr %this_s12883, i64 0  ; field
  %t53 = load i8, ptr %top_s12886, !range !8
  %t54 = sext i8 %t53 to i32
  %index.below.first.55 = icmp slt i32 %t54, 1
  %index.above.last.56 = icmp sgt i32 %t54, 64
  %t57 = or i1 %index.below.first.55, %index.above.last.56
  br i1 %t57, label %L91, label %L92, !prof !0
L91:
  br label %L87  ; index check failed
L92:
  %t58 = zext i32 %t54 to i64
  %elt.offset.59 = sub nsw i64 %t58, 1  ; index - A'FIRST
  %a.elt.addr.60 = getelementptr inbounds [3 x i8], ptr %t52, i64 %elt.offset.59  ; &A (I) (composite component)
  %t61 = getelementptr i8, ptr %a.elt.addr.60, i64 2  ; field
  %t62 = load i8, ptr %t61  ; .After_Key
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L93, label %L94  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L93:
  ; [sparrow-json-writers.adb:76:19]
  ; ASSIGN .After_Key :=
  %t65 = getelementptr i8, ptr %this_s12883, i64 0  ; field
  %t66 = load i8, ptr %top_s12886, !range !8
  %t67 = sext i8 %t66 to i32
  %index.below.first.68 = icmp slt i32 %t67, 1
  %index.above.last.69 = icmp sgt i32 %t67, 64
  %t70 = or i1 %index.below.first.68, %index.above.last.69
  br i1 %t70, label %L95, label %L96, !prof !0
L95:
  br label %L87  ; index check failed
L96:
  %t71 = zext i32 %t67 to i64
  %elt.offset.72 = sub nsw i64 %t71, 1  ; index - A'FIRST
  %a.elt.addr.73 = getelementptr inbounds [3 x i8], ptr %t65, i64 %elt.offset.72  ; &A (I) (composite component)
  %t74 = getelementptr i8, ptr %a.elt.addr.73, i64 2  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t74  ; assignment
  ; [sparrow-json-writers.adb:77:19]
  ; ASSIGN Fits :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %fits_s12885  ; assignment
  br label %L90
L94:
  ; -- ELSE branch
  ; [sparrow-json-writers.adb:79:19]
  ; ASSIGN .Sound :=
  %t79 = getelementptr i8, ptr %this_s12883, i64 194  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t79  ; assignment
  br label %L90
  ; -- END IF
L90:
  br label %L84
L89:
  ; -- ELSE branch
  ; [sparrow-json-writers.adb:82:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = getelementptr i8, ptr %this_s12883, i64 0  ; field
  %t83 = load i8, ptr %top_s12886, !range !8
  %t84 = sext i8 %t83 to i32
  %index.below.first.85 = icmp slt i32 %t84, 1
  %index.above.last.86 = icmp sgt i32 %t84, 64
  %t87 = or i1 %index.below.first.85, %index.above.last.86
  br i1 %t87, label %L98, label %L99, !prof !0
L98:
  br label %L87  ; index check failed
L99:
  %t88 = zext i32 %t84 to i64
  %elt.offset.89 = sub nsw i64 %t88, 1  ; index - A'FIRST
  %a.elt.addr.90 = getelementptr inbounds [3 x i8], ptr %t82, i64 %elt.offset.89  ; &A (I) (composite component)
  %t91 = getelementptr i8, ptr %a.elt.addr.90, i64 1  ; field
  %t92 = load i8, ptr %t91  ; .Has_Items
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L100, label %L101  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L100:
  ; [sparrow-json-writers.adb:83:19]
  ; CALL Append
  ; apply Append (procedure)
  %t95 = add i8 0, 44
  %t98 = zext i8 %t95 to i32
  %t99 = icmp sge i32 %t98, 0
  %t100 = icmp sle i32 %t98, 255
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L103, label %L102, !prof !1
L102:
  br label %L87  ; bound check
L103:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12884, i8 %t95)
  br label %L97
L101:
  br label %L97
  ; -- END IF
L97:
  ; [sparrow-json-writers.adb:85:16]
  ; ASSIGN .Has_Items :=
  %t103 = getelementptr i8, ptr %this_s12883, i64 0  ; field
  %t104 = load i8, ptr %top_s12886, !range !8
  %t105 = sext i8 %t104 to i32
  %index.below.first.106 = icmp slt i32 %t105, 1
  %index.above.last.107 = icmp sgt i32 %t105, 64
  %t108 = or i1 %index.below.first.106, %index.above.last.107
  br i1 %t108, label %L104, label %L105, !prof !0
L104:
  br label %L87  ; index check failed
L105:
  %t109 = zext i32 %t105 to i64
  %elt.offset.110 = sub nsw i64 %t109, 1  ; index - A'FIRST
  %a.elt.addr.111 = getelementptr inbounds [3 x i8], ptr %t103, i64 %elt.offset.110  ; &A (I) (composite component)
  %t112 = getelementptr i8, ptr %a.elt.addr.111, i64 1  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t112  ; assignment
  ; [sparrow-json-writers.adb:86:16]
  ; ASSIGN Fits :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %fits_s12885  ; assignment
  br label %L84
  ; -- END IF
L84:
  br label %L75
  ; -- END IF
L75:
  ret void
}


; ============================================================
; PROCEDURE End_Value
  ; [sparrow-json-writers.adb:97:4]
; ============================================================
define void @sparrow__json__writers__end_value_s4246749959(ptr nonnull noalias nocapture dereferenceable(195) %p0) nounwind uwtable {
entry:
  %this_s12888 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:98:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12888, i64 192  ; field
  %t7 = load i8, ptr %t6  ; .Current
  %t8 = add i32 0, 0
  %t10 = sext i8 %t7 to i32
  %t9 = icmp eq i32 %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L109, label %L110  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L109:
  ; [sparrow-json-writers.adb:99:10]
  ; ASSIGN .Done :=
  %t14 = getelementptr i8, ptr %this_s12888, i64 193  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t14  ; assignment
  br label %L108
L110:
  br label %L108
  ; -- END IF
L108:
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-json-writers.adb:107:4]
; ============================================================
define void @sparrow__json__writers__open_s3492280753(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, i8 %p2, i8 %p3) {
entry:
  %bracket_s12892 = alloca i8
  %in_object_s12893 = alloca i8
  %fits_s12894 = alloca i8, align 4
  %t18 = alloca i8  ; copy-in/copy-out temp
  %t65 = alloca [3 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L112, label %L111, !prof !1  ; stack extent probe
L111:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L112
L112:
  %this_s12890 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12891 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %bracket_s12892
  store i8 %p3, ptr %in_object_s12893
  ; [sparrow-json-writers.adb:109:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:111:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12890, i64 192  ; field
  %t7 = load i8, ptr %t6  ; .Current
  %t8 = add i8 0, 64  ; Last'LAST
  %t9 = icmp eq i8 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L114, label %L115  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L114:
  ; [sparrow-json-writers.adb:112:10]
  ; ASSIGN .Sound :=
  %t13 = getelementptr i8, ptr %this_s12890, i64 194  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t13  ; assignment
  ; [sparrow-json-writers.adb:113:10]
  ; RETURN from Open
  ret void
L115:
  br label %L113
  ; -- END IF
L113:
  ; [sparrow-json-writers.adb:116:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t19 = load i8, ptr %fits_s12894
  store i8 %t19, ptr %t18  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12890, ptr %into_s12891, ptr %t18)
  %t20 = load i8, ptr %t18  ; copy-out
  %t23 = sext i8 %t20 to i32
  %t24 = icmp sge i32 %t23, 0
  %t25 = icmp sle i32 %t23, 1
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L117, label %L116, !prof !1
L116:
  br label %L118
L118:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; bound check
  unreachable
L117:
  store i8 %t20, ptr %fits_s12894  ; OUT param copy-back
  ; [sparrow-json-writers.adb:117:7]
  ; IF statement
  ; -- evaluate condition
  %t28 = load i8, ptr %fits_s12894
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L120, label %L121  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L120:
  ; [sparrow-json-writers.adb:118:10]
  ; CALL Append
  ; apply Append (procedure)
  %t31 = load i8, ptr %bracket_s12892
  %t34 = zext i8 %t31 to i32
  %t35 = icmp sge i32 %t34, 0
  %t36 = icmp sle i32 %t34, 255
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L123, label %L122, !prof !1
L122:
  br label %L118  ; bound check
L123:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12891, i8 %t31)
  ; [sparrow-json-writers.adb:119:10]
  ; ASSIGN .Current :=
  %t39 = getelementptr i8, ptr %this_s12890, i64 192  ; field
  %t41 = getelementptr i8, ptr %this_s12890, i64 192  ; field
  %t42 = load i8, ptr %t41  ; .Current
  %t43 = add i32 0, 1
  %t45 = sext i8 %t42 to i32
  %t46 = add nsw i32 %t45, %t43  ; wrapping here is erroneous or impossible
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 64
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L125, label %L124, !prof !1
L124:
  br label %L118  ; bound check
L125:
  %t52 = trunc i32 %t46 to i8
  store i8 %t52, ptr %t39  ; assignment
  ; [sparrow-json-writers.adb:120:10]
  ; ASSIGN indexed/slice :=
  %t54 = getelementptr i8, ptr %this_s12890, i64 0  ; field
  %t56 = getelementptr i8, ptr %this_s12890, i64 192  ; field
  %t57 = load i8, ptr %t56  ; .Current
  %t58 = sext i8 %t57 to i32
  %index.below.first = icmp slt i32 %t58, 1
  %index.above.last = icmp sgt i32 %t58, 64
  %t61 = or i1 %index.below.first, %index.above.last
  br i1 %t61, label %L126, label %L127, !prof !0
L126:
  br label %L118  ; index check failed
L127:
  %t62 = zext i32 %t58 to i64
  %elt.offset = sub nsw i64 %t62, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [3 x i8], ptr %t54, i64 %elt.offset  ; &A (I) (composite component)
  %t66 = getelementptr i8, ptr %t65, i64 0  ; field
  %t67 = load i8, ptr %in_object_s12893, !range !9
  store i8 %t67, ptr %t66
  %t68 = getelementptr i8, ptr %t65, i64 1  ; field
  store i8 0, ptr %t68
  %t70 = getelementptr i8, ptr %t65, i64 2  ; field
  store i8 0, ptr %t70
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %t65, i64 3, i1 false)
  br label %L119
L121:
  br label %L119
  ; -- END IF
L119:
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-json-writers.adb:128:4]
; ============================================================
define void @sparrow__json__writers__close_s3492280753(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, i8 %p2, i8 %p3) {
entry:
  %bracket_s12898 = alloca i8
  %in_object_s12899 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L129, label %L128, !prof !1  ; stack extent probe
L128:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L129
L129:
  %this_s12896 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12897 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %bracket_s12898
  store i8 %p3, ptr %in_object_s12899
  ; [sparrow-json-writers.adb:130:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12896, i64 194  ; field
  %t7 = load i8, ptr %t6  ; .Sound
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Lorelse_check133
Lorelse_check133:
  br i1 %t11, label %Lorelse_done132, label %Lorelse_right131
Lorelse_right131:
  %t13 = getelementptr i8, ptr %this_s12896, i64 192  ; field
  %t14 = load i8, ptr %t13  ; .Current
  %t15 = add i32 0, 0
  %t17 = sext i8 %t14 to i32
  %t16 = icmp eq i32 %t17, %t15
  %t18 = zext i1 %t16 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Lorelse_merge134
Lorelse_merge134:
  br label %Lorelse_done132
Lorelse_done132:
  %t20 = phi i1 [ true, %Lorelse_check133 ], [ %t19, %Lorelse_merge134 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_check137
Lorelse_check137:
  br i1 %t22, label %Lorelse_done136, label %Lorelse_right135
Lorelse_right135:
  %t24 = getelementptr i8, ptr %this_s12896, i64 0  ; field
  %t26 = getelementptr i8, ptr %this_s12896, i64 192  ; field
  %t27 = load i8, ptr %t26  ; .Current
  %t28 = sext i8 %t27 to i32
  %index.below.first = icmp slt i32 %t28, 1
  %index.above.last = icmp sgt i32 %t28, 64
  %t31 = or i1 %index.below.first, %index.above.last
  br i1 %t31, label %L138, label %L139, !prof !0
L138:
  br label %L140
L140:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; index check failed
  unreachable
L139:
  %t33 = zext i32 %t28 to i64
  %elt.offset = sub nsw i64 %t33, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [3 x i8], ptr %t24, i64 %elt.offset  ; &A (I) (composite component)
  %t36 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t37 = load i8, ptr %t36  ; .In_Object
  %t38 = load i8, ptr %in_object_s12899, !range !9
  %t39 = icmp ne i8 %t37, %t38
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Lorelse_merge141
Lorelse_merge141:
  br label %Lorelse_done136
Lorelse_done136:
  %t42 = phi i1 [ true, %Lorelse_check137 ], [ %t41, %Lorelse_merge141 ]
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Lorelse_check144
Lorelse_check144:
  br i1 %t44, label %Lorelse_done143, label %Lorelse_right142
Lorelse_right142:
  %t46 = getelementptr i8, ptr %this_s12896, i64 0  ; field
  %t48 = getelementptr i8, ptr %this_s12896, i64 192  ; field
  %t49 = load i8, ptr %t48  ; .Current
  %t50 = sext i8 %t49 to i32
  %index.below.first.51 = icmp slt i32 %t50, 1
  %index.above.last.52 = icmp sgt i32 %t50, 64
  %t53 = or i1 %index.below.first.51, %index.above.last.52
  br i1 %t53, label %L145, label %L146, !prof !0
L145:
  br label %L140  ; index check failed
L146:
  %t54 = zext i32 %t50 to i64
  %elt.offset.55 = sub nsw i64 %t54, 1  ; index - A'FIRST
  %a.elt.addr.56 = getelementptr inbounds [3 x i8], ptr %t46, i64 %elt.offset.55  ; &A (I) (composite component)
  %t57 = getelementptr i8, ptr %a.elt.addr.56, i64 2  ; field
  %t58 = load i8, ptr %t57  ; .After_Key
  %t59 = icmp ne i8 %t58, 0
  br label %Lorelse_merge147
Lorelse_merge147:
  br label %Lorelse_done143
Lorelse_done143:
  %t60 = phi i1 [ true, %Lorelse_check144 ], [ %t59, %Lorelse_merge147 ]
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L148, label %L149  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L148:
  ; [sparrow-json-writers.adb:135:10]
  ; ASSIGN .Sound :=
  %t64 = getelementptr i8, ptr %this_s12896, i64 194  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t64  ; assignment
  ; [sparrow-json-writers.adb:136:10]
  ; RETURN from Close
  ret void
L149:
  br label %L130
  ; -- END IF
L130:
  ; [sparrow-json-writers.adb:139:7]
  ; CALL Append
  ; apply Append (procedure)
  %t67 = load i8, ptr %bracket_s12898
  %t70 = zext i8 %t67 to i32
  %t71 = icmp sge i32 %t70, 0
  %t72 = icmp sle i32 %t70, 255
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L151, label %L150, !prof !1
L150:
  br label %L140  ; bound check
L151:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12897, i8 %t67)
  ; [sparrow-json-writers.adb:140:7]
  ; ASSIGN .Current :=
  %t75 = getelementptr i8, ptr %this_s12896, i64 192  ; field
  %t77 = getelementptr i8, ptr %this_s12896, i64 192  ; field
  %t78 = load i8, ptr %t77  ; .Current
  %t79 = add i32 0, 1
  %t81 = sext i8 %t78 to i32
  %t82 = sub nsw i32 %t81, %t79  ; wrapping here is erroneous or impossible
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 64
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L153, label %L152, !prof !1
L152:
  br label %L140  ; bound check
L153:
  %t88 = trunc i32 %t82 to i8
  store i8 %t88, ptr %t75  ; assignment
  ; [sparrow-json-writers.adb:141:7]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12896)
  ret void
}


; ============================================================
; PROCEDURE Begin_Object
  ; [sparrow-json-writers.adb:144:4]
; ============================================================
define void @sparrow__json__writers__begin_object_s4102714495(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L155, label %L154, !prof !1  ; stack extent probe
L154:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L155
L155:
  %this_s12900 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12901 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:145:7]
  ; CALL Open
  ; apply Open (procedure)
  %t7 = add i8 0, 123
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L157, label %L156, !prof !1
L156:
  br label %L158
L158:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L157:
  call void @sparrow__json__writers__open_s3492280753(ptr %this_s12900, ptr %into_s12901, i8 %t7, i8 1)
  ret void
}


; ============================================================
; PROCEDURE End_Object
  ; [sparrow-json-writers.adb:148:4]
; ============================================================
define void @sparrow__json__writers__end_object_s4102714495(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L160, label %L159, !prof !1  ; stack extent probe
L159:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L160
L160:
  %this_s12902 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12903 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:149:7]
  ; CALL Close
  ; apply Close (procedure)
  %t7 = add i8 0, 125
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L162, label %L161, !prof !1
L161:
  br label %L163
L163:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L162:
  call void @sparrow__json__writers__close_s3492280753(ptr %this_s12902, ptr %into_s12903, i8 %t7, i8 1)
  ret void
}


; ============================================================
; PROCEDURE Begin_Array
  ; [sparrow-json-writers.adb:152:4]
; ============================================================
define void @sparrow__json__writers__begin_array_s4102714495(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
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
  %this_s12904 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12905 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:153:7]
  ; CALL Open
  ; apply Open (procedure)
  %t7 = add i8 0, 91
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L167, label %L166, !prof !1
L166:
  br label %L168
L168:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L167:
  call void @sparrow__json__writers__open_s3492280753(ptr %this_s12904, ptr %into_s12905, i8 %t7, i8 0)
  ret void
}


; ============================================================
; PROCEDURE End_Array
  ; [sparrow-json-writers.adb:156:4]
; ============================================================
define void @sparrow__json__writers__end_array_s4102714495(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
entry:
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
  %this_s12906 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12907 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:157:7]
  ; CALL Close
  ; apply Close (procedure)
  %t7 = add i8 0, 93
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L172, label %L171, !prof !1
L171:
  br label %L173
L173:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L172:
  call void @sparrow__json__writers__close_s3492280753(ptr %this_s12906, ptr %into_s12907, i8 %t7, i8 0)
  ret void
}


; ============================================================
; PROCEDURE Key
  ; [sparrow-json-writers.adb:164:4]
; ============================================================
define void @sparrow__json__writers__key_s2606961745(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, {ptr, ptr} %p2) {
entry:
  %name_s12910 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L175, label %L174, !prof !1  ; stack extent probe
L174:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L175
L175:
  %this_s12908 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12909 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s12910
  ; [sparrow-json-writers.adb:165:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12908, i64 194  ; field
  %t7 = load i8, ptr %t6  ; .Sound
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Lorelse_check179
Lorelse_check179:
  br i1 %t11, label %Lorelse_done178, label %Lorelse_right177
Lorelse_right177:
  %t13 = getelementptr i8, ptr %this_s12908, i64 192  ; field
  %t14 = load i8, ptr %t13  ; .Current
  %t15 = add i32 0, 0
  %t17 = sext i8 %t14 to i32
  %t16 = icmp eq i32 %t17, %t15
  %t18 = zext i1 %t16 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Lorelse_merge180
Lorelse_merge180:
  br label %Lorelse_done178
Lorelse_done178:
  %t20 = phi i1 [ true, %Lorelse_check179 ], [ %t19, %Lorelse_merge180 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_check183
Lorelse_check183:
  br i1 %t22, label %Lorelse_done182, label %Lorelse_right181
Lorelse_right181:
  %t24 = getelementptr i8, ptr %this_s12908, i64 0  ; field
  %t26 = getelementptr i8, ptr %this_s12908, i64 192  ; field
  %t27 = load i8, ptr %t26  ; .Current
  %t28 = sext i8 %t27 to i32
  %index.below.first = icmp slt i32 %t28, 1
  %index.above.last = icmp sgt i32 %t28, 64
  %t31 = or i1 %index.below.first, %index.above.last
  br i1 %t31, label %L184, label %L185, !prof !0
L184:
  br label %L186
L186:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; index check failed
  unreachable
L185:
  %t33 = zext i32 %t28 to i64
  %elt.offset = sub nsw i64 %t33, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [3 x i8], ptr %t24, i64 %elt.offset  ; &A (I) (composite component)
  %t36 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t37 = load i8, ptr %t36  ; .In_Object
  %t39 = icmp ne i8 %t37, 0
  %t40 = xor i1 %t39, 1
  %t38 = zext i1 %t40 to i8
  %t41 = icmp ne i8 %t38, 0
  br label %Lorelse_merge187
Lorelse_merge187:
  br label %Lorelse_done182
Lorelse_done182:
  %t42 = phi i1 [ true, %Lorelse_check183 ], [ %t41, %Lorelse_merge187 ]
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Lorelse_check190
Lorelse_check190:
  br i1 %t44, label %Lorelse_done189, label %Lorelse_right188
Lorelse_right188:
  %t46 = getelementptr i8, ptr %this_s12908, i64 0  ; field
  %t48 = getelementptr i8, ptr %this_s12908, i64 192  ; field
  %t49 = load i8, ptr %t48  ; .Current
  %t50 = sext i8 %t49 to i32
  %index.below.first.51 = icmp slt i32 %t50, 1
  %index.above.last.52 = icmp sgt i32 %t50, 64
  %t53 = or i1 %index.below.first.51, %index.above.last.52
  br i1 %t53, label %L191, label %L192, !prof !0
L191:
  br label %L186  ; index check failed
L192:
  %t54 = zext i32 %t50 to i64
  %elt.offset.55 = sub nsw i64 %t54, 1  ; index - A'FIRST
  %a.elt.addr.56 = getelementptr inbounds [3 x i8], ptr %t46, i64 %elt.offset.55  ; &A (I) (composite component)
  %t57 = getelementptr i8, ptr %a.elt.addr.56, i64 2  ; field
  %t58 = load i8, ptr %t57  ; .After_Key
  %t59 = icmp ne i8 %t58, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done189
Lorelse_done189:
  %t60 = phi i1 [ true, %Lorelse_check190 ], [ %t59, %Lorelse_merge193 ]
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t62, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  %t64 = load {ptr, ptr}, ptr %name_s12910
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t70 = sext i32 %a1.first to i64
  %t71 = sext i32 %a1.last to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t76 = add i32 0, 67108864
  %t78 = sext i32 %t76 to i64
  %t77 = icmp sgt i64 %t75, %t78
  %t79 = zext i1 %t77 to i8
  %t80 = icmp ne i8 %t79, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t81 = phi i1 [ true, %Lorelse_check196 ], [ %t80, %Lorelse_merge197 ]
  %t82 = zext i1 %t81 to i8
  %t83 = icmp ne i8 %t82, 0
  br label %Lorelse_check200
Lorelse_check200:
  br i1 %t83, label %Lorelse_done199, label %Lorelse_right198
Lorelse_right198:
  %t85 = load {ptr, ptr}, ptr %name_s12910
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = add i32 0, 2147483647  ; Last'LAST
  %t90 = icmp eq i32 %a1.last.88, %t89
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Lorelse_merge201
Lorelse_merge201:
  br label %Lorelse_done199
Lorelse_done199:
  %t93 = phi i1 [ true, %Lorelse_check200 ], [ %t92, %Lorelse_merge201 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L202, label %L203  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L202:
  ; [sparrow-json-writers.adb:171:10]
  ; ASSIGN .Sound :=
  %t97 = getelementptr i8, ptr %this_s12908, i64 194  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t97  ; assignment
  ; [sparrow-json-writers.adb:172:10]
  ; RETURN from Key
  ret void
L203:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-json-writers.adb:175:7]
  ; IF statement
  ; -- evaluate condition
  %t100 = getelementptr i8, ptr %this_s12908, i64 0  ; field
  %t102 = getelementptr i8, ptr %this_s12908, i64 192  ; field
  %t103 = load i8, ptr %t102  ; .Current
  %t104 = sext i8 %t103 to i32
  %index.below.first.105 = icmp slt i32 %t104, 1
  %index.above.last.106 = icmp sgt i32 %t104, 64
  %t107 = or i1 %index.below.first.105, %index.above.last.106
  br i1 %t107, label %L205, label %L206, !prof !0
L205:
  br label %L186  ; index check failed
L206:
  %t108 = zext i32 %t104 to i64
  %elt.offset.109 = sub nsw i64 %t108, 1  ; index - A'FIRST
  %a.elt.addr.110 = getelementptr inbounds [3 x i8], ptr %t100, i64 %elt.offset.109  ; &A (I) (composite component)
  %t111 = getelementptr i8, ptr %a.elt.addr.110, i64 1  ; field
  %t112 = load i8, ptr %t111  ; .Has_Items
  %t113 = icmp ne i8 %t112, 0
  br i1 %t113, label %L207, label %L208  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L207:
  ; [sparrow-json-writers.adb:176:10]
  ; CALL Append
  ; apply Append (procedure)
  %t115 = add i8 0, 44
  %t118 = zext i8 %t115 to i32
  %t119 = icmp sge i32 %t118, 0
  %t120 = icmp sle i32 %t118, 255
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L210, label %L209, !prof !1
L209:
  br label %L186  ; bound check
L210:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12909, i8 %t115)
  br label %L204
L208:
  br label %L204
  ; -- END IF
L204:
  ; [sparrow-json-writers.adb:178:7]
  ; ASSIGN .Has_Items :=
  %t123 = getelementptr i8, ptr %this_s12908, i64 0  ; field
  %t125 = getelementptr i8, ptr %this_s12908, i64 192  ; field
  %t126 = load i8, ptr %t125  ; .Current
  %t127 = sext i8 %t126 to i32
  %index.below.first.128 = icmp slt i32 %t127, 1
  %index.above.last.129 = icmp sgt i32 %t127, 64
  %t130 = or i1 %index.below.first.128, %index.above.last.129
  br i1 %t130, label %L211, label %L212, !prof !0
L211:
  br label %L186  ; index check failed
L212:
  %t131 = zext i32 %t127 to i64
  %elt.offset.132 = sub nsw i64 %t131, 1  ; index - A'FIRST
  %a.elt.addr.133 = getelementptr inbounds [3 x i8], ptr %t123, i64 %elt.offset.132  ; &A (I) (composite component)
  %t134 = getelementptr i8, ptr %a.elt.addr.133, i64 1  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t134  ; assignment
  ; [sparrow-json-writers.adb:179:7]
  ; ASSIGN .After_Key :=
  %t137 = getelementptr i8, ptr %this_s12908, i64 0  ; field
  %t139 = getelementptr i8, ptr %this_s12908, i64 192  ; field
  %t140 = load i8, ptr %t139  ; .Current
  %t141 = sext i8 %t140 to i32
  %index.below.first.142 = icmp slt i32 %t141, 1
  %index.above.last.143 = icmp sgt i32 %t141, 64
  %t144 = or i1 %index.below.first.142, %index.above.last.143
  br i1 %t144, label %L213, label %L214, !prof !0
L213:
  br label %L186  ; index check failed
L214:
  %t145 = zext i32 %t141 to i64
  %elt.offset.146 = sub nsw i64 %t145, 1  ; index - A'FIRST
  %a.elt.addr.147 = getelementptr inbounds [3 x i8], ptr %t137, i64 %elt.offset.146  ; &A (I) (composite component)
  %t148 = getelementptr i8, ptr %a.elt.addr.147, i64 2  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t148  ; assignment
  ; [sparrow-json-writers.adb:180:7]
  ; CALL Append_String
  ; apply Append_String (procedure)
  %t151 = load {ptr, ptr}, ptr %name_s12910
  call void @sparrow__json__writers__append_string_s3049062459(ptr %into_s12909, {ptr, ptr} %t151)
  ; [sparrow-json-writers.adb:181:7]
  ; CALL Append
  ; apply Append (procedure)
  %t153 = add i8 0, 58
  %t156 = zext i8 %t153 to i32
  %t157 = icmp sge i32 %t156, 0
  %t158 = icmp sle i32 %t156, 255
  %t159 = and i1 %t157, %t158
  br i1 %t159, label %L216, label %L215, !prof !1
L215:
  br label %L186  ; bound check
L216:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12909, i8 %t153)
  ret void
}


; ============================================================
; PROCEDURE Value
  ; [sparrow-json-writers.adb:188:4]
; ============================================================
define void @sparrow__json__writers__value_s2606961745(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, {ptr, ptr} %p2) {
entry:
  %text_s12913 = alloca {ptr, ptr}
  %fits_s12914 = alloca i8, align 4
  %t8 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L218, label %L217, !prof !1  ; stack extent probe
L217:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L218
L218:
  %this_s12911 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12912 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %text_s12913
  ; [sparrow-json-writers.adb:189:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:191:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t9 = load i8, ptr %fits_s12914
  store i8 %t9, ptr %t8  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12911, ptr %into_s12912, ptr %t8)
  %t10 = load i8, ptr %t8  ; copy-out
  %t13 = sext i8 %t10 to i32
  %t14 = icmp sge i32 %t13, 0
  %t15 = icmp sle i32 %t13, 1
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L220, label %L219, !prof !1
L219:
  br label %L221
L221:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L220:
  store i8 %t10, ptr %fits_s12914  ; OUT param copy-back
  ; [sparrow-json-writers.adb:192:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %fits_s12914
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_check225
Landthen_check225:
  br i1 %t19, label %Landthen_right223, label %Landthen_done224
Landthen_right223:
  %t21 = load {ptr, ptr}, ptr %text_s12913
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = add i32 0, 67108864
  %t35 = sext i32 %t33 to i64
  %t34 = icmp sgt i64 %t32, %t35
  %t36 = zext i1 %t34 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Lorelse_check228
Lorelse_check228:
  br i1 %t37, label %Lorelse_done227, label %Lorelse_right226
Lorelse_right226:
  %t39 = load {ptr, ptr}, ptr %text_s12913
  %a.bounds.40 = extractvalue {ptr, ptr} %t39, 1
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = add i32 0, 2147483647  ; Last'LAST
  %t44 = icmp eq i32 %a1.last.42, %t43
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br label %Lorelse_merge229
Lorelse_merge229:
  br label %Lorelse_done227
Lorelse_done227:
  %t47 = phi i1 [ true, %Lorelse_check228 ], [ %t46, %Lorelse_merge229 ]
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge230
Landthen_merge230:
  br label %Landthen_done224
Landthen_done224:
  %t50 = phi i1 [ false, %Landthen_check225 ], [ %t49, %Landthen_merge230 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L231, label %L232  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L231:
  ; [sparrow-json-writers.adb:193:10]
  ; ASSIGN .Sound :=
  %t54 = getelementptr i8, ptr %this_s12911, i64 194  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t54  ; assignment
  br label %L222

  ; -- ELSIF #1
  ; [sparrow-json-writers.adb:194:7]
L232:
  %t56 = load i8, ptr %fits_s12914
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L233, label %L234  ; ELSIF cond
L233:
  ; [sparrow-json-writers.adb:195:10]
  ; CALL Append_String
  ; apply Append_String (procedure)
  %t59 = load {ptr, ptr}, ptr %text_s12913
  call void @sparrow__json__writers__append_string_s3049062459(ptr %into_s12912, {ptr, ptr} %t59)
  ; [sparrow-json-writers.adb:196:10]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12911)
  br label %L222
L234:
  br label %L222
  ; -- END IF
L222:
  ret void
}


; ============================================================
; PROCEDURE Value
  ; [sparrow-json-writers.adb:200:4]
; ============================================================
define void @sparrow__json__writers__value_s2663366660(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, i64 %p2) {
entry:
  %number_s12917 = alloca i64
  %fits_s12918 = alloca i8, align 4
  %t8 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L236, label %L235, !prof !1  ; stack extent probe
L235:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L236
L236:
  %this_s12915 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12916 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %number_s12917
  ; [sparrow-json-writers.adb:201:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:203:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t9 = load i8, ptr %fits_s12918
  store i8 %t9, ptr %t8  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12915, ptr %into_s12916, ptr %t8)
  %t10 = load i8, ptr %t8  ; copy-out
  %t13 = sext i8 %t10 to i32
  %t14 = icmp sge i32 %t13, 0
  %t15 = icmp sle i32 %t13, 1
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L238, label %L237, !prof !1
L237:
  br label %L239
L239:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L238:
  store i8 %t10, ptr %fits_s12918  ; OUT param copy-back
  ; [sparrow-json-writers.adb:204:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %fits_s12918
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L241, label %L242  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L241:
  ; [sparrow-json-writers.adb:205:10]
  ; CALL Append_Integer
  ; apply Append_Integer (procedure)
  %t21 = load i64, ptr %number_s12917
  call void @sparrow__buffers__append_integer_s3022890010(ptr %into_s12916, i64 %t21)
  ; [sparrow-json-writers.adb:206:10]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12915)
  br label %L240
L242:
  br label %L240
  ; -- END IF
L240:
  ret void
}


; ============================================================
; FUNCTION Float_Image
  ; [sparrow-json-writers.adb:214:4]
; ============================================================
define {ptr, ptr} @sparrow__json__writers__float_image_s3926257781(double %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %number_s12920 = alloca double
  %float_text_s12921__default_fore = getelementptr i8, ptr %__frame_base, i64 0  ; Default_Fore in the activation record
  %float_text_s12921__default_aft = getelementptr i8, ptr %__frame_base, i64 4  ; Default_Aft in the activation record
  %float_text_s12921__default_exp = getelementptr i8, ptr %__frame_base, i64 8  ; Default_Exp in the activation record
  %fraction_digits_s12972 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.73 = alloca { ptr, i64, i64 }
  %text_s12973 = alloca [32 x i8], align 4
  %t78 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L244, label %L243, !prof !1  ; stack extent probe
L243:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L244
L244:
  ; Frame for nested function access
  store double %p0, ptr %number_s12920
  ; [turboada-runtime.ada:143:5]
  ; VAR Default_Fore : i32
  %t5 = add i32 0, 2
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t5, ptr %float_text_s12921__default_fore
  ; [turboada-runtime.ada:144:5]
  ; VAR Default_Aft : i32
  %t6 = add i32 0, 15  ; 'DIGITS
  %t7 = add i32 0, 1
  %t9 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t6, i32 %t7)
  %t10 = extractvalue {i32, i1} %t9, 0
  %t11 = extractvalue {i32, i1} %t9, 1
  br i1 %t11, label %L245, label %L246, !prof !0
L245:
  br label %L247
L247:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; arithmetic overflow
  unreachable
L246:
  %t15 = icmp sge i32 %t10, 0
  %t16 = icmp sle i32 %t10, 2147483647
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L249, label %L248, !prof !1
L248:
  br label %L247  ; bound check
L249:
  store i32 %t10, ptr %float_text_s12921__default_aft
  ; [turboada-runtime.ada:145:5]
  ; VAR Default_Exp : i32
  %t18 = add i32 0, 2
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t18, ptr %float_text_s12921__default_exp
  store i1 false, ptr @float_text__get_s12926.elab  ; Get elaboration flag reset
  store i1 false, ptr @float_text__get_s12927.elab  ; Get elaboration flag reset
  store i1 false, ptr @float_text__get_s12928.elab  ; Get elaboration flag reset
  store i1 false, ptr @float_text__put_s12929.elab  ; Put elaboration flag reset
  store i1 false, ptr @float_text__put_s12930.elab  ; Put elaboration flag reset
  store i1 false, ptr @float_text__put_s12931.elab  ; Put elaboration flag reset
  store i1 true, ptr @float_text_s12921.elab  ; Float_Text body elaborated
  store i1 true, ptr @float_text__get_s12926.elab  ; Get body elaborated
  store i1 true, ptr @float_text__get_s12928.elab  ; Get body elaborated
  store i1 true, ptr @float_text__put_s12929.elab  ; Put body elaborated
  store i1 true, ptr @float_text__put_s12930.elab  ; Put body elaborated
  store i1 true, ptr @float_text__get_s12927.elab  ; Get body elaborated
  store i1 true, ptr @float_text__put_s12931.elab  ; Put body elaborated
  ; Package body begin (inline): activation + initialization
  store i1 true, ptr @as_json_s12962.elab  ; As_Json body elaborated
  ; [sparrow-json-writers.adb:260:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load double, ptr %number_s12920
  %t21 = fsub double 0.0, %t19
  %t22 = fcmp olt double %t19, 0.0
  %t20 = select i1 %t22, double %t21, double %t19
  %t24 = fcmp olt double %t20, 0x430C6BF526340000
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check253
Landthen_check253:
  br i1 %t26, label %Landthen_right251, label %Landthen_done252
Landthen_right251:
  %t27 = load double, ptr %number_s12920
  ; apply LONG_FLOAT (type conversion)
  ; apply Long (type conversion)
  %t28 = load double, ptr %number_s12920
  %t29 = call double @llvm.round.f64(double %t28)
  %t30 = fcmp oge double %t29, 0xC3E0000000000000
  %t31 = fcmp olt double %t29, 0x43E0000000000000
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L255, label %L254, !prof !1
L254:
  br label %L247  ; real value outside the integer target's representation
L255:
  %t33 = fptosi double %t29 to i64
  %t34 = sitofp i64 %t33 to double
  %t35 = fcmp oeq double %t27, %t34
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_merge256
Landthen_merge256:
  br label %Landthen_done252
Landthen_done252:
  %t38 = phi i1 [ false, %Landthen_check253 ], [ %t37, %Landthen_merge256 ]
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L257, label %L258  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L257:
  ; [sparrow-json-writers.adb:261:10]
  ; RETURN from Float_Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t41 = load double, ptr %number_s12920
  %t42 = call double @llvm.round.f64(double %t41)
  %t43 = fcmp oge double %t42, 0xC3E0000000000000
  %t44 = fcmp olt double %t42, 0x43E0000000000000
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L260, label %L259, !prof !1
L259:
  br label %L247  ; real value outside the integer target's representation
L260:
  %t46 = fptosi double %t42 to i64
  %t47 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t46)
  %a.data = extractvalue {ptr, ptr} %t47, 0
  %a.bounds = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = mul i64 %t59, 1
  %a.block.bytes = add i64 %t60, 8  ; bounds and elements together
  %a.bounds.62 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.63 = getelementptr i8, ptr %a.bounds.62, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.62, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.63, ptr %a.data, i64 %t60, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.63, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.62, 1
  ret {ptr, ptr} %fat
L258:
  br label %L250
  ; -- END IF
L250:
  ; [sparrow-json-writers.adb:264:7]
  ; FOR Fraction_Digits IN  ... LOOP
  ; -- storage for loop parameter Fraction_Digits
  ; -- compute range bounds
  %t66 = add i32 0, 14
  %t67 = add i32 0, 16
  ; -- loop.entry: no iteration at all if the range is null
  %Fraction_Digits.range.null = icmp sgt i32 %t66, %t67
  br i1 %Fraction_Digits.range.null, label %L264, label %L261, !prof !5  ; -> loop.exit / loop.init
L261:
  store i32 %t66, ptr %fraction_digits_s12972
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L262
L262:
  %t70 = load i32, ptr %fraction_digits_s12972
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json-writers.adb:265:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.74 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.74, ptr %ss.mark.73
  ; [sparrow-json-writers.adb:266:13]
  ; VAR Text : ptr
  ; [sparrow-json-writers.adb:268:13]
  ; CALL Put
  ; apply Put (procedure)
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %text_s12973, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr @.bnd7, 1
  store {ptr, ptr} %fat.77, ptr %t78
  %t79 = load double, ptr %number_s12920
  %t80 = load i32, ptr %fraction_digits_s12972, !range !10
  %t83 = icmp sge i32 %t80, 0
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L266, label %L265, !prof !1
L265:
  br label %L247  ; bound check
L266:
  %t86 = add i32 0, 4
  %t89 = icmp sge i32 %t86, 0
  %t90 = icmp sle i32 %t86, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L268, label %L267, !prof !1
L267:
  br label %L247  ; bound check
L268:
  %t92 = load i1, ptr @float_text__put_s12931.elab  ; access-before-elaboration flag of Put
  br i1 %t92, label %L270, label %L269, !prof !1
L269:
  br label %L271
L271:
  %t93 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t93)  ; subprogram body not yet elaborated
  unreachable
L270:
  call void @float_text__put_s12931(ptr %__frame_base, ptr %t78, double %t79, i32 %t80, i32 %t86)
  ; [sparrow-json-writers.adb:269:13]
  ; IF statement
  ; -- evaluate condition
  %t94 = load i32, ptr %fraction_digits_s12972, !range !10
  %t95 = add i32 0, 16
  %t96 = icmp eq i32 %t94, %t95
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check275
Lorelse_check275:
  br i1 %t98, label %Lorelse_done274, label %Lorelse_right273
Lorelse_right273:
  %fat.data.101 = insertvalue {ptr, ptr} undef, ptr %text_s12973, 0
  %fat.102 = insertvalue {ptr, ptr} %fat.data.101, ptr @.bnd8, 1
  %t103 = call double @__ada_float_value({ptr, ptr} %fat.102)
  %t104 = load double, ptr %number_s12920
  %t105 = fcmp oeq double %t103, %t104
  %t106 = zext i1 %t105 to i8
  %t107 = icmp ne i8 %t106, 0
  br label %Lorelse_merge276
Lorelse_merge276:
  br label %Lorelse_done274
Lorelse_done274:
  %t108 = phi i1 [ true, %Lorelse_check275 ], [ %t107, %Lorelse_merge276 ]
  %t109 = zext i1 %t108 to i8
  %t110 = icmp ne i8 %t109, 0
  br i1 %t110, label %L277, label %L278  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L277:
  ; [sparrow-json-writers.adb:270:16]
  ; RETURN from Float_Image
  ; apply As_Json (function)
  ; apply To_Str (function)
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %text_s12973, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd9, 1
  %t114 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %fat.113)
  %t115 = call {ptr, ptr} @as_json_s12962(ptr %__frame_base, {ptr, ptr} %t114)
  %a.data.116 = extractvalue {ptr, ptr} %t115, 0
  %a.bounds.117 = extractvalue {ptr, ptr} %t115, 1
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
  %t128 = mul i64 %t127, 1
  %a.block.bytes.129 = add i64 %t128, 8  ; bounds and elements together
  %a.bounds.130 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.129)
  %a.data.131 = getelementptr i8, ptr %a.bounds.130, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.130, ptr %a.bounds.117, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.131, ptr %a.data.116, i64 %t128, i1 false)
  %fat.data.132 = insertvalue {ptr, ptr} undef, ptr %a.data.131, 0
  %fat.133 = insertvalue {ptr, ptr} %fat.data.132, ptr %a.bounds.130, 1
  ret {ptr, ptr} %fat.133
L278:
  br label %L272
  ; -- END IF
L272:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.73
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.135 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.135)  ; secondary stack master left
  br label %L263
L263:
  %Fraction_Digits.at.last = icmp eq i32 %t70, %t67
  br i1 %Fraction_Digits.at.last, label %L264, label %L279  ; -> loop.exit / loop.inc
L279:
  %t137 = add nsw i32 %t70, 1
  store i32 %t137, ptr %fraction_digits_s12972
  br label %L262
L264:
  ; [sparrow-json-writers.adb:275:7]
  ; RETURN from Float_Image
  %t138 = getelementptr [1 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.139 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.140 = insertvalue {ptr, ptr} %fat.data.139, ptr @.bnd10, 1
  %a.data.141 = extractvalue {ptr, ptr} %fat.140, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %fat.140, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = sext i32 %a1.first.144 to i64
  %t148 = sext i32 %a1.last.146 to i64
  %t149 = sub i64 %t148, %t147
  %t150 = add i64 %t149, 1
  %t151 = icmp sgt i64 %t147, %t148
  %t152 = select i1 %t151, i64 0, i64 %t150
  %t153 = mul i64 %t152, 1
  %a.block.bytes.154 = add i64 %t153, 8  ; bounds and elements together
  %a.bounds.155 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.154)
  %a.data.156 = getelementptr i8, ptr %a.bounds.155, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.155, ptr %a.bounds.142, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.156, ptr %a.data.141, i64 %t153, i1 false)
  %fat.data.157 = insertvalue {ptr, ptr} undef, ptr %a.data.156, 0
  %fat.158 = insertvalue {ptr, ptr} %fat.data.157, ptr %a.bounds.155, 1
  ret {ptr, ptr} %fat.158
}


; ============================================================
; FUNCTION As_Json (nested)
  ; [sparrow-json-writers.adb:219:7]
; ============================================================
define internal {ptr, ptr} @as_json_s12962(ptr %__parent_frame, {ptr, ptr} %p0) {
entry:
  %image_s12963 = alloca {ptr, ptr}
  %e_s12964 = alloca i32
  %first_s12965 = alloca i32
  %stop_s12966 = alloca i32
  %exponent_s12967 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark = alloca { ptr, i64, i64 }
  %sign_s12968 = alloca {ptr, ptr}
  %a.bounds.slot.235 = alloca [2 x i32]  ; bounds for 1 dims
  %start_s12969 = alloca i32
  %rest_s12970 = alloca {ptr, ptr}
  %a.bounds.slot.292 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.315 = alloca [2 x i32]  ; bounds for 1 dims
  %figures_s12971 = alloca {ptr, ptr}
  %t343 = alloca i8
  %t467 = alloca i32
  %a.bounds.slot.482 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.584 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.630 = alloca [2 x i32]  ; bounds for 1 dims
  %t766 = alloca i32
  %a.bounds.slot.781 = alloca [2 x i32]  ; bounds for 1 dims
  %t974 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L281, label %L280, !prof !1  ; stack extent probe
L280:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L281
L281:
  store {ptr, ptr} %p0, ptr %image_s12963
  ; [sparrow-json-writers.adb:220:10]
  ; VAR E : i32
  %t6 = load {ptr, ptr}, ptr %image_s12963
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %e_s12964
  ; [sparrow-json-writers.adb:221:10]
  ; VAR First : i32
  %t11 = load {ptr, ptr}, ptr %image_s12963
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.13 = getelementptr inbounds i32, ptr %a.bounds.12, i32 0
  %a1.first.14 = load i32, ptr %a1.first.addr.13
  store i32 %a1.first.14, ptr %first_s12965
  ; [sparrow-json-writers.adb:222:10]
  ; VAR Stop : i32
  ; [sparrow-json-writers.adb:223:10]
  ; VAR Exponent : i32
  ; [sparrow-json-writers.adb:225:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L282
  ; -- loop header (L282)
L282:
  ; -- WHILE condition
  ; apply Image (symbol)
  %t16 = load {ptr, ptr}, ptr %image_s12963
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = load i32, ptr %first_s12965, !range !11
  %a.last = sext i32 %t23 to i64
  %t25 = sext i32 %a1.first.20 to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L285, label %L286, !prof !0
L285:
  br label %L287
L287:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; index check failed
  unreachable
L286:
  %t34 = sext i32 %t23 to i64
  %t35 = sext i32 %a1.first.20 to i64
  %elt.offset = sub nsw i64 %t34, %t35  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t39 = add i8 0, 32
  %t40 = icmp eq i8 %a.elt, %t39
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L283, label %L284  ; WHILE cond -> body/exit
  ; -- loop body (L283)
L283:
  ; [sparrow-json-writers.adb:226:13]
  ; ASSIGN First :=
  %t43 = load i32, ptr %first_s12965, !range !11
  %t44 = add i32 0, 1
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L288, label %L289, !prof !0
L288:
  br label %L287  ; arithmetic overflow
L289:
  %t52 = icmp sge i32 %t47, 0
  %t53 = icmp sle i32 %t47, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L291, label %L290, !prof !1
L290:
  br label %L287  ; bound check
L291:
  store i32 %t47, ptr %first_s12965  ; assignment
  ; -- back to loop header
  br label %L282
  ; -- END LOOP (L284)
L284:
  ; [sparrow-json-writers.adb:228:10]
  ; LOOP (anonymous)
  %iteration.mark.55 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L292
  ; -- loop header (L292)
L292:
  ; -- WHILE condition
  ; apply Image (symbol)
  %t56 = load {ptr, ptr}, ptr %image_s12963
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = load i32, ptr %e_s12964, !range !11
  %a.last.64 = sext i32 %t63 to i64
  %t65 = sext i32 %a1.first.60 to i64
  %t66 = sext i32 %a1.last.62 to i64
  %index.offset.67 = sub i64 %a.last.64, %t65  ; index - first
  %t68 = sub i64 %t66, %t65
  %t69 = add i64 %t68, 1
  %t70 = icmp slt i64 %t69, 1
  %index.room.71 = select i1 %t70, i64 0, i64 %t69  ; the elements
  %index.outside.72 = icmp uge i64 %index.offset.67, %index.room.71
  br i1 %index.outside.72, label %L295, label %L296, !prof !0
L295:
  br label %L287  ; index check failed
L296:
  %t73 = sext i32 %t63 to i64
  %t74 = sext i32 %a1.first.60 to i64
  %elt.offset.75 = sub nsw i64 %t73, %t74  ; index - A'FIRST
  %a.elt.addr.76 = getelementptr inbounds i8, ptr %a.data.57, i64 %elt.offset.75  ; &A (I)
  %a.elt.77 = load i8, ptr %a.elt.addr.76  ; A (I)
  %t78 = add i8 0, 69
  %t79 = icmp ne i8 %a.elt.77, %t78
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L293, label %L294  ; WHILE cond -> body/exit
  ; -- loop body (L293)
L293:
  ; [sparrow-json-writers.adb:229:13]
  ; ASSIGN E :=
  %t82 = load i32, ptr %e_s12964, !range !11
  %t83 = add i32 0, 1
  %t85 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t82, i32 %t83)
  %t86 = extractvalue {i32, i1} %t85, 0
  %t87 = extractvalue {i32, i1} %t85, 1
  br i1 %t87, label %L297, label %L298, !prof !0
L297:
  br label %L287  ; arithmetic overflow
L298:
  %t91 = icmp sge i32 %t86, 0
  %t92 = icmp sle i32 %t86, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L300, label %L299, !prof !1
L299:
  br label %L287  ; bound check
L300:
  store i32 %t86, ptr %e_s12964  ; assignment
  ; -- back to loop header
  br label %L292
  ; -- END LOOP (L294)
L294:
  ; [sparrow-json-writers.adb:231:10]
  ; ASSIGN Exponent :=
  ; apply To_String (function)
  ; apply Image (symbol)
  %t95 = load {ptr, ptr}, ptr %image_s12963
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = load i32, ptr %e_s12964, !range !11
  %t103 = add i32 0, 1
  %t105 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t102, i32 %t103)
  %t106 = extractvalue {i32, i1} %t105, 0
  %t107 = extractvalue {i32, i1} %t105, 1
  br i1 %t107, label %L301, label %L302, !prof !0
L301:
  br label %L287  ; arithmetic overflow
L302:
  %t109 = load {ptr, ptr}, ptr %image_s12963
  %a.bounds.110 = extractvalue {ptr, ptr} %t109, 1
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = icmp slt i32 %t106, %a1.first.99
  %t114 = icmp sgt i32 %t106, %a1.last.101
  %t115 = or i1 %t113, %t114
  %t116 = icmp slt i32 %a1.last.112, %a1.first.99
  %t117 = or i1 %t115, %t116
  %t118 = icmp sgt i32 %a1.last.112, %a1.last.101
  %t119 = or i1 %t117, %t118
  %t120 = icmp sle i32 %t106, %a1.last.112
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L303, label %L304, !prof !0
L303:
  br label %L287  ; slice bound outside array
L304:
  %t122 = sub i32 %t106, %a1.first.99
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.96, i32 %t122  ; &A (slice'FIRST)
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t106, ptr %a1.first.addr.125
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.112, ptr %a1.last.addr.126
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t129 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat)
  %t130 = call i64 @__ada_integer_value({ptr, ptr} %t129)
  %t131 = icmp slt i64 %t130, -2147483648
  br i1 %t131, label %L307, label %L305, !prof !0
L305:
  %t132 = icmp sgt i64 %t130, 2147483647
  br i1 %t132, label %L307, label %L306, !prof !0
L307:
  br label %L287  ; 'VALUE
L306:
  %t133 = trunc i64 %t130 to i32
  store i32 %t133, ptr %exponent_s12967  ; assignment
  ; [sparrow-json-writers.adb:233:10]
  ; ASSIGN Stop :=
  %t135 = load i32, ptr %e_s12964, !range !11
  %t136 = add i32 0, 1
  %t138 = sub nsw i32 %t135, %t136  ; wrapping here is erroneous or impossible
  %t142 = icmp sge i32 %t138, 0
  %t143 = icmp sle i32 %t138, 2147483647
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L309, label %L308, !prof !1
L308:
  br label %L287  ; bound check
L309:
  store i32 %t138, ptr %stop_s12966  ; assignment
  ; [sparrow-json-writers.adb:234:10]
  ; LOOP (anonymous)
  %iteration.mark.145 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L310
  ; -- loop header (L310)
L310:
  ; -- WHILE condition
  ; apply Image (symbol)
  %t146 = load {ptr, ptr}, ptr %image_s12963
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %a.bounds.148 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t153 = load i32, ptr %stop_s12966, !range !11
  %a.last.154 = sext i32 %t153 to i64
  %t155 = sext i32 %a1.first.150 to i64
  %t156 = sext i32 %a1.last.152 to i64
  %index.offset.157 = sub i64 %a.last.154, %t155  ; index - first
  %t158 = sub i64 %t156, %t155
  %t159 = add i64 %t158, 1
  %t160 = icmp slt i64 %t159, 1
  %index.room.161 = select i1 %t160, i64 0, i64 %t159  ; the elements
  %index.outside.162 = icmp uge i64 %index.offset.157, %index.room.161
  br i1 %index.outside.162, label %L313, label %L314, !prof !0
L313:
  br label %L287  ; index check failed
L314:
  %t163 = sext i32 %t153 to i64
  %t164 = sext i32 %a1.first.150 to i64
  %elt.offset.165 = sub nsw i64 %t163, %t164  ; index - A'FIRST
  %a.elt.addr.166 = getelementptr inbounds i8, ptr %a.data.147, i64 %elt.offset.165  ; &A (I)
  %a.elt.167 = load i8, ptr %a.elt.addr.166  ; A (I)
  %t168 = add i8 0, 48
  %t169 = icmp eq i8 %a.elt.167, %t168
  %t170 = zext i1 %t169 to i8
  %t171 = icmp ne i8 %t170, 0
  br i1 %t171, label %L311, label %L312  ; WHILE cond -> body/exit
  ; -- loop body (L311)
L311:
  ; [sparrow-json-writers.adb:235:13]
  ; ASSIGN Stop :=
  %t172 = load i32, ptr %stop_s12966, !range !11
  %t173 = add i32 0, 1
  %t175 = sub nsw i32 %t172, %t173  ; wrapping here is erroneous or impossible
  %t179 = icmp sge i32 %t175, 0
  %t180 = icmp sle i32 %t175, 2147483647
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L316, label %L315, !prof !1
L315:
  br label %L287  ; bound check
L316:
  store i32 %t175, ptr %stop_s12966  ; assignment
  ; -- back to loop header
  br label %L310
  ; -- END LOOP (L312)
L312:
  ; [sparrow-json-writers.adb:238:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json-writers.adb:239:13]
  ; CONST Sign : {ptr, ptr}
  ; [sparrow-json-writers.adb:239:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Image (symbol)
  %t184 = load {ptr, ptr}, ptr %image_s12963
  %a.data.185 = extractvalue {ptr, ptr} %t184, 0
  %a.bounds.186 = extractvalue {ptr, ptr} %t184, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = load i32, ptr %first_s12965, !range !11
  %a.last.192 = sext i32 %t191 to i64
  %t193 = sext i32 %a1.first.188 to i64
  %t194 = sext i32 %a1.last.190 to i64
  %index.offset.195 = sub i64 %a.last.192, %t193  ; index - first
  %t196 = sub i64 %t194, %t193
  %t197 = add i64 %t196, 1
  %t198 = icmp slt i64 %t197, 1
  %index.room.199 = select i1 %t198, i64 0, i64 %t197  ; the elements
  %index.outside.200 = icmp uge i64 %index.offset.195, %index.room.199
  br i1 %index.outside.200, label %L318, label %L319, !prof !0
L318:
  br label %L287  ; index check failed
L319:
  %t201 = sext i32 %t191 to i64
  %t202 = sext i32 %a1.first.188 to i64
  %elt.offset.203 = sub nsw i64 %t201, %t202  ; index - A'FIRST
  %a.elt.addr.204 = getelementptr inbounds i8, ptr %a.data.185, i64 %elt.offset.203  ; &A (I)
  %a.elt.205 = load i8, ptr %a.elt.addr.204  ; A (I)
  %t206 = add i8 0, 45
  %t207 = icmp eq i8 %a.elt.205, %t206
  %t208 = zext i1 %t207 to i8
  %t209 = icmp ne i8 %t208, 0
  br i1 %t209, label %L320, label %L321  ; IF expression condition
L320:
  %t210 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.211 = insertvalue {ptr, ptr} undef, ptr %t210, 0
  %fat.212 = insertvalue {ptr, ptr} %fat.data.211, ptr @.bnd11, 1
  br label %L322
L322:
  br label %L317
L321:
  %t213 = getelementptr [0 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd12, 1
  br label %L323
L323:
  br label %L317
L317:
  %t216 = phi {ptr, ptr} [ %fat.212, %L322 ], [ %fat.215, %L323 ]
  %a.data.217 = extractvalue {ptr, ptr} %t216, 0
  %a.bounds.218 = extractvalue {ptr, ptr} %t216, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = sext i32 %a1.first.220 to i64
  %t224 = sext i32 %a1.last.222 to i64
  %t225 = sub i64 %t224, %t223
  %t226 = add i64 %t225, 1
  %t227 = icmp sgt i64 %t223, %t224
  %t228 = select i1 %t227, i64 0, i64 %t226
  %stack.now.229 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.230 = ptrtoint ptr %stack.now.229 to i64
  %frame.reaches = sub i64 %stack.now.addr.230, %t228  ; where this frame reaches
  %stack.floor.232 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.233 = icmp ugt i64 %frame.reaches, %stack.floor.232
  br i1 %stack.fits.233, label %L325, label %L324, !prof !1  ; stack extent probe
L324:
  call void @__ada_stack_check(i64 %t228)  ; storage exhaustion check
  br label %L325
L325:
  %t234 = alloca i8, i64 %t228, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t234)
  call void @llvm.memcpy.p0.p0.i64(ptr %t234, ptr %a.data.217, i64 %t228, i1 false)
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.slot.235, i32 0
  store i32 %a1.first.220, ptr %a1.first.addr.236
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.slot.235, i32 1
  store i32 %a1.last.222, ptr %a1.last.addr.237
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %t234, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr %a.bounds.slot.235, 1
  store {ptr, ptr} %fat.239, ptr %sign_s12968
  ; [sparrow-json-writers.adb:240:13]
  ; CONST Start : i32
  %t240 = load i32, ptr %first_s12965, !range !11
  %t242 = load {ptr, ptr}, ptr %sign_s12968
  %a.bounds.243 = extractvalue {ptr, ptr} %t242, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %t248 = sext i32 %a1.first.245 to i64
  %t249 = sext i32 %a1.last.247 to i64
  %t250 = sub i64 %t249, %t248
  %t251 = add i64 %t250, 1
  %t252 = icmp sgt i64 %t248, %t249
  %t253 = select i1 %t252, i64 0, i64 %t251
  %t255 = sext i32 %t240 to i64
  %t256 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t255, i64 %t253)
  %t257 = extractvalue {i64, i1} %t256, 0
  %t258 = extractvalue {i64, i1} %t256, 1
  br i1 %t258, label %L326, label %L327, !prof !0
L326:
  br label %L287  ; arithmetic overflow
L327:
  %t261 = sext i32 0 to i64
  %t262 = sext i32 2147483647 to i64
  %t263 = icmp sge i64 %t257, %t261
  %t264 = icmp sle i64 %t257, %t262
  %t265 = and i1 %t263, %t264
  br i1 %t265, label %L329, label %L328, !prof !1
L328:
  br label %L287  ; bound check
L329:
  %t266 = trunc i64 %t257 to i32
  store i32 %t266, ptr %start_s12969
  ; [sparrow-json-writers.adb:241:13]
  ; CONST Rest : {ptr, ptr}
  ; apply Image (symbol)
  %t267 = load {ptr, ptr}, ptr %image_s12963
  %a.data.268 = extractvalue {ptr, ptr} %t267, 0
  %a.bounds.269 = extractvalue {ptr, ptr} %t267, 1
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.269, i32 0
  %a1.first.271 = load i32, ptr %a1.first.addr.270
  %a1.last.addr.272 = getelementptr inbounds i32, ptr %a.bounds.269, i32 1
  %a1.last.273 = load i32, ptr %a1.last.addr.272
  %t274 = load i32, ptr %start_s12969, !range !11
  %t275 = add i32 0, 2
  %t277 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t274, i32 %t275)
  %t278 = extractvalue {i32, i1} %t277, 0
  %t279 = extractvalue {i32, i1} %t277, 1
  br i1 %t279, label %L330, label %L331, !prof !0
L330:
  br label %L287  ; arithmetic overflow
L331:
  %t280 = load i32, ptr %stop_s12966, !range !11
  %t281 = icmp slt i32 %t278, %a1.first.271
  %t282 = icmp sgt i32 %t278, %a1.last.273
  %t283 = or i1 %t281, %t282
  %t284 = icmp slt i32 %t280, %a1.first.271
  %t285 = or i1 %t283, %t284
  %t286 = icmp sgt i32 %t280, %a1.last.273
  %t287 = or i1 %t285, %t286
  %t288 = icmp sle i32 %t278, %t280
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L332, label %L333, !prof !0
L332:
  br label %L287  ; slice bound outside array
L333:
  %t290 = sub i32 %t278, %a1.first.271
  %slice.data.291 = getelementptr inbounds [1 x i8], ptr %a.data.268, i32 %t290  ; &A (slice'FIRST)
  %a1.first.addr.293 = getelementptr inbounds i32, ptr %a.bounds.slot.292, i32 0
  store i32 %t278, ptr %a1.first.addr.293
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.slot.292, i32 1
  store i32 %t280, ptr %a1.last.addr.294
  %fat.data.295 = insertvalue {ptr, ptr} undef, ptr %slice.data.291, 0
  %fat.296 = insertvalue {ptr, ptr} %fat.data.295, ptr %a.bounds.slot.292, 1
  %a.data.297 = extractvalue {ptr, ptr} %fat.296, 0
  %a.bounds.298 = extractvalue {ptr, ptr} %fat.296, 1
  %a1.first.addr.299 = getelementptr inbounds i32, ptr %a.bounds.298, i32 0
  %a1.first.300 = load i32, ptr %a1.first.addr.299
  %a1.last.addr.301 = getelementptr inbounds i32, ptr %a.bounds.298, i32 1
  %a1.last.302 = load i32, ptr %a1.last.addr.301
  %t303 = sext i32 %a1.first.300 to i64
  %t304 = sext i32 %a1.last.302 to i64
  %t305 = sub i64 %t304, %t303
  %t306 = add i64 %t305, 1
  %t307 = icmp sgt i64 %t303, %t304
  %t308 = select i1 %t307, i64 0, i64 %t306
  %stack.now.309 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.310 = ptrtoint ptr %stack.now.309 to i64
  %frame.reaches.311 = sub i64 %stack.now.addr.310, %t308  ; where this frame reaches
  %stack.floor.312 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.313 = icmp ugt i64 %frame.reaches.311, %stack.floor.312
  br i1 %stack.fits.313, label %L335, label %L334, !prof !1  ; stack extent probe
L334:
  call void @__ada_stack_check(i64 %t308)  ; storage exhaustion check
  br label %L335
L335:
  %t314 = alloca i8, i64 %t308, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t314)
  call void @llvm.memcpy.p0.p0.i64(ptr %t314, ptr %a.data.297, i64 %t308, i1 false)
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.slot.315, i32 0
  store i32 %a1.first.300, ptr %a1.first.addr.316
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.slot.315, i32 1
  store i32 %a1.last.302, ptr %a1.last.addr.317
  %fat.data.318 = insertvalue {ptr, ptr} undef, ptr %t314, 0
  %fat.319 = insertvalue {ptr, ptr} %fat.data.318, ptr %a.bounds.slot.315, 1
  store {ptr, ptr} %fat.319, ptr %rest_s12970
  ; [sparrow-json-writers.adb:242:13]
  ; CONST Figures : {ptr, ptr}
  ; apply Image (symbol)
  %t320 = load {ptr, ptr}, ptr %image_s12963
  %a.data.321 = extractvalue {ptr, ptr} %t320, 0
  %a.bounds.322 = extractvalue {ptr, ptr} %t320, 1
  %a1.first.addr.323 = getelementptr inbounds i32, ptr %a.bounds.322, i32 0
  %a1.first.324 = load i32, ptr %a1.first.addr.323
  %a1.last.addr.325 = getelementptr inbounds i32, ptr %a.bounds.322, i32 1
  %a1.last.326 = load i32, ptr %a1.last.addr.325
  %t327 = load i32, ptr %start_s12969, !range !11
  %a.last.328 = sext i32 %t327 to i64
  %t329 = sext i32 %a1.first.324 to i64
  %t330 = sext i32 %a1.last.326 to i64
  %index.offset.331 = sub i64 %a.last.328, %t329  ; index - first
  %t332 = sub i64 %t330, %t329
  %t333 = add i64 %t332, 1
  %t334 = icmp slt i64 %t333, 1
  %index.room.335 = select i1 %t334, i64 0, i64 %t333  ; the elements
  %index.outside.336 = icmp uge i64 %index.offset.331, %index.room.335
  br i1 %index.outside.336, label %L336, label %L337, !prof !0
L336:
  br label %L287  ; index check failed
L337:
  %t337 = sext i32 %t327 to i64
  %t338 = sext i32 %a1.first.324 to i64
  %elt.offset.339 = sub nsw i64 %t337, %t338  ; index - A'FIRST
  %a.elt.addr.340 = getelementptr inbounds i8, ptr %a.data.321, i64 %elt.offset.339  ; &A (I)
  %a.elt.341 = load i8, ptr %a.elt.addr.340  ; A (I)
  %t342 = load {ptr, ptr}, ptr %rest_s12970
  store i8 %a.elt.341, ptr %t343
  %fat.data.344 = insertvalue {ptr, ptr} undef, ptr %t343, 0
  %fat.345 = insertvalue {ptr, ptr} %fat.data.344, ptr @.bnd13, 1
  %a.bounds.346 = extractvalue {ptr, ptr} %fat.345, 1
  %a1.first.addr.347 = getelementptr inbounds i32, ptr %a.bounds.346, i32 0
  %a1.first.348 = load i32, ptr %a1.first.addr.347
  %a1.last.addr.349 = getelementptr inbounds i32, ptr %a.bounds.346, i32 1
  %a1.last.350 = load i32, ptr %a1.last.addr.349
  %a.data.351 = extractvalue {ptr, ptr} %fat.345, 0
  %a.bounds.352 = extractvalue {ptr, ptr} %t342, 1
  %a1.first.addr.353 = getelementptr inbounds i32, ptr %a.bounds.352, i32 0
  %a1.first.354 = load i32, ptr %a1.first.addr.353
  %a1.last.addr.355 = getelementptr inbounds i32, ptr %a.bounds.352, i32 1
  %a1.last.356 = load i32, ptr %a1.last.addr.355
  %a.data.357 = extractvalue {ptr, ptr} %t342, 0
  %t358 = sext i32 %a1.first.348 to i64
  %t359 = sext i32 %a1.last.350 to i64
  %t360 = sub i64 %t359, %t358
  %t361 = add i64 %t360, 1
  %t362 = icmp sgt i64 %t358, %t359
  %t363 = select i1 %t362, i64 0, i64 %t361
  %t364 = sext i32 %a1.first.354 to i64
  %t365 = sext i32 %a1.last.356 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %t370 = add i64 %t363, %t369
  %t372 = sext i32 1 to i64
  %t373 = add i64 %t372, %t370
  %t374 = sub i64 %t373, 1  ; low + total_len - 1
  %t375 = icmp ne i64 %t370, 0
  %t377 = sext i32 2147483647 to i64
  %t378 = icmp sgt i64 %t374, %t377
  %t379 = and i1 %t378, %t375  ; upper-bound check (non-null result)
  br i1 %t379, label %L338, label %L339, !prof !0
L338:
  br label %L287  ; catenation result upper bound exceeds index subtype
L339:
  %a.block.bytes = add i64 %t370, 8  ; bounds and elements together
  %stack.now.381 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.382 = ptrtoint ptr %stack.now.381 to i64
  %frame.reaches.383 = sub i64 %stack.now.addr.382, %a.block.bytes  ; where this frame reaches
  %stack.floor.384 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.385 = icmp ugt i64 %frame.reaches.383, %stack.floor.384
  br i1 %stack.fits.385, label %L341, label %L340, !prof !1  ; stack extent probe
L340:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L341
L341:
  %t386 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t386)
  %a.data.387 = getelementptr i8, ptr %t386, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.387, ptr %a.data.351, i64 %t363, i1 false)
  %t388 = getelementptr i8, ptr %a.data.387, i64 %t363
  call void @llvm.memcpy.p0.p0.i64(ptr %t388, ptr %a.data.357, i64 %t369, i1 false)
  %t389 = trunc i64 %t374 to i32
  %a1.first.addr.390 = getelementptr inbounds i32, ptr %t386, i32 0
  store i32 1, ptr %a1.first.addr.390
  %a1.last.addr.391 = getelementptr inbounds i32, ptr %t386, i32 1
  store i32 %t389, ptr %a1.last.addr.391
  %fat.data.392 = insertvalue {ptr, ptr} undef, ptr %a.data.387, 0
  %fat.393 = insertvalue {ptr, ptr} %fat.data.392, ptr %t386, 1
  store {ptr, ptr} %fat.393, ptr %figures_s12971  ; the object IS the result
  ; [sparrow-json-writers.adb:244:13]
  ; IF statement
  ; -- evaluate condition
  %t394 = load i32, ptr %exponent_s12967
  %t395 = add i32 0, 0
  %t396 = add i32 0, 20
  %t397 = icmp sge i32 %t394, %t395
  %t398 = icmp sle i32 %t394, %t396
  %t399 = and i1 %t397, %t398
  %t400 = zext i1 %t399 to i8
  %t401 = icmp ne i8 %t400, 0
  br i1 %t401, label %L343, label %L344  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L343:
  ; [sparrow-json-writers.adb:245:16]
  ; IF statement
  ; -- evaluate condition
  %t403 = load {ptr, ptr}, ptr %rest_s12970
  %a.bounds.404 = extractvalue {ptr, ptr} %t403, 1
  %a1.first.addr.405 = getelementptr inbounds i32, ptr %a.bounds.404, i32 0
  %a1.first.406 = load i32, ptr %a1.first.addr.405
  %a1.last.addr.407 = getelementptr inbounds i32, ptr %a.bounds.404, i32 1
  %a1.last.408 = load i32, ptr %a1.last.addr.407
  %t409 = sext i32 %a1.first.406 to i64
  %t410 = sext i32 %a1.last.408 to i64
  %t411 = sub i64 %t410, %t409
  %t412 = add i64 %t411, 1
  %t413 = icmp sgt i64 %t409, %t410
  %t414 = select i1 %t413, i64 0, i64 %t412
  %t415 = load i32, ptr %exponent_s12967
  %t417 = sext i32 %t415 to i64
  %t416 = icmp sle i64 %t414, %t417
  %t418 = zext i1 %t416 to i8
  %t419 = icmp ne i8 %t418, 0
  br i1 %t419, label %L346, label %L347  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L346:
  ; [sparrow-json-writers.adb:246:19]
  ; RETURN from As_Json
  %t420 = load {ptr, ptr}, ptr %sign_s12968
  %t421 = load {ptr, ptr}, ptr %figures_s12971
  %t423 = load i32, ptr %exponent_s12967
  %t425 = load {ptr, ptr}, ptr %rest_s12970
  %a.bounds.426 = extractvalue {ptr, ptr} %t425, 1
  %a1.first.addr.427 = getelementptr inbounds i32, ptr %a.bounds.426, i32 0
  %a1.first.428 = load i32, ptr %a1.first.addr.427
  %a1.last.addr.429 = getelementptr inbounds i32, ptr %a.bounds.426, i32 1
  %a1.last.430 = load i32, ptr %a1.last.addr.429
  %t431 = sext i32 %a1.first.428 to i64
  %t432 = sext i32 %a1.last.430 to i64
  %t433 = sub i64 %t432, %t431
  %t434 = add i64 %t433, 1
  %t435 = icmp sgt i64 %t431, %t432
  %t436 = select i1 %t435, i64 0, i64 %t434
  %t438 = sext i32 %t423 to i64
  %t439 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t438, i64 %t436)
  %t440 = extractvalue {i64, i1} %t439, 0
  %t441 = extractvalue {i64, i1} %t439, 1
  br i1 %t441, label %L348, label %L349, !prof !0
L348:
  br label %L287  ; arithmetic overflow
L349:
  %t442 = trunc i64 %t440 to i32
  %t443 = sext i32 1 to i64
  %t444 = sext i32 %t442 to i64
  %t445 = sub i64 %t444, %t443
  %t446 = add i64 %t445, 1
  %t447 = icmp sgt i64 %t443, %t444
  %t448 = select i1 %t447, i64 0, i64 %t446
  %t449 = mul i64 %t448, 1
  %t450 = icmp slt i64 %t449, 0
  %t451 = select i1 %t450, i64 0, i64 %t449
  %t452 = icmp ugt i64 %t451, 2147483647
  br i1 %t452, label %L350, label %L351, !prof !0
L350:
  br label %L352
L352:
  %t453 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t453)  ; aggregate size exceeds INTEGER range
  unreachable
L351:
  %stack.now.454 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.455 = ptrtoint ptr %stack.now.454 to i64
  %frame.reaches.456 = sub i64 %stack.now.addr.455, %t451  ; where this frame reaches
  %stack.floor.457 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.458 = icmp ugt i64 %frame.reaches.456, %stack.floor.457
  br i1 %stack.fits.458, label %L354, label %L353, !prof !1  ; stack extent probe
L353:
  call void @__ada_stack_check(i64 %t451)  ; storage exhaustion check
  br label %L354
L354:
  %t459 = alloca i8, i64 %t451, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t459)
  %t461 = icmp sgt i32 1, %t442
  br i1 %t461, label %L355, label %L356
L356:
  %t462 = icmp slt i32 1, 1
  br i1 %t462, label %L359, label %L357, !prof !0
L357:
  %t463 = icmp sgt i32 1, 2147483647
  br i1 %t463, label %L359, label %L358, !prof !0
L359:
  br label %L287  ; aggregate index subtype check
L358:
  %t464 = icmp slt i32 %t442, 1
  br i1 %t464, label %L362, label %L360, !prof !0
L360:
  %t465 = icmp sgt i32 %t442, 2147483647
  br i1 %t465, label %L362, label %L361, !prof !0
L362:
  br label %L287  ; aggregate index subtype check
L361:
  br label %L355
L355:
  %t468 = icmp sgt i32 1, %t442
  br i1 %t468, label %L366, label %L363, !prof !5  ; -> loop.exit / loop.init
L363:
  store i32 1, ptr %t467
  %iteration.mark.469 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L364
L364:
  %t470 = load i32, ptr %t467
  %t471 = sub i32 %t470, 1
  %t472 = add i8 0, 48
  %t475 = zext i8 %t472 to i32
  %t476 = icmp sge i32 %t475, 0
  %t477 = icmp sle i32 %t475, 255
  %t478 = and i1 %t476, %t477
  br i1 %t478, label %L368, label %L367, !prof !1
L367:
  br label %L287  ; bound check
L368:
  %t479 = getelementptr i8, ptr %t459, i32 %t471
  store i8 %t472, ptr %t479
  br label %L365
L365:
  %t480 = icmp eq i32 %t470, %t442
  br i1 %t480, label %L366, label %L369  ; -> loop.exit / loop.inc
L369:
  %t481 = add nsw i32 %t470, 1
  store i32 %t481, ptr %t467
  br label %L364
L366:
  %a1.first.addr.483 = getelementptr inbounds i32, ptr %a.bounds.slot.482, i32 0
  store i32 1, ptr %a1.first.addr.483
  %a1.last.addr.484 = getelementptr inbounds i32, ptr %a.bounds.slot.482, i32 1
  store i32 %t442, ptr %a1.last.addr.484
  %fat.data.485 = insertvalue {ptr, ptr} undef, ptr %t459, 0
  %fat.486 = insertvalue {ptr, ptr} %fat.data.485, ptr %a.bounds.slot.482, 1
  %a.bounds.487 = extractvalue {ptr, ptr} %t420, 1
  %a1.first.addr.488 = getelementptr inbounds i32, ptr %a.bounds.487, i32 0
  %a1.first.489 = load i32, ptr %a1.first.addr.488
  %a1.last.addr.490 = getelementptr inbounds i32, ptr %a.bounds.487, i32 1
  %a1.last.491 = load i32, ptr %a1.last.addr.490
  %a.data.492 = extractvalue {ptr, ptr} %t420, 0
  %a.bounds.493 = extractvalue {ptr, ptr} %t421, 1
  %a1.first.addr.494 = getelementptr inbounds i32, ptr %a.bounds.493, i32 0
  %a1.first.495 = load i32, ptr %a1.first.addr.494
  %a1.last.addr.496 = getelementptr inbounds i32, ptr %a.bounds.493, i32 1
  %a1.last.497 = load i32, ptr %a1.last.addr.496
  %a.data.498 = extractvalue {ptr, ptr} %t421, 0
  %a.bounds.499 = extractvalue {ptr, ptr} %fat.486, 1
  %a1.first.addr.500 = getelementptr inbounds i32, ptr %a.bounds.499, i32 0
  %a1.first.501 = load i32, ptr %a1.first.addr.500
  %a1.last.addr.502 = getelementptr inbounds i32, ptr %a.bounds.499, i32 1
  %a1.last.503 = load i32, ptr %a1.last.addr.502
  %a.data.504 = extractvalue {ptr, ptr} %fat.486, 0
  %t505 = sext i32 %a1.first.489 to i64
  %t506 = sext i32 %a1.last.491 to i64
  %t507 = sub i64 %t506, %t505
  %t508 = add i64 %t507, 1
  %t509 = icmp sgt i64 %t505, %t506
  %t510 = select i1 %t509, i64 0, i64 %t508
  %t511 = sext i32 %a1.first.495 to i64
  %t512 = sext i32 %a1.last.497 to i64
  %t513 = sub i64 %t512, %t511
  %t514 = add i64 %t513, 1
  %t515 = icmp sgt i64 %t511, %t512
  %t516 = select i1 %t515, i64 0, i64 %t514
  %t517 = add i64 %t510, %t516
  %t518 = sext i32 %a1.first.501 to i64
  %t519 = sext i32 %a1.last.503 to i64
  %t520 = sub i64 %t519, %t518
  %t521 = add i64 %t520, 1
  %t522 = icmp sgt i64 %t518, %t519
  %t523 = select i1 %t522, i64 0, i64 %t521
  %t524 = add i64 %t517, %t523
  %t525 = icmp eq i64 %t510, 0
  %t526 = select i1 %t525, i32 %a1.first.495, i32 %a1.first.489  ; result low (null-left → right's low)
  %t527 = icmp eq i64 %t517, 0
  %t528 = select i1 %t527, i32 %a1.first.501, i32 %t526  ; result low (null-left → right's low)
  %t529 = sext i32 %t528 to i64
  %t530 = add i64 %t529, %t524
  %t531 = sub i64 %t530, 1  ; low + total_len - 1
  %t532 = sext i32 %a1.last.503 to i64
  %t533 = select i1 %t527, i64 %t532, i64 %t531  ; result high (null-left → right's high)
  %t534 = icmp ne i64 %t524, 0
  %t536 = sext i32 2147483647 to i64
  %t537 = icmp sgt i64 %t533, %t536
  %t538 = and i1 %t537, %t534  ; upper-bound check (non-null result)
  br i1 %t538, label %L370, label %L371, !prof !0
L370:
  br label %L287  ; catenation result upper bound exceeds index subtype
L371:
  %a.block.bytes.539 = add i64 %t524, 8  ; bounds and elements together
  %a.bounds.540 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.539)
  %a.data.541 = getelementptr i8, ptr %a.bounds.540, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.541, ptr %a.data.492, i64 %t510, i1 false)
  %t542 = getelementptr i8, ptr %a.data.541, i64 %t510
  call void @llvm.memcpy.p0.p0.i64(ptr %t542, ptr %a.data.498, i64 %t516, i1 false)
  %t543 = add i64 %t510, %t516  ; past operand 2
  %t544 = getelementptr i8, ptr %a.data.541, i64 %t543
  call void @llvm.memcpy.p0.p0.i64(ptr %t544, ptr %a.data.504, i64 %t523, i1 false)
  %t545 = trunc i64 %t533 to i32
  %a1.first.addr.546 = getelementptr inbounds i32, ptr %a.bounds.540, i32 0
  store i32 %t528, ptr %a1.first.addr.546
  %a1.last.addr.547 = getelementptr inbounds i32, ptr %a.bounds.540, i32 1
  store i32 %t545, ptr %a1.last.addr.547
  %fat.data.548 = insertvalue {ptr, ptr} undef, ptr %a.data.541, 0
  %fat.549 = insertvalue {ptr, ptr} %fat.data.548, ptr %a.bounds.540, 1
  ret {ptr, ptr} %fat.549
L347:
  ; -- ELSE branch
  ; [sparrow-json-writers.adb:248:19]
  ; RETURN from As_Json
  %t550 = load {ptr, ptr}, ptr %sign_s12968
  ; apply Figures (symbol)
  %t551 = load {ptr, ptr}, ptr %figures_s12971
  %a.data.552 = extractvalue {ptr, ptr} %t551, 0
  %a.bounds.553 = extractvalue {ptr, ptr} %t551, 1
  %a1.first.addr.554 = getelementptr inbounds i32, ptr %a.bounds.553, i32 0
  %a1.first.555 = load i32, ptr %a1.first.addr.554
  %a1.last.addr.556 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  %a1.last.557 = load i32, ptr %a1.last.addr.556
  %t559 = load {ptr, ptr}, ptr %figures_s12971
  %a.bounds.560 = extractvalue {ptr, ptr} %t559, 1
  %a1.first.addr.561 = getelementptr inbounds i32, ptr %a.bounds.560, i32 0
  %a1.first.562 = load i32, ptr %a1.first.addr.561
  %t564 = load {ptr, ptr}, ptr %figures_s12971
  %a.bounds.565 = extractvalue {ptr, ptr} %t564, 1
  %a1.first.addr.566 = getelementptr inbounds i32, ptr %a.bounds.565, i32 0
  %a1.first.567 = load i32, ptr %a1.first.addr.566
  %t568 = load i32, ptr %exponent_s12967
  %t570 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.567, i32 %t568)
  %t571 = extractvalue {i32, i1} %t570, 0
  %t572 = extractvalue {i32, i1} %t570, 1
  br i1 %t572, label %L372, label %L373, !prof !0
L372:
  br label %L287  ; arithmetic overflow
L373:
  %t573 = icmp slt i32 %a1.first.562, %a1.first.555
  %t574 = icmp sgt i32 %a1.first.562, %a1.last.557
  %t575 = or i1 %t573, %t574
  %t576 = icmp slt i32 %t571, %a1.first.555
  %t577 = or i1 %t575, %t576
  %t578 = icmp sgt i32 %t571, %a1.last.557
  %t579 = or i1 %t577, %t578
  %t580 = icmp sle i32 %a1.first.562, %t571
  %t581 = and i1 %t579, %t580
  br i1 %t581, label %L374, label %L375, !prof !0
L374:
  br label %L287  ; slice bound outside array
L375:
  %t582 = sub i32 %a1.first.562, %a1.first.555
  %slice.data.583 = getelementptr inbounds [1 x i8], ptr %a.data.552, i32 %t582  ; &A (slice'FIRST)
  %a1.first.addr.585 = getelementptr inbounds i32, ptr %a.bounds.slot.584, i32 0
  store i32 %a1.first.562, ptr %a1.first.addr.585
  %a1.last.addr.586 = getelementptr inbounds i32, ptr %a.bounds.slot.584, i32 1
  store i32 %t571, ptr %a1.last.addr.586
  %fat.data.587 = insertvalue {ptr, ptr} undef, ptr %slice.data.583, 0
  %fat.588 = insertvalue {ptr, ptr} %fat.data.587, ptr %a.bounds.slot.584, 1
  %t589 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.590 = insertvalue {ptr, ptr} undef, ptr %t589, 0
  %fat.591 = insertvalue {ptr, ptr} %fat.data.590, ptr @.bnd14, 1
  ; apply Figures (symbol)
  %t592 = load {ptr, ptr}, ptr %figures_s12971
  %a.data.593 = extractvalue {ptr, ptr} %t592, 0
  %a.bounds.594 = extractvalue {ptr, ptr} %t592, 1
  %a1.first.addr.595 = getelementptr inbounds i32, ptr %a.bounds.594, i32 0
  %a1.first.596 = load i32, ptr %a1.first.addr.595
  %a1.last.addr.597 = getelementptr inbounds i32, ptr %a.bounds.594, i32 1
  %a1.last.598 = load i32, ptr %a1.last.addr.597
  %t600 = load {ptr, ptr}, ptr %figures_s12971
  %a.bounds.601 = extractvalue {ptr, ptr} %t600, 1
  %a1.first.addr.602 = getelementptr inbounds i32, ptr %a.bounds.601, i32 0
  %a1.first.603 = load i32, ptr %a1.first.addr.602
  %t604 = load i32, ptr %exponent_s12967
  %t606 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.603, i32 %t604)
  %t607 = extractvalue {i32, i1} %t606, 0
  %t608 = extractvalue {i32, i1} %t606, 1
  br i1 %t608, label %L376, label %L377, !prof !0
L376:
  br label %L287  ; arithmetic overflow
L377:
  %t609 = add i32 0, 1
  %t611 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t607, i32 %t609)
  %t612 = extractvalue {i32, i1} %t611, 0
  %t613 = extractvalue {i32, i1} %t611, 1
  br i1 %t613, label %L378, label %L379, !prof !0
L378:
  br label %L287  ; arithmetic overflow
L379:
  %t615 = load {ptr, ptr}, ptr %figures_s12971
  %a.bounds.616 = extractvalue {ptr, ptr} %t615, 1
  %a1.last.addr.617 = getelementptr inbounds i32, ptr %a.bounds.616, i32 1
  %a1.last.618 = load i32, ptr %a1.last.addr.617
  %t619 = icmp slt i32 %t612, %a1.first.596
  %t620 = icmp sgt i32 %t612, %a1.last.598
  %t621 = or i1 %t619, %t620
  %t622 = icmp slt i32 %a1.last.618, %a1.first.596
  %t623 = or i1 %t621, %t622
  %t624 = icmp sgt i32 %a1.last.618, %a1.last.598
  %t625 = or i1 %t623, %t624
  %t626 = icmp sle i32 %t612, %a1.last.618
  %t627 = and i1 %t625, %t626
  br i1 %t627, label %L380, label %L381, !prof !0
L380:
  br label %L287  ; slice bound outside array
L381:
  %t628 = sub i32 %t612, %a1.first.596
  %slice.data.629 = getelementptr inbounds [1 x i8], ptr %a.data.593, i32 %t628  ; &A (slice'FIRST)
  %a1.first.addr.631 = getelementptr inbounds i32, ptr %a.bounds.slot.630, i32 0
  store i32 %t612, ptr %a1.first.addr.631
  %a1.last.addr.632 = getelementptr inbounds i32, ptr %a.bounds.slot.630, i32 1
  store i32 %a1.last.618, ptr %a1.last.addr.632
  %fat.data.633 = insertvalue {ptr, ptr} undef, ptr %slice.data.629, 0
  %fat.634 = insertvalue {ptr, ptr} %fat.data.633, ptr %a.bounds.slot.630, 1
  %a.bounds.635 = extractvalue {ptr, ptr} %t550, 1
  %a1.first.addr.636 = getelementptr inbounds i32, ptr %a.bounds.635, i32 0
  %a1.first.637 = load i32, ptr %a1.first.addr.636
  %a1.last.addr.638 = getelementptr inbounds i32, ptr %a.bounds.635, i32 1
  %a1.last.639 = load i32, ptr %a1.last.addr.638
  %a.data.640 = extractvalue {ptr, ptr} %t550, 0
  %a.bounds.641 = extractvalue {ptr, ptr} %fat.588, 1
  %a1.first.addr.642 = getelementptr inbounds i32, ptr %a.bounds.641, i32 0
  %a1.first.643 = load i32, ptr %a1.first.addr.642
  %a1.last.addr.644 = getelementptr inbounds i32, ptr %a.bounds.641, i32 1
  %a1.last.645 = load i32, ptr %a1.last.addr.644
  %a.data.646 = extractvalue {ptr, ptr} %fat.588, 0
  %a.bounds.647 = extractvalue {ptr, ptr} %fat.591, 1
  %a1.first.addr.648 = getelementptr inbounds i32, ptr %a.bounds.647, i32 0
  %a1.first.649 = load i32, ptr %a1.first.addr.648
  %a1.last.addr.650 = getelementptr inbounds i32, ptr %a.bounds.647, i32 1
  %a1.last.651 = load i32, ptr %a1.last.addr.650
  %a.data.652 = extractvalue {ptr, ptr} %fat.591, 0
  %a.bounds.653 = extractvalue {ptr, ptr} %fat.634, 1
  %a1.first.addr.654 = getelementptr inbounds i32, ptr %a.bounds.653, i32 0
  %a1.first.655 = load i32, ptr %a1.first.addr.654
  %a1.last.addr.656 = getelementptr inbounds i32, ptr %a.bounds.653, i32 1
  %a1.last.657 = load i32, ptr %a1.last.addr.656
  %a.data.658 = extractvalue {ptr, ptr} %fat.634, 0
  %t659 = sext i32 %a1.first.637 to i64
  %t660 = sext i32 %a1.last.639 to i64
  %t661 = sub i64 %t660, %t659
  %t662 = add i64 %t661, 1
  %t663 = icmp sgt i64 %t659, %t660
  %t664 = select i1 %t663, i64 0, i64 %t662
  %t665 = sext i32 %a1.first.643 to i64
  %t666 = sext i32 %a1.last.645 to i64
  %t667 = sub i64 %t666, %t665
  %t668 = add i64 %t667, 1
  %t669 = icmp sgt i64 %t665, %t666
  %t670 = select i1 %t669, i64 0, i64 %t668
  %t671 = add i64 %t664, %t670
  %t672 = sext i32 %a1.first.649 to i64
  %t673 = sext i32 %a1.last.651 to i64
  %t674 = sub i64 %t673, %t672
  %t675 = add i64 %t674, 1
  %t676 = icmp sgt i64 %t672, %t673
  %t677 = select i1 %t676, i64 0, i64 %t675
  %t678 = add i64 %t671, %t677
  %t679 = sext i32 %a1.first.655 to i64
  %t680 = sext i32 %a1.last.657 to i64
  %t681 = sub i64 %t680, %t679
  %t682 = add i64 %t681, 1
  %t683 = icmp sgt i64 %t679, %t680
  %t684 = select i1 %t683, i64 0, i64 %t682
  %t685 = add i64 %t678, %t684
  %t686 = icmp eq i64 %t664, 0
  %t687 = select i1 %t686, i32 %a1.first.643, i32 %a1.first.637  ; result low (null-left → right's low)
  %t688 = icmp eq i64 %t671, 0
  %t689 = select i1 %t688, i32 %a1.first.649, i32 %t687  ; result low (null-left → right's low)
  %t690 = icmp eq i64 %t678, 0
  %t691 = select i1 %t690, i32 %a1.first.655, i32 %t689  ; result low (null-left → right's low)
  %t692 = sext i32 %t691 to i64
  %t693 = add i64 %t692, %t685
  %t694 = sub i64 %t693, 1  ; low + total_len - 1
  %t695 = sext i32 %a1.last.657 to i64
  %t696 = select i1 %t690, i64 %t695, i64 %t694  ; result high (null-left → right's high)
  %t697 = icmp ne i64 %t685, 0
  %t699 = sext i32 2147483647 to i64
  %t700 = icmp sgt i64 %t696, %t699
  %t701 = and i1 %t700, %t697  ; upper-bound check (non-null result)
  br i1 %t701, label %L382, label %L383, !prof !0
L382:
  br label %L287  ; catenation result upper bound exceeds index subtype
L383:
  %a.block.bytes.702 = add i64 %t685, 8  ; bounds and elements together
  %a.bounds.703 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.702)
  %a.data.704 = getelementptr i8, ptr %a.bounds.703, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.704, ptr %a.data.640, i64 %t664, i1 false)
  %t705 = getelementptr i8, ptr %a.data.704, i64 %t664
  call void @llvm.memcpy.p0.p0.i64(ptr %t705, ptr %a.data.646, i64 %t670, i1 false)
  %t706 = add i64 %t664, %t670  ; past operand 2
  %t707 = getelementptr i8, ptr %a.data.704, i64 %t706
  call void @llvm.memcpy.p0.p0.i64(ptr %t707, ptr %a.data.652, i64 %t677, i1 false)
  %t708 = add i64 %t706, %t677  ; past operand 3
  %t709 = getelementptr i8, ptr %a.data.704, i64 %t708
  call void @llvm.memcpy.p0.p0.i64(ptr %t709, ptr %a.data.658, i64 %t684, i1 false)
  %t710 = trunc i64 %t696 to i32
  %a1.first.addr.711 = getelementptr inbounds i32, ptr %a.bounds.703, i32 0
  store i32 %t691, ptr %a1.first.addr.711
  %a1.last.addr.712 = getelementptr inbounds i32, ptr %a.bounds.703, i32 1
  store i32 %t710, ptr %a1.last.addr.712
  %fat.data.713 = insertvalue {ptr, ptr} undef, ptr %a.data.704, 0
  %fat.714 = insertvalue {ptr, ptr} %fat.data.713, ptr %a.bounds.703, 1
  ret {ptr, ptr} %fat.714
  ; -- END IF
L345:
  br label %L342

  ; -- ELSIF #1
  ; [sparrow-json-writers.adb:251:13]
L344:
  %t715 = load i32, ptr %exponent_s12967
  %t716 = add i32 0, 6
  %t719 = sub nsw i32 0, %t716  ; wrapping here is erroneous or impossible
  %t720 = add i32 0, 1
  %t723 = sub nsw i32 0, %t720  ; wrapping here is erroneous or impossible
  %t724 = icmp sge i32 %t715, %t719
  %t725 = icmp sle i32 %t715, %t723
  %t726 = and i1 %t724, %t725
  %t727 = zext i1 %t726 to i8
  %t728 = icmp ne i8 %t727, 0
  br i1 %t728, label %L384, label %L385  ; ELSIF cond
L384:
  ; [sparrow-json-writers.adb:252:16]
  ; RETURN from As_Json
  %t729 = load {ptr, ptr}, ptr %sign_s12968
  %t730 = getelementptr [2 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.731 = insertvalue {ptr, ptr} undef, ptr %t730, 0
  %fat.732 = insertvalue {ptr, ptr} %fat.data.731, ptr @.bnd15, 1
  %t734 = load i32, ptr %exponent_s12967
  %t737 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 0, i32 %t734)
  %t738 = extractvalue {i32, i1} %t737, 0
  %t739 = extractvalue {i32, i1} %t737, 1
  br i1 %t739, label %L386, label %L387, !prof !0
L386:
  br label %L287  ; arithmetic overflow
L387:
  %t740 = add i32 0, 1
  %t742 = sub nsw i32 %t738, %t740  ; wrapping here is erroneous or impossible
  %t743 = sext i32 1 to i64
  %t744 = sext i32 %t742 to i64
  %t745 = sub i64 %t744, %t743
  %t746 = add i64 %t745, 1
  %t747 = icmp sgt i64 %t743, %t744
  %t748 = select i1 %t747, i64 0, i64 %t746
  %t749 = mul i64 %t748, 1
  %t750 = icmp slt i64 %t749, 0
  %t751 = select i1 %t750, i64 0, i64 %t749
  %t752 = icmp ugt i64 %t751, 2147483647
  br i1 %t752, label %L388, label %L389, !prof !0
L388:
  br label %L352  ; aggregate size exceeds INTEGER range
L389:
  %stack.now.753 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.754 = ptrtoint ptr %stack.now.753 to i64
  %frame.reaches.755 = sub i64 %stack.now.addr.754, %t751  ; where this frame reaches
  %stack.floor.756 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.757 = icmp ugt i64 %frame.reaches.755, %stack.floor.756
  br i1 %stack.fits.757, label %L391, label %L390, !prof !1  ; stack extent probe
L390:
  call void @__ada_stack_check(i64 %t751)  ; storage exhaustion check
  br label %L391
L391:
  %t758 = alloca i8, i64 %t751, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t758)
  %t760 = icmp sgt i32 1, %t742
  br i1 %t760, label %L392, label %L393
L393:
  %t761 = icmp slt i32 1, 1
  br i1 %t761, label %L396, label %L394, !prof !0
L394:
  %t762 = icmp sgt i32 1, 2147483647
  br i1 %t762, label %L396, label %L395, !prof !0
L396:
  br label %L287  ; aggregate index subtype check
L395:
  %t763 = icmp slt i32 %t742, 1
  br i1 %t763, label %L399, label %L397, !prof !0
L397:
  %t764 = icmp sgt i32 %t742, 2147483647
  br i1 %t764, label %L399, label %L398, !prof !0
L399:
  br label %L287  ; aggregate index subtype check
L398:
  br label %L392
L392:
  %t767 = icmp sgt i32 1, %t742
  br i1 %t767, label %L403, label %L400, !prof !5  ; -> loop.exit / loop.init
L400:
  store i32 1, ptr %t766
  %iteration.mark.768 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L401
L401:
  %t769 = load i32, ptr %t766
  %t770 = sub i32 %t769, 1
  %t771 = add i8 0, 48
  %t774 = zext i8 %t771 to i32
  %t775 = icmp sge i32 %t774, 0
  %t776 = icmp sle i32 %t774, 255
  %t777 = and i1 %t775, %t776
  br i1 %t777, label %L405, label %L404, !prof !1
L404:
  br label %L287  ; bound check
L405:
  %t778 = getelementptr i8, ptr %t758, i32 %t770
  store i8 %t771, ptr %t778
  br label %L402
L402:
  %t779 = icmp eq i32 %t769, %t742
  br i1 %t779, label %L403, label %L406  ; -> loop.exit / loop.inc
L406:
  %t780 = add nsw i32 %t769, 1
  store i32 %t780, ptr %t766
  br label %L401
L403:
  %a1.first.addr.782 = getelementptr inbounds i32, ptr %a.bounds.slot.781, i32 0
  store i32 1, ptr %a1.first.addr.782
  %a1.last.addr.783 = getelementptr inbounds i32, ptr %a.bounds.slot.781, i32 1
  store i32 %t742, ptr %a1.last.addr.783
  %fat.data.784 = insertvalue {ptr, ptr} undef, ptr %t758, 0
  %fat.785 = insertvalue {ptr, ptr} %fat.data.784, ptr %a.bounds.slot.781, 1
  %t786 = load {ptr, ptr}, ptr %figures_s12971
  %a.bounds.787 = extractvalue {ptr, ptr} %t729, 1
  %a1.first.addr.788 = getelementptr inbounds i32, ptr %a.bounds.787, i32 0
  %a1.first.789 = load i32, ptr %a1.first.addr.788
  %a1.last.addr.790 = getelementptr inbounds i32, ptr %a.bounds.787, i32 1
  %a1.last.791 = load i32, ptr %a1.last.addr.790
  %a.data.792 = extractvalue {ptr, ptr} %t729, 0
  %a.bounds.793 = extractvalue {ptr, ptr} %fat.732, 1
  %a1.first.addr.794 = getelementptr inbounds i32, ptr %a.bounds.793, i32 0
  %a1.first.795 = load i32, ptr %a1.first.addr.794
  %a1.last.addr.796 = getelementptr inbounds i32, ptr %a.bounds.793, i32 1
  %a1.last.797 = load i32, ptr %a1.last.addr.796
  %a.data.798 = extractvalue {ptr, ptr} %fat.732, 0
  %a.bounds.799 = extractvalue {ptr, ptr} %fat.785, 1
  %a1.first.addr.800 = getelementptr inbounds i32, ptr %a.bounds.799, i32 0
  %a1.first.801 = load i32, ptr %a1.first.addr.800
  %a1.last.addr.802 = getelementptr inbounds i32, ptr %a.bounds.799, i32 1
  %a1.last.803 = load i32, ptr %a1.last.addr.802
  %a.data.804 = extractvalue {ptr, ptr} %fat.785, 0
  %a.bounds.805 = extractvalue {ptr, ptr} %t786, 1
  %a1.first.addr.806 = getelementptr inbounds i32, ptr %a.bounds.805, i32 0
  %a1.first.807 = load i32, ptr %a1.first.addr.806
  %a1.last.addr.808 = getelementptr inbounds i32, ptr %a.bounds.805, i32 1
  %a1.last.809 = load i32, ptr %a1.last.addr.808
  %a.data.810 = extractvalue {ptr, ptr} %t786, 0
  %t811 = sext i32 %a1.first.789 to i64
  %t812 = sext i32 %a1.last.791 to i64
  %t813 = sub i64 %t812, %t811
  %t814 = add i64 %t813, 1
  %t815 = icmp sgt i64 %t811, %t812
  %t816 = select i1 %t815, i64 0, i64 %t814
  %t817 = sext i32 %a1.first.795 to i64
  %t818 = sext i32 %a1.last.797 to i64
  %t819 = sub i64 %t818, %t817
  %t820 = add i64 %t819, 1
  %t821 = icmp sgt i64 %t817, %t818
  %t822 = select i1 %t821, i64 0, i64 %t820
  %t823 = add i64 %t816, %t822
  %t824 = sext i32 %a1.first.801 to i64
  %t825 = sext i32 %a1.last.803 to i64
  %t826 = sub i64 %t825, %t824
  %t827 = add i64 %t826, 1
  %t828 = icmp sgt i64 %t824, %t825
  %t829 = select i1 %t828, i64 0, i64 %t827
  %t830 = add i64 %t823, %t829
  %t831 = sext i32 %a1.first.807 to i64
  %t832 = sext i32 %a1.last.809 to i64
  %t833 = sub i64 %t832, %t831
  %t834 = add i64 %t833, 1
  %t835 = icmp sgt i64 %t831, %t832
  %t836 = select i1 %t835, i64 0, i64 %t834
  %t837 = add i64 %t830, %t836
  %t838 = icmp eq i64 %t816, 0
  %t839 = select i1 %t838, i32 %a1.first.795, i32 %a1.first.789  ; result low (null-left → right's low)
  %t840 = icmp eq i64 %t823, 0
  %t841 = select i1 %t840, i32 %a1.first.801, i32 %t839  ; result low (null-left → right's low)
  %t842 = icmp eq i64 %t830, 0
  %t843 = select i1 %t842, i32 %a1.first.807, i32 %t841  ; result low (null-left → right's low)
  %t844 = sext i32 %t843 to i64
  %t845 = add i64 %t844, %t837
  %t846 = sub i64 %t845, 1  ; low + total_len - 1
  %t847 = sext i32 %a1.last.809 to i64
  %t848 = select i1 %t842, i64 %t847, i64 %t846  ; result high (null-left → right's high)
  %t849 = icmp ne i64 %t837, 0
  %t851 = sext i32 2147483647 to i64
  %t852 = icmp sgt i64 %t848, %t851
  %t853 = and i1 %t852, %t849  ; upper-bound check (non-null result)
  br i1 %t853, label %L407, label %L408, !prof !0
L407:
  br label %L287  ; catenation result upper bound exceeds index subtype
L408:
  %a.block.bytes.854 = add i64 %t837, 8  ; bounds and elements together
  %a.bounds.855 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.854)
  %a.data.856 = getelementptr i8, ptr %a.bounds.855, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.856, ptr %a.data.792, i64 %t816, i1 false)
  %t857 = getelementptr i8, ptr %a.data.856, i64 %t816
  call void @llvm.memcpy.p0.p0.i64(ptr %t857, ptr %a.data.798, i64 %t822, i1 false)
  %t858 = add i64 %t816, %t822  ; past operand 2
  %t859 = getelementptr i8, ptr %a.data.856, i64 %t858
  call void @llvm.memcpy.p0.p0.i64(ptr %t859, ptr %a.data.804, i64 %t829, i1 false)
  %t860 = add i64 %t858, %t829  ; past operand 3
  %t861 = getelementptr i8, ptr %a.data.856, i64 %t860
  call void @llvm.memcpy.p0.p0.i64(ptr %t861, ptr %a.data.810, i64 %t836, i1 false)
  %t862 = trunc i64 %t848 to i32
  %a1.first.addr.863 = getelementptr inbounds i32, ptr %a.bounds.855, i32 0
  store i32 %t843, ptr %a1.first.addr.863
  %a1.last.addr.864 = getelementptr inbounds i32, ptr %a.bounds.855, i32 1
  store i32 %t862, ptr %a1.last.addr.864
  %fat.data.865 = insertvalue {ptr, ptr} undef, ptr %a.data.856, 0
  %fat.866 = insertvalue {ptr, ptr} %fat.data.865, ptr %a.bounds.855, 1
  ret {ptr, ptr} %fat.866
L385:
  ; -- ELSE branch
  ; [sparrow-json-writers.adb:254:16]
  ; RETURN from As_Json
  %t867 = load {ptr, ptr}, ptr %sign_s12968
  ; apply Image (symbol)
  %t868 = load {ptr, ptr}, ptr %image_s12963
  %a.data.869 = extractvalue {ptr, ptr} %t868, 0
  %a.bounds.870 = extractvalue {ptr, ptr} %t868, 1
  %a1.first.addr.871 = getelementptr inbounds i32, ptr %a.bounds.870, i32 0
  %a1.first.872 = load i32, ptr %a1.first.addr.871
  %a1.last.addr.873 = getelementptr inbounds i32, ptr %a.bounds.870, i32 1
  %a1.last.874 = load i32, ptr %a1.last.addr.873
  %t875 = load i32, ptr %start_s12969, !range !11
  %a.last.876 = sext i32 %t875 to i64
  %t877 = sext i32 %a1.first.872 to i64
  %t878 = sext i32 %a1.last.874 to i64
  %index.offset.879 = sub i64 %a.last.876, %t877  ; index - first
  %t880 = sub i64 %t878, %t877
  %t881 = add i64 %t880, 1
  %t882 = icmp slt i64 %t881, 1
  %index.room.883 = select i1 %t882, i64 0, i64 %t881  ; the elements
  %index.outside.884 = icmp uge i64 %index.offset.879, %index.room.883
  br i1 %index.outside.884, label %L409, label %L410, !prof !0
L409:
  br label %L287  ; index check failed
L410:
  %t885 = sext i32 %t875 to i64
  %t886 = sext i32 %a1.first.872 to i64
  %elt.offset.887 = sub nsw i64 %t885, %t886  ; index - A'FIRST
  %a.elt.addr.888 = getelementptr inbounds i8, ptr %a.data.869, i64 %elt.offset.887  ; &A (I)
  %a.elt.889 = load i8, ptr %a.elt.addr.888  ; A (I)
  ; [sparrow-json-writers.adb:254:47]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t891 = load {ptr, ptr}, ptr %rest_s12970
  %a.bounds.892 = extractvalue {ptr, ptr} %t891, 1
  %a1.first.addr.893 = getelementptr inbounds i32, ptr %a.bounds.892, i32 0
  %a1.first.894 = load i32, ptr %a1.first.addr.893
  %a1.last.addr.895 = getelementptr inbounds i32, ptr %a.bounds.892, i32 1
  %a1.last.896 = load i32, ptr %a1.last.addr.895
  %t897 = sext i32 %a1.first.894 to i64
  %t898 = sext i32 %a1.last.896 to i64
  %t899 = sub i64 %t898, %t897
  %t900 = add i64 %t899, 1
  %t901 = icmp sgt i64 %t897, %t898
  %t902 = select i1 %t901, i64 0, i64 %t900
  %t903 = add i32 0, 0
  %t905 = sext i32 %t903 to i64
  %t904 = icmp sgt i64 %t902, %t905
  %t906 = zext i1 %t904 to i8
  %t907 = icmp ne i8 %t906, 0
  br i1 %t907, label %L412, label %L413  ; IF expression condition
L412:
  %t908 = getelementptr [1 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.909 = insertvalue {ptr, ptr} undef, ptr %t908, 0
  %fat.910 = insertvalue {ptr, ptr} %fat.data.909, ptr @.bnd16, 1
  %t911 = load {ptr, ptr}, ptr %rest_s12970
  %a.bounds.912 = extractvalue {ptr, ptr} %fat.910, 1
  %a1.first.addr.913 = getelementptr inbounds i32, ptr %a.bounds.912, i32 0
  %a1.first.914 = load i32, ptr %a1.first.addr.913
  %a1.last.addr.915 = getelementptr inbounds i32, ptr %a.bounds.912, i32 1
  %a1.last.916 = load i32, ptr %a1.last.addr.915
  %a.data.917 = extractvalue {ptr, ptr} %fat.910, 0
  %a.bounds.918 = extractvalue {ptr, ptr} %t911, 1
  %a1.first.addr.919 = getelementptr inbounds i32, ptr %a.bounds.918, i32 0
  %a1.first.920 = load i32, ptr %a1.first.addr.919
  %a1.last.addr.921 = getelementptr inbounds i32, ptr %a.bounds.918, i32 1
  %a1.last.922 = load i32, ptr %a1.last.addr.921
  %a.data.923 = extractvalue {ptr, ptr} %t911, 0
  %t924 = sext i32 %a1.first.914 to i64
  %t925 = sext i32 %a1.last.916 to i64
  %t926 = sub i64 %t925, %t924
  %t927 = add i64 %t926, 1
  %t928 = icmp sgt i64 %t924, %t925
  %t929 = select i1 %t928, i64 0, i64 %t927
  %t930 = sext i32 %a1.first.920 to i64
  %t931 = sext i32 %a1.last.922 to i64
  %t932 = sub i64 %t931, %t930
  %t933 = add i64 %t932, 1
  %t934 = icmp sgt i64 %t930, %t931
  %t935 = select i1 %t934, i64 0, i64 %t933
  %t936 = add i64 %t929, %t935
  %t937 = icmp eq i64 %t929, 0
  %t938 = select i1 %t937, i32 %a1.first.920, i32 %a1.first.914  ; result low (null-left → right's low)
  %t939 = sext i32 %t938 to i64
  %t940 = add i64 %t939, %t936
  %t941 = sub i64 %t940, 1  ; low + total_len - 1
  %t942 = sext i32 %a1.last.922 to i64
  %t943 = select i1 %t937, i64 %t942, i64 %t941  ; result high (null-left → right's high)
  %t944 = icmp ne i64 %t936, 0
  %t946 = sext i32 2147483647 to i64
  %t947 = icmp sgt i64 %t943, %t946
  %t948 = and i1 %t947, %t944  ; upper-bound check (non-null result)
  br i1 %t948, label %L414, label %L415, !prof !0
L414:
  br label %L287  ; catenation result upper bound exceeds index subtype
L415:
  %a.block.bytes.949 = add i64 %t936, 8  ; bounds and elements together
  %a.bounds.950 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.949)
  %a.data.951 = getelementptr i8, ptr %a.bounds.950, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.951, ptr %a.data.917, i64 %t929, i1 false)
  %t952 = getelementptr i8, ptr %a.data.951, i64 %t929
  call void @llvm.memcpy.p0.p0.i64(ptr %t952, ptr %a.data.923, i64 %t935, i1 false)
  %t953 = trunc i64 %t943 to i32
  %a1.first.addr.954 = getelementptr inbounds i32, ptr %a.bounds.950, i32 0
  store i32 %t938, ptr %a1.first.addr.954
  %a1.last.addr.955 = getelementptr inbounds i32, ptr %a.bounds.950, i32 1
  store i32 %t953, ptr %a1.last.addr.955
  %fat.data.956 = insertvalue {ptr, ptr} undef, ptr %a.data.951, 0
  %fat.957 = insertvalue {ptr, ptr} %fat.data.956, ptr %a.bounds.950, 1
  br label %L416
L416:
  br label %L411
L413:
  %t958 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.959 = insertvalue {ptr, ptr} undef, ptr %t958, 0
  %fat.960 = insertvalue {ptr, ptr} %fat.data.959, ptr @.bnd17, 1
  br label %L417
L417:
  br label %L411
L411:
  %t961 = phi {ptr, ptr} [ %fat.957, %L416 ], [ %fat.960, %L417 ]
  %t962 = getelementptr [1 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.963 = insertvalue {ptr, ptr} undef, ptr %t962, 0
  %fat.964 = insertvalue {ptr, ptr} %fat.data.963, ptr @.bnd18, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t965 = load i32, ptr %exponent_s12967
  ; bound check omitted: the operands confine the value to Long
  %t966 = sext i32 %t965 to i64
  %t967 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t966)
  %a.bounds.968 = extractvalue {ptr, ptr} %t867, 1
  %a1.first.addr.969 = getelementptr inbounds i32, ptr %a.bounds.968, i32 0
  %a1.first.970 = load i32, ptr %a1.first.addr.969
  %a1.last.addr.971 = getelementptr inbounds i32, ptr %a.bounds.968, i32 1
  %a1.last.972 = load i32, ptr %a1.last.addr.971
  %a.data.973 = extractvalue {ptr, ptr} %t867, 0
  store i8 %a.elt.889, ptr %t974
  %fat.data.975 = insertvalue {ptr, ptr} undef, ptr %t974, 0
  %fat.976 = insertvalue {ptr, ptr} %fat.data.975, ptr @.bnd19, 1
  %a.bounds.977 = extractvalue {ptr, ptr} %fat.976, 1
  %a1.first.addr.978 = getelementptr inbounds i32, ptr %a.bounds.977, i32 0
  %a1.first.979 = load i32, ptr %a1.first.addr.978
  %a1.last.addr.980 = getelementptr inbounds i32, ptr %a.bounds.977, i32 1
  %a1.last.981 = load i32, ptr %a1.last.addr.980
  %a.data.982 = extractvalue {ptr, ptr} %fat.976, 0
  %a.bounds.983 = extractvalue {ptr, ptr} %t961, 1
  %a1.first.addr.984 = getelementptr inbounds i32, ptr %a.bounds.983, i32 0
  %a1.first.985 = load i32, ptr %a1.first.addr.984
  %a1.last.addr.986 = getelementptr inbounds i32, ptr %a.bounds.983, i32 1
  %a1.last.987 = load i32, ptr %a1.last.addr.986
  %a.data.988 = extractvalue {ptr, ptr} %t961, 0
  %a.bounds.989 = extractvalue {ptr, ptr} %fat.964, 1
  %a1.first.addr.990 = getelementptr inbounds i32, ptr %a.bounds.989, i32 0
  %a1.first.991 = load i32, ptr %a1.first.addr.990
  %a1.last.addr.992 = getelementptr inbounds i32, ptr %a.bounds.989, i32 1
  %a1.last.993 = load i32, ptr %a1.last.addr.992
  %a.data.994 = extractvalue {ptr, ptr} %fat.964, 0
  %a.bounds.995 = extractvalue {ptr, ptr} %t967, 1
  %a1.first.addr.996 = getelementptr inbounds i32, ptr %a.bounds.995, i32 0
  %a1.first.997 = load i32, ptr %a1.first.addr.996
  %a1.last.addr.998 = getelementptr inbounds i32, ptr %a.bounds.995, i32 1
  %a1.last.999 = load i32, ptr %a1.last.addr.998
  %a.data.1000 = extractvalue {ptr, ptr} %t967, 0
  %t1001 = sext i32 %a1.first.970 to i64
  %t1002 = sext i32 %a1.last.972 to i64
  %t1003 = sub i64 %t1002, %t1001
  %t1004 = add i64 %t1003, 1
  %t1005 = icmp sgt i64 %t1001, %t1002
  %t1006 = select i1 %t1005, i64 0, i64 %t1004
  %t1007 = sext i32 %a1.first.979 to i64
  %t1008 = sext i32 %a1.last.981 to i64
  %t1009 = sub i64 %t1008, %t1007
  %t1010 = add i64 %t1009, 1
  %t1011 = icmp sgt i64 %t1007, %t1008
  %t1012 = select i1 %t1011, i64 0, i64 %t1010
  %t1013 = add i64 %t1006, %t1012
  %t1014 = sext i32 %a1.first.985 to i64
  %t1015 = sext i32 %a1.last.987 to i64
  %t1016 = sub i64 %t1015, %t1014
  %t1017 = add i64 %t1016, 1
  %t1018 = icmp sgt i64 %t1014, %t1015
  %t1019 = select i1 %t1018, i64 0, i64 %t1017
  %t1020 = add i64 %t1013, %t1019
  %t1021 = sext i32 %a1.first.991 to i64
  %t1022 = sext i32 %a1.last.993 to i64
  %t1023 = sub i64 %t1022, %t1021
  %t1024 = add i64 %t1023, 1
  %t1025 = icmp sgt i64 %t1021, %t1022
  %t1026 = select i1 %t1025, i64 0, i64 %t1024
  %t1027 = add i64 %t1020, %t1026
  %t1028 = sext i32 %a1.first.997 to i64
  %t1029 = sext i32 %a1.last.999 to i64
  %t1030 = sub i64 %t1029, %t1028
  %t1031 = add i64 %t1030, 1
  %t1032 = icmp sgt i64 %t1028, %t1029
  %t1033 = select i1 %t1032, i64 0, i64 %t1031
  %t1034 = add i64 %t1027, %t1033
  %t1035 = icmp eq i64 %t1006, 0
  %t1036 = select i1 %t1035, i32 %a1.first.979, i32 %a1.first.970  ; result low (null-left → right's low)
  %t1037 = icmp eq i64 %t1013, 0
  %t1038 = select i1 %t1037, i32 %a1.first.985, i32 %t1036  ; result low (null-left → right's low)
  %t1039 = icmp eq i64 %t1020, 0
  %t1040 = select i1 %t1039, i32 %a1.first.991, i32 %t1038  ; result low (null-left → right's low)
  %t1041 = icmp eq i64 %t1027, 0
  %t1042 = select i1 %t1041, i32 %a1.first.997, i32 %t1040  ; result low (null-left → right's low)
  %t1043 = sext i32 %t1042 to i64
  %t1044 = add i64 %t1043, %t1034
  %t1045 = sub i64 %t1044, 1  ; low + total_len - 1
  %t1046 = sext i32 %a1.last.999 to i64
  %t1047 = select i1 %t1041, i64 %t1046, i64 %t1045  ; result high (null-left → right's high)
  %t1048 = icmp ne i64 %t1034, 0
  %t1050 = sext i32 2147483647 to i64
  %t1051 = icmp sgt i64 %t1047, %t1050
  %t1052 = and i1 %t1051, %t1048  ; upper-bound check (non-null result)
  br i1 %t1052, label %L418, label %L419, !prof !0
L418:
  br label %L287  ; catenation result upper bound exceeds index subtype
L419:
  %a.block.bytes.1053 = add i64 %t1034, 8  ; bounds and elements together
  %a.bounds.1054 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1053)
  %a.data.1055 = getelementptr i8, ptr %a.bounds.1054, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1055, ptr %a.data.973, i64 %t1006, i1 false)
  %t1056 = getelementptr i8, ptr %a.data.1055, i64 %t1006
  call void @llvm.memcpy.p0.p0.i64(ptr %t1056, ptr %a.data.982, i64 %t1012, i1 false)
  %t1057 = add i64 %t1006, %t1012  ; past operand 2
  %t1058 = getelementptr i8, ptr %a.data.1055, i64 %t1057
  call void @llvm.memcpy.p0.p0.i64(ptr %t1058, ptr %a.data.988, i64 %t1019, i1 false)
  %t1059 = add i64 %t1057, %t1019  ; past operand 3
  %t1060 = getelementptr i8, ptr %a.data.1055, i64 %t1059
  call void @llvm.memcpy.p0.p0.i64(ptr %t1060, ptr %a.data.994, i64 %t1026, i1 false)
  %t1061 = add i64 %t1059, %t1026  ; past operand 4
  %t1062 = getelementptr i8, ptr %a.data.1055, i64 %t1061
  call void @llvm.memcpy.p0.p0.i64(ptr %t1062, ptr %a.data.1000, i64 %t1033, i1 false)
  %t1063 = trunc i64 %t1047 to i32
  %a1.first.addr.1064 = getelementptr inbounds i32, ptr %a.bounds.1054, i32 0
  store i32 %t1042, ptr %a1.first.addr.1064
  %a1.last.addr.1065 = getelementptr inbounds i32, ptr %a.bounds.1054, i32 1
  store i32 %t1063, ptr %a1.last.addr.1065
  %fat.data.1066 = insertvalue {ptr, ptr} undef, ptr %a.data.1055, 0
  %fat.1067 = insertvalue {ptr, ptr} %fat.data.1066, ptr %a.bounds.1054, 1
  ret {ptr, ptr} %fat.1067
  ; -- END IF
L342:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L420
L420:
  %t1069 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t1069)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Put (nested)
  ; [turboada-runtime.ada:2291:5]
; ============================================================
define internal void @float_text__put_s12931(ptr %__parent_frame, ptr nonnull noalias nocapture %p0, double %p1, i32 %p2, i32 %p3) {
entry:
  %item_s12957 = alloca double
  %aft_s12958 = alloca i32
  %exp_s12959 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %img_s12960 = alloca {ptr, ptr}
  %i_s12961 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L422, label %L421, !prof !1  ; stack extent probe
L421:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L422
L422:
  %__frame.float_text_s12921__default_aft = getelementptr i8, ptr %__parent_frame, i64 4
  %__frame.float_text_s12921__default_exp = getelementptr i8, ptr %__parent_frame, i64 8
  %to_s12956 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %item_s12957
  store i32 %p2, ptr %aft_s12958
  store i32 %p3, ptr %exp_s12959
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [turboada-runtime.ada:2292:7]
  ; CONST Img : {ptr, ptr}
  ; apply Render_Real (function)
  ; apply Long_Real (type conversion)
  %t7 = load double, ptr %item_s12957
  %t8 = add i32 0, 1
  ; apply INTEGER (type conversion)
  %t9 = load i32, ptr %aft_s12958, !range !11
  ; bound check omitted: the operands confine the value to INTEGER
  ; apply INTEGER (type conversion)
  %t10 = load i32, ptr %exp_s12959, !range !11
  ; bound check omitted: the operands confine the value to INTEGER
  %t11 = call {ptr, ptr} @text_io__render_real_s3424336924(double %t7, i32 %t8, i32 %t9, i32 %t10)
  store {ptr, ptr} %t11, ptr %img_s12960  ; the object IS the result
  ; [turboada-runtime.ada:2294:9]
  ; IF statement
  ; -- evaluate condition
  %t13 = load {ptr, ptr}, ptr %img_s12960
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
  %t26 = load {ptr, ptr}, ptr %to_s12956
  %a.bounds.27 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %t32 = sext i32 %a1.first.29 to i64
  %t33 = sext i32 %a1.last.31 to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = icmp sgt i64 %t24, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L424, label %L425  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L424:
  ; [turboada-runtime.ada:2294:40]
  ; RAISE text_io__layout_error
  %t41 = ptrtoint ptr @__exc.text_io__layout_error to i64
  call void @__ada_raise(i64 %t41)  ; raise statement
  unreachable
L425:
  br label %L423
  ; -- END IF
L423:
  ; [turboada-runtime.ada:2295:9]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t42 = load {ptr, ptr}, ptr %to_s12956
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.45, %a1.last.47
  br i1 %I.range.null, label %L429, label %L426, !prof !5  ; -> loop.exit / loop.init
L426:
  store i32 %a1.first.45, ptr %i_s12961
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L427
L427:
  %t50 = load i32, ptr %i_s12961
  ; [turboada-runtime.ada:2295:32]
  ; ASSIGN indexed/slice :=
  %t51 = load {ptr, ptr}, ptr %to_s12956
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %a.bounds.53 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t58 = load i32, ptr %i_s12961
  %t59 = sext i32 %t58 to i64
  %t60 = sext i32 %a1.first.55 to i64
  %elt.offset = sub nsw i64 %t59, %t60  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t63 = add i8 0, 32
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t63, ptr %a.elt.addr  ; assignment
  br label %L428
L428:
  %I.at.last = icmp eq i32 %t50, %a1.last.47
  br i1 %I.at.last, label %L429, label %L430  ; -> loop.exit / loop.inc
L430:
  %t65 = add nsw i32 %t50, 1
  store i32 %t65, ptr %i_s12961
  br label %L427
L429:
  ; [turboada-runtime.ada:2296:9]
  ; ASSIGN indexed/slice :=
  %t66 = load {ptr, ptr}, ptr %to_s12956
  %a.data.67 = extractvalue {ptr, ptr} %t66, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t74 = load {ptr, ptr}, ptr %to_s12956
  %a.bounds.75 = extractvalue {ptr, ptr} %t74, 1
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t79 = load {ptr, ptr}, ptr %img_s12960
  %a.bounds.80 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t85 = sext i32 %a1.first.82 to i64
  %t86 = sext i32 %a1.last.84 to i64
  %t87 = sub i64 %t86, %t85
  %t88 = add i64 %t87, 1
  %t89 = icmp sgt i64 %t85, %t86
  %t90 = select i1 %t89, i64 0, i64 %t88
  %t92 = sext i32 %a1.last.77 to i64
  %t93 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t92, i64 %t90)
  %t94 = extractvalue {i64, i1} %t93, 0
  %t95 = extractvalue {i64, i1} %t93, 1
  br i1 %t95, label %L431, label %L432, !prof !0
L431:
  br label %L433
L433:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t96)  ; arithmetic overflow
  unreachable
L432:
  %t97 = add i32 0, 1
  %t99 = sext i32 %t97 to i64
  %t100 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t94, i64 %t99)
  %t101 = extractvalue {i64, i1} %t100, 0
  %t102 = extractvalue {i64, i1} %t100, 1
  br i1 %t102, label %L434, label %L435, !prof !0
L434:
  br label %L433  ; arithmetic overflow
L435:
  %t104 = load {ptr, ptr}, ptr %to_s12956
  %a.bounds.105 = extractvalue {ptr, ptr} %t104, 1
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.107 = load i32, ptr %a1.last.addr.106
  %t108 = sext i32 %a1.last.107 to i64
  %t109 = sext i32 %a1.first.70 to i64
  %t110 = sext i32 %a1.last.72 to i64
  %t111 = icmp slt i64 %t101, %t109
  %t112 = icmp sgt i64 %t101, %t110
  %t113 = or i1 %t111, %t112
  %t114 = icmp slt i64 %t108, %t109
  %t115 = or i1 %t113, %t114
  %t116 = icmp sgt i64 %t108, %t110
  %t117 = or i1 %t115, %t116
  %t118 = icmp sle i64 %t101, %t108
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L436, label %L437, !prof !0
L436:
  br label %L433  ; slice bound outside array
L437:
  %t120 = sub i64 %t101, %t109  ; slice start - array low
  %t121 = sext i64 %t101 to i128
  %t122 = sext i64 %t108 to i128
  %t123 = sub i128 %t122, %t121
  %t124 = add i128 %t123, 1
  %t125 = icmp sgt i128 %t121, %t122
  %t126 = select i1 %t125, i128 0, i128 %t124
  %t127 = trunc i128 %t126 to i64
  %t128 = load {ptr, ptr}, ptr %img_s12960
  %a.data.130 = extractvalue {ptr, ptr} %t128, 0
  %a.bounds.132 = extractvalue {ptr, ptr} %t128, 1
  %a1.first.addr.133 = getelementptr inbounds i32, ptr %a.bounds.132, i32 0
  %a1.first.134 = load i32, ptr %a1.first.addr.133
  %a1.last.addr.135 = getelementptr inbounds i32, ptr %a.bounds.132, i32 1
  %a1.last.136 = load i32, ptr %a1.last.addr.135
  %t137 = sext i32 %a1.first.134 to i64
  %t138 = sext i32 %a1.last.136 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %t143 = icmp ne i64 %t142, %t127
  br i1 %t143, label %L438, label %L439, !prof !0
L438:
  br label %L433  ; length check failed
L439:
  %a.elt.addr.144 = getelementptr inbounds [1 x i8], ptr %a.data.67, i64 %t120  ; &A (component)
  %a.elt.addr.145 = getelementptr inbounds [1 x i8], ptr %a.data.130, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.144, ptr %a.elt.addr.145, i64 %t127, i1 false)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Get (nested)
  ; [turboada-runtime.ada:2275:5]
; ============================================================
define internal void @float_text__get_s12927(ptr %__parent_frame, {ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2) personality ptr @__ada_personality {
entry:
  %from_s12950 = alloca {ptr, ptr}
  %token_start_s12953 = alloca i32
  %token_end_s12954 = alloca i32
  %v_s12955 = alloca double
  %t23 = alloca ptr
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L441, label %L440, !prof !1  ; stack extent probe
L440:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L441
L441:
  store {ptr, ptr} %p0, ptr %from_s12950
  %item_s12951 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s12952 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [turboada-runtime.ada:2276:7]
  ; CONST Token_Start : i32
  ; apply First_Nonblank (function)
  %t5 = load {ptr, ptr}, ptr %from_s12950
  %t6 = call i32 @text_io__first_nonblank_s2847650380({ptr, ptr} %t5)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t6, ptr %token_start_s12953
  ; [turboada-runtime.ada:2277:7]
  ; VAR Token_End : i32
  ; [turboada-runtime.ada:2279:9]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr %token_start_s12953
  %t9 = load {ptr, ptr}, ptr %from_s12950
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sgt i32 %t7, %a1.last
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L443, label %L444  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L443:
  ; [turboada-runtime.ada:2279:41]
  ; RAISE text_io__end_error
  %t16 = ptrtoint ptr @__exc.text_io__end_error to i64
  call void @__ada_raise(i64 %t16)  ; raise statement
  unreachable
L444:
  br label %L442
  ; -- END IF
L442:
  ; [turboada-runtime.ada:2280:9]
  ; ASSIGN Token_End :=
  ; apply Scan_String_Number (function)
  %t17 = load {ptr, ptr}, ptr %from_s12950
  %t18 = load i32, ptr %token_start_s12953
  %t20 = call i32 @text_io__scan_string_number_s2232290096({ptr, ptr} %t17, i32 %t18, i8 1)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t20, ptr %token_end_s12954  ; assignment
  ; [turboada-runtime.ada:2281:9]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  ; [turboada-runtime.ada:2282:11]
  ; VAR V : double
  ; -- setup exception handler for statement part
  %t22 = call ptr @__ada_master_current()
  store ptr %t22, ptr %t23
  br label %L446
L448:
  %t24 = load ptr, ptr %t23
  call void @__ada_master_unwind(ptr %t24)
  br label %L447
L446:
  ; -- BEGIN statements (covered by handler)
  ; [turboada-runtime.ada:2284:13]
  ; ASSIGN V :=
  ; apply Number (type conversion)
  ; apply Real_Value (function)
  ; apply From (symbol)
  %t25 = load {ptr, ptr}, ptr %from_s12950
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %a.bounds.27 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %t32 = load i32, ptr %token_start_s12953
  %t33 = load i32, ptr %token_end_s12954
  %t34 = icmp slt i32 %t32, %a1.first
  %t35 = icmp sgt i32 %t32, %a1.last.31
  %t36 = or i1 %t34, %t35
  %t37 = icmp slt i32 %t33, %a1.first
  %t38 = or i1 %t36, %t37
  %t39 = icmp sgt i32 %t33, %a1.last.31
  %t40 = or i1 %t38, %t39
  %t41 = icmp sle i32 %t32, %t33
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L450, label %L451, !prof !0
L450:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  %t44 = inttoptr i64 %t43 to ptr
  store ptr %t44, ptr @__current_exception  ; slice bound outside array
  %t45 = load ptr, ptr @__pending_detail
  store ptr %t45, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L448
L451:
  %t46 = sub i32 %t32, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t46  ; &A (slice'FIRST)
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t32, ptr %a1.first.addr.49
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t33, ptr %a1.last.addr.50
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t53 = invoke double @text_io__real_value_s3766005675({ptr, ptr} %fat)
          to label %L452 unwind label %L449
L452:
  store double %t53, ptr %v_s12955  ; assignment
  ; [turboada-runtime.ada:2285:13]
  ; IF statement
  ; -- evaluate condition
  %t55 = load double, ptr %v_s12955
  %t56 = fadd double 0.0, 0xFFEFFFFFFFFFFFFF  ; First'FIRST (unconstrained)
  %t57 = fcmp olt double %t55, %t56
  %t58 = zext i1 %t57 to i8
  %t59 = load double, ptr %v_s12955
  %t60 = fadd double 0.0, 0x7FEFFFFFFFFFFFFF  ; Last'LAST (unconstrained)
  %t61 = fcmp ogt double %t59, %t60
  %t62 = zext i1 %t61 to i8
  %t64 = icmp ne i8 %t58, 0
  %t65 = icmp ne i8 %t62, 0
  %t63 = or i1 %t64, %t65
  %t66 = zext i1 %t63 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L454, label %L455  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L454:
  ; [turboada-runtime.ada:2285:57]
  ; RAISE text_io__data_error
  %t68 = ptrtoint ptr @__exc.text_io__data_error to i64
  %t69 = inttoptr i64 %t68 to ptr
  store ptr %t69, ptr @__current_exception  ; raise statement
  %t70 = load ptr, ptr @__pending_detail
  store ptr %t70, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L448
L455:
  br label %L453
  ; -- END IF
L453:
  ; [turboada-runtime.ada:2286:13]
  ; ASSIGN Item :=
  %t71 = load double, ptr %v_s12955
  store double %t71, ptr %item_s12951  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L445
L449:
  %t73 = landingpad { ptr, i32 }
          cleanup
  br label %L448
L447:
  ; -- EXCEPTION handler entry (L447)
  %t74 = call i64 @__ada_current_exception()
  %t75 = ptrtoint ptr @__exc.abort to i64
  %t76 = icmp eq i64 %t74, %t75
  br i1 %t76, label %L456, label %L457, !prof !0
L457:
  ; [turboada-runtime.ada:2287:36]
  ; RAISE text_io__data_error
  %t77 = ptrtoint ptr @__exc.text_io__data_error to i64
  call void @__ada_raise(i64 %t77)  ; raise statement
  unreachable
L456:
  call void @__ada_reraise()
  unreachable
L445:
  ; [turboada-runtime.ada:2289:9]
  ; ASSIGN Last :=
  %t78 = load i32, ptr %token_end_s12954
  %t82 = icmp sge i32 %t78, 1
  %t83 = icmp sle i32 %t78, 2147483647
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L459, label %L458, !prof !1
L458:
  br label %L460
L460:
  %t85 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t85)  ; bound check
  unreachable
L459:
  store i32 %t78, ptr %last_s12952  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Put (nested)
  ; [turboada-runtime.ada:2271:5]
; ============================================================
define internal void @float_text__put_s12930(ptr %__parent_frame, double %p0, i32 %p1, i32 %p2, i32 %p3) {
entry:
  %item_s12946 = alloca double
  %fore_s12947 = alloca i32
  %aft_s12948 = alloca i32
  %exp_s12949 = alloca i32
  %t5 = alloca [4 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L462, label %L461, !prof !1  ; stack extent probe
L461:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L462
L462:
  %__frame.float_text_s12921__default_fore = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.float_text_s12921__default_aft = getelementptr i8, ptr %__parent_frame, i64 4
  %__frame.float_text_s12921__default_exp = getelementptr i8, ptr %__parent_frame, i64 8
  store double %p0, ptr %item_s12946
  store i32 %p1, ptr %fore_s12947
  store i32 %p2, ptr %aft_s12948
  store i32 %p3, ptr %exp_s12949
  ; [turboada-runtime.ada:2273:9]
  ; CALL Put
  ; apply Put (procedure)
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t7 = load i32, ptr @text_io__current_output_slot
  store i32 %t7, ptr %t6
  %t8 = load double, ptr %item_s12946
  %t9 = load i32, ptr %fore_s12947, !range !11
  %t10 = load i32, ptr %aft_s12948, !range !11
  %t11 = load i32, ptr %exp_s12949, !range !11
  %t12 = load i1, ptr @float_text__put_s12929.elab  ; access-before-elaboration flag of Put
  br i1 %t12, label %L464, label %L463, !prof !1
L463:
  br label %L465
L465:
  %t13 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t13)  ; subprogram body not yet elaborated
  unreachable
L464:
  call void @float_text__put_s12929(ptr %__parent_frame, ptr %t5, double %t8, i32 %t9, i32 %t10, i32 %t11)
  ret void
}


; ============================================================
; PROCEDURE Put (nested)
  ; [turboada-runtime.ada:2261:5]
; ============================================================
define internal void @float_text__put_s12929(ptr %__parent_frame, ptr nonnull readonly nocapture dereferenceable(4) %p0, double %p1, i32 %p2, i32 %p3, i32 %p4) {
entry:
  %item_s12942 = alloca double
  %fore_s12943 = alloca i32
  %aft_s12944 = alloca i32
  %exp_s12945 = alloca i32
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
  %__frame.float_text_s12921__default_fore = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.float_text_s12921__default_aft = getelementptr i8, ptr %__parent_frame, i64 4
  %__frame.float_text_s12921__default_exp = getelementptr i8, ptr %__parent_frame, i64 8
  %file_s12941 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %item_s12942
  store i32 %p2, ptr %fore_s12943
  store i32 %p3, ptr %aft_s12944
  store i32 %p4, ptr %exp_s12945
  ; [turboada-runtime.ada:2267:9]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  %t6 = getelementptr i8, ptr %file_s12941, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Handle
  call void @text_io__require_open_s2701081346(i32 %t7)
  ; [turboada-runtime.ada:2268:9]
  ; IF statement
  ; -- evaluate condition
  %t10 = getelementptr i8, ptr %file_s12941, i64 0  ; field
  %t11 = load i32, ptr %t10  ; .Handle
  %index.below.first = icmp slt i32 %t11, 0
  %index.above.last = icmp sgt i32 %t11, 99
  %t14 = or i1 %index.below.first, %index.above.last
  br i1 %t14, label %L469, label %L470, !prof !0
L469:
  br label %L471
L471:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index check failed
  unreachable
L470:
  %t16 = zext i32 %t11 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t16  ; &A (I) (composite component)
  %t18 = getelementptr i8, ptr %a.elt.addr, i64 8  ; field
  %t19 = load i8, ptr %t18  ; .Mode
  %t21 = icmp eq i8 %t19, 0
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L472, label %L473  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L472:
  ; [turboada-runtime.ada:2268:66]
  ; RAISE text_io__mode_error
  %t24 = ptrtoint ptr @__exc.text_io__mode_error to i64
  call void @__ada_raise(i64 %t24)  ; raise statement
  unreachable
L473:
  br label %L468
  ; -- END IF
L468:
  ; [turboada-runtime.ada:2269:9]
  ; CALL Format_Real
  ; apply Format_Real (procedure)
  ; apply Long_Real (type conversion)
  %t26 = load double, ptr %item_s12942
  ; apply INTEGER (type conversion)
  %t27 = load i32, ptr %fore_s12943, !range !11
  ; bound check omitted: the operands confine the value to INTEGER
  ; apply INTEGER (type conversion)
  %t28 = load i32, ptr %aft_s12944, !range !11
  ; bound check omitted: the operands confine the value to INTEGER
  ; apply INTEGER (type conversion)
  %t29 = load i32, ptr %exp_s12945, !range !11
  ; bound check omitted: the operands confine the value to INTEGER
  call void @text_io__format_real_s3605274110(ptr %file_s12941, double %t26, i32 %t27, i32 %t28, i32 %t29)
  ret void
}


; ============================================================
; PROCEDURE Get (nested)
  ; [turboada-runtime.ada:2257:5]
; ============================================================
define internal void @float_text__get_s12928(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(8) %p0, i32 %p1) {
entry:
  %width_s12940 = alloca i32
  %t5 = alloca [4 x i8]  ; record aggregate
  %t9 = alloca double  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L475, label %L474, !prof !1  ; stack extent probe
L474:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L475
L475:
  %item_s12939 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %width_s12940
  ; [turboada-runtime.ada:2259:9]
  ; CALL Get
  ; apply Get (procedure)
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t7 = load i32, ptr @text_io__current_input_slot
  store i32 %t7, ptr %t6
  %t10 = load i32, ptr %width_s12940, !range !11
  %t11 = load i1, ptr @float_text__get_s12926.elab  ; access-before-elaboration flag of Get
  br i1 %t11, label %L477, label %L476, !prof !1
L476:
  br label %L478
L478:
  %t12 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t12)  ; subprogram body not yet elaborated
  unreachable
L477:
  call void @float_text__get_s12926(ptr %__parent_frame, ptr %t5, ptr %t9, i32 %t10)
  %t13 = load double, ptr %t9  ; copy-out
  store double %t13, ptr %item_s12939  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Get (nested)
  ; [turboada-runtime.ada:2237:5]
; ============================================================
define internal void @float_text__get_s12926(ptr %__parent_frame, ptr nonnull readonly nocapture dereferenceable(4) %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, i32 %p2) personality ptr @__ada_personality {
entry:
  %width_s12934 = alloca i32
  %table_slot_s12935 = alloca i32
  %scratch_s12936 = alloca [256 x i8], align 4
  %text_length_s12937 = alloca i32
  %t30 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t32 = alloca i32  ; copy-in/copy-out temp
  %v_s12938 = alloca double
  %t48 = alloca ptr
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L480, label %L479, !prof !1  ; stack extent probe
L479:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L480
L480:
  %file_s12932 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12933 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %width_s12934
  ; [turboada-runtime.ada:2238:7]
  ; VAR Table_Slot : i32
  %t6 = getelementptr i8, ptr %file_s12932, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Handle
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %table_slot_s12935
  ; [turboada-runtime.ada:2239:7]
  ; VAR Scratch : ptr
  ; [turboada-runtime.ada:2240:7]
  ; VAR Text_Length : i32
  ; [turboada-runtime.ada:2242:9]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  %t8 = load i32, ptr %table_slot_s12935
  call void @text_io__require_open_s2701081346(i32 %t8)
  ; [turboada-runtime.ada:2243:9]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i32, ptr %table_slot_s12935
  %index.below.first = icmp slt i32 %t10, 0
  %index.above.last = icmp sgt i32 %t10, 99
  %t13 = or i1 %index.below.first, %index.above.last
  br i1 %t13, label %L482, label %L483, !prof !0
L482:
  br label %L484
L484:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index check failed
  unreachable
L483:
  %t15 = zext i32 %t10 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t15  ; &A (I) (composite component)
  %t17 = getelementptr i8, ptr %a.elt.addr, i64 8  ; field
  %t18 = load i8, ptr %t17  ; .Mode
  %t20 = icmp ne i8 %t18, 0
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L485, label %L486  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L485:
  ; [turboada-runtime.ada:2243:66]
  ; RAISE text_io__mode_error
  %t23 = ptrtoint ptr @__exc.text_io__mode_error to i64
  call void @__ada_raise(i64 %t23)  ; raise statement
  unreachable
L486:
  br label %L481
  ; -- END IF
L481:
  ; [turboada-runtime.ada:2244:9]
  ; CALL Read_Number_Token
  ; apply Read_Number_Token (procedure)
  %t24 = load i32, ptr %table_slot_s12935
  ; apply INTEGER (type conversion)
  %t25 = load i32, ptr %width_s12934, !range !11
  ; bound check omitted: the operands confine the value to INTEGER
  %fat.data = insertvalue {ptr, ptr} undef, ptr %scratch_s12936, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd20, 1
  store {ptr, ptr} %fat, ptr %t30
  call void @text_io__read_number_token_s4007846783(i32 %t24, i32 %t25, i8 1, ptr %t30, ptr %t32)
  %t33 = load i32, ptr %t32  ; copy-out
  store i32 %t33, ptr %text_length_s12937  ; OUT param copy-back
  ; [turboada-runtime.ada:2245:9]
  ; IF statement
  ; -- evaluate condition
  %t34 = load i32, ptr %text_length_s12937
  %t35 = add i32 0, 0
  %t36 = icmp eq i32 %t34, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L488, label %L489  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L488:
  ; [turboada-runtime.ada:2246:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Raw_Peek (function)
  %t39 = load i32, ptr %table_slot_s12935
  %t40 = call i32 @text_io__raw_peek_s2598070833(i32 %t39)
  %t41 = add i32 0, 0
  %t42 = icmp slt i32 %t40, %t41
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L491, label %L492  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L491:
  ; [turboada-runtime.ada:2246:45]
  ; RAISE text_io__end_error
  %t45 = ptrtoint ptr @__exc.text_io__end_error to i64
  call void @__ada_raise(i64 %t45)  ; raise statement
  unreachable
L492:
  ; -- ELSE branch
  ; [turboada-runtime.ada:2246:67]
  ; RAISE text_io__data_error
  %t46 = ptrtoint ptr @__exc.text_io__data_error to i64
  call void @__ada_raise(i64 %t46)  ; raise statement
  unreachable
  ; -- END IF
L490:
  br label %L487
L489:
  br label %L487
  ; -- END IF
L487:
  ; [turboada-runtime.ada:2248:9]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  ; [turboada-runtime.ada:2249:11]
  ; VAR V : double
  ; -- setup exception handler for statement part
  %t47 = call ptr @__ada_master_current()
  store ptr %t47, ptr %t48
  br label %L494
L496:
  %t49 = load ptr, ptr %t48
  call void @__ada_master_unwind(ptr %t49)
  br label %L495
L494:
  ; -- BEGIN statements (covered by handler)
  ; [turboada-runtime.ada:2251:13]
  ; ASSIGN V :=
  ; apply Number (type conversion)
  ; apply Real_Value (function)
  ; apply Scratch (symbol)
  %t51 = add i32 0, 1
  %t52 = load i32, ptr %text_length_s12937
  %t55 = icmp slt i32 %t51, 1
  %t56 = icmp sgt i32 %t51, 256
  %t57 = or i1 %t55, %t56
  %t58 = icmp slt i32 %t52, 1
  %t59 = or i1 %t57, %t58
  %t60 = icmp sgt i32 %t52, 256
  %t61 = or i1 %t59, %t60
  %t62 = icmp sle i32 %t51, %t52
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L498, label %L499, !prof !0
L498:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  %t65 = inttoptr i64 %t64 to ptr
  store ptr %t65, ptr @__current_exception  ; slice bound outside array
  %t66 = load ptr, ptr @__pending_detail
  store ptr %t66, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L496
L499:
  %t67 = sub i32 %t51, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %scratch_s12936, i32 %t67  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t51, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t52, ptr %a1.last.addr
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr %a.bounds.slot, 1
  %t74 = invoke double @text_io__real_value_s3766005675({ptr, ptr} %fat.73)
          to label %L500 unwind label %L497
L500:
  store double %t74, ptr %v_s12938  ; assignment
  ; [turboada-runtime.ada:2252:13]
  ; IF statement
  ; -- evaluate condition
  %t76 = load double, ptr %v_s12938
  %t77 = fadd double 0.0, 0xFFEFFFFFFFFFFFFF  ; First'FIRST (unconstrained)
  %t78 = fcmp olt double %t76, %t77
  %t79 = zext i1 %t78 to i8
  %t80 = load double, ptr %v_s12938
  %t81 = fadd double 0.0, 0x7FEFFFFFFFFFFFFF  ; Last'LAST (unconstrained)
  %t82 = fcmp ogt double %t80, %t81
  %t83 = zext i1 %t82 to i8
  %t85 = icmp ne i8 %t79, 0
  %t86 = icmp ne i8 %t83, 0
  %t84 = or i1 %t85, %t86
  %t87 = zext i1 %t84 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L502, label %L503  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L502:
  ; [turboada-runtime.ada:2252:57]
  ; RAISE text_io__data_error
  %t89 = ptrtoint ptr @__exc.text_io__data_error to i64
  %t90 = inttoptr i64 %t89 to ptr
  store ptr %t90, ptr @__current_exception  ; raise statement
  %t91 = load ptr, ptr @__pending_detail
  store ptr %t91, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L496
L503:
  br label %L501
  ; -- END IF
L501:
  ; [turboada-runtime.ada:2253:13]
  ; ASSIGN Item :=
  %t92 = load double, ptr %v_s12938
  store double %t92, ptr %item_s12933  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L493
L497:
  %t94 = landingpad { ptr, i32 }
          cleanup
  br label %L496
L495:
  ; -- EXCEPTION handler entry (L495)
  %t95 = call i64 @__ada_current_exception()
  %t96 = ptrtoint ptr @__exc.abort to i64
  %t97 = icmp eq i64 %t95, %t96
  br i1 %t97, label %L504, label %L505, !prof !0
L505:
  ; [turboada-runtime.ada:2254:36]
  ; RAISE text_io__data_error
  %t98 = ptrtoint ptr @__exc.text_io__data_error to i64
  call void @__ada_raise(i64 %t98)  ; raise statement
  unreachable
L504:
  call void @__ada_reraise()
  unreachable
L493:
  ret void
}


; ============================================================
; FUNCTION Is_Finite
  ; [sparrow-json-writers.adb:279:4]
; ============================================================
define i8 @sparrow__json__writers__is_finite_s3002874756(double %p0) inlinehint nounwind uwtable {
entry:
  %number_s12975 = alloca double
  store double %p0, ptr %number_s12975
  ; [sparrow-json-writers.adb:279:70]
  ; RETURN from Is_Finite
  %t6 = load double, ptr %number_s12975
  %t7 = call double @llvm.fabs.f64(double %t6)
  %t8 = fcmp olt double %t7, 0x7FF0000000000000  ; 'VALID: finite
  %t9 = zext i1 %t8 to i8
  ret i8 %t9
}


; ============================================================
; PROCEDURE Value
  ; [sparrow-json-writers.adb:281:4]
; ============================================================
define void @sparrow__json__writers__value_s2254890311(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, double %p2) {
entry:
  %number_s12978 = alloca double
  %ss.mark = alloca { ptr, i64, i64 }
  %fits_s12979 = alloca i8, align 4
  %t10 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L509, label %L508, !prof !1  ; stack extent probe
L508:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L509
L509:
  %this_s12976 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12977 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store double %p2, ptr %number_s12978
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json-writers.adb:282:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:284:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t11 = load i8, ptr %fits_s12979
  store i8 %t11, ptr %t10  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12976, ptr %into_s12977, ptr %t10)
  %t12 = load i8, ptr %t10  ; copy-out
  %t15 = sext i8 %t12 to i32
  %t16 = icmp sge i32 %t15, 0
  %t17 = icmp sle i32 %t15, 1
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L511, label %L510, !prof !1
L510:
  br label %L512
L512:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; bound check
  unreachable
L511:
  store i8 %t12, ptr %fits_s12979  ; OUT param copy-back
  ; [sparrow-json-writers.adb:285:7]
  ; IF statement
  ; -- evaluate condition
  %t20 = load i8, ptr %fits_s12979
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L514, label %L515  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L514:
  ; [sparrow-json-writers.adb:286:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Finite (function)
  %t22 = load double, ptr %number_s12978
  %t23 = call i8 @sparrow__json__writers__is_finite_s3002874756(double %t22)
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L517, label %L518  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L517:
  ; [sparrow-json-writers.adb:287:13]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Float_Image (function)
  %t26 = load double, ptr %number_s12978
  %t27 = call {ptr, ptr} @sparrow__json__writers__float_image_s3926257781(double %t26)
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12977, {ptr, ptr} %t27)
  br label %L516
L518:
  ; -- ELSE branch
  ; [sparrow-json-writers.adb:289:13]
  ; CALL Append
  ; apply Append (procedure)
  %t29 = getelementptr [4 x i8], ptr @.str15, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd21, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12977, {ptr, ptr} %fat)
  br label %L516
  ; -- END IF
L516:
  ; [sparrow-json-writers.adb:291:10]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12976)
  br label %L513
L515:
  br label %L513
  ; -- END IF
L513:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Value
  ; [sparrow-json-writers.adb:295:4]
; ============================================================
define void @sparrow__json__writers__value_s2426169516(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, i8 %p2) {
entry:
  %flag_s12982 = alloca i8
  %fits_s12983 = alloca i8, align 4
  %t8 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L520, label %L519, !prof !1  ; stack extent probe
L519:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L520
L520:
  %this_s12980 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12981 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %flag_s12982
  ; [sparrow-json-writers.adb:296:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:298:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t9 = load i8, ptr %fits_s12983
  store i8 %t9, ptr %t8  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12980, ptr %into_s12981, ptr %t8)
  %t10 = load i8, ptr %t8  ; copy-out
  %t13 = sext i8 %t10 to i32
  %t14 = icmp sge i32 %t13, 0
  %t15 = icmp sle i32 %t13, 1
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L522, label %L521, !prof !1
L521:
  br label %L523
L523:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L522:
  store i8 %t10, ptr %fits_s12983  ; OUT param copy-back
  ; [sparrow-json-writers.adb:299:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %fits_s12983
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L525, label %L526  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L525:
  ; [sparrow-json-writers.adb:300:10]
  ; CALL Append
  ; apply Append (procedure)
  ; [sparrow-json-writers.adb:300:25]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t21 = load i8, ptr %flag_s12982, !range !9
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L528, label %L529  ; IF expression condition
L528:
  %t23 = getelementptr [4 x i8], ptr @.str16, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  br label %L530
L530:
  br label %L527
L529:
  %t26 = getelementptr [5 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd23, 1
  br label %L531
L531:
  br label %L527
L527:
  %t29 = phi {ptr, ptr} [ %fat, %L530 ], [ %fat.28, %L531 ]
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12981, {ptr, ptr} %t29)
  ; [sparrow-json-writers.adb:301:10]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12980)
  br label %L524
L526:
  br label %L524
  ; -- END IF
L524:
  ret void
}


; ============================================================
; PROCEDURE Null_Value
  ; [sparrow-json-writers.adb:309:4]
; ============================================================
define void @sparrow__json__writers__null_value_s4102714495(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
entry:
  %fits_s12986 = alloca i8, align 4
  %t8 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L533, label %L532, !prof !1  ; stack extent probe
L532:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L533
L533:
  %this_s12984 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12985 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json-writers.adb:310:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:312:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t9 = load i8, ptr %fits_s12986
  store i8 %t9, ptr %t8  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12984, ptr %into_s12985, ptr %t8)
  %t10 = load i8, ptr %t8  ; copy-out
  %t13 = sext i8 %t10 to i32
  %t14 = icmp sge i32 %t13, 0
  %t15 = icmp sle i32 %t13, 1
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L535, label %L534, !prof !1
L534:
  br label %L536
L536:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L535:
  store i8 %t10, ptr %fits_s12986  ; OUT param copy-back
  ; [sparrow-json-writers.adb:313:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %fits_s12986
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L538, label %L539  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L538:
  ; [sparrow-json-writers.adb:314:10]
  ; CALL Append
  ; apply Append (procedure)
  %t21 = getelementptr [4 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd24, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12985, {ptr, ptr} %fat)
  ; [sparrow-json-writers.adb:315:10]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12984)
  br label %L537
L539:
  br label %L537
  ; -- END IF
L537:
  ret void
}


; ============================================================
; PROCEDURE Raw_Value
  ; [sparrow-json-writers.adb:323:4]
; ============================================================
define void @sparrow__json__writers__raw_value_s2606961745(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, {ptr, ptr} %p2) {
entry:
  %fragment_s12989 = alloca {ptr, ptr}
  %fits_s12990 = alloca i8, align 4
  %t8 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L541, label %L540, !prof !1  ; stack extent probe
L540:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L541
L541:
  %this_s12987 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12988 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %fragment_s12989
  ; [sparrow-json-writers.adb:324:7]
  ; VAR Fits : i8
  ; [sparrow-json-writers.adb:326:7]
  ; CALL Begin_Value
  ; apply Begin_Value (procedure)
  %t9 = load i8, ptr %fits_s12990
  store i8 %t9, ptr %t8  ; copy-in
  call void @sparrow__json__writers__begin_value_s2426169516(ptr %this_s12987, ptr %into_s12988, ptr %t8)
  %t10 = load i8, ptr %t8  ; copy-out
  %t13 = sext i8 %t10 to i32
  %t14 = icmp sge i32 %t13, 0
  %t15 = icmp sle i32 %t13, 1
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L543, label %L542, !prof !1
L542:
  br label %L544
L544:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L543:
  store i8 %t10, ptr %fits_s12990  ; OUT param copy-back
  ; [sparrow-json-writers.adb:327:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %fits_s12990
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L546, label %L547  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L546:
  ; [sparrow-json-writers.adb:328:10]
  ; CALL Append_Text
  ; apply Append_Text (procedure)
  %t21 = load {ptr, ptr}, ptr %fragment_s12989
  call void @sparrow__buffers__append_text_s3049062459(ptr %into_s12988, {ptr, ptr} %t21)
  ; [sparrow-json-writers.adb:329:10]
  ; CALL End_Value
  ; apply End_Value (procedure)
  call void @sparrow__json__writers__end_value_s4246749959(ptr %this_s12987)
  br label %L545
L547:
  br label %L545
  ; -- END IF
L545:
  ret void
}


; ============================================================
; PROCEDURE Member
  ; [sparrow-json-writers.adb:337:4]
; ============================================================
define void @sparrow__json__writers__member_s2224467975(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %name_s12993 = alloca {ptr, ptr}
  %text_s12994 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L549, label %L548, !prof !1  ; stack extent probe
L548:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L549
L549:
  %this_s12991 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12992 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s12993
  store {ptr, ptr} %p3, ptr %text_s12994
  ; [sparrow-json-writers.adb:338:7]
  ; CALL Key
  ; apply Key (procedure)
  %t7 = load {ptr, ptr}, ptr %name_s12993
  call void @sparrow__json__writers__key_s2606961745(ptr %this_s12991, ptr %into_s12992, {ptr, ptr} %t7)
  ; [sparrow-json-writers.adb:339:7]
  ; CALL Value
  ; apply Value (procedure)
  %t10 = load {ptr, ptr}, ptr %text_s12994
  call void @sparrow__json__writers__value_s2606961745(ptr %this_s12991, ptr %into_s12992, {ptr, ptr} %t10)
  ret void
}


; ============================================================
; PROCEDURE Member
  ; [sparrow-json-writers.adb:342:4]
; ============================================================
define void @sparrow__json__writers__member_s3532921198(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, {ptr, ptr} %p2, i64 %p3) {
entry:
  %name_s12997 = alloca {ptr, ptr}
  %number_s12998 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L551, label %L550, !prof !1  ; stack extent probe
L550:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L551
L551:
  %this_s12995 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12996 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s12997
  store i64 %p3, ptr %number_s12998
  ; [sparrow-json-writers.adb:344:7]
  ; CALL Key
  ; apply Key (procedure)
  %t7 = load {ptr, ptr}, ptr %name_s12997
  call void @sparrow__json__writers__key_s2606961745(ptr %this_s12995, ptr %into_s12996, {ptr, ptr} %t7)
  ; [sparrow-json-writers.adb:345:7]
  ; CALL Value
  ; apply Value (procedure)
  %t10 = load i64, ptr %number_s12998
  call void @sparrow__json__writers__value_s2663366660(ptr %this_s12995, ptr %into_s12996, i64 %t10)
  ret void
}


; ============================================================
; PROCEDURE Member
  ; [sparrow-json-writers.adb:348:4]
; ============================================================
define void @sparrow__json__writers__member_s2858400478(ptr nonnull noalias nocapture dereferenceable(195) %p0, ptr nonnull noalias dereferenceable(21) %p1, {ptr, ptr} %p2, i8 %p3) {
entry:
  %name_s13001 = alloca {ptr, ptr}
  %flag_s13002 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L553, label %L552, !prof !1  ; stack extent probe
L552:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L553
L553:
  %this_s12999 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s13000 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s13001
  store i8 %p3, ptr %flag_s13002
  ; [sparrow-json-writers.adb:349:7]
  ; CALL Key
  ; apply Key (procedure)
  %t7 = load {ptr, ptr}, ptr %name_s13001
  call void @sparrow__json__writers__key_s2606961745(ptr %this_s12999, ptr %into_s13000, {ptr, ptr} %t7)
  ; [sparrow-json-writers.adb:350:7]
  ; CALL Value
  ; apply Value (procedure)
  %t10 = load i8, ptr %flag_s13002, !range !9
  call void @sparrow__json__writers__value_s2426169516(ptr %this_s12999, ptr %into_s13000, i8 %t10)
  ret void
}


; Package body elaboration
define void @sparrow__json__writers___elab() {
entry:
  store i1 true, ptr @sparrow__json__writers__well_formed_s3085649630.elab  ; Well_Formed body elaborated
  store i1 true, ptr @sparrow__json__writers__complete_s3085649630.elab  ; Complete body elaborated
  ; elaborate Hex_Digits
  %t6 = getelementptr i8, ptr @sparrow__json__writers__hex_digits, i64 0
  %t7 = getelementptr [16 x i8], ptr @.str19, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t13 = sext i32 1 to i64
  %t14 = sext i32 16 to i64
  %t15 = sub i64 %t14, %t13
  %t16 = add i64 %t15, 1
  %t17 = icmp sgt i64 %t13, %t14
  %t18 = select i1 %t17, i64 0, i64 %t16
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t34 = sext i32 %a1.first.31 to i64
  %t35 = sext i32 %a1.last.33 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = sext i32 1 to i64
  %t41 = sext i32 16 to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t46 = icmp ne i64 %t39, 0
  %t47 = icmp ne i64 %t18, 0
  %t48 = or i1 %t46, %t47
  %t49 = icmp ne i64 %t29, %t45
  %t50 = and i1 %t49, %t48
  br i1 %t50, label %L556, label %L557, !prof !0
L556:
  br label %L558
L558:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t51)  ; length check failed
  unreachable
L557:
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %a.data, i64 16, i1 false)
  store i1 true, ptr @sparrow__json__writers__append_string_s3049062459.elab  ; Append_String body elaborated
  store i1 true, ptr @sparrow__json__writers__begin_object_s4102714495.elab  ; Begin_Object body elaborated
  store i1 true, ptr @sparrow__json__writers__end_object_s4102714495.elab  ; End_Object body elaborated
  store i1 true, ptr @sparrow__json__writers__begin_array_s4102714495.elab  ; Begin_Array body elaborated
  store i1 true, ptr @sparrow__json__writers__end_array_s4102714495.elab  ; End_Array body elaborated
  store i1 true, ptr @sparrow__json__writers__key_s2606961745.elab  ; Key body elaborated
  store i1 true, ptr @sparrow__json__writers__value_s2606961745.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__json__writers__value_s2663366660.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__json__writers__float_image_s3926257781.elab  ; Float_Image body elaborated
  store i1 true, ptr @sparrow__json__writers__is_finite_s3002874756.elab  ; Is_Finite body elaborated
  store i1 true, ptr @sparrow__json__writers__value_s2254890311.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__json__writers__value_s2426169516.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__json__writers__null_value_s4102714495.elab  ; Null_Value body elaborated
  store i1 true, ptr @sparrow__json__writers__raw_value_s2606961745.elab  ; Raw_Value body elaborated
  store i1 true, ptr @sparrow__json__writers__member_s2224467975.elab  ; Member body elaborated
  store i1 true, ptr @sparrow__json__writers__member_s3532921198.elab  ; Member body elaborated
  store i1 true, ptr @sparrow__json__writers__member_s2858400478.elab  ; Member body elaborated
  store i1 true, ptr @sparrow__json__writers.elab  ; Writers body elaborated
  ret void
}


; String constants
@sparrow__json__writers.elab = linkonce_odr global i1 false
@sparrow__json__writers__well_formed_s3085649630.elab = linkonce_odr global i1 false
@sparrow__json__writers__complete_s3085649630.elab = linkonce_odr global i1 false
@sparrow__json__writers__begin_object_s4102714495.elab = linkonce_odr global i1 false
@sparrow__json__writers__end_object_s4102714495.elab = linkonce_odr global i1 false
@sparrow__json__writers__begin_array_s4102714495.elab = linkonce_odr global i1 false
@sparrow__json__writers__end_array_s4102714495.elab = linkonce_odr global i1 false
@sparrow__json__writers__key_s2606961745.elab = linkonce_odr global i1 false
@sparrow__json__writers__value_s2606961745.elab = linkonce_odr global i1 false
@sparrow__json__writers__value_s2663366660.elab = linkonce_odr global i1 false
@sparrow__json__writers__value_s2254890311.elab = linkonce_odr global i1 false
@sparrow__json__writers__value_s2426169516.elab = linkonce_odr global i1 false
@sparrow__json__writers__null_value_s4102714495.elab = linkonce_odr global i1 false
@sparrow__json__writers__raw_value_s2606961745.elab = linkonce_odr global i1 false
@sparrow__json__writers__member_s2224467975.elab = linkonce_odr global i1 false
@sparrow__json__writers__member_s3532921198.elab = linkonce_odr global i1 false
@sparrow__json__writers__member_s2858400478.elab = linkonce_odr global i1 false
@sparrow__json__writers__append_string_s3049062459.elab = linkonce_odr global i1 false
@flush_s12878.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [2 x i8] c"\5C\22", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c"\5C\5C", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [2 x i8] c"\5Cn", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [2 x i8] c"\5Cr", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [2 x i8] c"\5Ct", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [4 x i8] c"\5Cu00", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__json__writers__begin_value_s2426169516.elab = linkonce_odr global i1 false
@sparrow__json__writers__end_value_s4246749959.elab = linkonce_odr global i1 false
@sparrow__json__writers__open_s3492280753.elab = linkonce_odr global i1 false
@sparrow__json__writers__close_s3492280753.elab = linkonce_odr global i1 false
@sparrow__json__writers__float_image_s3926257781.elab = linkonce_odr global i1 false
@float_text__get_s12926.elab = linkonce_odr global i1 false
@float_text__get_s12927.elab = linkonce_odr global i1 false
@float_text__get_s12928.elab = linkonce_odr global i1 false
@float_text__put_s12929.elab = linkonce_odr global i1 false
@float_text__put_s12930.elab = linkonce_odr global i1 false
@float_text__put_s12931.elab = linkonce_odr global i1 false
@float_text_s12921.elab = linkonce_odr global i1 false
@as_json_s12962.elab = linkonce_odr global i1 false
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [1 x i8] c"0", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [2 x i8] c"0.", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [1 x i8] c"e", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 256]  ; static bounds for 1 dims
@sparrow__json__writers__is_finite_s3002874756.elab = linkonce_odr global i1 false
@.str15 = private unnamed_addr constant [4 x i8] c"null", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [4 x i8] c"true", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [5 x i8] c"false", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [4 x i8] c"null", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [16 x i8] c"0123456789abcdef", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims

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

  ; [turboada-runtime.ada:39:3]
  ; CONST Unbounded : i16
@text_io__initialized = linkonce_odr global i8 0, align 4
  ; [turboada-runtime.ada:281:3]
  ; VAR File_Control_Blocks : ptr
@text_io__file_control_blocks = linkonce_odr global [100 x [1357 x i8]] zeroinitializer, align 4
  ; [turboada-runtime.ada:282:3]
  ; VAR Current_Input_Slot : i32
@text_io__current_input_slot = linkonce_odr global i32 1
  ; [turboada-runtime.ada:283:3]
  ; VAR Current_Output_Slot : i32
@text_io__current_output_slot = linkonce_odr global i32 2
  ; [turboada-runtime.ada:284:3]
  ; VAR Current_Error_Slot : i32
@text_io__null_address = linkonce_odr global i64 0
  ; [turboada-runtime.ada:288:3]
  ; CONST Put_Line_Buffer_Limit : i32
; ============================================================
; FUNCTION C_Fwrite
  ; [turboada-runtime.ada:292:3]
; ============================================================
define linkonce_odr i32 @text_io__c_fwrite_s3823014960(i64 %p0, i32 %p1, i32 %p2, i64 %p3) {
entry:
  %pointer_s280 = alloca i64
  %size_s281 = alloca i32
  %count_s282 = alloca i32
  %stream_s283 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L562, label %L561, !prof !1  ; stack extent probe
L561:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L562
L562:
  store i64 %p0, ptr %pointer_s280
  store i32 %p1, ptr %size_s281
  store i32 %p2, ptr %count_s282
  store i64 %p3, ptr %stream_s283
  ; [turboada-runtime.ada:294:5]
  ; RETURN from C_Fwrite
  ; apply INTEGER (type conversion)
  ; apply C_Fwrite_Raw (function)
  %t5 = load i64, ptr %pointer_s280
  ; apply C_Size (type conversion)
  %t6 = load i32, ptr %size_s281
  %t9 = sext i32 %t6 to i64
  %t10 = sext i32 0 to i64
  %t11 = icmp sge i64 %t9, %t10
  %t12 = icmp sle i64 %t9, 9223372036854775807
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L564, label %L563, !prof !1
L563:
  br label %L565
L565:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L564:
  %t15 = sext i32 %t6 to i64
  ; apply C_Size (type conversion)
  %t16 = load i32, ptr %count_s282
  %t19 = sext i32 %t16 to i64
  %t20 = sext i32 0 to i64
  %t21 = icmp sge i64 %t19, %t20
  %t22 = icmp sle i64 %t19, 9223372036854775807
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L567, label %L566, !prof !1
L566:
  br label %L565  ; bound check
L567:
  %t24 = sext i32 %t16 to i64
  %t25 = load i64, ptr %stream_s283
  %t26 = call i64 @fwrite(i64 %t5, i64 %t15, i64 %t24, i64 %t25)
  %t29 = sext i32 -2147483648 to i64
  %t30 = sext i32 2147483647 to i64
  %t31 = icmp sge i64 %t26, %t29
  %t32 = icmp sle i64 %t26, %t30
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L569, label %L568, !prof !1
L568:
  br label %L565  ; bound check
L569:
  %t34 = trunc i64 %t26 to i32
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t34
}


; ============================================================
; FUNCTION C_Ftell
  ; [turboada-runtime.ada:297:3]
; ============================================================
define linkonce_odr i32 @text_io__c_ftell_s3478564698(i64 %p0) {
entry:
  %stream_s284 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L571, label %L570, !prof !1  ; stack extent probe
L570:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L571
L571:
  store i64 %p0, ptr %stream_s284
  ; [turboada-runtime.ada:299:5]
  ; RETURN from C_Ftell
  ; apply INTEGER (type conversion)
  ; apply C_Ftell_Raw (function)
  %t5 = load i64, ptr %stream_s284
  %t6 = call i64 @ftell(i64 %t5)
  %t9 = sext i32 -2147483648 to i64
  %t10 = sext i32 2147483647 to i64
  %t11 = icmp sge i64 %t6, %t9
  %t12 = icmp sle i64 %t6, %t10
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L573, label %L572, !prof !1
L572:
  br label %L574
L574:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L573:
  %t15 = trunc i64 %t6 to i32
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t15
}


; ============================================================
; FUNCTION C_Fseek
  ; [turboada-runtime.ada:302:3]
; ============================================================
define linkonce_odr i32 @text_io__c_fseek_s2688204228(i64 %p0, i32 %p1, i32 %p2) {
entry:
  %stream_s285 = alloca i64
  %offset_s286 = alloca i32
  %whence_s287 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L576, label %L575, !prof !1  ; stack extent probe
L575:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L576
L576:
  store i64 %p0, ptr %stream_s285
  store i32 %p1, ptr %offset_s286
  store i32 %p2, ptr %whence_s287
  ; [turboada-runtime.ada:304:5]
  ; RETURN from C_Fseek
  ; apply C_Fseek_Raw (function)
  %t5 = load i64, ptr %stream_s285
  ; apply C_Long (type conversion)
  %t6 = load i32, ptr %offset_s286
  ; bound check omitted: the operands confine the value to C_Long
  %t7 = sext i32 %t6 to i64
  %t8 = load i32, ptr %whence_s287
  %t9 = call i32 @fseek(i64 %t5, i64 %t7, i32 %t8)
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t9
}


; ============================================================
; FUNCTION C_Memchr
  ; [turboada-runtime.ada:307:3]
; ============================================================
; FUNCTION C_Strlen
  ; [turboada-runtime.ada:312:3]
; ============================================================
; PROCEDURE To_C_String
  ; [turboada-runtime.ada:317:3]
; ============================================================
; FUNCTION Open_Mode_String
  ; [turboada-runtime.ada:326:3]
; ============================================================
; PROCEDURE Reset_Position
  ; [turboada-runtime.ada:334:3]
; ============================================================
define linkonce_odr void @text_io__reset_position_s2701081346(i32 %p0) {
entry:
  %table_slot_s300 = alloca i32
  store i32 %p0, ptr %table_slot_s300
  ; [turboada-runtime.ada:336:7]
  ; ASSIGN .Col :=
  %t6 = load i32, ptr %table_slot_s300
  %index.below.first = icmp slt i32 %t6, 0
  %index.above.last = icmp sgt i32 %t6, 99
  %t9 = or i1 %index.below.first, %index.above.last
  br i1 %t9, label %L629, label %L630, !prof !0
L629:
  br label %L631
L631:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; index check failed
  unreachable
L630:
  %t11 = zext i32 %t6 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t11  ; &A (I) (composite component)
  %t13 = getelementptr i8, ptr %a.elt.addr, i64 1298  ; field
  %t14 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t14, ptr %t13  ; assignment
  ; [turboada-runtime.ada:337:7]
  ; ASSIGN .Line :=
  %t16 = load i32, ptr %table_slot_s300
  %index.below.first.17 = icmp slt i32 %t16, 0
  %index.above.last.18 = icmp sgt i32 %t16, 99
  %t19 = or i1 %index.below.first.17, %index.above.last.18
  br i1 %t19, label %L632, label %L633, !prof !0
L632:
  br label %L631  ; index check failed
L633:
  %t20 = zext i32 %t16 to i64
  %a.elt.addr.21 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t20  ; &A (I) (composite component)
  %t22 = getelementptr i8, ptr %a.elt.addr.21, i64 1302  ; field
  %t23 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t23, ptr %t22  ; assignment
  ; [turboada-runtime.ada:338:7]
  ; ASSIGN .Page :=
  %t25 = load i32, ptr %table_slot_s300
  %index.below.first.26 = icmp slt i32 %t25, 0
  %index.above.last.27 = icmp sgt i32 %t25, 99
  %t28 = or i1 %index.below.first.26, %index.above.last.27
  br i1 %t28, label %L634, label %L635, !prof !0
L634:
  br label %L631  ; index check failed
L635:
  %t29 = zext i32 %t25 to i64
  %a.elt.addr.30 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t29  ; &A (I) (composite component)
  %t31 = getelementptr i8, ptr %a.elt.addr.30, i64 1306  ; field
  %t32 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t32, ptr %t31  ; assignment
  ; [turboada-runtime.ada:339:7]
  ; ASSIGN .Line_Length :=
  %t34 = load i32, ptr %table_slot_s300
  %index.below.first.35 = icmp slt i32 %t34, 0
  %index.above.last.36 = icmp sgt i32 %t34, 99
  %t37 = or i1 %index.below.first.35, %index.above.last.36
  br i1 %t37, label %L636, label %L637, !prof !0
L636:
  br label %L631  ; index check failed
L637:
  %t38 = zext i32 %t34 to i64
  %a.elt.addr.39 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t38  ; &A (I) (composite component)
  %t40 = getelementptr i8, ptr %a.elt.addr.39, i64 1310  ; field
  ; bound check omitted: the operands confine the value to Count
  store i16 0, ptr %t40  ; assignment
  ; [turboada-runtime.ada:340:7]
  ; ASSIGN .Page_Length :=
  %t43 = load i32, ptr %table_slot_s300
  %index.below.first.44 = icmp slt i32 %t43, 0
  %index.above.last.45 = icmp sgt i32 %t43, 99
  %t46 = or i1 %index.below.first.44, %index.above.last.45
  br i1 %t46, label %L638, label %L639, !prof !0
L638:
  br label %L631  ; index check failed
L639:
  %t47 = zext i32 %t43 to i64
  %a.elt.addr.48 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t47  ; &A (I) (composite component)
  %t49 = getelementptr i8, ptr %a.elt.addr.48, i64 1312  ; field
  ; bound check omitted: the operands confine the value to Count
  store i16 0, ptr %t49  ; assignment
  ; [turboada-runtime.ada:341:7]
  ; ASSIGN .Look_Count :=
  %t52 = load i32, ptr %table_slot_s300
  %index.below.first.53 = icmp slt i32 %t52, 0
  %index.above.last.54 = icmp sgt i32 %t52, 99
  %t55 = or i1 %index.below.first.53, %index.above.last.54
  br i1 %t55, label %L640, label %L641, !prof !0
L640:
  br label %L631  ; index check failed
L641:
  %t56 = zext i32 %t52 to i64
  %a.elt.addr.57 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t56  ; &A (I) (composite component)
  %t58 = getelementptr i8, ptr %a.elt.addr.57, i64 1347  ; field
  %t59 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t59, ptr %t58  ; assignment
  ; [turboada-runtime.ada:342:7]
  ; ASSIGN .Page_Active :=
  %t61 = load i32, ptr %table_slot_s300
  %index.below.first.62 = icmp slt i32 %t61, 0
  %index.above.last.63 = icmp sgt i32 %t61, 99
  %t64 = or i1 %index.below.first.62, %index.above.last.63
  br i1 %t64, label %L642, label %L643, !prof !0
L642:
  br label %L631  ; index check failed
L643:
  %t65 = zext i32 %t61 to i64
  %a.elt.addr.66 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t65  ; &A (I) (composite component)
  %t67 = getelementptr i8, ptr %a.elt.addr.66, i64 1351  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t67  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Init_Standard_File
  ; [turboada-runtime.ada:344:3]
; ============================================================
define linkonce_odr void @text_io__init_standard_file_s3954894561(i32 %p0, i64 %p1, i8 %p2) {
entry:
  %table_slot_s302 = alloca i32
  %stream_s303 = alloca i64
  %mode_s304 = alloca i8
  store i32 %p0, ptr %table_slot_s302
  store i64 %p1, ptr %stream_s303
  store i8 %p2, ptr %mode_s304
  ; [turboada-runtime.ada:346:7]
  ; ASSIGN .Stream :=
  %t6 = load i32, ptr %table_slot_s302
  %index.below.first = icmp slt i32 %t6, 0
  %index.above.last = icmp sgt i32 %t6, 99
  %t9 = or i1 %index.below.first, %index.above.last
  br i1 %t9, label %L646, label %L647, !prof !0
L646:
  br label %L648
L648:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; index check failed
  unreachable
L647:
  %t11 = zext i32 %t6 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t11  ; &A (I) (composite component)
  %t13 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t14 = load i64, ptr %stream_s303
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t14, ptr %t13  ; assignment
  ; [turboada-runtime.ada:347:7]
  ; ASSIGN .Mode :=
  %t16 = load i32, ptr %table_slot_s302
  %index.below.first.17 = icmp slt i32 %t16, 0
  %index.above.last.18 = icmp sgt i32 %t16, 99
  %t19 = or i1 %index.below.first.17, %index.above.last.18
  br i1 %t19, label %L649, label %L650, !prof !0
L649:
  br label %L648  ; index check failed
L650:
  %t20 = zext i32 %t16 to i64
  %a.elt.addr.21 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t20  ; &A (I) (composite component)
  %t22 = getelementptr i8, ptr %a.elt.addr.21, i64 8  ; field
  %t23 = load i8, ptr %mode_s304, !range !12
  ; bound check omitted: the operands confine the value to File_Mode
  store i8 %t23, ptr %t22  ; assignment
  ; [turboada-runtime.ada:348:7]
  ; ASSIGN .Is_Open :=
  %t25 = load i32, ptr %table_slot_s302
  %index.below.first.26 = icmp slt i32 %t25, 0
  %index.above.last.27 = icmp sgt i32 %t25, 99
  %t28 = or i1 %index.below.first.26, %index.above.last.27
  br i1 %t28, label %L651, label %L652, !prof !0
L651:
  br label %L648  ; index check failed
L652:
  %t29 = zext i32 %t25 to i64
  %a.elt.addr.30 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t29  ; &A (I) (composite component)
  %t31 = getelementptr i8, ptr %a.elt.addr.30, i64 9  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t31  ; assignment
  ; [turboada-runtime.ada:349:7]
  ; ASSIGN .Name_Length :=
  %t34 = load i32, ptr %table_slot_s302
  %index.below.first.35 = icmp slt i32 %t34, 0
  %index.above.last.36 = icmp sgt i32 %t34, 99
  %t37 = or i1 %index.below.first.35, %index.above.last.36
  br i1 %t37, label %L653, label %L654, !prof !0
L653:
  br label %L648  ; index check failed
L654:
  %t38 = zext i32 %t34 to i64
  %a.elt.addr.39 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t38  ; &A (I) (composite component)
  %t40 = getelementptr i8, ptr %a.elt.addr.39, i64 10  ; field
  %t41 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t41, ptr %t40  ; assignment
  ; [turboada-runtime.ada:350:7]
  ; ASSIGN .Form_Length :=
  %t43 = load i32, ptr %table_slot_s302
  %index.below.first.44 = icmp slt i32 %t43, 0
  %index.above.last.45 = icmp sgt i32 %t43, 99
  %t46 = or i1 %index.below.first.44, %index.above.last.45
  br i1 %t46, label %L655, label %L656, !prof !0
L655:
  br label %L648  ; index check failed
L656:
  %t47 = zext i32 %t43 to i64
  %a.elt.addr.48 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t47  ; &A (I) (composite component)
  %t49 = getelementptr i8, ptr %a.elt.addr.48, i64 1038  ; field
  %t50 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t50, ptr %t49  ; assignment
  ; [turboada-runtime.ada:351:7]
  ; ASSIGN .Is_Standard :=
  %t52 = load i32, ptr %table_slot_s302
  %index.below.first.53 = icmp slt i32 %t52, 0
  %index.above.last.54 = icmp sgt i32 %t52, 99
  %t55 = or i1 %index.below.first.53, %index.above.last.54
  br i1 %t55, label %L657, label %L658, !prof !0
L657:
  br label %L648  ; index check failed
L658:
  %t56 = zext i32 %t52 to i64
  %a.elt.addr.57 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t56  ; &A (I) (composite component)
  %t58 = getelementptr i8, ptr %a.elt.addr.57, i64 1314  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t58  ; assignment
  ; [turboada-runtime.ada:352:7]
  ; ASSIGN .Shared :=
  %t61 = load i32, ptr %table_slot_s302
  %index.below.first.62 = icmp slt i32 %t61, 0
  %index.above.last.63 = icmp sgt i32 %t61, 99
  %t64 = or i1 %index.below.first.62, %index.above.last.63
  br i1 %t64, label %L659, label %L660, !prof !0
L659:
  br label %L648  ; index check failed
L660:
  %t65 = zext i32 %t61 to i64
  %a.elt.addr.66 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t65  ; &A (I) (composite component)
  %t67 = getelementptr i8, ptr %a.elt.addr.66, i64 1352  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t67  ; assignment
  ; [turboada-runtime.ada:353:7]
  ; CALL Reset_Position
  ; apply Reset_Position (procedure)
  %t69 = load i32, ptr %table_slot_s302
  call void @text_io__reset_position_s2701081346(i32 %t69)
  ret void
}


; ============================================================
; PROCEDURE Init_Standard_Files
  ; [turboada-runtime.ada:355:3]
; ============================================================
define linkonce_odr void @text_io__init_standard_files_s3825267641() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L662, label %L661, !prof !1  ; stack extent probe
L661:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L662
L662:
  ; [turboada-runtime.ada:357:7]
  ; CALL Init_Standard_File
  ; apply Init_Standard_File (procedure)
  %t5 = add i32 0, 1
  %t6 = call i64 @__ada_stdin()
  call void @text_io__init_standard_file_s3954894561(i32 %t5, i64 %t6, i8 0)
  ; [turboada-runtime.ada:358:7]
  ; CALL Init_Standard_File
  ; apply Init_Standard_File (procedure)
  %t8 = add i32 0, 2
  %t9 = call i64 @__ada_stdout()
  call void @text_io__init_standard_file_s3954894561(i32 %t8, i64 %t9, i8 1)
  ; [turboada-runtime.ada:359:7]
  ; CALL Init_Standard_File
  ; apply Init_Standard_File (procedure)
  %t11 = add i32 0, 3
  %t12 = call i64 @__ada_stderr()
  call void @text_io__init_standard_file_s3954894561(i32 %t11, i64 %t12, i8 1)
  ret void
}


; ============================================================
; PROCEDURE Ensure_Init
  ; [turboada-runtime.ada:361:3]
; ============================================================
define linkonce_odr void @text_io__ensure_init_s3825267641() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L664, label %L663, !prof !1  ; stack extent probe
L663:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L664
L664:
  ; [turboada-runtime.ada:363:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr @text_io__initialized
  %t7 = icmp ne i8 %t5, 0
  %t8 = xor i1 %t7, 1
  %t6 = zext i1 %t8 to i8
  %t9 = icmp ne i8 %t6, 0
  br i1 %t9, label %L666, label %L667  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L666:
  ; [turboada-runtime.ada:364:9]
  ; CALL Init_Standard_Files
  ; apply Init_Standard_Files (procedure)
  call void @text_io__init_standard_files_s3825267641()
  ; [turboada-runtime.ada:365:9]
  ; ASSIGN Initialized :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr @text_io__initialized  ; assignment
  br label %L665
L667:
  br label %L665
  ; -- END IF
L665:
  ret void
}


; ============================================================
; FUNCTION Is_Open_Index
  ; [turboada-runtime.ada:368:3]
; ============================================================
define linkonce_odr i8 @text_io__is_open_index_s2599700347(i32 %p0) {
entry:
  %table_slot_s308 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L669, label %L668, !prof !1  ; stack extent probe
L668:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L669
L669:
  store i32 %p0, ptr %table_slot_s308
  ; [turboada-runtime.ada:370:7]
  ; CALL Ensure_Init
  ; apply Ensure_Init (procedure)
  call void @text_io__ensure_init_s3825267641()
  ; [turboada-runtime.ada:371:7]
  ; RETURN from Is_Open_Index
  %t5 = load i32, ptr %table_slot_s308
  %t6 = add i32 0, 1
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = load i32, ptr %table_slot_s308
  %t10 = add i32 0, 99
  %t11 = icmp sle i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t8, 0
  %t15 = icmp ne i8 %t12, 0
  %t13 = and i1 %t14, %t15
  %t16 = zext i1 %t13 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Landthen_check672
Landthen_check672:
  br i1 %t17, label %Landthen_right670, label %Landthen_done671
Landthen_right670:
  %t19 = load i32, ptr %table_slot_s308
  %index.below.first = icmp slt i32 %t19, 0
  %index.above.last = icmp sgt i32 %t19, 99
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L673, label %L674, !prof !0
L673:
  br label %L675
L675:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L674:
  %t24 = zext i32 %t19 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t24  ; &A (I) (composite component)
  %t26 = getelementptr i8, ptr %a.elt.addr, i64 9  ; field
  %t27 = load i8, ptr %t26  ; .Is_Open
  %t28 = icmp ne i8 %t27, 0
  br label %Landthen_merge676
Landthen_merge676:
  br label %Landthen_done671
Landthen_done671:
  %t29 = phi i1 [ false, %Landthen_check672 ], [ %t28, %Landthen_merge676 ]
  %t30 = zext i1 %t29 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t30
}


; ============================================================
; PROCEDURE Require_Open
  ; [turboada-runtime.ada:373:3]
; ============================================================
define linkonce_odr void @text_io__require_open_s2701081346(i32 %p0) {
entry:
  %table_slot_s310 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L678, label %L677, !prof !1  ; stack extent probe
L677:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L678
L678:
  store i32 %p0, ptr %table_slot_s310
  ; [turboada-runtime.ada:375:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open_Index (function)
  %t5 = load i32, ptr %table_slot_s310
  %t6 = call i8 @text_io__is_open_index_s2599700347(i32 %t5)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L680, label %L681  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L680:
  ; [turboada-runtime.ada:375:46]
  ; RAISE text_io__status_error
  %t11 = ptrtoint ptr @__exc.text_io__status_error to i64
  call void @__ada_raise(i64 %t11)  ; raise statement
  unreachable
L681:
  br label %L679
  ; -- END IF
L679:
  ret void
}


; ============================================================
; FUNCTION Same_External
  ; [turboada-runtime.ada:378:3]
; ============================================================
; FUNCTION Find_Open_By_Name
  ; [turboada-runtime.ada:385:3]
; ============================================================
; PROCEDURE Flush_External
  ; [turboada-runtime.ada:392:3]
; ============================================================
; FUNCTION Open_Temporary
  ; [turboada-runtime.ada:402:3]
; ============================================================
; PROCEDURE Append_Number (nested)
  ; [turboada-runtime.ada:415:5]
; ============================================================
; PROCEDURE Create
  ; [turboada-runtime.ada:468:3]
; ============================================================
; PROCEDURE Open
  ; [turboada-runtime.ada:509:3]
; ============================================================
; PROCEDURE Close
  ; [turboada-runtime.ada:582:3]
; ============================================================
; PROCEDURE Delete
  ; [turboada-runtime.ada:621:3]
; ============================================================
; PROCEDURE Reset
  ; [turboada-runtime.ada:641:3]
; ============================================================
; PROCEDURE Reset
  ; [turboada-runtime.ada:693:3]
; ============================================================
; FUNCTION Mode
  ; [turboada-runtime.ada:697:3]
; ============================================================
; FUNCTION Name
  ; [turboada-runtime.ada:703:3]
; ============================================================
; FUNCTION Form
  ; [turboada-runtime.ada:712:3]
; ============================================================
; FUNCTION Is_Open
  ; [turboada-runtime.ada:721:3]
; ============================================================
; PROCEDURE Set_Input
  ; [turboada-runtime.ada:725:3]
; ============================================================
; PROCEDURE Set_Output
  ; [turboada-runtime.ada:731:3]
; ============================================================
; PROCEDURE Set_Error
  ; [turboada-runtime.ada:737:3]
; ============================================================
; FUNCTION Standard_Input
  ; [turboada-runtime.ada:743:3]
; ============================================================
; FUNCTION Standard_Output
  ; [turboada-runtime.ada:747:3]
; ============================================================
; FUNCTION Standard_Error
  ; [turboada-runtime.ada:751:3]
; ============================================================
; FUNCTION Current_Input
  ; [turboada-runtime.ada:755:3]
; ============================================================
; FUNCTION Current_Output
  ; [turboada-runtime.ada:759:3]
; ============================================================
; FUNCTION Current_Error
  ; [turboada-runtime.ada:763:3]
; ============================================================
; PROCEDURE Flush
  ; [turboada-runtime.ada:767:3]
; ============================================================
; PROCEDURE Flush
  ; [turboada-runtime.ada:775:3]
; ============================================================
; PROCEDURE Set_Line_Length
  ; [turboada-runtime.ada:779:3]
; ============================================================
; PROCEDURE Set_Line_Length
  ; [turboada-runtime.ada:786:3]
; ============================================================
; PROCEDURE Set_Page_Length
  ; [turboada-runtime.ada:790:3]
; ============================================================
; PROCEDURE Set_Page_Length
  ; [turboada-runtime.ada:797:3]
; ============================================================
; FUNCTION Line_Length
  ; [turboada-runtime.ada:801:3]
; ============================================================
; FUNCTION Line_Length
  ; [turboada-runtime.ada:808:3]
; ============================================================
; FUNCTION Page_Length
  ; [turboada-runtime.ada:812:3]
; ============================================================
; FUNCTION Page_Length
  ; [turboada-runtime.ada:819:3]
; ============================================================
; PROCEDURE Raw_Put
  ; [turboada-runtime.ada:823:3]
; ============================================================
define linkonce_odr void @text_io__raw_put_s3593564459(i32 %p0, i32 %p1) {
entry:
  %table_slot_s399 = alloca i32
  %c_s400 = alloca i32
  %dummy_s401 = alloca i32
  %saved_s402 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1347, label %L1346, !prof !1  ; stack extent probe
L1346:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1347
L1347:
  store i32 %p0, ptr %table_slot_s399
  store i32 %p1, ptr %c_s400
  ; [turboada-runtime.ada:824:5]
  ; VAR Dummy : i32
  ; [turboada-runtime.ada:825:5]
  ; VAR Saved : i32
  ; [turboada-runtime.ada:827:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i32, ptr %table_slot_s399
  %index.below.first = icmp slt i32 %t6, 0
  %index.above.last = icmp sgt i32 %t6, 99
  %t9 = or i1 %index.below.first, %index.above.last
  br i1 %t9, label %L1349, label %L1350, !prof !0
L1349:
  br label %L1351
L1351:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; index check failed
  unreachable
L1350:
  %t11 = zext i32 %t6 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t11  ; &A (I) (composite component)
  %t13 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Stream
  %t16 = icmp ne i64 %t14, 0
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1352, label %L1353  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1352:
  ; [turboada-runtime.ada:828:9]
  ; IF statement
  ; -- evaluate condition
  %t20 = load i32, ptr %table_slot_s399
  %index.below.first.21 = icmp slt i32 %t20, 0
  %index.above.last.22 = icmp sgt i32 %t20, 99
  %t23 = or i1 %index.below.first.21, %index.above.last.22
  br i1 %t23, label %L1355, label %L1356, !prof !0
L1355:
  br label %L1351  ; index check failed
L1356:
  %t24 = zext i32 %t20 to i64
  %a.elt.addr.25 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t24  ; &A (I) (composite component)
  %t26 = getelementptr i8, ptr %a.elt.addr.25, i64 1352  ; field
  %t27 = load i8, ptr %t26  ; .Shared
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L1357, label %L1358  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1357:
  ; [turboada-runtime.ada:829:11]
  ; ASSIGN Saved :=
  ; apply C_Ftell (function)
  %t30 = load i32, ptr %table_slot_s399
  %index.below.first.31 = icmp slt i32 %t30, 0
  %index.above.last.32 = icmp sgt i32 %t30, 99
  %t33 = or i1 %index.below.first.31, %index.above.last.32
  br i1 %t33, label %L1359, label %L1360, !prof !0
L1359:
  br label %L1351  ; index check failed
L1360:
  %t34 = zext i32 %t30 to i64
  %a.elt.addr.35 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t34  ; &A (I) (composite component)
  %t36 = getelementptr i8, ptr %a.elt.addr.35, i64 0  ; field
  %t37 = load i64, ptr %t36  ; .Stream
  %t38 = call i32 @text_io__c_ftell_s3478564698(i64 %t37)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t38, ptr %saved_s402  ; assignment
  ; [turboada-runtime.ada:830:11]
  ; ASSIGN Dummy :=
  ; apply C_Fseek (function)
  %t41 = load i32, ptr %table_slot_s399
  %index.below.first.42 = icmp slt i32 %t41, 0
  %index.above.last.43 = icmp sgt i32 %t41, 99
  %t44 = or i1 %index.below.first.42, %index.above.last.43
  br i1 %t44, label %L1361, label %L1362, !prof !0
L1361:
  br label %L1351  ; index check failed
L1362:
  %t45 = zext i32 %t41 to i64
  %a.elt.addr.46 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t45  ; &A (I) (composite component)
  %t47 = getelementptr i8, ptr %a.elt.addr.46, i64 0  ; field
  %t48 = load i64, ptr %t47  ; .Stream
  %t50 = load i32, ptr %table_slot_s399
  %index.below.first.51 = icmp slt i32 %t50, 0
  %index.above.last.52 = icmp sgt i32 %t50, 99
  %t53 = or i1 %index.below.first.51, %index.above.last.52
  br i1 %t53, label %L1363, label %L1364, !prof !0
L1363:
  br label %L1351  ; index check failed
L1364:
  %t54 = zext i32 %t50 to i64
  %a.elt.addr.55 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t54  ; &A (I) (composite component)
  %t56 = getelementptr i8, ptr %a.elt.addr.55, i64 1353  ; field
  %t57 = load i32, ptr %t56  ; .Write_Pos
  %t58 = add i32 0, 0
  %t59 = call i32 @text_io__c_fseek_s2688204228(i64 %t48, i32 %t57, i32 %t58)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t59, ptr %dummy_s401  ; assignment
  ; [turboada-runtime.ada:831:11]
  ; ASSIGN Dummy :=
  ; apply C_Fputc (function)
  %t61 = load i32, ptr %c_s400
  %t63 = load i32, ptr %table_slot_s399
  %index.below.first.64 = icmp slt i32 %t63, 0
  %index.above.last.65 = icmp sgt i32 %t63, 99
  %t66 = or i1 %index.below.first.64, %index.above.last.65
  br i1 %t66, label %L1365, label %L1366, !prof !0
L1365:
  br label %L1351  ; index check failed
L1366:
  %t67 = zext i32 %t63 to i64
  %a.elt.addr.68 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t67  ; &A (I) (composite component)
  %t69 = getelementptr i8, ptr %a.elt.addr.68, i64 0  ; field
  %t70 = load i64, ptr %t69  ; .Stream
  %t71 = call i32 @fputc(i32 %t61, i64 %t70)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t71, ptr %dummy_s401  ; assignment
  ; [turboada-runtime.ada:832:11]
  ; ASSIGN .Write_Pos :=
  %t74 = load i32, ptr %table_slot_s399
  %index.below.first.75 = icmp slt i32 %t74, 0
  %index.above.last.76 = icmp sgt i32 %t74, 99
  %t77 = or i1 %index.below.first.75, %index.above.last.76
  br i1 %t77, label %L1367, label %L1368, !prof !0
L1367:
  br label %L1351  ; index check failed
L1368:
  %t78 = zext i32 %t74 to i64
  %a.elt.addr.79 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t78  ; &A (I) (composite component)
  %t80 = getelementptr i8, ptr %a.elt.addr.79, i64 1353  ; field
  %t82 = load i32, ptr %table_slot_s399
  %index.below.first.83 = icmp slt i32 %t82, 0
  %index.above.last.84 = icmp sgt i32 %t82, 99
  %t85 = or i1 %index.below.first.83, %index.above.last.84
  br i1 %t85, label %L1369, label %L1370, !prof !0
L1369:
  br label %L1351  ; index check failed
L1370:
  %t86 = zext i32 %t82 to i64
  %a.elt.addr.87 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t86  ; &A (I) (composite component)
  %t88 = getelementptr i8, ptr %a.elt.addr.87, i64 1353  ; field
  %t89 = load i32, ptr %t88  ; .Write_Pos
  %t90 = add i32 0, 1
  %t92 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t89, i32 %t90)
  %t93 = extractvalue {i32, i1} %t92, 0
  %t94 = extractvalue {i32, i1} %t92, 1
  br i1 %t94, label %L1371, label %L1372, !prof !0
L1371:
  br label %L1351  ; arithmetic overflow
L1372:
  store i32 %t93, ptr %t80  ; assignment
  ; [turboada-runtime.ada:833:11]
  ; ASSIGN Dummy :=
  ; apply C_Fflush (function)
  %t96 = load i32, ptr %table_slot_s399
  %index.below.first.97 = icmp slt i32 %t96, 0
  %index.above.last.98 = icmp sgt i32 %t96, 99
  %t99 = or i1 %index.below.first.97, %index.above.last.98
  br i1 %t99, label %L1373, label %L1374, !prof !0
L1373:
  br label %L1351  ; index check failed
L1374:
  %t100 = zext i32 %t96 to i64
  %a.elt.addr.101 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t100  ; &A (I) (composite component)
  %t102 = getelementptr i8, ptr %a.elt.addr.101, i64 0  ; field
  %t103 = load i64, ptr %t102  ; .Stream
  %t104 = call i32 @fflush(i64 %t103)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t104, ptr %dummy_s401  ; assignment
  ; [turboada-runtime.ada:834:11]
  ; ASSIGN Dummy :=
  ; apply C_Fseek (function)
  %t107 = load i32, ptr %table_slot_s399
  %index.below.first.108 = icmp slt i32 %t107, 0
  %index.above.last.109 = icmp sgt i32 %t107, 99
  %t110 = or i1 %index.below.first.108, %index.above.last.109
  br i1 %t110, label %L1375, label %L1376, !prof !0
L1375:
  br label %L1351  ; index check failed
L1376:
  %t111 = zext i32 %t107 to i64
  %a.elt.addr.112 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t111  ; &A (I) (composite component)
  %t113 = getelementptr i8, ptr %a.elt.addr.112, i64 0  ; field
  %t114 = load i64, ptr %t113  ; .Stream
  %t115 = load i32, ptr %saved_s402
  %t116 = add i32 0, 0
  %t117 = call i32 @text_io__c_fseek_s2688204228(i64 %t114, i32 %t115, i32 %t116)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t117, ptr %dummy_s401  ; assignment
  br label %L1354
L1358:
  ; -- ELSE branch
  ; [turboada-runtime.ada:836:11]
  ; ASSIGN Dummy :=
  ; apply C_Fputc (function)
  %t119 = load i32, ptr %c_s400
  %t121 = load i32, ptr %table_slot_s399
  %index.below.first.122 = icmp slt i32 %t121, 0
  %index.above.last.123 = icmp sgt i32 %t121, 99
  %t124 = or i1 %index.below.first.122, %index.above.last.123
  br i1 %t124, label %L1377, label %L1378, !prof !0
L1377:
  br label %L1351  ; index check failed
L1378:
  %t125 = zext i32 %t121 to i64
  %a.elt.addr.126 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t125  ; &A (I) (composite component)
  %t127 = getelementptr i8, ptr %a.elt.addr.126, i64 0  ; field
  %t128 = load i64, ptr %t127  ; .Stream
  %t129 = call i32 @fputc(i32 %t119, i64 %t128)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t129, ptr %dummy_s401  ; assignment
  br label %L1354
  ; -- END IF
L1354:
  br label %L1348
L1353:
  br label %L1348
  ; -- END IF
L1348:
  ret void
}


; ============================================================
; PROCEDURE Raw_Write
  ; [turboada-runtime.ada:840:3]
; ============================================================
define linkonce_odr void @text_io__raw_write_s3132480974(i32 %p0, {ptr, ptr} %p1) {
entry:
  %table_slot_s404 = alloca i32
  %item_s405 = alloca {ptr, ptr}
  %dummy_s406 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1380, label %L1379, !prof !1  ; stack extent probe
L1379:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1380
L1380:
  store i32 %p0, ptr %table_slot_s404
  store {ptr, ptr} %p1, ptr %item_s405
  ; [turboada-runtime.ada:841:5]
  ; VAR Dummy : i32
  ; [turboada-runtime.ada:843:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i32, ptr %table_slot_s404
  %index.below.first = icmp slt i32 %t6, 0
  %index.above.last = icmp sgt i32 %t6, 99
  %t9 = or i1 %index.below.first, %index.above.last
  br i1 %t9, label %L1382, label %L1383, !prof !0
L1382:
  br label %L1384
L1384:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; index check failed
  unreachable
L1383:
  %t11 = zext i32 %t6 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t11  ; &A (I) (composite component)
  %t13 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Stream
  %t16 = icmp ne i64 %t14, 0
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1385, label %L1386  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1385:
  ; [turboada-runtime.ada:844:9]
  ; ASSIGN Dummy :=
  ; apply C_Fwrite (function)
  %t20 = load {ptr, ptr}, ptr %item_s405
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %t19 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t22 = add i32 0, 1
  %t24 = load {ptr, ptr}, ptr %item_s405
  %a.bounds = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t38 = sext i32 -2147483648 to i64
  %t39 = sext i32 2147483647 to i64
  %t40 = icmp sge i64 %t35, %t38
  %t41 = icmp sle i64 %t35, %t39
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L1388, label %L1387, !prof !1
L1387:
  br label %L1384  ; bound check
L1388:
  %t43 = trunc i64 %t35 to i32
  %t45 = load i32, ptr %table_slot_s404
  %index.below.first.46 = icmp slt i32 %t45, 0
  %index.above.last.47 = icmp sgt i32 %t45, 99
  %t48 = or i1 %index.below.first.46, %index.above.last.47
  br i1 %t48, label %L1389, label %L1390, !prof !0
L1389:
  br label %L1384  ; index check failed
L1390:
  %t49 = zext i32 %t45 to i64
  %a.elt.addr.50 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t49  ; &A (I) (composite component)
  %t51 = getelementptr i8, ptr %a.elt.addr.50, i64 0  ; field
  %t52 = load i64, ptr %t51  ; .Stream
  %t53 = call i32 @text_io__c_fwrite_s3823014960(i64 %t19, i32 %t22, i32 %t43, i64 %t52)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t53, ptr %dummy_s406  ; assignment
  br label %L1381
L1386:
  br label %L1381
  ; -- END IF
L1381:
  ret void
}


; ============================================================
; FUNCTION Peek_N
  ; [turboada-runtime.ada:847:3]
; ============================================================
define linkonce_odr i32 @text_io__peek_n_s2543523244(i32 %p0, i32 %p1) {
entry:
  %table_slot_s408 = alloca i32
  %n_s409 = alloca i32
  %c_s410 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1392, label %L1391, !prof !1  ; stack extent probe
L1391:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1392
L1392:
  store i32 %p0, ptr %table_slot_s408
  store i32 %p1, ptr %n_s409
  ; [turboada-runtime.ada:848:5]
  ; VAR C : i32
  ; [turboada-runtime.ada:850:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1393
  ; -- loop header (L1393)
L1393:
  ; -- WHILE condition
  %t7 = load i32, ptr %table_slot_s408
  %index.below.first = icmp slt i32 %t7, 0
  %index.above.last = icmp sgt i32 %t7, 99
  %t10 = or i1 %index.below.first, %index.above.last
  br i1 %t10, label %L1396, label %L1397, !prof !0
L1396:
  br label %L1398
L1398:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; index check failed
  unreachable
L1397:
  %t12 = zext i32 %t7 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t12  ; &A (I) (composite component)
  %t14 = getelementptr i8, ptr %a.elt.addr, i64 1347  ; field
  %t15 = load i32, ptr %t14  ; .Look_Count
  %t16 = load i32, ptr %n_s409
  %t17 = icmp sle i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L1394, label %L1395  ; WHILE cond -> body/exit
  ; -- loop body (L1394)
L1394:
  ; [turboada-runtime.ada:851:9]
  ; IF statement
  ; -- evaluate condition
  %t21 = load i32, ptr %table_slot_s408
  %index.below.first.22 = icmp slt i32 %t21, 0
  %index.above.last.23 = icmp sgt i32 %t21, 99
  %t24 = or i1 %index.below.first.22, %index.above.last.23
  br i1 %t24, label %L1400, label %L1401, !prof !0
L1400:
  br label %L1398  ; index check failed
L1401:
  %t25 = zext i32 %t21 to i64
  %a.elt.addr.26 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t25  ; &A (I) (composite component)
  %t27 = getelementptr i8, ptr %a.elt.addr.26, i64 0  ; field
  %t28 = load i64, ptr %t27  ; .Stream
  %t30 = icmp ne i64 %t28, 0
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L1402, label %L1403  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1402:
  ; [turboada-runtime.ada:852:11]
  ; ASSIGN C :=
  ; apply C_Fgetc (function)
  %t34 = load i32, ptr %table_slot_s408
  %index.below.first.35 = icmp slt i32 %t34, 0
  %index.above.last.36 = icmp sgt i32 %t34, 99
  %t37 = or i1 %index.below.first.35, %index.above.last.36
  br i1 %t37, label %L1404, label %L1405, !prof !0
L1404:
  br label %L1398  ; index check failed
L1405:
  %t38 = zext i32 %t34 to i64
  %a.elt.addr.39 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t38  ; &A (I) (composite component)
  %t40 = getelementptr i8, ptr %a.elt.addr.39, i64 0  ; field
  %t41 = load i64, ptr %t40  ; .Stream
  %t42 = call i32 @fgetc(i64 %t41)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t42, ptr %c_s410  ; assignment
  br label %L1399
L1403:
  ; -- ELSE branch
  ; [turboada-runtime.ada:854:11]
  ; ASSIGN C :=
  %t44 = add i32 0, 1
  %t47 = sub nsw i32 0, %t44  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t47, ptr %c_s410  ; assignment
  br label %L1399
  ; -- END IF
L1399:
  ; [turboada-runtime.ada:856:9]
  ; ASSIGN indexed/slice :=
  %t50 = load i32, ptr %table_slot_s408
  %index.below.first.51 = icmp slt i32 %t50, 0
  %index.above.last.52 = icmp sgt i32 %t50, 99
  %t53 = or i1 %index.below.first.51, %index.above.last.52
  br i1 %t53, label %L1406, label %L1407, !prof !0
L1406:
  br label %L1398  ; index check failed
L1407:
  %t54 = zext i32 %t50 to i64
  %a.elt.addr.55 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t54  ; &A (I) (composite component)
  %t56 = getelementptr i8, ptr %a.elt.addr.55, i64 1315  ; field
  %t58 = load i32, ptr %table_slot_s408
  %index.below.first.59 = icmp slt i32 %t58, 0
  %index.above.last.60 = icmp sgt i32 %t58, 99
  %t61 = or i1 %index.below.first.59, %index.above.last.60
  br i1 %t61, label %L1408, label %L1409, !prof !0
L1408:
  br label %L1398  ; index check failed
L1409:
  %t62 = zext i32 %t58 to i64
  %a.elt.addr.63 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t62  ; &A (I) (composite component)
  %t64 = getelementptr i8, ptr %a.elt.addr.63, i64 1347  ; field
  %t65 = load i32, ptr %t64  ; .Look_Count
  %index.below.first.66 = icmp slt i32 %t65, 0
  %index.above.last.67 = icmp sgt i32 %t65, 7
  %t68 = or i1 %index.below.first.66, %index.above.last.67
  br i1 %t68, label %L1410, label %L1411, !prof !0
L1410:
  br label %L1398  ; index check failed
L1411:
  %t69 = zext i32 %t65 to i64
  %a.elt.addr.70 = getelementptr inbounds i32, ptr %t56, i64 %t69  ; &A (I)
  %t71 = load i32, ptr %c_s410
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t71, ptr %a.elt.addr.70  ; assignment
  ; [turboada-runtime.ada:857:9]
  ; ASSIGN .Look_Count :=
  %t73 = load i32, ptr %table_slot_s408
  %index.below.first.74 = icmp slt i32 %t73, 0
  %index.above.last.75 = icmp sgt i32 %t73, 99
  %t76 = or i1 %index.below.first.74, %index.above.last.75
  br i1 %t76, label %L1412, label %L1413, !prof !0
L1412:
  br label %L1398  ; index check failed
L1413:
  %t77 = zext i32 %t73 to i64
  %a.elt.addr.78 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t77  ; &A (I) (composite component)
  %t79 = getelementptr i8, ptr %a.elt.addr.78, i64 1347  ; field
  %t81 = load i32, ptr %table_slot_s408
  %index.below.first.82 = icmp slt i32 %t81, 0
  %index.above.last.83 = icmp sgt i32 %t81, 99
  %t84 = or i1 %index.below.first.82, %index.above.last.83
  br i1 %t84, label %L1414, label %L1415, !prof !0
L1414:
  br label %L1398  ; index check failed
L1415:
  %t85 = zext i32 %t81 to i64
  %a.elt.addr.86 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t85  ; &A (I) (composite component)
  %t87 = getelementptr i8, ptr %a.elt.addr.86, i64 1347  ; field
  %t88 = load i32, ptr %t87  ; .Look_Count
  %t89 = add i32 0, 1
  %t91 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t88, i32 %t89)
  %t92 = extractvalue {i32, i1} %t91, 0
  %t93 = extractvalue {i32, i1} %t91, 1
  br i1 %t93, label %L1416, label %L1417, !prof !0
L1416:
  br label %L1398  ; arithmetic overflow
L1417:
  store i32 %t92, ptr %t79  ; assignment
  ; -- back to loop header
  br label %L1393
  ; -- END LOOP (L1395)
L1395:
  ; [turboada-runtime.ada:859:7]
  ; RETURN from Peek_N
  %t95 = load i32, ptr %table_slot_s408
  %index.below.first.96 = icmp slt i32 %t95, 0
  %index.above.last.97 = icmp sgt i32 %t95, 99
  %t98 = or i1 %index.below.first.96, %index.above.last.97
  br i1 %t98, label %L1418, label %L1419, !prof !0
L1418:
  br label %L1398  ; index check failed
L1419:
  %t99 = zext i32 %t95 to i64
  %a.elt.addr.100 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t99  ; &A (I) (composite component)
  %t101 = getelementptr i8, ptr %a.elt.addr.100, i64 1315  ; field
  %t102 = load i32, ptr %n_s409
  %index.below.first.103 = icmp slt i32 %t102, 0
  %index.above.last.104 = icmp sgt i32 %t102, 7
  %t105 = or i1 %index.below.first.103, %index.above.last.104
  br i1 %t105, label %L1420, label %L1421, !prof !0
L1420:
  br label %L1398  ; index check failed
L1421:
  %t106 = zext i32 %t102 to i64
  %a.elt.addr.107 = getelementptr inbounds i32, ptr %t101, i64 %t106  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.107  ; A (I)
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %a.elt
}


; ============================================================
; FUNCTION Raw_Peek
  ; [turboada-runtime.ada:861:3]
; ============================================================
define linkonce_odr i32 @text_io__raw_peek_s2598070833(i32 %p0) {
entry:
  %table_slot_s412 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1423, label %L1422, !prof !1  ; stack extent probe
L1422:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1423
L1423:
  store i32 %p0, ptr %table_slot_s412
  ; [turboada-runtime.ada:863:7]
  ; RETURN from Raw_Peek
  ; apply Peek_N (function)
  %t5 = load i32, ptr %table_slot_s412
  %t6 = add i32 0, 0
  %t7 = call i32 @text_io__peek_n_s2543523244(i32 %t5, i32 %t6)
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t7
}


; ============================================================
; FUNCTION Raw_Get
  ; [turboada-runtime.ada:865:3]
; ============================================================
define linkonce_odr i32 @text_io__raw_get_s2598070833(i32 %p0) {
entry:
  %table_slot_s414 = alloca i32
  %c_s415 = alloca i32
  %k_s416 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1425, label %L1424, !prof !1  ; stack extent probe
L1424:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1425
L1425:
  store i32 %p0, ptr %table_slot_s414
  ; [turboada-runtime.ada:866:5]
  ; VAR C : i32
  ; apply Peek_N (function)
  %t5 = load i32, ptr %table_slot_s414
  %t6 = add i32 0, 0
  %t7 = call i32 @text_io__peek_n_s2543523244(i32 %t5, i32 %t6)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %c_s415
  ; [turboada-runtime.ada:868:7]
  ; FOR K IN  ... LOOP
  ; -- storage for loop parameter K
  ; -- compute range bounds
  %t8 = add i32 0, 1
  %t10 = load i32, ptr %table_slot_s414
  %index.below.first = icmp slt i32 %t10, 0
  %index.above.last = icmp sgt i32 %t10, 99
  %t13 = or i1 %index.below.first, %index.above.last
  br i1 %t13, label %L1426, label %L1427, !prof !0
L1426:
  br label %L1428
L1428:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index check failed
  unreachable
L1427:
  %t15 = zext i32 %t10 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t15  ; &A (I) (composite component)
  %t17 = getelementptr i8, ptr %a.elt.addr, i64 1347  ; field
  %t18 = load i32, ptr %t17  ; .Look_Count
  %t19 = add i32 0, 1
  %t21 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t18, i32 %t19)
  %t22 = extractvalue {i32, i1} %t21, 0
  %t23 = extractvalue {i32, i1} %t21, 1
  br i1 %t23, label %L1429, label %L1430, !prof !0
L1429:
  br label %L1428  ; arithmetic overflow
L1430:
  ; -- loop.entry: no iteration at all if the range is null
  %K.range.null = icmp sgt i32 %t8, %t22
  br i1 %K.range.null, label %L1434, label %L1431, !prof !5  ; -> loop.exit / loop.init
L1431:
  store i32 %t8, ptr %k_s416
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1432
L1432:
  %t26 = load i32, ptr %k_s416
  ; [turboada-runtime.ada:869:9]
  ; ASSIGN indexed/slice :=
  %t28 = load i32, ptr %table_slot_s414
  %index.below.first.29 = icmp slt i32 %t28, 0
  %index.above.last.30 = icmp sgt i32 %t28, 99
  %t31 = or i1 %index.below.first.29, %index.above.last.30
  br i1 %t31, label %L1435, label %L1436, !prof !0
L1435:
  br label %L1428  ; index check failed
L1436:
  %t32 = zext i32 %t28 to i64
  %a.elt.addr.33 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t32  ; &A (I) (composite component)
  %t34 = getelementptr i8, ptr %a.elt.addr.33, i64 1315  ; field
  %t35 = load i32, ptr %k_s416
  %t36 = add i32 0, 1
  %t38 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L1437, label %L1438, !prof !0
L1437:
  br label %L1428  ; arithmetic overflow
L1438:
  %index.below.first.41 = icmp slt i32 %t39, 0
  %index.above.last.42 = icmp sgt i32 %t39, 7
  %t43 = or i1 %index.below.first.41, %index.above.last.42
  br i1 %t43, label %L1439, label %L1440, !prof !0
L1439:
  br label %L1428  ; index check failed
L1440:
  %t44 = zext i32 %t39 to i64
  %a.elt.addr.45 = getelementptr inbounds i32, ptr %t34, i64 %t44  ; &A (I)
  %t47 = load i32, ptr %table_slot_s414
  %index.below.first.48 = icmp slt i32 %t47, 0
  %index.above.last.49 = icmp sgt i32 %t47, 99
  %t50 = or i1 %index.below.first.48, %index.above.last.49
  br i1 %t50, label %L1441, label %L1442, !prof !0
L1441:
  br label %L1428  ; index check failed
L1442:
  %t51 = zext i32 %t47 to i64
  %a.elt.addr.52 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t51  ; &A (I) (composite component)
  %t53 = getelementptr i8, ptr %a.elt.addr.52, i64 1315  ; field
  %t54 = load i32, ptr %k_s416
  %index.below.first.55 = icmp slt i32 %t54, 0
  %index.above.last.56 = icmp sgt i32 %t54, 7
  %t57 = or i1 %index.below.first.55, %index.above.last.56
  br i1 %t57, label %L1443, label %L1444, !prof !0
L1443:
  br label %L1428  ; index check failed
L1444:
  %t58 = zext i32 %t54 to i64
  %a.elt.addr.59 = getelementptr inbounds i32, ptr %t53, i64 %t58  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.59  ; A (I)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %a.elt, ptr %a.elt.addr.45  ; assignment
  br label %L1433
L1433:
  %K.at.last = icmp eq i32 %t26, %t22
  br i1 %K.at.last, label %L1434, label %L1445  ; -> loop.exit / loop.inc
L1445:
  %t62 = add nsw i32 %t26, 1
  store i32 %t62, ptr %k_s416
  br label %L1432
L1434:
  ; [turboada-runtime.ada:871:7]
  ; ASSIGN .Look_Count :=
  %t64 = load i32, ptr %table_slot_s414
  %index.below.first.65 = icmp slt i32 %t64, 0
  %index.above.last.66 = icmp sgt i32 %t64, 99
  %t67 = or i1 %index.below.first.65, %index.above.last.66
  br i1 %t67, label %L1446, label %L1447, !prof !0
L1446:
  br label %L1428  ; index check failed
L1447:
  %t68 = zext i32 %t64 to i64
  %a.elt.addr.69 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t68  ; &A (I) (composite component)
  %t70 = getelementptr i8, ptr %a.elt.addr.69, i64 1347  ; field
  %t72 = load i32, ptr %table_slot_s414
  %index.below.first.73 = icmp slt i32 %t72, 0
  %index.above.last.74 = icmp sgt i32 %t72, 99
  %t75 = or i1 %index.below.first.73, %index.above.last.74
  br i1 %t75, label %L1448, label %L1449, !prof !0
L1448:
  br label %L1428  ; index check failed
L1449:
  %t76 = zext i32 %t72 to i64
  %a.elt.addr.77 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t76  ; &A (I) (composite component)
  %t78 = getelementptr i8, ptr %a.elt.addr.77, i64 1347  ; field
  %t79 = load i32, ptr %t78  ; .Look_Count
  %t80 = add i32 0, 1
  %t82 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L1450, label %L1451, !prof !0
L1450:
  br label %L1428  ; arithmetic overflow
L1451:
  store i32 %t83, ptr %t70  ; assignment
  ; [turboada-runtime.ada:872:7]
  ; RETURN from Raw_Get
  %t85 = load i32, ptr %c_s415
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t85
}


; ============================================================
; PROCEDURE New_Line
  ; [turboada-runtime.ada:874:3]
; ============================================================
define linkonce_odr void @text_io__new_line_s3628503823(ptr nonnull readonly nocapture dereferenceable(4) %p0, i16 %p1) {
entry:
  %spacing_s418 = alloca i16
  %table_slot_s419 = alloca i32
  %i_s420 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1453, label %L1452, !prof !1  ; stack extent probe
L1452:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1453
L1453:
  %file_s417 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %spacing_s418
  ; [turboada-runtime.ada:875:5]
  ; VAR Table_Slot : i32
  %t6 = getelementptr i8, ptr %file_s417, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Handle
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %table_slot_s419
  ; [turboada-runtime.ada:877:7]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  %t8 = load i32, ptr %table_slot_s419
  call void @text_io__require_open_s2701081346(i32 %t8)
  ; [turboada-runtime.ada:878:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i32, ptr %table_slot_s419
  %index.below.first = icmp slt i32 %t10, 0
  %index.above.last = icmp sgt i32 %t10, 99
  %t13 = or i1 %index.below.first, %index.above.last
  br i1 %t13, label %L1455, label %L1456, !prof !0
L1455:
  br label %L1457
L1457:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index check failed
  unreachable
L1456:
  %t15 = zext i32 %t10 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t15  ; &A (I) (composite component)
  %t17 = getelementptr i8, ptr %a.elt.addr, i64 8  ; field
  %t18 = load i8, ptr %t17  ; .Mode
  %t20 = icmp eq i8 %t18, 0
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L1458, label %L1459  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1458:
  ; [turboada-runtime.ada:879:9]
  ; RAISE text_io__mode_error
  %t23 = ptrtoint ptr @__exc.text_io__mode_error to i64
  call void @__ada_raise(i64 %t23)  ; raise statement
  unreachable
L1459:
  br label %L1454
  ; -- END IF
L1454:
  ; [turboada-runtime.ada:881:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t24 = add i32 0, 1
  ; apply INTEGER (type conversion)
  %t25 = load i16, ptr %spacing_s418, !range !15
  ; bound check omitted: the operands confine the value to INTEGER
  %t26 = sext i16 %t25 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %t24, %t26
  br i1 %I.range.null, label %L1463, label %L1460, !prof !5  ; -> loop.exit / loop.init
L1460:
  store i32 %t24, ptr %i_s420
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1461
L1461:
  %t29 = load i32, ptr %i_s420
  ; [turboada-runtime.ada:882:9]
  ; CALL Raw_Put
  ; apply Raw_Put (procedure)
  %t30 = load i32, ptr %table_slot_s419
  %t31 = add i32 0, 10
  call void @text_io__raw_put_s3593564459(i32 %t30, i32 %t31)
  ; [turboada-runtime.ada:883:9]
  ; ASSIGN .Col :=
  %t33 = load i32, ptr %table_slot_s419
  %index.below.first.34 = icmp slt i32 %t33, 0
  %index.above.last.35 = icmp sgt i32 %t33, 99
  %t36 = or i1 %index.below.first.34, %index.above.last.35
  br i1 %t36, label %L1464, label %L1465, !prof !0
L1464:
  br label %L1457  ; index check failed
L1465:
  %t37 = zext i32 %t33 to i64
  %a.elt.addr.38 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t37  ; &A (I) (composite component)
  %t39 = getelementptr i8, ptr %a.elt.addr.38, i64 1298  ; field
  %t40 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t40, ptr %t39  ; assignment
  ; [turboada-runtime.ada:884:9]
  ; ASSIGN .Line :=
  %t42 = load i32, ptr %table_slot_s419
  %index.below.first.43 = icmp slt i32 %t42, 0
  %index.above.last.44 = icmp sgt i32 %t42, 99
  %t45 = or i1 %index.below.first.43, %index.above.last.44
  br i1 %t45, label %L1466, label %L1467, !prof !0
L1466:
  br label %L1457  ; index check failed
L1467:
  %t46 = zext i32 %t42 to i64
  %a.elt.addr.47 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t46  ; &A (I) (composite component)
  %t48 = getelementptr i8, ptr %a.elt.addr.47, i64 1302  ; field
  %t50 = load i32, ptr %table_slot_s419
  %index.below.first.51 = icmp slt i32 %t50, 0
  %index.above.last.52 = icmp sgt i32 %t50, 99
  %t53 = or i1 %index.below.first.51, %index.above.last.52
  br i1 %t53, label %L1468, label %L1469, !prof !0
L1468:
  br label %L1457  ; index check failed
L1469:
  %t54 = zext i32 %t50 to i64
  %a.elt.addr.55 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t54  ; &A (I) (composite component)
  %t56 = getelementptr i8, ptr %a.elt.addr.55, i64 1302  ; field
  %t57 = load i32, ptr %t56  ; .Line
  %t58 = add i32 0, 1
  %t60 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t57, i32 %t58)
  %t61 = extractvalue {i32, i1} %t60, 0
  %t62 = extractvalue {i32, i1} %t60, 1
  br i1 %t62, label %L1470, label %L1471, !prof !0
L1470:
  br label %L1457  ; arithmetic overflow
L1471:
  store i32 %t61, ptr %t48  ; assignment
  ; [turboada-runtime.ada:885:9]
  ; ASSIGN .Page_Active :=
  %t64 = load i32, ptr %table_slot_s419
  %index.below.first.65 = icmp slt i32 %t64, 0
  %index.above.last.66 = icmp sgt i32 %t64, 99
  %t67 = or i1 %index.below.first.65, %index.above.last.66
  br i1 %t67, label %L1472, label %L1473, !prof !0
L1472:
  br label %L1457  ; index check failed
L1473:
  %t68 = zext i32 %t64 to i64
  %a.elt.addr.69 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t68  ; &A (I) (composite component)
  %t70 = getelementptr i8, ptr %a.elt.addr.69, i64 1351  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t70  ; assignment
  ; [turboada-runtime.ada:886:9]
  ; IF statement
  ; -- evaluate condition
  %t73 = load i32, ptr %table_slot_s419
  %index.below.first.74 = icmp slt i32 %t73, 0
  %index.above.last.75 = icmp sgt i32 %t73, 99
  %t76 = or i1 %index.below.first.74, %index.above.last.75
  br i1 %t76, label %L1475, label %L1476, !prof !0
L1475:
  br label %L1457  ; index check failed
L1476:
  %t77 = zext i32 %t73 to i64
  %a.elt.addr.78 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t77  ; &A (I) (composite component)
  %t79 = getelementptr i8, ptr %a.elt.addr.78, i64 1312  ; field
  %t80 = load i16, ptr %t79  ; .Page_Length
  %t82 = icmp ne i16 %t80, 0
  %t83 = zext i1 %t82 to i8
  %t85 = load i32, ptr %table_slot_s419
  %index.below.first.86 = icmp slt i32 %t85, 0
  %index.above.last.87 = icmp sgt i32 %t85, 99
  %t88 = or i1 %index.below.first.86, %index.above.last.87
  br i1 %t88, label %L1477, label %L1478, !prof !0
L1477:
  br label %L1457  ; index check failed
L1478:
  %t89 = zext i32 %t85 to i64
  %a.elt.addr.90 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t89  ; &A (I) (composite component)
  %t91 = getelementptr i8, ptr %a.elt.addr.90, i64 1302  ; field
  %t92 = load i32, ptr %t91  ; .Line
  ; apply INTEGER (type conversion)
  %t94 = load i32, ptr %table_slot_s419
  %index.below.first.95 = icmp slt i32 %t94, 0
  %index.above.last.96 = icmp sgt i32 %t94, 99
  %t97 = or i1 %index.below.first.95, %index.above.last.96
  br i1 %t97, label %L1479, label %L1480, !prof !0
L1479:
  br label %L1457  ; index check failed
L1480:
  %t98 = zext i32 %t94 to i64
  %a.elt.addr.99 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t98  ; &A (I) (composite component)
  %t100 = getelementptr i8, ptr %a.elt.addr.99, i64 1312  ; field
  %t101 = load i16, ptr %t100  ; .Page_Length
  ; bound check omitted: the operands confine the value to INTEGER
  %t102 = sext i16 %t101 to i32
  %t103 = icmp sgt i32 %t92, %t102
  %t104 = zext i1 %t103 to i8
  %t106 = icmp ne i8 %t83, 0
  %t107 = icmp ne i8 %t104, 0
  %t105 = and i1 %t106, %t107
  %t108 = zext i1 %t105 to i8
  %t109 = icmp ne i8 %t108, 0
  br i1 %t109, label %L1481, label %L1482  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1481:
  ; [turboada-runtime.ada:888:11]
  ; CALL Raw_Put
  ; apply Raw_Put (procedure)
  %t110 = load i32, ptr %table_slot_s419
  %t111 = add i32 0, 12
  call void @text_io__raw_put_s3593564459(i32 %t110, i32 %t111)
  ; [turboada-runtime.ada:889:11]
  ; ASSIGN .Line :=
  %t113 = load i32, ptr %table_slot_s419
  %index.below.first.114 = icmp slt i32 %t113, 0
  %index.above.last.115 = icmp sgt i32 %t113, 99
  %t116 = or i1 %index.below.first.114, %index.above.last.115
  br i1 %t116, label %L1483, label %L1484, !prof !0
L1483:
  br label %L1457  ; index check failed
L1484:
  %t117 = zext i32 %t113 to i64
  %a.elt.addr.118 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t117  ; &A (I) (composite component)
  %t119 = getelementptr i8, ptr %a.elt.addr.118, i64 1302  ; field
  %t120 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t120, ptr %t119  ; assignment
  ; [turboada-runtime.ada:890:11]
  ; ASSIGN .Page :=
  %t122 = load i32, ptr %table_slot_s419
  %index.below.first.123 = icmp slt i32 %t122, 0
  %index.above.last.124 = icmp sgt i32 %t122, 99
  %t125 = or i1 %index.below.first.123, %index.above.last.124
  br i1 %t125, label %L1485, label %L1486, !prof !0
L1485:
  br label %L1457  ; index check failed
L1486:
  %t126 = zext i32 %t122 to i64
  %a.elt.addr.127 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t126  ; &A (I) (composite component)
  %t128 = getelementptr i8, ptr %a.elt.addr.127, i64 1306  ; field
  %t130 = load i32, ptr %table_slot_s419
  %index.below.first.131 = icmp slt i32 %t130, 0
  %index.above.last.132 = icmp sgt i32 %t130, 99
  %t133 = or i1 %index.below.first.131, %index.above.last.132
  br i1 %t133, label %L1487, label %L1488, !prof !0
L1487:
  br label %L1457  ; index check failed
L1488:
  %t134 = zext i32 %t130 to i64
  %a.elt.addr.135 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t134  ; &A (I) (composite component)
  %t136 = getelementptr i8, ptr %a.elt.addr.135, i64 1306  ; field
  %t137 = load i32, ptr %t136  ; .Page
  %t138 = add i32 0, 1
  %t140 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t137, i32 %t138)
  %t141 = extractvalue {i32, i1} %t140, 0
  %t142 = extractvalue {i32, i1} %t140, 1
  br i1 %t142, label %L1489, label %L1490, !prof !0
L1489:
  br label %L1457  ; arithmetic overflow
L1490:
  store i32 %t141, ptr %t128  ; assignment
  ; [turboada-runtime.ada:891:11]
  ; ASSIGN .Page_Active :=
  %t144 = load i32, ptr %table_slot_s419
  %index.below.first.145 = icmp slt i32 %t144, 0
  %index.above.last.146 = icmp sgt i32 %t144, 99
  %t147 = or i1 %index.below.first.145, %index.above.last.146
  br i1 %t147, label %L1491, label %L1492, !prof !0
L1491:
  br label %L1457  ; index check failed
L1492:
  %t148 = zext i32 %t144 to i64
  %a.elt.addr.149 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t148  ; &A (I) (composite component)
  %t150 = getelementptr i8, ptr %a.elt.addr.149, i64 1351  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t150  ; assignment
  br label %L1474
L1482:
  br label %L1474
  ; -- END IF
L1474:
  br label %L1462
L1462:
  %I.at.last = icmp eq i32 %t29, %t26
  br i1 %I.at.last, label %L1463, label %L1493  ; -> loop.exit / loop.inc
L1493:
  %t153 = add nsw i32 %t29, 1
  store i32 %t153, ptr %i_s420
  br label %L1461
L1463:
  ret void
}


; ============================================================
; PROCEDURE New_Line
  ; [turboada-runtime.ada:895:3]
; ============================================================
; PROCEDURE Skip_Line
  ; [turboada-runtime.ada:899:3]
; ============================================================
; PROCEDURE Skip_Line
  ; [turboada-runtime.ada:931:3]
; ============================================================
; FUNCTION End_Of_Line
  ; [turboada-runtime.ada:935:3]
; ============================================================
; FUNCTION End_Of_Line
  ; [turboada-runtime.ada:946:3]
; ============================================================
; PROCEDURE New_Page
  ; [turboada-runtime.ada:950:3]
; ============================================================
; PROCEDURE New_Page
  ; [turboada-runtime.ada:967:3]
; ============================================================
; PROCEDURE Skip_Page
  ; [turboada-runtime.ada:971:3]
; ============================================================
; PROCEDURE Skip_Page
  ; [turboada-runtime.ada:997:3]
; ============================================================
; FUNCTION End_Of_Page
  ; [turboada-runtime.ada:1001:3]
; ============================================================
; FUNCTION End_Of_Page
  ; [turboada-runtime.ada:1017:3]
; ============================================================
; FUNCTION End_Of_File
  ; [turboada-runtime.ada:1021:3]
; ============================================================
; FUNCTION End_Of_File
  ; [turboada-runtime.ada:1039:3]
; ============================================================
; PROCEDURE Set_Col
  ; [turboada-runtime.ada:1043:3]
; ============================================================
; PROCEDURE Set_Col
  ; [turboada-runtime.ada:1080:3]
; ============================================================
; PROCEDURE Set_Line
  ; [turboada-runtime.ada:1084:3]
; ============================================================
; PROCEDURE Set_Line
  ; [turboada-runtime.ada:1109:3]
; ============================================================
; FUNCTION Col
  ; [turboada-runtime.ada:1113:3]
; ============================================================
; FUNCTION Col
  ; [turboada-runtime.ada:1122:3]
; ============================================================
; FUNCTION Line
  ; [turboada-runtime.ada:1126:3]
; ============================================================
; FUNCTION Line
  ; [turboada-runtime.ada:1135:3]
; ============================================================
; FUNCTION Page
  ; [turboada-runtime.ada:1139:3]
; ============================================================
; FUNCTION Page
  ; [turboada-runtime.ada:1148:3]
; ============================================================
; PROCEDURE Get
  ; [turboada-runtime.ada:1152:3]
; ============================================================
; PROCEDURE Get
  ; [turboada-runtime.ada:1178:3]
; ============================================================
; PROCEDURE Put
  ; [turboada-runtime.ada:1182:3]
; ============================================================
; PROCEDURE Put
  ; [turboada-runtime.ada:1197:3]
; ============================================================
; PROCEDURE Get
  ; [turboada-runtime.ada:1201:3]
; ============================================================
; PROCEDURE Get
  ; [turboada-runtime.ada:1207:3]
; ============================================================
; PROCEDURE Put
  ; [turboada-runtime.ada:1211:3]
; ============================================================
; PROCEDURE Put
  ; [turboada-runtime.ada:1228:3]
; ============================================================
; PROCEDURE Read_Run
  ; [turboada-runtime.ada:1239:3]
; ============================================================
; PROCEDURE Get_Line
  ; [turboada-runtime.ada:1261:3]
; ============================================================
; PROCEDURE Get_Line
  ; [turboada-runtime.ada:1338:3]
; ============================================================
; PROCEDURE Put_Line
  ; [turboada-runtime.ada:1342:3]
; ============================================================
; PROCEDURE Put_Line
  ; [turboada-runtime.ada:1366:3]
; ============================================================
; PROCEDURE Skip_Blanks_And_Terminators
  ; [turboada-runtime.ada:1370:3]
; ============================================================
define linkonce_odr void @text_io__skip_blanks_and_terminators_s2701081346(i32 %p0) {
entry:
  %table_slot_s506 = alloca i32
  %c_s507 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2159, label %L2158, !prof !1  ; stack extent probe
L2158:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2159
L2159:
  store i32 %p0, ptr %table_slot_s506
  ; [turboada-runtime.ada:1371:5]
  ; VAR C : i32
  ; [turboada-runtime.ada:1373:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2160
  ; -- loop header (L2160)
L2160:
  br label %L2161
  ; -- loop body (L2161)
L2161:
  ; [turboada-runtime.ada:1374:9]
  ; ASSIGN C :=
  ; apply Raw_Peek (function)
  %t6 = load i32, ptr %table_slot_s506
  %t7 = call i32 @text_io__raw_peek_s2598070833(i32 %t6)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %c_s507  ; assignment
  ; [turboada-runtime.ada:1375:9]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %c_s507
  %t10 = add i32 0, 32
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = load i32, ptr %c_s507
  %t14 = add i32 0, 9
  %t15 = icmp eq i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t18 = icmp ne i8 %t12, 0
  %t19 = icmp ne i8 %t16, 0
  %t17 = or i1 %t18, %t19
  %t20 = zext i1 %t17 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L2164, label %L2165  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2164:
  ; [turboada-runtime.ada:1376:11]
  ; ASSIGN C :=
  ; apply Raw_Get (function)
  %t22 = load i32, ptr %table_slot_s506
  %t23 = call i32 @text_io__raw_get_s2598070833(i32 %t22)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t23, ptr %c_s507  ; assignment
  ; [turboada-runtime.ada:1377:11]
  ; ASSIGN .Col :=
  %t26 = load i32, ptr %table_slot_s506
  %index.below.first = icmp slt i32 %t26, 0
  %index.above.last = icmp sgt i32 %t26, 99
  %t29 = or i1 %index.below.first, %index.above.last
  br i1 %t29, label %L2166, label %L2167, !prof !0
L2166:
  br label %L2168
L2168:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; index check failed
  unreachable
L2167:
  %t31 = zext i32 %t26 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t31  ; &A (I) (composite component)
  %t33 = getelementptr i8, ptr %a.elt.addr, i64 1298  ; field
  %t35 = load i32, ptr %table_slot_s506
  %index.below.first.36 = icmp slt i32 %t35, 0
  %index.above.last.37 = icmp sgt i32 %t35, 99
  %t38 = or i1 %index.below.first.36, %index.above.last.37
  br i1 %t38, label %L2169, label %L2170, !prof !0
L2169:
  br label %L2168  ; index check failed
L2170:
  %t39 = zext i32 %t35 to i64
  %a.elt.addr.40 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t39  ; &A (I) (composite component)
  %t41 = getelementptr i8, ptr %a.elt.addr.40, i64 1298  ; field
  %t42 = load i32, ptr %t41  ; .Col
  %t43 = add i32 0, 1
  %t45 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t42, i32 %t43)
  %t46 = extractvalue {i32, i1} %t45, 0
  %t47 = extractvalue {i32, i1} %t45, 1
  br i1 %t47, label %L2171, label %L2172, !prof !0
L2171:
  br label %L2168  ; arithmetic overflow
L2172:
  store i32 %t46, ptr %t33  ; assignment
  br label %L2163

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1378:9]
L2165:
  %t48 = load i32, ptr %c_s507
  %t49 = add i32 0, 10
  %t50 = icmp eq i32 %t48, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L2173, label %L2174  ; ELSIF cond
L2173:
  ; [turboada-runtime.ada:1379:11]
  ; ASSIGN C :=
  ; apply Raw_Get (function)
  %t53 = load i32, ptr %table_slot_s506
  %t54 = call i32 @text_io__raw_get_s2598070833(i32 %t53)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t54, ptr %c_s507  ; assignment
  ; [turboada-runtime.ada:1380:11]
  ; ASSIGN .Col :=
  %t57 = load i32, ptr %table_slot_s506
  %index.below.first.58 = icmp slt i32 %t57, 0
  %index.above.last.59 = icmp sgt i32 %t57, 99
  %t60 = or i1 %index.below.first.58, %index.above.last.59
  br i1 %t60, label %L2175, label %L2176, !prof !0
L2175:
  br label %L2168  ; index check failed
L2176:
  %t61 = zext i32 %t57 to i64
  %a.elt.addr.62 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t61  ; &A (I) (composite component)
  %t63 = getelementptr i8, ptr %a.elt.addr.62, i64 1298  ; field
  %t64 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t64, ptr %t63  ; assignment
  ; [turboada-runtime.ada:1381:11]
  ; ASSIGN .Line :=
  %t66 = load i32, ptr %table_slot_s506
  %index.below.first.67 = icmp slt i32 %t66, 0
  %index.above.last.68 = icmp sgt i32 %t66, 99
  %t69 = or i1 %index.below.first.67, %index.above.last.68
  br i1 %t69, label %L2177, label %L2178, !prof !0
L2177:
  br label %L2168  ; index check failed
L2178:
  %t70 = zext i32 %t66 to i64
  %a.elt.addr.71 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t70  ; &A (I) (composite component)
  %t72 = getelementptr i8, ptr %a.elt.addr.71, i64 1302  ; field
  %t74 = load i32, ptr %table_slot_s506
  %index.below.first.75 = icmp slt i32 %t74, 0
  %index.above.last.76 = icmp sgt i32 %t74, 99
  %t77 = or i1 %index.below.first.75, %index.above.last.76
  br i1 %t77, label %L2179, label %L2180, !prof !0
L2179:
  br label %L2168  ; index check failed
L2180:
  %t78 = zext i32 %t74 to i64
  %a.elt.addr.79 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t78  ; &A (I) (composite component)
  %t80 = getelementptr i8, ptr %a.elt.addr.79, i64 1302  ; field
  %t81 = load i32, ptr %t80  ; .Line
  %t82 = add i32 0, 1
  %t84 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t81, i32 %t82)
  %t85 = extractvalue {i32, i1} %t84, 0
  %t86 = extractvalue {i32, i1} %t84, 1
  br i1 %t86, label %L2181, label %L2182, !prof !0
L2181:
  br label %L2168  ; arithmetic overflow
L2182:
  store i32 %t85, ptr %t72  ; assignment
  br label %L2163

  ; -- ELSIF #2
  ; [turboada-runtime.ada:1382:9]
L2174:
  %t87 = load i32, ptr %c_s507
  %t88 = add i32 0, 12
  %t89 = icmp eq i32 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L2183, label %L2184  ; ELSIF cond
L2183:
  ; [turboada-runtime.ada:1383:11]
  ; ASSIGN C :=
  ; apply Raw_Get (function)
  %t92 = load i32, ptr %table_slot_s506
  %t93 = call i32 @text_io__raw_get_s2598070833(i32 %t92)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t93, ptr %c_s507  ; assignment
  ; [turboada-runtime.ada:1384:11]
  ; ASSIGN .Col :=
  %t96 = load i32, ptr %table_slot_s506
  %index.below.first.97 = icmp slt i32 %t96, 0
  %index.above.last.98 = icmp sgt i32 %t96, 99
  %t99 = or i1 %index.below.first.97, %index.above.last.98
  br i1 %t99, label %L2185, label %L2186, !prof !0
L2185:
  br label %L2168  ; index check failed
L2186:
  %t100 = zext i32 %t96 to i64
  %a.elt.addr.101 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t100  ; &A (I) (composite component)
  %t102 = getelementptr i8, ptr %a.elt.addr.101, i64 1298  ; field
  %t103 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t103, ptr %t102  ; assignment
  ; [turboada-runtime.ada:1385:11]
  ; ASSIGN .Line :=
  %t105 = load i32, ptr %table_slot_s506
  %index.below.first.106 = icmp slt i32 %t105, 0
  %index.above.last.107 = icmp sgt i32 %t105, 99
  %t108 = or i1 %index.below.first.106, %index.above.last.107
  br i1 %t108, label %L2187, label %L2188, !prof !0
L2187:
  br label %L2168  ; index check failed
L2188:
  %t109 = zext i32 %t105 to i64
  %a.elt.addr.110 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t109  ; &A (I) (composite component)
  %t111 = getelementptr i8, ptr %a.elt.addr.110, i64 1302  ; field
  %t112 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t112, ptr %t111  ; assignment
  ; [turboada-runtime.ada:1386:11]
  ; ASSIGN .Page :=
  %t114 = load i32, ptr %table_slot_s506
  %index.below.first.115 = icmp slt i32 %t114, 0
  %index.above.last.116 = icmp sgt i32 %t114, 99
  %t117 = or i1 %index.below.first.115, %index.above.last.116
  br i1 %t117, label %L2189, label %L2190, !prof !0
L2189:
  br label %L2168  ; index check failed
L2190:
  %t118 = zext i32 %t114 to i64
  %a.elt.addr.119 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t118  ; &A (I) (composite component)
  %t120 = getelementptr i8, ptr %a.elt.addr.119, i64 1306  ; field
  %t122 = load i32, ptr %table_slot_s506
  %index.below.first.123 = icmp slt i32 %t122, 0
  %index.above.last.124 = icmp sgt i32 %t122, 99
  %t125 = or i1 %index.below.first.123, %index.above.last.124
  br i1 %t125, label %L2191, label %L2192, !prof !0
L2191:
  br label %L2168  ; index check failed
L2192:
  %t126 = zext i32 %t122 to i64
  %a.elt.addr.127 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t126  ; &A (I) (composite component)
  %t128 = getelementptr i8, ptr %a.elt.addr.127, i64 1306  ; field
  %t129 = load i32, ptr %t128  ; .Page
  %t130 = add i32 0, 1
  %t132 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t129, i32 %t130)
  %t133 = extractvalue {i32, i1} %t132, 0
  %t134 = extractvalue {i32, i1} %t132, 1
  br i1 %t134, label %L2193, label %L2194, !prof !0
L2193:
  br label %L2168  ; arithmetic overflow
L2194:
  store i32 %t133, ptr %t120  ; assignment
  br label %L2163

  ; -- ELSIF #3
  ; [turboada-runtime.ada:1387:9]
L2184:
  %t135 = load i32, ptr %c_s507
  %t136 = add i32 0, 13
  %t137 = icmp eq i32 %t135, %t136
  %t138 = zext i1 %t137 to i8
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L2195, label %L2196  ; ELSIF cond
L2195:
  ; [turboada-runtime.ada:1388:11]
  ; ASSIGN C :=
  ; apply Raw_Get (function)
  %t140 = load i32, ptr %table_slot_s506
  %t141 = call i32 @text_io__raw_get_s2598070833(i32 %t140)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t141, ptr %c_s507  ; assignment
  br label %L2163
L2196:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1390:11]
  ; EXIT (innermost loop)
  br label %L2162  ; unconditional exit
  ; -- END IF
L2163:
  ; -- back to loop header
  br label %L2160
  ; -- END LOOP (L2162)
L2162:
  ret void
}


; ============================================================
; FUNCTION Scan_String_Number
  ; [turboada-runtime.ada:1394:3]
; ============================================================
define linkonce_odr i32 @text_io__scan_string_number_s2232290096({ptr, ptr} %p0, i32 %p1, i8 %p2) {
entry:
  %__frame_base = alloca i8, i64 120, align 16
  %i_s512 = getelementptr i8, ptr %__frame_base, i64 80  ; I in the activation record
  %hi_s513 = getelementptr i8, ptr %__frame_base, i64 84  ; Hi in the activation record
  %got_s514 = getelementptr i8, ptr %__frame_base, i64 88  ; Got in the activation record
  %based_s515 = getelementptr i8, ptr %__frame_base, i64 92  ; Based in the activation record
  %dot1_s516 = getelementptr i8, ptr %__frame_base, i64 96  ; Dot1 in the activation record
  %dot2_s517 = getelementptr i8, ptr %__frame_base, i64 100  ; Dot2 in the activation record
  %has_e_s518 = getelementptr i8, ptr %__frame_base, i64 104  ; Has_E in the activation record
  %frac_s519 = getelementptr i8, ptr %__frame_base, i64 108  ; Frac in the activation record
  %t14 = alloca i8  ; copy-in/copy-out temp
  %t24 = alloca i8  ; copy-in/copy-out temp
  %t46 = alloca i8  ; copy-in/copy-out temp
  %t61 = alloca i8  ; copy-in/copy-out temp
  %t74 = alloca i8  ; copy-in/copy-out temp
  %t85 = alloca i8  ; copy-in/copy-out temp
  %t98 = alloca i8  ; copy-in/copy-out temp
  %t109 = alloca i8  ; copy-in/copy-out temp
  %t120 = alloca i8  ; copy-in/copy-out temp
  %t133 = alloca i8  ; copy-in/copy-out temp
  %t142 = alloca i8  ; copy-in/copy-out temp
  %t194 = alloca i8  ; copy-in/copy-out temp
  %t205 = alloca i8  ; copy-in/copy-out temp
  %t218 = alloca i8  ; copy-in/copy-out temp
  %t231 = alloca i8  ; copy-in/copy-out temp
  %t240 = alloca i8  ; copy-in/copy-out temp
  %t251 = alloca i8  ; copy-in/copy-out temp
  %t264 = alloca i8  ; copy-in/copy-out temp
  %t273 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2198, label %L2197, !prof !1  ; stack extent probe
L2197:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2198
L2198:
  ; Frame for nested function access
  %s_s509 = getelementptr i8, ptr %__frame_base, i64 48
  store {ptr, ptr} %p0, ptr %s_s509
  %first_s510 = getelementptr i8, ptr %__frame_base, i64 64
  store i32 %p1, ptr %first_s510
  %allow_point_s511 = getelementptr i8, ptr %__frame_base, i64 72
  store i8 %p2, ptr %allow_point_s511
  ; [turboada-runtime.ada:1395:5]
  ; VAR I : i32
  %t5 = load i32, ptr %first_s510
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t5, ptr %i_s512
  ; [turboada-runtime.ada:1396:5]
  ; CONST Hi : i32
  %t7 = load {ptr, ptr}, ptr %s_s509
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %hi_s513
  ; [turboada-runtime.ada:1397:5]
  ; VAR Got : i8
  ; VAR Based : i8
  ; VAR Dot1 : i8
  ; VAR Dot2 : i8
  ; VAR Has_E : i8
  ; VAR Frac : i8
  store i1 true, ptr @is_dig_s520.elab  ; Is_Dig body elaborated
  store i1 true, ptr @is_ext_s522.elab  ; Is_Ext body elaborated
  store i1 true, ptr @skip_digits_s524.elab  ; Skip_Digits body elaborated
  store i1 true, ptr @skip_extended_s527.elab  ; Skip_Extended body elaborated
  store i1 true, ptr @match_s529.elab  ; Match body elaborated
  ; [turboada-runtime.ada:1434:7]
  ; CALL Match
  ; apply Match (procedure)
  %t11 = add i8 0, 43
  %t12 = add i8 0, 45
  call void @match_s529(ptr %__frame_base, i8 %t11, i8 %t12, ptr %t14)
  %t15 = load i8, ptr %t14  ; copy-out
  %t18 = sext i8 %t15 to i32
  %t19 = icmp sge i32 %t18, 0
  %t20 = icmp sle i32 %t18, 1
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L2200, label %L2199, !prof !1
L2199:
  br label %L2201
L2201:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; bound check
  unreachable
L2200:
  store i8 %t15, ptr %got_s514  ; OUT param copy-back
  ; [turboada-runtime.ada:1435:7]
  ; CALL Skip_Digits
  ; apply Skip_Digits (procedure)
  call void @skip_digits_s524(ptr %__frame_base, ptr %t24)
  %t25 = load i8, ptr %t24  ; copy-out
  %t28 = sext i8 %t25 to i32
  %t29 = icmp sge i32 %t28, 0
  %t30 = icmp sle i32 %t28, 1
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L2203, label %L2202, !prof !1
L2202:
  br label %L2201  ; bound check
L2203:
  store i8 %t25, ptr %got_s514  ; OUT param copy-back
  ; [turboada-runtime.ada:1436:7]
  ; IF statement
  ; -- evaluate condition
  %t32 = load i8, ptr %got_s514
  %t34 = icmp ne i8 %t32, 0
  %t35 = xor i1 %t34, 1
  %t33 = zext i1 %t35 to i8
  %t36 = icmp ne i8 %t33, 0
  br i1 %t36, label %L2205, label %L2206  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2205:
  ; [turboada-runtime.ada:1436:23]
  ; RETURN from Scan_String_Number
  %t37 = load i32, ptr %first_s510
  %t38 = add i32 0, 1
  %t40 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t37, i32 %t38)
  %t41 = extractvalue {i32, i1} %t40, 0
  %t42 = extractvalue {i32, i1} %t40, 1
  br i1 %t42, label %L2207, label %L2208, !prof !0
L2207:
  br label %L2201  ; arithmetic overflow
L2208:
  ret i32 %t41
L2206:
  br label %L2204
  ; -- END IF
L2204:
  ; [turboada-runtime.ada:1437:7]
  ; CALL Match
  ; apply Match (procedure)
  %t43 = add i8 0, 35
  %t44 = add i8 0, 58
  call void @match_s529(ptr %__frame_base, i8 %t43, i8 %t44, ptr %t46)
  %t47 = load i8, ptr %t46  ; copy-out
  %t50 = sext i8 %t47 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 1
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L2210, label %L2209, !prof !1
L2209:
  br label %L2201  ; bound check
L2210:
  store i8 %t47, ptr %based_s515  ; OUT param copy-back
  ; [turboada-runtime.ada:1438:7]
  ; IF statement
  ; -- evaluate condition
  %t54 = load i8, ptr %based_s515
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L2212, label %L2213  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2212:
  ; [turboada-runtime.ada:1439:9]
  ; IF statement
  ; -- evaluate condition
  %t56 = load i8, ptr %allow_point_s511, !range !9
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L2215, label %L2216  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2215:
  ; [turboada-runtime.ada:1440:11]
  ; CALL Match
  ; apply Match (procedure)
  %t58 = add i8 0, 46
  %t59 = add i8 0, 46
  call void @match_s529(ptr %__frame_base, i8 %t58, i8 %t59, ptr %t61)
  %t62 = load i8, ptr %t61  ; copy-out
  %t65 = sext i8 %t62 to i32
  %t66 = icmp sge i32 %t65, 0
  %t67 = icmp sle i32 %t65, 1
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L2218, label %L2217, !prof !1
L2217:
  br label %L2201  ; bound check
L2218:
  store i8 %t62, ptr %dot1_s516  ; OUT param copy-back
  ; [turboada-runtime.ada:1441:11]
  ; IF statement
  ; -- evaluate condition
  %t69 = load i8, ptr %dot1_s516
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L2220, label %L2221  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2220:
  ; [turboada-runtime.ada:1442:13]
  ; CALL Skip_Extended
  ; apply Skip_Extended (procedure)
  call void @skip_extended_s527(ptr %__frame_base)
  ; [turboada-runtime.ada:1442:28]
  ; CALL Match
  ; apply Match (procedure)
  %t71 = add i8 0, 35
  %t72 = add i8 0, 58
  call void @match_s529(ptr %__frame_base, i8 %t71, i8 %t72, ptr %t74)
  %t75 = load i8, ptr %t74  ; copy-out
  %t78 = sext i8 %t75 to i32
  %t79 = icmp sge i32 %t78, 0
  %t80 = icmp sle i32 %t78, 1
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L2223, label %L2222, !prof !1
L2222:
  br label %L2201  ; bound check
L2223:
  store i8 %t75, ptr %got_s514  ; OUT param copy-back
  br label %L2219
L2221:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1444:13]
  ; CALL Skip_Extended
  ; apply Skip_Extended (procedure)
  call void @skip_extended_s527(ptr %__frame_base)
  ; [turboada-runtime.ada:1444:28]
  ; CALL Match
  ; apply Match (procedure)
  %t82 = add i8 0, 46
  %t83 = add i8 0, 46
  call void @match_s529(ptr %__frame_base, i8 %t82, i8 %t83, ptr %t85)
  %t86 = load i8, ptr %t85  ; copy-out
  %t89 = sext i8 %t86 to i32
  %t90 = icmp sge i32 %t89, 0
  %t91 = icmp sle i32 %t89, 1
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L2225, label %L2224, !prof !1
L2224:
  br label %L2201  ; bound check
L2225:
  store i8 %t86, ptr %dot2_s517  ; OUT param copy-back
  ; [turboada-runtime.ada:1445:13]
  ; IF statement
  ; -- evaluate condition
  %t93 = load i8, ptr %dot2_s517
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L2227, label %L2228  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2227:
  ; [turboada-runtime.ada:1445:26]
  ; CALL Skip_Extended
  ; apply Skip_Extended (procedure)
  call void @skip_extended_s527(ptr %__frame_base)
  br label %L2226
L2228:
  br label %L2226
  ; -- END IF
L2226:
  ; [turboada-runtime.ada:1446:13]
  ; CALL Match
  ; apply Match (procedure)
  %t95 = add i8 0, 35
  %t96 = add i8 0, 58
  call void @match_s529(ptr %__frame_base, i8 %t95, i8 %t96, ptr %t98)
  %t99 = load i8, ptr %t98  ; copy-out
  %t102 = sext i8 %t99 to i32
  %t103 = icmp sge i32 %t102, 0
  %t104 = icmp sle i32 %t102, 1
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L2230, label %L2229, !prof !1
L2229:
  br label %L2201  ; bound check
L2230:
  store i8 %t99, ptr %got_s514  ; OUT param copy-back
  br label %L2219
  ; -- END IF
L2219:
  br label %L2214
L2216:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1449:11]
  ; CALL Skip_Extended
  ; apply Skip_Extended (procedure)
  call void @skip_extended_s527(ptr %__frame_base)
  ; [turboada-runtime.ada:1449:26]
  ; CALL Match
  ; apply Match (procedure)
  %t106 = add i8 0, 35
  %t107 = add i8 0, 58
  call void @match_s529(ptr %__frame_base, i8 %t106, i8 %t107, ptr %t109)
  %t110 = load i8, ptr %t109  ; copy-out
  %t113 = sext i8 %t110 to i32
  %t114 = icmp sge i32 %t113, 0
  %t115 = icmp sle i32 %t113, 1
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L2232, label %L2231, !prof !1
L2231:
  br label %L2201  ; bound check
L2232:
  store i8 %t110, ptr %got_s514  ; OUT param copy-back
  br label %L2214
  ; -- END IF
L2214:
  ; [turboada-runtime.ada:1451:9]
  ; CALL Match
  ; apply Match (procedure)
  %t117 = add i8 0, 69
  %t118 = add i8 0, 101
  call void @match_s529(ptr %__frame_base, i8 %t117, i8 %t118, ptr %t120)
  %t121 = load i8, ptr %t120  ; copy-out
  %t124 = sext i8 %t121 to i32
  %t125 = icmp sge i32 %t124, 0
  %t126 = icmp sle i32 %t124, 1
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L2234, label %L2233, !prof !1
L2233:
  br label %L2201  ; bound check
L2234:
  store i8 %t121, ptr %has_e_s518  ; OUT param copy-back
  ; [turboada-runtime.ada:1452:9]
  ; IF statement
  ; -- evaluate condition
  %t128 = load i8, ptr %has_e_s518
  %t129 = icmp ne i8 %t128, 0
  br i1 %t129, label %L2236, label %L2237  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2236:
  ; [turboada-runtime.ada:1452:23]
  ; CALL Match
  ; apply Match (procedure)
  %t130 = add i8 0, 43
  %t131 = add i8 0, 45
  call void @match_s529(ptr %__frame_base, i8 %t130, i8 %t131, ptr %t133)
  %t134 = load i8, ptr %t133  ; copy-out
  %t137 = sext i8 %t134 to i32
  %t138 = icmp sge i32 %t137, 0
  %t139 = icmp sle i32 %t137, 1
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L2239, label %L2238, !prof !1
L2238:
  br label %L2201  ; bound check
L2239:
  store i8 %t134, ptr %got_s514  ; OUT param copy-back
  ; [turboada-runtime.ada:1452:46]
  ; CALL Skip_Digits
  ; apply Skip_Digits (procedure)
  call void @skip_digits_s524(ptr %__frame_base, ptr %t142)
  %t143 = load i8, ptr %t142  ; copy-out
  %t146 = sext i8 %t143 to i32
  %t147 = icmp sge i32 %t146, 0
  %t148 = icmp sle i32 %t146, 1
  %t149 = and i1 %t147, %t148
  br i1 %t149, label %L2241, label %L2240, !prof !1
L2240:
  br label %L2201  ; bound check
L2241:
  store i8 %t143, ptr %got_s514  ; OUT param copy-back
  br label %L2235
L2237:
  br label %L2235
  ; -- END IF
L2235:
  br label %L2211

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1453:7]
L2213:
  %t150 = load i8, ptr %allow_point_s511, !range !9
  %t151 = icmp ne i8 %t150, 0
  br i1 %t151, label %L2242, label %L2243  ; ELSIF cond
L2242:
  ; [turboada-runtime.ada:1454:9]
  ; IF statement
  ; -- evaluate condition
  %t152 = load i32, ptr %i_s512
  %t153 = load i32, ptr %first_s510
  %t154 = icmp sgt i32 %t152, %t153
  %t155 = zext i1 %t154 to i8
  %t156 = icmp ne i8 %t155, 0
  br label %Landthen_check2247
Landthen_check2247:
  br i1 %t156, label %Landthen_right2245, label %Landthen_done2246
Landthen_right2245:
  ; apply S (symbol)
  %t157 = load {ptr, ptr}, ptr %s_s509
  %a.data = extractvalue {ptr, ptr} %t157, 0
  %a.bounds.159 = extractvalue {ptr, ptr} %t157, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  %a1.last.163 = load i32, ptr %a1.last.addr.162
  %t164 = load i32, ptr %i_s512
  %t165 = add i32 0, 1
  %t167 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t164, i32 %t165)
  %t168 = extractvalue {i32, i1} %t167, 0
  %t169 = extractvalue {i32, i1} %t167, 1
  br i1 %t169, label %L2248, label %L2249, !prof !0
L2248:
  br label %L2201  ; arithmetic overflow
L2249:
  %a.last = sext i32 %t168 to i64
  %t171 = sext i32 %a1.first to i64
  %t172 = sext i32 %a1.last.163 to i64
  %index.offset = sub i64 %a.last, %t171  ; index - first
  %t174 = sub i64 %t172, %t171
  %t175 = add i64 %t174, 1
  %t176 = icmp slt i64 %t175, 1
  %index.room = select i1 %t176, i64 0, i64 %t175  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L2250, label %L2251, !prof !0
L2250:
  br label %L2201  ; index check failed
L2251:
  %t179 = sext i32 %t168 to i64
  %t180 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t179, %t180  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t184 = add i8 0, 95
  %t185 = icmp ne i8 %a.elt, %t184
  %t186 = zext i1 %t185 to i8
  %t187 = icmp ne i8 %t186, 0
  br label %Landthen_merge2252
Landthen_merge2252:
  br label %Landthen_done2246
Landthen_done2246:
  %t188 = phi i1 [ false, %Landthen_check2247 ], [ %t187, %Landthen_merge2252 ]
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br i1 %t190, label %L2253, label %L2254  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2253:
  ; [turboada-runtime.ada:1455:11]
  ; CALL Match
  ; apply Match (procedure)
  %t191 = add i8 0, 46
  %t192 = add i8 0, 46
  call void @match_s529(ptr %__frame_base, i8 %t191, i8 %t192, ptr %t194)
  %t195 = load i8, ptr %t194  ; copy-out
  %t198 = sext i8 %t195 to i32
  %t199 = icmp sge i32 %t198, 0
  %t200 = icmp sle i32 %t198, 1
  %t201 = and i1 %t199, %t200
  br i1 %t201, label %L2256, label %L2255, !prof !1
L2255:
  br label %L2201  ; bound check
L2256:
  store i8 %t195, ptr %dot1_s516  ; OUT param copy-back
  ; [turboada-runtime.ada:1456:11]
  ; IF statement
  ; -- evaluate condition
  %t202 = load i8, ptr %dot1_s516
  %t203 = icmp ne i8 %t202, 0
  br i1 %t203, label %L2258, label %L2259  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2258:
  ; [turboada-runtime.ada:1457:13]
  ; CALL Skip_Digits
  ; apply Skip_Digits (procedure)
  call void @skip_digits_s524(ptr %__frame_base, ptr %t205)
  %t206 = load i8, ptr %t205  ; copy-out
  %t209 = sext i8 %t206 to i32
  %t210 = icmp sge i32 %t209, 0
  %t211 = icmp sle i32 %t209, 1
  %t212 = and i1 %t210, %t211
  br i1 %t212, label %L2261, label %L2260, !prof !1
L2260:
  br label %L2201  ; bound check
L2261:
  store i8 %t206, ptr %frac_s519  ; OUT param copy-back
  ; [turboada-runtime.ada:1458:13]
  ; IF statement
  ; -- evaluate condition
  %t213 = load i8, ptr %frac_s519
  %t214 = icmp ne i8 %t213, 0
  br i1 %t214, label %L2263, label %L2264  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2263:
  ; [turboada-runtime.ada:1459:15]
  ; CALL Match
  ; apply Match (procedure)
  %t215 = add i8 0, 69
  %t216 = add i8 0, 101
  call void @match_s529(ptr %__frame_base, i8 %t215, i8 %t216, ptr %t218)
  %t219 = load i8, ptr %t218  ; copy-out
  %t222 = sext i8 %t219 to i32
  %t223 = icmp sge i32 %t222, 0
  %t224 = icmp sle i32 %t222, 1
  %t225 = and i1 %t223, %t224
  br i1 %t225, label %L2266, label %L2265, !prof !1
L2265:
  br label %L2201  ; bound check
L2266:
  store i8 %t219, ptr %has_e_s518  ; OUT param copy-back
  ; [turboada-runtime.ada:1460:15]
  ; IF statement
  ; -- evaluate condition
  %t226 = load i8, ptr %has_e_s518
  %t227 = icmp ne i8 %t226, 0
  br i1 %t227, label %L2268, label %L2269  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2268:
  ; [turboada-runtime.ada:1460:29]
  ; CALL Match
  ; apply Match (procedure)
  %t228 = add i8 0, 43
  %t229 = add i8 0, 45
  call void @match_s529(ptr %__frame_base, i8 %t228, i8 %t229, ptr %t231)
  %t232 = load i8, ptr %t231  ; copy-out
  %t235 = sext i8 %t232 to i32
  %t236 = icmp sge i32 %t235, 0
  %t237 = icmp sle i32 %t235, 1
  %t238 = and i1 %t236, %t237
  br i1 %t238, label %L2271, label %L2270, !prof !1
L2270:
  br label %L2201  ; bound check
L2271:
  store i8 %t232, ptr %got_s514  ; OUT param copy-back
  ; [turboada-runtime.ada:1460:52]
  ; CALL Skip_Digits
  ; apply Skip_Digits (procedure)
  call void @skip_digits_s524(ptr %__frame_base, ptr %t240)
  %t241 = load i8, ptr %t240  ; copy-out
  %t244 = sext i8 %t241 to i32
  %t245 = icmp sge i32 %t244, 0
  %t246 = icmp sle i32 %t244, 1
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L2273, label %L2272, !prof !1
L2272:
  br label %L2201  ; bound check
L2273:
  store i8 %t241, ptr %got_s514  ; OUT param copy-back
  br label %L2267
L2269:
  br label %L2267
  ; -- END IF
L2267:
  br label %L2262
L2264:
  br label %L2262
  ; -- END IF
L2262:
  br label %L2257
L2259:
  br label %L2257
  ; -- END IF
L2257:
  br label %L2244
L2254:
  br label %L2244
  ; -- END IF
L2244:
  br label %L2211
L2243:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1465:9]
  ; CALL Match
  ; apply Match (procedure)
  %t248 = add i8 0, 69
  %t249 = add i8 0, 101
  call void @match_s529(ptr %__frame_base, i8 %t248, i8 %t249, ptr %t251)
  %t252 = load i8, ptr %t251  ; copy-out
  %t255 = sext i8 %t252 to i32
  %t256 = icmp sge i32 %t255, 0
  %t257 = icmp sle i32 %t255, 1
  %t258 = and i1 %t256, %t257
  br i1 %t258, label %L2275, label %L2274, !prof !1
L2274:
  br label %L2201  ; bound check
L2275:
  store i8 %t252, ptr %has_e_s518  ; OUT param copy-back
  ; [turboada-runtime.ada:1466:9]
  ; IF statement
  ; -- evaluate condition
  %t259 = load i8, ptr %has_e_s518
  %t260 = icmp ne i8 %t259, 0
  br i1 %t260, label %L2277, label %L2278  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2277:
  ; [turboada-runtime.ada:1466:23]
  ; CALL Match
  ; apply Match (procedure)
  %t261 = add i8 0, 43
  %t262 = add i8 0, 45
  call void @match_s529(ptr %__frame_base, i8 %t261, i8 %t262, ptr %t264)
  %t265 = load i8, ptr %t264  ; copy-out
  %t268 = sext i8 %t265 to i32
  %t269 = icmp sge i32 %t268, 0
  %t270 = icmp sle i32 %t268, 1
  %t271 = and i1 %t269, %t270
  br i1 %t271, label %L2280, label %L2279, !prof !1
L2279:
  br label %L2201  ; bound check
L2280:
  store i8 %t265, ptr %got_s514  ; OUT param copy-back
  ; [turboada-runtime.ada:1466:46]
  ; CALL Skip_Digits
  ; apply Skip_Digits (procedure)
  call void @skip_digits_s524(ptr %__frame_base, ptr %t273)
  %t274 = load i8, ptr %t273  ; copy-out
  %t277 = sext i8 %t274 to i32
  %t278 = icmp sge i32 %t277, 0
  %t279 = icmp sle i32 %t277, 1
  %t280 = and i1 %t278, %t279
  br i1 %t280, label %L2282, label %L2281, !prof !1
L2281:
  br label %L2201  ; bound check
L2282:
  store i8 %t274, ptr %got_s514  ; OUT param copy-back
  br label %L2276
L2278:
  br label %L2276
  ; -- END IF
L2276:
  br label %L2211
  ; -- END IF
L2211:
  ; [turboada-runtime.ada:1468:7]
  ; RETURN from Scan_String_Number
  %t281 = load i32, ptr %i_s512
  %t282 = add i32 0, 1
  %t284 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t281, i32 %t282)
  %t285 = extractvalue {i32, i1} %t284, 0
  %t286 = extractvalue {i32, i1} %t284, 1
  br i1 %t286, label %L2283, label %L2284, !prof !0
L2283:
  br label %L2201  ; arithmetic overflow
L2284:
  ret i32 %t285
}


; ============================================================
; PROCEDURE Match (nested)
  ; [turboada-runtime.ada:1425:5]
; ============================================================
define linkonce_odr void @match_s529(ptr %__parent_frame, i8 %p0, i8 %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %c1_s530 = alloca i8
  %c2_s531 = alloca i8
  %__frame.s_s509 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.i_s512 = getelementptr i8, ptr %__parent_frame, i64 80
  %__frame.hi_s513 = getelementptr i8, ptr %__parent_frame, i64 84
  store i8 %p0, ptr %c1_s530
  store i8 %p1, ptr %c2_s531
  %got_s532 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [turboada-runtime.ada:1427:9]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %__frame.i_s512
  %t6 = load i32, ptr %__frame.hi_s513
  %t7 = icmp sle i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Landthen_check2290
Landthen_check2290:
  br i1 %t9, label %Landthen_right2288, label %Landthen_done2289
Landthen_right2288:
  ; apply S (symbol)
  %t10 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = load i32, ptr %__frame.i_s512
  %a.last = sext i32 %t17 to i64
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t19  ; index - first
  %t22 = sub i64 %t20, %t19
  %t23 = add i64 %t22, 1
  %t24 = icmp slt i64 %t23, 1
  %index.room = select i1 %t24, i64 0, i64 %t23  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L2291, label %L2292, !prof !0
L2291:
  br label %L2293
L2293:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index check failed
  unreachable
L2292:
  %t28 = sext i32 %t17 to i64
  %t29 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t28, %t29  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t33 = load i8, ptr %c1_s530, !range !16
  %t34 = icmp eq i8 %a.elt, %t33
  %t35 = zext i1 %t34 to i8
  ; apply S (symbol)
  %t36 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data.37 = extractvalue {ptr, ptr} %t36, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = load i32, ptr %__frame.i_s512
  %a.last.44 = sext i32 %t43 to i64
  %t45 = sext i32 %a1.first.40 to i64
  %t46 = sext i32 %a1.last.42 to i64
  %index.offset.47 = sub i64 %a.last.44, %t45  ; index - first
  %t48 = sub i64 %t46, %t45
  %t49 = add i64 %t48, 1
  %t50 = icmp slt i64 %t49, 1
  %index.room.51 = select i1 %t50, i64 0, i64 %t49  ; the elements
  %index.outside.52 = icmp uge i64 %index.offset.47, %index.room.51
  br i1 %index.outside.52, label %L2294, label %L2295, !prof !0
L2294:
  br label %L2293  ; index check failed
L2295:
  %t53 = sext i32 %t43 to i64
  %t54 = sext i32 %a1.first.40 to i64
  %elt.offset.55 = sub nsw i64 %t53, %t54  ; index - A'FIRST
  %a.elt.addr.56 = getelementptr inbounds i8, ptr %a.data.37, i64 %elt.offset.55  ; &A (I)
  %a.elt.57 = load i8, ptr %a.elt.addr.56  ; A (I)
  %t58 = load i8, ptr %c2_s531, !range !16
  %t59 = icmp eq i8 %a.elt.57, %t58
  %t60 = zext i1 %t59 to i8
  %t62 = icmp ne i8 %t35, 0
  %t63 = icmp ne i8 %t60, 0
  %t61 = or i1 %t62, %t63
  %t64 = zext i1 %t61 to i8
  %t65 = icmp ne i8 %t64, 0
  br label %Landthen_merge2296
Landthen_merge2296:
  br label %Landthen_done2289
Landthen_done2289:
  %t66 = phi i1 [ false, %Landthen_check2290 ], [ %t65, %Landthen_merge2296 ]
  %t67 = zext i1 %t66 to i8
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L2297, label %L2298  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2297:
  ; [turboada-runtime.ada:1428:11]
  ; ASSIGN I :=
  %t69 = load i32, ptr %__frame.i_s512
  %t70 = add i32 0, 1
  %t72 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t69, i32 %t70)
  %t73 = extractvalue {i32, i1} %t72, 0
  %t74 = extractvalue {i32, i1} %t72, 1
  br i1 %t74, label %L2299, label %L2300, !prof !0
L2299:
  br label %L2293  ; arithmetic overflow
L2300:
  store i32 %t73, ptr %__frame.i_s512  ; assignment
  ; [turboada-runtime.ada:1428:23]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %got_s532  ; assignment
  br label %L2287
L2298:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1430:11]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %got_s532  ; assignment
  br label %L2287
  ; -- END IF
L2287:
  ret void
}


; ============================================================
; PROCEDURE Skip_Extended (nested)
  ; [turboada-runtime.ada:1416:5]
; ============================================================
define linkonce_odr void @skip_extended_s527(ptr %__parent_frame) {
entry:
  %after_s528 = alloca i8, align 4
  %__frame.s_s509 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.i_s512 = getelementptr i8, ptr %__parent_frame, i64 80
  %__frame.hi_s513 = getelementptr i8, ptr %__parent_frame, i64 84
  ; [turboada-runtime.ada:1417:7]
  ; VAR After : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s528
  ; [turboada-runtime.ada:1419:9]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2303
  ; -- loop header (L2303)
L2303:
  ; -- WHILE condition
  %t7 = load i32, ptr %__frame.i_s512
  %t8 = load i32, ptr %__frame.hi_s513
  %t9 = icmp sle i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L2304, label %L2305  ; WHILE cond -> body/exit
  ; -- loop body (L2304)
L2304:
  ; [turboada-runtime.ada:1420:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Ext (function)
  ; apply S (symbol)
  %t12 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = load i32, ptr %__frame.i_s512
  %a.last = sext i32 %t19 to i64
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t21  ; index - first
  %t24 = sub i64 %t22, %t21
  %t25 = add i64 %t24, 1
  %t26 = icmp slt i64 %t25, 1
  %index.room = select i1 %t26, i64 0, i64 %t25  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L2307, label %L2308, !prof !0
L2307:
  br label %L2309
L2309:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; index check failed
  unreachable
L2308:
  %t30 = sext i32 %t19 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t35 = call i8 @is_ext_s522(ptr %__parent_frame, i8 %a.elt)
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L2310, label %L2311  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2310:
  ; [turboada-runtime.ada:1420:34]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_s528  ; assignment
  ; [turboada-runtime.ada:1420:49]
  ; ASSIGN I :=
  %t39 = load i32, ptr %__frame.i_s512
  %t40 = add i32 0, 1
  %t42 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t39, i32 %t40)
  %t43 = extractvalue {i32, i1} %t42, 0
  %t44 = extractvalue {i32, i1} %t42, 1
  br i1 %t44, label %L2312, label %L2313, !prof !0
L2312:
  br label %L2309  ; arithmetic overflow
L2313:
  store i32 %t43, ptr %__frame.i_s512  ; assignment
  br label %L2306

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1421:11]
L2311:
  ; apply S (symbol)
  %t46 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data.47 = extractvalue {ptr, ptr} %t46, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t53 = load i32, ptr %__frame.i_s512
  %a.last.54 = sext i32 %t53 to i64
  %t55 = sext i32 %a1.first.50 to i64
  %t56 = sext i32 %a1.last.52 to i64
  %index.offset.57 = sub i64 %a.last.54, %t55  ; index - first
  %t58 = sub i64 %t56, %t55
  %t59 = add i64 %t58, 1
  %t60 = icmp slt i64 %t59, 1
  %index.room.61 = select i1 %t60, i64 0, i64 %t59  ; the elements
  %index.outside.62 = icmp uge i64 %index.offset.57, %index.room.61
  br i1 %index.outside.62, label %L2314, label %L2315, !prof !0
L2314:
  br label %L2309  ; index check failed
L2315:
  %t63 = sext i32 %t53 to i64
  %t64 = sext i32 %a1.first.50 to i64
  %elt.offset.65 = sub nsw i64 %t63, %t64  ; index - A'FIRST
  %a.elt.addr.66 = getelementptr inbounds i8, ptr %a.data.47, i64 %elt.offset.65  ; &A (I)
  %a.elt.67 = load i8, ptr %a.elt.addr.66  ; A (I)
  %t68 = add i8 0, 95
  %t69 = icmp eq i8 %a.elt.67, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Landthen_check2318
Landthen_check2318:
  br i1 %t71, label %Landthen_right2316, label %Landthen_done2317
Landthen_right2316:
  %t72 = load i8, ptr %after_s528, !range !9
  %t73 = icmp ne i8 %t72, 0
  br label %Landthen_merge2319
Landthen_merge2319:
  br label %Landthen_done2317
Landthen_done2317:
  %t74 = phi i1 [ false, %Landthen_check2318 ], [ %t73, %Landthen_merge2319 ]
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L2320, label %L2321  ; ELSIF cond
L2320:
  ; [turboada-runtime.ada:1421:49]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s528  ; assignment
  ; [turboada-runtime.ada:1421:65]
  ; ASSIGN I :=
  %t79 = load i32, ptr %__frame.i_s512
  %t80 = add i32 0, 1
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L2322, label %L2323, !prof !0
L2322:
  br label %L2309  ; arithmetic overflow
L2323:
  store i32 %t83, ptr %__frame.i_s512  ; assignment
  br label %L2306
L2321:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1422:16]
  ; EXIT (innermost loop)
  br label %L2305  ; unconditional exit
  ; -- END IF
L2306:
  ; -- back to loop header
  br label %L2303
  ; -- END LOOP (L2305)
L2305:
  ret void
}


; ============================================================
; PROCEDURE Skip_Digits (nested)
  ; [turboada-runtime.ada:1405:5]
; ============================================================
define linkonce_odr void @skip_digits_s524(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(1) %p0) {
entry:
  %after_s526 = alloca i8, align 4
  %__frame.s_s509 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.i_s512 = getelementptr i8, ptr %__parent_frame, i64 80
  %__frame.hi_s513 = getelementptr i8, ptr %__parent_frame, i64 84
  %got_s525 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime.ada:1406:7]
  ; VAR After : i8
  ; [turboada-runtime.ada:1408:9]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %__frame.i_s512
  %t6 = load i32, ptr %__frame.hi_s513
  %t7 = icmp sgt i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Lorelse_check2329
Lorelse_check2329:
  br i1 %t9, label %Lorelse_done2328, label %Lorelse_right2327
Lorelse_right2327:
  ; apply Is_Dig (function)
  ; apply S (symbol)
  %t10 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = load i32, ptr %__frame.i_s512
  %a.last = sext i32 %t17 to i64
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t19  ; index - first
  %t22 = sub i64 %t20, %t19
  %t23 = add i64 %t22, 1
  %t24 = icmp slt i64 %t23, 1
  %index.room = select i1 %t24, i64 0, i64 %t23  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L2330, label %L2331, !prof !0
L2330:
  br label %L2332
L2332:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index check failed
  unreachable
L2331:
  %t28 = sext i32 %t17 to i64
  %t29 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t28, %t29  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t33 = call i8 @is_dig_s520(ptr %__parent_frame, i8 %a.elt)
  %t35 = icmp ne i8 %t33, 0
  %t36 = xor i1 %t35, 1
  %t34 = zext i1 %t36 to i8
  %t37 = icmp ne i8 %t34, 0
  br label %Lorelse_merge2333
Lorelse_merge2333:
  br label %Lorelse_done2328
Lorelse_done2328:
  %t38 = phi i1 [ true, %Lorelse_check2329 ], [ %t37, %Lorelse_merge2333 ]
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L2334, label %L2335  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2334:
  ; [turboada-runtime.ada:1408:51]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %got_s525  ; assignment
  ; [turboada-runtime.ada:1408:65]
  ; RETURN from Skip_Digits
  ret void
L2335:
  br label %L2326
  ; -- END IF
L2326:
  ; [turboada-runtime.ada:1409:9]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %got_s525  ; assignment
  ; [turboada-runtime.ada:1409:22]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_s526  ; assignment
  ; [turboada-runtime.ada:1409:37]
  ; ASSIGN I :=
  %t47 = load i32, ptr %__frame.i_s512
  %t48 = add i32 0, 1
  %t50 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t47, i32 %t48)
  %t51 = extractvalue {i32, i1} %t50, 0
  %t52 = extractvalue {i32, i1} %t50, 1
  br i1 %t52, label %L2336, label %L2337, !prof !0
L2336:
  br label %L2332  ; arithmetic overflow
L2337:
  store i32 %t51, ptr %__frame.i_s512  ; assignment
  ; [turboada-runtime.ada:1410:9]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2338
  ; -- loop header (L2338)
L2338:
  ; -- WHILE condition
  %t55 = load i32, ptr %__frame.i_s512
  %t56 = load i32, ptr %__frame.hi_s513
  %t57 = icmp sle i32 %t55, %t56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L2339, label %L2340  ; WHILE cond -> body/exit
  ; -- loop body (L2339)
L2339:
  ; [turboada-runtime.ada:1411:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Dig (function)
  ; apply S (symbol)
  %t60 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = load i32, ptr %__frame.i_s512
  %a.last.68 = sext i32 %t67 to i64
  %t69 = sext i32 %a1.first.64 to i64
  %t70 = sext i32 %a1.last.66 to i64
  %index.offset.71 = sub i64 %a.last.68, %t69  ; index - first
  %t72 = sub i64 %t70, %t69
  %t73 = add i64 %t72, 1
  %t74 = icmp slt i64 %t73, 1
  %index.room.75 = select i1 %t74, i64 0, i64 %t73  ; the elements
  %index.outside.76 = icmp uge i64 %index.offset.71, %index.room.75
  br i1 %index.outside.76, label %L2342, label %L2343, !prof !0
L2342:
  br label %L2332  ; index check failed
L2343:
  %t77 = sext i32 %t67 to i64
  %t78 = sext i32 %a1.first.64 to i64
  %elt.offset.79 = sub nsw i64 %t77, %t78  ; index - A'FIRST
  %a.elt.addr.80 = getelementptr inbounds i8, ptr %a.data.61, i64 %elt.offset.79  ; &A (I)
  %a.elt.81 = load i8, ptr %a.elt.addr.80  ; A (I)
  %t82 = call i8 @is_dig_s520(ptr %__parent_frame, i8 %a.elt.81)
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L2344, label %L2345  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2344:
  ; [turboada-runtime.ada:1411:34]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_s526  ; assignment
  ; [turboada-runtime.ada:1411:49]
  ; ASSIGN I :=
  %t86 = load i32, ptr %__frame.i_s512
  %t87 = add i32 0, 1
  %t89 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t86, i32 %t87)
  %t90 = extractvalue {i32, i1} %t89, 0
  %t91 = extractvalue {i32, i1} %t89, 1
  br i1 %t91, label %L2346, label %L2347, !prof !0
L2346:
  br label %L2332  ; arithmetic overflow
L2347:
  store i32 %t90, ptr %__frame.i_s512  ; assignment
  br label %L2341

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1412:11]
L2345:
  ; apply S (symbol)
  %t93 = load {ptr, ptr}, ptr %__frame.s_s509
  %a.data.94 = extractvalue {ptr, ptr} %t93, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = load i32, ptr %__frame.i_s512
  %a.last.101 = sext i32 %t100 to i64
  %t102 = sext i32 %a1.first.97 to i64
  %t103 = sext i32 %a1.last.99 to i64
  %index.offset.104 = sub i64 %a.last.101, %t102  ; index - first
  %t105 = sub i64 %t103, %t102
  %t106 = add i64 %t105, 1
  %t107 = icmp slt i64 %t106, 1
  %index.room.108 = select i1 %t107, i64 0, i64 %t106  ; the elements
  %index.outside.109 = icmp uge i64 %index.offset.104, %index.room.108
  br i1 %index.outside.109, label %L2348, label %L2349, !prof !0
L2348:
  br label %L2332  ; index check failed
L2349:
  %t110 = sext i32 %t100 to i64
  %t111 = sext i32 %a1.first.97 to i64
  %elt.offset.112 = sub nsw i64 %t110, %t111  ; index - A'FIRST
  %a.elt.addr.113 = getelementptr inbounds i8, ptr %a.data.94, i64 %elt.offset.112  ; &A (I)
  %a.elt.114 = load i8, ptr %a.elt.addr.113  ; A (I)
  %t115 = add i8 0, 95
  %t116 = icmp eq i8 %a.elt.114, %t115
  %t117 = zext i1 %t116 to i8
  %t118 = icmp ne i8 %t117, 0
  br label %Landthen_check2352
Landthen_check2352:
  br i1 %t118, label %Landthen_right2350, label %Landthen_done2351
Landthen_right2350:
  %t119 = load i8, ptr %after_s526, !range !9
  %t120 = icmp ne i8 %t119, 0
  br label %Landthen_merge2353
Landthen_merge2353:
  br label %Landthen_done2351
Landthen_done2351:
  %t121 = phi i1 [ false, %Landthen_check2352 ], [ %t120, %Landthen_merge2353 ]
  %t122 = zext i1 %t121 to i8
  %t123 = icmp ne i8 %t122, 0
  br i1 %t123, label %L2354, label %L2355  ; ELSIF cond
L2354:
  ; [turboada-runtime.ada:1412:49]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s526  ; assignment
  ; [turboada-runtime.ada:1412:65]
  ; ASSIGN I :=
  %t126 = load i32, ptr %__frame.i_s512
  %t127 = add i32 0, 1
  %t129 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L2356, label %L2357, !prof !0
L2356:
  br label %L2332  ; arithmetic overflow
L2357:
  store i32 %t130, ptr %__frame.i_s512  ; assignment
  br label %L2341
L2355:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1413:16]
  ; EXIT (innermost loop)
  br label %L2340  ; unconditional exit
  ; -- END IF
L2341:
  ; -- back to loop header
  br label %L2338
  ; -- END LOOP (L2340)
L2340:
  ret void
}


; ============================================================
; FUNCTION Is_Ext (nested)
  ; [turboada-runtime.ada:1400:5]
; ============================================================
define linkonce_odr i8 @is_ext_s522(ptr %__parent_frame, i8 %p0) nounwind uwtable {
entry:
  %one_character_s523 = alloca i8
  store i8 %p0, ptr %one_character_s523
  ; [turboada-runtime.ada:1402:9]
  ; RETURN from Is_Ext
  %t5 = load i8, ptr %one_character_s523, !range !16
  %t6 = add i8 0, 48
  %t7 = icmp sge i8 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = load i8, ptr %one_character_s523, !range !16
  %t10 = add i8 0, 57
  %t11 = icmp sle i8 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t8, 0
  %t15 = icmp ne i8 %t12, 0
  %t13 = and i1 %t14, %t15
  %t16 = zext i1 %t13 to i8
  %t17 = load i8, ptr %one_character_s523, !range !16
  %t18 = add i8 0, 65
  %t19 = icmp sge i8 %t17, %t18
  %t20 = zext i1 %t19 to i8
  %t21 = load i8, ptr %one_character_s523, !range !16
  %t22 = add i8 0, 70
  %t23 = icmp sle i8 %t21, %t22
  %t24 = zext i1 %t23 to i8
  %t26 = icmp ne i8 %t20, 0
  %t27 = icmp ne i8 %t24, 0
  %t25 = and i1 %t26, %t27
  %t28 = zext i1 %t25 to i8
  %t30 = icmp ne i8 %t16, 0
  %t31 = icmp ne i8 %t28, 0
  %t29 = or i1 %t30, %t31
  %t32 = zext i1 %t29 to i8
  %t33 = load i8, ptr %one_character_s523, !range !16
  %t34 = add i8 0, 97
  %t35 = icmp sge i8 %t33, %t34
  %t36 = zext i1 %t35 to i8
  %t37 = load i8, ptr %one_character_s523, !range !16
  %t38 = add i8 0, 102
  %t39 = icmp sle i8 %t37, %t38
  %t40 = zext i1 %t39 to i8
  %t42 = icmp ne i8 %t36, 0
  %t43 = icmp ne i8 %t40, 0
  %t41 = and i1 %t42, %t43
  %t44 = zext i1 %t41 to i8
  %t46 = icmp ne i8 %t32, 0
  %t47 = icmp ne i8 %t44, 0
  %t45 = or i1 %t46, %t47
  %t48 = zext i1 %t45 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t48
}


; ============================================================
; FUNCTION Is_Dig (nested)
  ; [turboada-runtime.ada:1398:5]
; ============================================================
define linkonce_odr i8 @is_dig_s520(ptr %__parent_frame, i8 %p0) nounwind uwtable {
entry:
  %one_character_s521 = alloca i8
  store i8 %p0, ptr %one_character_s521
  ; [turboada-runtime.ada:1399:13]
  ; RETURN from Is_Dig
  %t5 = load i8, ptr %one_character_s521, !range !16
  %t6 = add i8 0, 48
  %t7 = icmp sge i8 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = load i8, ptr %one_character_s521, !range !16
  %t10 = add i8 0, 57
  %t11 = icmp sle i8 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t8, 0
  %t15 = icmp ne i8 %t12, 0
  %t13 = and i1 %t14, %t15
  %t16 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t16
}


; ============================================================
; PROCEDURE Read_Number_Token
  ; [turboada-runtime.ada:1470:3]
; ============================================================
define linkonce_odr void @text_io__read_number_token_s4007846783(i32 %p0, i32 %p1, i8 %p2, ptr nonnull %p3, ptr nonnull dereferenceable(4) %p4) {
entry:
  %__frame_base = alloca i8, i64 408, align 16
  %local_s539 = getelementptr i8, ptr %__frame_base, i64 96  ; Local in the activation record
  %p_s540 = getelementptr i8, ptr %__frame_base, i64 352  ; P in the activation record
  %loaded_s541 = getelementptr i8, ptr %__frame_base, i64 356  ; Loaded in the activation record
  %based_s542 = getelementptr i8, ptr %__frame_base, i64 360  ; Based in the activation record
  %dot1_s543 = getelementptr i8, ptr %__frame_base, i64 364  ; Dot1 in the activation record
  %dot2_s544 = getelementptr i8, ptr %__frame_base, i64 368  ; Dot2 in the activation record
  %has_e_s545 = getelementptr i8, ptr %__frame_base, i64 372  ; Has_E in the activation record
  %frac_s546 = getelementptr i8, ptr %__frame_base, i64 376  ; Frac in the activation record
  %hash_char_s547 = getelementptr i8, ptr %__frame_base, i64 380  ; Hash_Char in the activation record
  %cc_s548 = getelementptr i8, ptr %__frame_base, i64 384  ; Cc in the activation record
  %i_s563 = alloca i32  ; loop parameter
  %lo_s564 = getelementptr i8, ptr %__frame_base, i64 392  ; Lo in the activation record
  %hi_s565 = getelementptr i8, ptr %__frame_base, i64 396  ; Hi in the activation record
  %t262 = alloca i8  ; copy-in/copy-out temp
  %t271 = alloca i8  ; copy-in/copy-out temp
  %t284 = alloca i8  ; copy-in/copy-out temp
  %t314 = alloca i8  ; copy-in/copy-out temp
  %t327 = alloca i8  ; copy-in/copy-out temp
  %t341 = alloca i8  ; copy-in/copy-out temp
  %t354 = alloca i8  ; copy-in/copy-out temp
  %t368 = alloca i8  ; copy-in/copy-out temp
  %t379 = alloca i8  ; copy-in/copy-out temp
  %t392 = alloca i8  ; copy-in/copy-out temp
  %t401 = alloca i8  ; copy-in/copy-out temp
  %t430 = alloca i8  ; copy-in/copy-out temp
  %t441 = alloca i8  ; copy-in/copy-out temp
  %t454 = alloca i8  ; copy-in/copy-out temp
  %t467 = alloca i8  ; copy-in/copy-out temp
  %t476 = alloca i8  ; copy-in/copy-out temp
  %t487 = alloca i8  ; copy-in/copy-out temp
  %t500 = alloca i8  ; copy-in/copy-out temp
  %t509 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2363, label %L2362, !prof !1  ; stack extent probe
L2362:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2363
L2363:
  ; Frame for nested function access
  %table_slot_s534 = getelementptr i8, ptr %__frame_base, i64 48
  store i32 %p0, ptr %table_slot_s534
  %width_s535 = getelementptr i8, ptr %__frame_base, i64 56
  store i32 %p1, ptr %width_s535
  %allow_point_s536 = getelementptr i8, ptr %__frame_base, i64 64
  store i8 %p2, ptr %allow_point_s536
  %scratch_s537 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 72
  store ptr %p3, ptr %t5
  %text_length_s538 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 88
  store ptr %p4, ptr %t6
  ; [turboada-runtime.ada:1475:5]
  ; VAR Local : ptr
  ; [turboada-runtime.ada:1476:5]
  ; VAR P : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %p_s540
  ; [turboada-runtime.ada:1477:5]
  ; VAR Loaded : i8
  ; VAR Based : i8
  ; VAR Dot1 : i8
  ; VAR Dot2 : i8
  ; VAR Has_E : i8
  ; VAR Frac : i8
  ; [turboada-runtime.ada:1478:5]
  ; VAR Hash_Char : i32
  ; [turboada-runtime.ada:1479:5]
  ; VAR Cc : i32
  store i1 true, ptr @store_s549.elab  ; Store body elaborated
  store i1 true, ptr @load_char_s551.elab  ; Load_Char body elaborated
  store i1 true, ptr @load_digits_s556.elab  ; Load_Digits body elaborated
  store i1 true, ptr @load_extended_s560.elab  ; Load_Extended body elaborated
  ; [turboada-runtime.ada:1533:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i32, ptr %width_s535
  %t9 = add i32 0, 0
  %t10 = icmp sgt i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L2365, label %L2366  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2365:
  ; [turboada-runtime.ada:1534:9]
  ; ASSIGN Cc :=
  ; apply Raw_Peek (function)
  %t13 = load i32, ptr %table_slot_s534
  %t14 = call i32 @text_io__raw_peek_s2598070833(i32 %t13)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t14, ptr %cc_s548  ; assignment
  ; [turboada-runtime.ada:1535:9]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i32, ptr %cc_s548
  %t17 = add i32 0, 10
  %t18 = icmp eq i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = load i32, ptr %cc_s548
  %t21 = add i32 0, 12
  %t22 = icmp eq i32 %t20, %t21
  %t23 = zext i1 %t22 to i8
  %t25 = icmp ne i8 %t19, 0
  %t26 = icmp ne i8 %t23, 0
  %t24 = or i1 %t25, %t26
  %t27 = zext i1 %t24 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L2368, label %L2369  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2368:
  ; [turboada-runtime.ada:1535:36]
  ; RAISE text_io__data_error
  %t29 = ptrtoint ptr @__exc.text_io__data_error to i64
  call void @__ada_raise(i64 %t29)  ; raise statement
  unreachable
L2369:
  br label %L2367
  ; -- END IF
L2367:
  ; [turboada-runtime.ada:1536:9]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t30 = add i32 0, 1
  %t31 = load i32, ptr %width_s535
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %t30, %t31
  br i1 %I.range.null, label %L2373, label %L2370, !prof !5  ; -> loop.exit / loop.init
L2370:
  store i32 %t30, ptr %i_s563
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2371
L2371:
  %t34 = load i32, ptr %i_s563
  ; [turboada-runtime.ada:1537:11]
  ; ASSIGN Cc :=
  ; apply Raw_Peek (function)
  %t35 = load i32, ptr %table_slot_s534
  %t36 = call i32 @text_io__raw_peek_s2598070833(i32 %t35)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t36, ptr %cc_s548  ; assignment
  ; [turboada-runtime.ada:1538:11]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t38 = load i32, ptr %cc_s548
  %t39 = add i32 0, 0
  %t40 = icmp slt i32 %t38, %t39
  %t41 = zext i1 %t40 to i8
  %t42 = load i32, ptr %cc_s548
  %t43 = add i32 0, 10
  %t44 = icmp eq i32 %t42, %t43
  %t45 = zext i1 %t44 to i8
  %t47 = icmp ne i8 %t41, 0
  %t48 = icmp ne i8 %t45, 0
  %t46 = or i1 %t47, %t48
  %t49 = zext i1 %t46 to i8
  %t50 = load i32, ptr %cc_s548
  %t51 = add i32 0, 12
  %t52 = icmp eq i32 %t50, %t51
  %t53 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t49, 0
  %t56 = icmp ne i8 %t53, 0
  %t54 = or i1 %t55, %t56
  %t57 = zext i1 %t54 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L2373, label %L2374
L2374:
  ; [turboada-runtime.ada:1539:11]
  ; ASSIGN Cc :=
  ; apply Raw_Get (function)
  %t59 = load i32, ptr %table_slot_s534
  %t60 = call i32 @text_io__raw_get_s2598070833(i32 %t59)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t60, ptr %cc_s548  ; assignment
  ; [turboada-runtime.ada:1539:39]
  ; CALL Store
  ; apply Store (procedure)
  %t62 = load i32, ptr %cc_s548
  call void @store_s549(ptr %__frame_base, i32 %t62)
  br label %L2372
L2372:
  %I.at.last = icmp eq i32 %t34, %t31
  br i1 %I.at.last, label %L2373, label %L2375  ; -> loop.exit / loop.inc
L2375:
  %t64 = add nsw i32 %t34, 1
  store i32 %t64, ptr %i_s563
  br label %L2371
L2373:
  ; [turboada-runtime.ada:1541:9]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:1542:11]
  ; VAR Lo : i32
  %t65 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t65, ptr %lo_s564
  ; [turboada-runtime.ada:1543:11]
  ; VAR Hi : i32
  %t66 = load i32, ptr %p_s540
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t66, ptr %hi_s565
  ; [turboada-runtime.ada:1545:13]
  ; LOOP (anonymous)
  %iteration.mark.67 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2376
  ; -- loop header (L2376)
L2376:
  ; -- WHILE condition
  %t68 = load i32, ptr %lo_s564
  %t69 = load i32, ptr %hi_s565
  %t70 = icmp sle i32 %t68, %t69
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Landthen_check2381
Landthen_check2381:
  br i1 %t72, label %Landthen_right2379, label %Landthen_done2380
Landthen_right2379:
  ; apply Local (symbol)
  %t74 = load i32, ptr %lo_s564
  %index.below.first = icmp slt i32 %t74, 1
  %index.above.last = icmp sgt i32 %t74, 256
  %t77 = or i1 %index.below.first, %index.above.last
  br i1 %t77, label %L2382, label %L2383, !prof !0
L2382:
  br label %L2384
L2384:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; index check failed
  unreachable
L2383:
  %t79 = zext i32 %t74 to i64
  %elt.offset = sub nsw i64 %t79, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %local_s539, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t83 = add i8 0, 32
  %t84 = icmp eq i8 %a.elt, %t83
  %t85 = zext i1 %t84 to i8
  ; apply Local (symbol)
  %t87 = load i32, ptr %lo_s564
  %index.below.first.88 = icmp slt i32 %t87, 1
  %index.above.last.89 = icmp sgt i32 %t87, 256
  %t90 = or i1 %index.below.first.88, %index.above.last.89
  br i1 %t90, label %L2385, label %L2386, !prof !0
L2385:
  br label %L2384  ; index check failed
L2386:
  %t91 = zext i32 %t87 to i64
  %elt.offset.92 = sub nsw i64 %t91, 1  ; index - A'FIRST
  %a.elt.addr.93 = getelementptr inbounds i8, ptr %local_s539, i64 %elt.offset.92  ; &A (I)
  %a.elt.94 = load i8, ptr %a.elt.addr.93  ; A (I)
  %t96 = add i32 0, 9
  %t97 = icmp slt i32 %t96, 0
  br i1 %t97, label %L2389, label %L2387, !prof !0
L2387:
  %t98 = icmp sgt i32 %t96, 127
  br i1 %t98, label %L2389, label %L2388, !prof !0
L2389:
  br label %L2384  ; 'VAL
L2388:
  %t99 = trunc i32 %t96 to i8
  %t100 = icmp eq i8 %a.elt.94, %t99
  %t101 = zext i1 %t100 to i8
  %t103 = icmp ne i8 %t85, 0
  %t104 = icmp ne i8 %t101, 0
  %t102 = or i1 %t103, %t104
  %t105 = zext i1 %t102 to i8
  %t106 = icmp ne i8 %t105, 0
  br label %Landthen_merge2390
Landthen_merge2390:
  br label %Landthen_done2380
Landthen_done2380:
  %t107 = phi i1 [ false, %Landthen_check2381 ], [ %t106, %Landthen_merge2390 ]
  %t108 = zext i1 %t107 to i8
  %t109 = icmp ne i8 %t108, 0
  br i1 %t109, label %L2377, label %L2378  ; WHILE cond -> body/exit
  ; -- loop body (L2377)
L2377:
  ; [turboada-runtime.ada:1546:15]
  ; ASSIGN Lo :=
  %t110 = load i32, ptr %lo_s564
  %t111 = add i32 0, 1
  %t113 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t110, i32 %t111)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L2391, label %L2392, !prof !0
L2391:
  br label %L2384  ; arithmetic overflow
L2392:
  store i32 %t114, ptr %lo_s564  ; assignment
  ; -- back to loop header
  br label %L2376
  ; -- END LOOP (L2378)
L2378:
  ; [turboada-runtime.ada:1548:13]
  ; LOOP (anonymous)
  %iteration.mark.117 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2393
  ; -- loop header (L2393)
L2393:
  ; -- WHILE condition
  %t118 = load i32, ptr %hi_s565
  %t119 = load i32, ptr %lo_s564
  %t120 = icmp sge i32 %t118, %t119
  %t121 = zext i1 %t120 to i8
  %t122 = icmp ne i8 %t121, 0
  br label %Landthen_check2398
Landthen_check2398:
  br i1 %t122, label %Landthen_right2396, label %Landthen_done2397
Landthen_right2396:
  ; apply Local (symbol)
  %t124 = load i32, ptr %hi_s565
  %index.below.first.125 = icmp slt i32 %t124, 1
  %index.above.last.126 = icmp sgt i32 %t124, 256
  %t127 = or i1 %index.below.first.125, %index.above.last.126
  br i1 %t127, label %L2399, label %L2400, !prof !0
L2399:
  br label %L2384  ; index check failed
L2400:
  %t128 = zext i32 %t124 to i64
  %elt.offset.129 = sub nsw i64 %t128, 1  ; index - A'FIRST
  %a.elt.addr.130 = getelementptr inbounds i8, ptr %local_s539, i64 %elt.offset.129  ; &A (I)
  %a.elt.131 = load i8, ptr %a.elt.addr.130  ; A (I)
  %t132 = add i8 0, 32
  %t133 = icmp eq i8 %a.elt.131, %t132
  %t134 = zext i1 %t133 to i8
  ; apply Local (symbol)
  %t136 = load i32, ptr %hi_s565
  %index.below.first.137 = icmp slt i32 %t136, 1
  %index.above.last.138 = icmp sgt i32 %t136, 256
  %t139 = or i1 %index.below.first.137, %index.above.last.138
  br i1 %t139, label %L2401, label %L2402, !prof !0
L2401:
  br label %L2384  ; index check failed
L2402:
  %t140 = zext i32 %t136 to i64
  %elt.offset.141 = sub nsw i64 %t140, 1  ; index - A'FIRST
  %a.elt.addr.142 = getelementptr inbounds i8, ptr %local_s539, i64 %elt.offset.141  ; &A (I)
  %a.elt.143 = load i8, ptr %a.elt.addr.142  ; A (I)
  %t145 = add i32 0, 9
  %t146 = icmp slt i32 %t145, 0
  br i1 %t146, label %L2405, label %L2403, !prof !0
L2403:
  %t147 = icmp sgt i32 %t145, 127
  br i1 %t147, label %L2405, label %L2404, !prof !0
L2405:
  br label %L2384  ; 'VAL
L2404:
  %t148 = trunc i32 %t145 to i8
  %t149 = icmp eq i8 %a.elt.143, %t148
  %t150 = zext i1 %t149 to i8
  %t152 = icmp ne i8 %t134, 0
  %t153 = icmp ne i8 %t150, 0
  %t151 = or i1 %t152, %t153
  %t154 = zext i1 %t151 to i8
  %t155 = icmp ne i8 %t154, 0
  br label %Landthen_merge2406
Landthen_merge2406:
  br label %Landthen_done2397
Landthen_done2397:
  %t156 = phi i1 [ false, %Landthen_check2398 ], [ %t155, %Landthen_merge2406 ]
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br i1 %t158, label %L2394, label %L2395  ; WHILE cond -> body/exit
  ; -- loop body (L2394)
L2394:
  ; [turboada-runtime.ada:1549:15]
  ; ASSIGN Hi :=
  %t159 = load i32, ptr %hi_s565
  %t160 = add i32 0, 1
  %t162 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t159, i32 %t160)
  %t163 = extractvalue {i32, i1} %t162, 0
  %t164 = extractvalue {i32, i1} %t162, 1
  br i1 %t164, label %L2407, label %L2408, !prof !0
L2407:
  br label %L2384  ; arithmetic overflow
L2408:
  store i32 %t163, ptr %hi_s565  ; assignment
  ; -- back to loop header
  br label %L2393
  ; -- END LOOP (L2395)
L2395:
  ; [turboada-runtime.ada:1551:13]
  ; ASSIGN Text_Length :=
  %t166 = load i32, ptr %hi_s565
  %t167 = load i32, ptr %lo_s564
  %t169 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t166, i32 %t167)
  %t170 = extractvalue {i32, i1} %t169, 0
  %t171 = extractvalue {i32, i1} %t169, 1
  br i1 %t171, label %L2409, label %L2410, !prof !0
L2409:
  br label %L2384  ; arithmetic overflow
L2410:
  %t172 = add i32 0, 1
  %t174 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t170, i32 %t172)
  %t175 = extractvalue {i32, i1} %t174, 0
  %t176 = extractvalue {i32, i1} %t174, 1
  br i1 %t176, label %L2411, label %L2412, !prof !0
L2411:
  br label %L2384  ; arithmetic overflow
L2412:
  store i32 %t175, ptr %text_length_s538  ; assignment
  ; [turboada-runtime.ada:1552:13]
  ; IF statement
  ; -- evaluate condition
  %t178 = load i32, ptr %hi_s565
  %t179 = load i32, ptr %lo_s564
  %t180 = icmp sge i32 %t178, %t179
  %t181 = zext i1 %t180 to i8
  %t182 = icmp ne i8 %t181, 0
  br i1 %t182, label %L2414, label %L2415  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2414:
  ; [turboada-runtime.ada:1552:30]
  ; ASSIGN indexed/slice :=
  %t183 = load {ptr, ptr}, ptr %scratch_s537
  %a.data = extractvalue {ptr, ptr} %t183, 0
  %a.bounds = extractvalue {ptr, ptr} %t183, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t191 = load {ptr, ptr}, ptr %scratch_s537
  %a.bounds.192 = extractvalue {ptr, ptr} %t191, 1
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %a.bounds.192, i32 0
  %a1.first.194 = load i32, ptr %a1.first.addr.193
  %t196 = load {ptr, ptr}, ptr %scratch_s537
  %a.bounds.197 = extractvalue {ptr, ptr} %t196, 1
  %a1.first.addr.198 = getelementptr inbounds i32, ptr %a.bounds.197, i32 0
  %a1.first.199 = load i32, ptr %a1.first.addr.198
  %t200 = load i32, ptr %hi_s565
  %t201 = load i32, ptr %lo_s564
  %t203 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t200, i32 %t201)
  %t204 = extractvalue {i32, i1} %t203, 0
  %t205 = extractvalue {i32, i1} %t203, 1
  br i1 %t205, label %L2416, label %L2417, !prof !0
L2416:
  br label %L2384  ; arithmetic overflow
L2417:
  %t207 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.199, i32 %t204)
  %t208 = extractvalue {i32, i1} %t207, 0
  %t209 = extractvalue {i32, i1} %t207, 1
  br i1 %t209, label %L2418, label %L2419, !prof !0
L2418:
  br label %L2384  ; arithmetic overflow
L2419:
  %t210 = sext i32 %a1.first.194 to i64
  %t211 = sext i32 %t208 to i64
  %t212 = sext i32 %a1.first to i64
  %t213 = sext i32 %a1.last to i64
  %t214 = icmp slt i64 %t210, %t212
  %t215 = icmp sgt i64 %t210, %t213
  %t216 = or i1 %t214, %t215
  %t217 = icmp slt i64 %t211, %t212
  %t218 = or i1 %t216, %t217
  %t219 = icmp sgt i64 %t211, %t213
  %t220 = or i1 %t218, %t219
  %t221 = icmp sle i64 %t210, %t211
  %t222 = and i1 %t220, %t221
  br i1 %t222, label %L2420, label %L2421, !prof !0
L2420:
  br label %L2384  ; slice bound outside array
L2421:
  %t223 = sub i64 %t210, %t212  ; slice start - array low
  %t224 = sext i64 %t210 to i128
  %t225 = sext i64 %t211 to i128
  %t226 = sub i128 %t225, %t224
  %t227 = add i128 %t226, 1
  %t228 = icmp sgt i128 %t224, %t225
  %t229 = select i1 %t228, i128 0, i128 %t227
  %t230 = trunc i128 %t229 to i64
  %t232 = load i32, ptr %lo_s564
  %t233 = load i32, ptr %hi_s565
  %t234 = sext i32 %t232 to i64
  %t235 = sext i32 %t233 to i64
  %t238 = icmp slt i64 %t234, 1
  %t239 = icmp sgt i64 %t234, 256
  %t240 = or i1 %t238, %t239
  %t241 = icmp slt i64 %t235, 1
  %t242 = or i1 %t240, %t241
  %t243 = icmp sgt i64 %t235, 256
  %t244 = or i1 %t242, %t243
  %t245 = icmp sle i64 %t234, %t235
  %t246 = and i1 %t244, %t245
  br i1 %t246, label %L2422, label %L2423, !prof !0
L2422:
  br label %L2384  ; slice bound outside array
L2423:
  %t247 = sub i64 %t234, 1  ; slice start - array low
  %t248 = sext i64 %t234 to i128
  %t249 = sext i64 %t235 to i128
  %t250 = sub i128 %t249, %t248
  %t251 = add i128 %t250, 1
  %t252 = icmp sgt i128 %t248, %t249
  %t253 = select i1 %t252, i128 0, i128 %t251
  %t254 = trunc i128 %t253 to i64
  %t255 = icmp ne i64 %t254, %t230
  br i1 %t255, label %L2424, label %L2425, !prof !0
L2424:
  br label %L2384  ; length check failed
L2425:
  %a.elt.addr.256 = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t223  ; &A (component)
  %a.elt.addr.257 = getelementptr inbounds [1 x i8], ptr %local_s539, i64 %t247  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.256, ptr %a.elt.addr.257, i64 %t230, i1 false)
  br label %L2413
L2415:
  br label %L2413
  ; -- END IF
L2413:
  ; [turboada-runtime.ada:1554:9]
  ; RETURN from Read_Number_Token
  ret void
L2366:
  br label %L2364
  ; -- END IF
L2364:
  ; [turboada-runtime.ada:1556:7]
  ; CALL Skip_Blanks_And_Terminators
  ; apply Skip_Blanks_And_Terminators (procedure)
  %t258 = load i32, ptr %table_slot_s534
  call void @text_io__skip_blanks_and_terminators_s2701081346(i32 %t258)
  ; [turboada-runtime.ada:1557:7]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t259 = add i32 0, 43
  %t260 = add i32 0, 45
  call void @load_char_s551(ptr %__frame_base, i32 %t259, i32 %t260, ptr %t262)
  %t263 = load i8, ptr %t262  ; copy-out
  %t266 = sext i8 %t263 to i32
  %t267 = icmp sge i32 %t266, 0
  %t268 = icmp sle i32 %t266, 1
  %t269 = and i1 %t267, %t268
  br i1 %t269, label %L2427, label %L2426, !prof !1
L2426:
  br label %L2384  ; bound check
L2427:
  store i8 %t263, ptr %loaded_s541  ; OUT param copy-back
  ; [turboada-runtime.ada:1558:7]
  ; CALL Load_Digits
  ; apply Load_Digits (procedure)
  call void @load_digits_s556(ptr %__frame_base, ptr %t271)
  %t272 = load i8, ptr %t271  ; copy-out
  %t275 = sext i8 %t272 to i32
  %t276 = icmp sge i32 %t275, 0
  %t277 = icmp sle i32 %t275, 1
  %t278 = and i1 %t276, %t277
  br i1 %t278, label %L2429, label %L2428, !prof !1
L2428:
  br label %L2384  ; bound check
L2429:
  store i8 %t272, ptr %loaded_s541  ; OUT param copy-back
  ; [turboada-runtime.ada:1559:7]
  ; IF statement
  ; -- evaluate condition
  %t279 = load i8, ptr %loaded_s541
  %t280 = icmp ne i8 %t279, 0
  br i1 %t280, label %L2431, label %L2432  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2431:
  ; [turboada-runtime.ada:1560:9]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t281 = add i32 0, 35
  %t282 = add i32 0, 58
  call void @load_char_s551(ptr %__frame_base, i32 %t281, i32 %t282, ptr %t284)
  %t285 = load i8, ptr %t284  ; copy-out
  %t288 = sext i8 %t285 to i32
  %t289 = icmp sge i32 %t288, 0
  %t290 = icmp sle i32 %t288, 1
  %t291 = and i1 %t289, %t290
  br i1 %t291, label %L2434, label %L2433, !prof !1
L2433:
  br label %L2384  ; bound check
L2434:
  store i8 %t285, ptr %based_s542  ; OUT param copy-back
  ; [turboada-runtime.ada:1561:9]
  ; IF statement
  ; -- evaluate condition
  %t292 = load i8, ptr %based_s542
  %t293 = icmp ne i8 %t292, 0
  br i1 %t293, label %L2436, label %L2437  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2436:
  ; [turboada-runtime.ada:1562:11]
  ; ASSIGN Hash_Char :=
  ; apply Local (symbol)
  %t296 = load i32, ptr %p_s540
  %index.below.first.297 = icmp slt i32 %t296, 1
  %index.above.last.298 = icmp sgt i32 %t296, 256
  %t299 = or i1 %index.below.first.297, %index.above.last.298
  br i1 %t299, label %L2438, label %L2439, !prof !0
L2438:
  br label %L2384  ; index check failed
L2439:
  %t300 = zext i32 %t296 to i64
  %elt.offset.301 = sub nsw i64 %t300, 1  ; index - A'FIRST
  %a.elt.addr.302 = getelementptr inbounds i8, ptr %local_s539, i64 %elt.offset.301  ; &A (I)
  %a.elt.303 = load i8, ptr %a.elt.addr.302  ; A (I)
  %t304 = sext i8 %a.elt.303 to i32
  store i32 %t304, ptr %hash_char_s547  ; assignment
  ; [turboada-runtime.ada:1563:11]
  ; IF statement
  ; -- evaluate condition
  %t306 = load i8, ptr %allow_point_s536, !range !9
  %t307 = icmp ne i8 %t306, 0
  br i1 %t307, label %L2441, label %L2442  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2441:
  ; [turboada-runtime.ada:1564:13]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t308 = add i32 0, 46
  %t309 = add i32 0, 1
  %t312 = sub nsw i32 0, %t309  ; wrapping here is erroneous or impossible
  call void @load_char_s551(ptr %__frame_base, i32 %t308, i32 %t312, ptr %t314)
  %t315 = load i8, ptr %t314  ; copy-out
  %t318 = sext i8 %t315 to i32
  %t319 = icmp sge i32 %t318, 0
  %t320 = icmp sle i32 %t318, 1
  %t321 = and i1 %t319, %t320
  br i1 %t321, label %L2444, label %L2443, !prof !1
L2443:
  br label %L2384  ; bound check
L2444:
  store i8 %t315, ptr %dot1_s543  ; OUT param copy-back
  ; [turboada-runtime.ada:1565:13]
  ; IF statement
  ; -- evaluate condition
  %t322 = load i8, ptr %dot1_s543
  %t323 = icmp ne i8 %t322, 0
  br i1 %t323, label %L2446, label %L2447  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2446:
  ; [turboada-runtime.ada:1566:15]
  ; CALL Load_Extended
  ; apply Load_Extended (procedure)
  call void @load_extended_s560(ptr %__frame_base)
  ; [turboada-runtime.ada:1567:15]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t324 = add i32 0, 35
  %t325 = add i32 0, 58
  call void @load_char_s551(ptr %__frame_base, i32 %t324, i32 %t325, ptr %t327)
  %t328 = load i8, ptr %t327  ; copy-out
  %t331 = sext i8 %t328 to i32
  %t332 = icmp sge i32 %t331, 0
  %t333 = icmp sle i32 %t331, 1
  %t334 = and i1 %t332, %t333
  br i1 %t334, label %L2449, label %L2448, !prof !1
L2448:
  br label %L2384  ; bound check
L2449:
  store i8 %t328, ptr %loaded_s541  ; OUT param copy-back
  br label %L2445
L2447:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1569:15]
  ; CALL Load_Extended
  ; apply Load_Extended (procedure)
  call void @load_extended_s560(ptr %__frame_base)
  ; [turboada-runtime.ada:1570:15]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t335 = add i32 0, 46
  %t336 = add i32 0, 1
  %t339 = sub nsw i32 0, %t336  ; wrapping here is erroneous or impossible
  call void @load_char_s551(ptr %__frame_base, i32 %t335, i32 %t339, ptr %t341)
  %t342 = load i8, ptr %t341  ; copy-out
  %t345 = sext i8 %t342 to i32
  %t346 = icmp sge i32 %t345, 0
  %t347 = icmp sle i32 %t345, 1
  %t348 = and i1 %t346, %t347
  br i1 %t348, label %L2451, label %L2450, !prof !1
L2450:
  br label %L2384  ; bound check
L2451:
  store i8 %t342, ptr %dot2_s544  ; OUT param copy-back
  ; [turboada-runtime.ada:1571:15]
  ; IF statement
  ; -- evaluate condition
  %t349 = load i8, ptr %dot2_s544
  %t350 = icmp ne i8 %t349, 0
  br i1 %t350, label %L2453, label %L2454  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2453:
  ; [turboada-runtime.ada:1571:28]
  ; CALL Load_Extended
  ; apply Load_Extended (procedure)
  call void @load_extended_s560(ptr %__frame_base)
  br label %L2452
L2454:
  br label %L2452
  ; -- END IF
L2452:
  ; [turboada-runtime.ada:1572:15]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t351 = add i32 0, 35
  %t352 = add i32 0, 58
  call void @load_char_s551(ptr %__frame_base, i32 %t351, i32 %t352, ptr %t354)
  %t355 = load i8, ptr %t354  ; copy-out
  %t358 = sext i8 %t355 to i32
  %t359 = icmp sge i32 %t358, 0
  %t360 = icmp sle i32 %t358, 1
  %t361 = and i1 %t359, %t360
  br i1 %t361, label %L2456, label %L2455, !prof !1
L2455:
  br label %L2384  ; bound check
L2456:
  store i8 %t355, ptr %loaded_s541  ; OUT param copy-back
  br label %L2445
  ; -- END IF
L2445:
  br label %L2440
L2442:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1575:13]
  ; CALL Load_Extended
  ; apply Load_Extended (procedure)
  call void @load_extended_s560(ptr %__frame_base)
  ; [turboada-runtime.ada:1576:13]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t362 = load i32, ptr %hash_char_s547
  %t363 = add i32 0, 1
  %t366 = sub nsw i32 0, %t363  ; wrapping here is erroneous or impossible
  call void @load_char_s551(ptr %__frame_base, i32 %t362, i32 %t366, ptr %t368)
  %t369 = load i8, ptr %t368  ; copy-out
  %t372 = sext i8 %t369 to i32
  %t373 = icmp sge i32 %t372, 0
  %t374 = icmp sle i32 %t372, 1
  %t375 = and i1 %t373, %t374
  br i1 %t375, label %L2458, label %L2457, !prof !1
L2457:
  br label %L2384  ; bound check
L2458:
  store i8 %t369, ptr %loaded_s541  ; OUT param copy-back
  br label %L2440
  ; -- END IF
L2440:
  ; [turboada-runtime.ada:1578:11]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t376 = add i32 0, 69
  %t377 = add i32 0, 101
  call void @load_char_s551(ptr %__frame_base, i32 %t376, i32 %t377, ptr %t379)
  %t380 = load i8, ptr %t379  ; copy-out
  %t383 = sext i8 %t380 to i32
  %t384 = icmp sge i32 %t383, 0
  %t385 = icmp sle i32 %t383, 1
  %t386 = and i1 %t384, %t385
  br i1 %t386, label %L2460, label %L2459, !prof !1
L2459:
  br label %L2384  ; bound check
L2460:
  store i8 %t380, ptr %has_e_s545  ; OUT param copy-back
  ; [turboada-runtime.ada:1579:11]
  ; IF statement
  ; -- evaluate condition
  %t387 = load i8, ptr %has_e_s545
  %t388 = icmp ne i8 %t387, 0
  br i1 %t388, label %L2462, label %L2463  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2462:
  ; [turboada-runtime.ada:1580:13]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t389 = add i32 0, 43
  %t390 = add i32 0, 45
  call void @load_char_s551(ptr %__frame_base, i32 %t389, i32 %t390, ptr %t392)
  %t393 = load i8, ptr %t392  ; copy-out
  %t396 = sext i8 %t393 to i32
  %t397 = icmp sge i32 %t396, 0
  %t398 = icmp sle i32 %t396, 1
  %t399 = and i1 %t397, %t398
  br i1 %t399, label %L2465, label %L2464, !prof !1
L2464:
  br label %L2384  ; bound check
L2465:
  store i8 %t393, ptr %loaded_s541  ; OUT param copy-back
  ; [turboada-runtime.ada:1581:13]
  ; CALL Load_Digits
  ; apply Load_Digits (procedure)
  call void @load_digits_s556(ptr %__frame_base, ptr %t401)
  %t402 = load i8, ptr %t401  ; copy-out
  %t405 = sext i8 %t402 to i32
  %t406 = icmp sge i32 %t405, 0
  %t407 = icmp sle i32 %t405, 1
  %t408 = and i1 %t406, %t407
  br i1 %t408, label %L2467, label %L2466, !prof !1
L2466:
  br label %L2384  ; bound check
L2467:
  store i8 %t402, ptr %loaded_s541  ; OUT param copy-back
  br label %L2461
L2463:
  br label %L2461
  ; -- END IF
L2461:
  br label %L2435

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1583:9]
L2437:
  %t409 = load i8, ptr %allow_point_s536, !range !9
  %t410 = icmp ne i8 %t409, 0
  br i1 %t410, label %L2468, label %L2469  ; ELSIF cond
L2468:
  ; [turboada-runtime.ada:1584:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Local (symbol)
  %t412 = load i32, ptr %p_s540
  %index.below.first.413 = icmp slt i32 %t412, 1
  %index.above.last.414 = icmp sgt i32 %t412, 256
  %t415 = or i1 %index.below.first.413, %index.above.last.414
  br i1 %t415, label %L2471, label %L2472, !prof !0
L2471:
  br label %L2384  ; index check failed
L2472:
  %t416 = zext i32 %t412 to i64
  %elt.offset.417 = sub nsw i64 %t416, 1  ; index - A'FIRST
  %a.elt.addr.418 = getelementptr inbounds i8, ptr %local_s539, i64 %elt.offset.417  ; &A (I)
  %a.elt.419 = load i8, ptr %a.elt.addr.418  ; A (I)
  %t420 = add i8 0, 95
  %t421 = icmp ne i8 %a.elt.419, %t420
  %t422 = zext i1 %t421 to i8
  %t423 = icmp ne i8 %t422, 0
  br i1 %t423, label %L2473, label %L2474  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2473:
  ; [turboada-runtime.ada:1585:13]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t424 = add i32 0, 46
  %t425 = add i32 0, 1
  %t428 = sub nsw i32 0, %t425  ; wrapping here is erroneous or impossible
  call void @load_char_s551(ptr %__frame_base, i32 %t424, i32 %t428, ptr %t430)
  %t431 = load i8, ptr %t430  ; copy-out
  %t434 = sext i8 %t431 to i32
  %t435 = icmp sge i32 %t434, 0
  %t436 = icmp sle i32 %t434, 1
  %t437 = and i1 %t435, %t436
  br i1 %t437, label %L2476, label %L2475, !prof !1
L2475:
  br label %L2384  ; bound check
L2476:
  store i8 %t431, ptr %dot1_s543  ; OUT param copy-back
  ; [turboada-runtime.ada:1586:13]
  ; IF statement
  ; -- evaluate condition
  %t438 = load i8, ptr %dot1_s543
  %t439 = icmp ne i8 %t438, 0
  br i1 %t439, label %L2478, label %L2479  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2478:
  ; [turboada-runtime.ada:1587:15]
  ; CALL Load_Digits
  ; apply Load_Digits (procedure)
  call void @load_digits_s556(ptr %__frame_base, ptr %t441)
  %t442 = load i8, ptr %t441  ; copy-out
  %t445 = sext i8 %t442 to i32
  %t446 = icmp sge i32 %t445, 0
  %t447 = icmp sle i32 %t445, 1
  %t448 = and i1 %t446, %t447
  br i1 %t448, label %L2481, label %L2480, !prof !1
L2480:
  br label %L2384  ; bound check
L2481:
  store i8 %t442, ptr %frac_s546  ; OUT param copy-back
  ; [turboada-runtime.ada:1588:15]
  ; IF statement
  ; -- evaluate condition
  %t449 = load i8, ptr %frac_s546
  %t450 = icmp ne i8 %t449, 0
  br i1 %t450, label %L2483, label %L2484  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2483:
  ; [turboada-runtime.ada:1589:17]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t451 = add i32 0, 69
  %t452 = add i32 0, 101
  call void @load_char_s551(ptr %__frame_base, i32 %t451, i32 %t452, ptr %t454)
  %t455 = load i8, ptr %t454  ; copy-out
  %t458 = sext i8 %t455 to i32
  %t459 = icmp sge i32 %t458, 0
  %t460 = icmp sle i32 %t458, 1
  %t461 = and i1 %t459, %t460
  br i1 %t461, label %L2486, label %L2485, !prof !1
L2485:
  br label %L2384  ; bound check
L2486:
  store i8 %t455, ptr %has_e_s545  ; OUT param copy-back
  ; [turboada-runtime.ada:1590:17]
  ; IF statement
  ; -- evaluate condition
  %t462 = load i8, ptr %has_e_s545
  %t463 = icmp ne i8 %t462, 0
  br i1 %t463, label %L2488, label %L2489  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2488:
  ; [turboada-runtime.ada:1591:19]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t464 = add i32 0, 43
  %t465 = add i32 0, 45
  call void @load_char_s551(ptr %__frame_base, i32 %t464, i32 %t465, ptr %t467)
  %t468 = load i8, ptr %t467  ; copy-out
  %t471 = sext i8 %t468 to i32
  %t472 = icmp sge i32 %t471, 0
  %t473 = icmp sle i32 %t471, 1
  %t474 = and i1 %t472, %t473
  br i1 %t474, label %L2491, label %L2490, !prof !1
L2490:
  br label %L2384  ; bound check
L2491:
  store i8 %t468, ptr %loaded_s541  ; OUT param copy-back
  ; [turboada-runtime.ada:1592:19]
  ; CALL Load_Digits
  ; apply Load_Digits (procedure)
  call void @load_digits_s556(ptr %__frame_base, ptr %t476)
  %t477 = load i8, ptr %t476  ; copy-out
  %t480 = sext i8 %t477 to i32
  %t481 = icmp sge i32 %t480, 0
  %t482 = icmp sle i32 %t480, 1
  %t483 = and i1 %t481, %t482
  br i1 %t483, label %L2493, label %L2492, !prof !1
L2492:
  br label %L2384  ; bound check
L2493:
  store i8 %t477, ptr %loaded_s541  ; OUT param copy-back
  br label %L2487
L2489:
  br label %L2487
  ; -- END IF
L2487:
  br label %L2482
L2484:
  br label %L2482
  ; -- END IF
L2482:
  br label %L2477
L2479:
  br label %L2477
  ; -- END IF
L2477:
  br label %L2470
L2474:
  br label %L2470
  ; -- END IF
L2470:
  br label %L2435
L2469:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1598:11]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t484 = add i32 0, 69
  %t485 = add i32 0, 101
  call void @load_char_s551(ptr %__frame_base, i32 %t484, i32 %t485, ptr %t487)
  %t488 = load i8, ptr %t487  ; copy-out
  %t491 = sext i8 %t488 to i32
  %t492 = icmp sge i32 %t491, 0
  %t493 = icmp sle i32 %t491, 1
  %t494 = and i1 %t492, %t493
  br i1 %t494, label %L2495, label %L2494, !prof !1
L2494:
  br label %L2384  ; bound check
L2495:
  store i8 %t488, ptr %has_e_s545  ; OUT param copy-back
  ; [turboada-runtime.ada:1599:11]
  ; IF statement
  ; -- evaluate condition
  %t495 = load i8, ptr %has_e_s545
  %t496 = icmp ne i8 %t495, 0
  br i1 %t496, label %L2497, label %L2498  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2497:
  ; [turboada-runtime.ada:1600:13]
  ; CALL Load_Char
  ; apply Load_Char (procedure)
  %t497 = add i32 0, 43
  %t498 = add i32 0, 45
  call void @load_char_s551(ptr %__frame_base, i32 %t497, i32 %t498, ptr %t500)
  %t501 = load i8, ptr %t500  ; copy-out
  %t504 = sext i8 %t501 to i32
  %t505 = icmp sge i32 %t504, 0
  %t506 = icmp sle i32 %t504, 1
  %t507 = and i1 %t505, %t506
  br i1 %t507, label %L2500, label %L2499, !prof !1
L2499:
  br label %L2384  ; bound check
L2500:
  store i8 %t501, ptr %loaded_s541  ; OUT param copy-back
  ; [turboada-runtime.ada:1601:13]
  ; CALL Load_Digits
  ; apply Load_Digits (procedure)
  call void @load_digits_s556(ptr %__frame_base, ptr %t509)
  %t510 = load i8, ptr %t509  ; copy-out
  %t513 = sext i8 %t510 to i32
  %t514 = icmp sge i32 %t513, 0
  %t515 = icmp sle i32 %t513, 1
  %t516 = and i1 %t514, %t515
  br i1 %t516, label %L2502, label %L2501, !prof !1
L2501:
  br label %L2384  ; bound check
L2502:
  store i8 %t510, ptr %loaded_s541  ; OUT param copy-back
  br label %L2496
L2498:
  br label %L2496
  ; -- END IF
L2496:
  br label %L2435
  ; -- END IF
L2435:
  br label %L2430
L2432:
  br label %L2430
  ; -- END IF
L2430:
  ; [turboada-runtime.ada:1605:7]
  ; ASSIGN Text_Length :=
  %t517 = load i32, ptr %p_s540
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t517, ptr %text_length_s538  ; assignment
  ; [turboada-runtime.ada:1606:7]
  ; IF statement
  ; -- evaluate condition
  %t519 = load i32, ptr %p_s540
  %t520 = add i32 0, 0
  %t521 = icmp sgt i32 %t519, %t520
  %t522 = zext i1 %t521 to i8
  %t523 = icmp ne i8 %t522, 0
  br i1 %t523, label %L2504, label %L2505  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2504:
  ; [turboada-runtime.ada:1606:21]
  ; ASSIGN indexed/slice :=
  %t524 = load {ptr, ptr}, ptr %scratch_s537
  %a.data.525 = extractvalue {ptr, ptr} %t524, 0
  %a.bounds.526 = extractvalue {ptr, ptr} %t524, 1
  %a1.first.addr.527 = getelementptr inbounds i32, ptr %a.bounds.526, i32 0
  %a1.first.528 = load i32, ptr %a1.first.addr.527
  %a1.last.addr.529 = getelementptr inbounds i32, ptr %a.bounds.526, i32 1
  %a1.last.530 = load i32, ptr %a1.last.addr.529
  %t532 = load {ptr, ptr}, ptr %scratch_s537
  %a.bounds.533 = extractvalue {ptr, ptr} %t532, 1
  %a1.first.addr.534 = getelementptr inbounds i32, ptr %a.bounds.533, i32 0
  %a1.first.535 = load i32, ptr %a1.first.addr.534
  %t537 = load {ptr, ptr}, ptr %scratch_s537
  %a.bounds.538 = extractvalue {ptr, ptr} %t537, 1
  %a1.first.addr.539 = getelementptr inbounds i32, ptr %a.bounds.538, i32 0
  %a1.first.540 = load i32, ptr %a1.first.addr.539
  %t541 = load i32, ptr %p_s540
  %t543 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.540, i32 %t541)
  %t544 = extractvalue {i32, i1} %t543, 0
  %t545 = extractvalue {i32, i1} %t543, 1
  br i1 %t545, label %L2506, label %L2507, !prof !0
L2506:
  br label %L2384  ; arithmetic overflow
L2507:
  %t546 = add i32 0, 1
  %t548 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t544, i32 %t546)
  %t549 = extractvalue {i32, i1} %t548, 0
  %t550 = extractvalue {i32, i1} %t548, 1
  br i1 %t550, label %L2508, label %L2509, !prof !0
L2508:
  br label %L2384  ; arithmetic overflow
L2509:
  %t551 = sext i32 %a1.first.535 to i64
  %t552 = sext i32 %t549 to i64
  %t553 = sext i32 %a1.first.528 to i64
  %t554 = sext i32 %a1.last.530 to i64
  %t555 = icmp slt i64 %t551, %t553
  %t556 = icmp sgt i64 %t551, %t554
  %t557 = or i1 %t555, %t556
  %t558 = icmp slt i64 %t552, %t553
  %t559 = or i1 %t557, %t558
  %t560 = icmp sgt i64 %t552, %t554
  %t561 = or i1 %t559, %t560
  %t562 = icmp sle i64 %t551, %t552
  %t563 = and i1 %t561, %t562
  br i1 %t563, label %L2510, label %L2511, !prof !0
L2510:
  br label %L2384  ; slice bound outside array
L2511:
  %t564 = sub i64 %t551, %t553  ; slice start - array low
  %t565 = sext i64 %t551 to i128
  %t566 = sext i64 %t552 to i128
  %t567 = sub i128 %t566, %t565
  %t568 = add i128 %t567, 1
  %t569 = icmp sgt i128 %t565, %t566
  %t570 = select i1 %t569, i128 0, i128 %t568
  %t571 = trunc i128 %t570 to i64
  %t573 = add i32 0, 1
  %t574 = load i32, ptr %p_s540
  %t575 = sext i32 %t573 to i64
  %t576 = sext i32 %t574 to i64
  %t579 = icmp slt i64 %t575, 1
  %t580 = icmp sgt i64 %t575, 256
  %t581 = or i1 %t579, %t580
  %t582 = icmp slt i64 %t576, 1
  %t583 = or i1 %t581, %t582
  %t584 = icmp sgt i64 %t576, 256
  %t585 = or i1 %t583, %t584
  %t586 = icmp sle i64 %t575, %t576
  %t587 = and i1 %t585, %t586
  br i1 %t587, label %L2512, label %L2513, !prof !0
L2512:
  br label %L2384  ; slice bound outside array
L2513:
  %t588 = sub i64 %t575, 1  ; slice start - array low
  %t589 = sext i64 %t575 to i128
  %t590 = sext i64 %t576 to i128
  %t591 = sub i128 %t590, %t589
  %t592 = add i128 %t591, 1
  %t593 = icmp sgt i128 %t589, %t590
  %t594 = select i1 %t593, i128 0, i128 %t592
  %t595 = trunc i128 %t594 to i64
  %t596 = icmp ne i64 %t595, %t571
  br i1 %t596, label %L2514, label %L2515, !prof !0
L2514:
  br label %L2384  ; length check failed
L2515:
  %a.elt.addr.597 = getelementptr inbounds [1 x i8], ptr %a.data.525, i64 %t564  ; &A (component)
  %a.elt.addr.598 = getelementptr inbounds [1 x i8], ptr %local_s539, i64 %t588  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.597, ptr %a.elt.addr.598, i64 %t571, i1 false)
  br label %L2503
L2505:
  br label %L2503
  ; -- END IF
L2503:
  ret void
}


; ============================================================
; PROCEDURE Load_Extended (nested)
  ; [turboada-runtime.ada:1515:5]
; ============================================================
define linkonce_odr void @load_extended_s560(ptr %__parent_frame) {
entry:
  %one_character_s561 = alloca i32
  %after_digit_s562 = alloca i8, align 4
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2517, label %L2516, !prof !1  ; stack extent probe
L2516:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2517
L2517:
  %__frame.table_slot_s534 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.cc_s548 = getelementptr i8, ptr %__parent_frame, i64 384
  ; [turboada-runtime.ada:1516:7]
  ; VAR One_Character : i32
  ; [turboada-runtime.ada:1517:7]
  ; VAR After_Digit : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_digit_s562
  ; [turboada-runtime.ada:1519:9]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2518
  ; -- loop header (L2518)
L2518:
  br label %L2519
  ; -- loop body (L2519)
L2519:
  ; [turboada-runtime.ada:1520:11]
  ; ASSIGN One_Character :=
  ; apply Raw_Peek (function)
  %t7 = load i32, ptr %__frame.table_slot_s534
  %t8 = call i32 @text_io__raw_peek_s2598070833(i32 %t7)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t8, ptr %one_character_s561  ; assignment
  ; [turboada-runtime.ada:1521:11]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i32, ptr %one_character_s561
  %t11 = add i32 0, 48
  %t12 = icmp sge i32 %t10, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = load i32, ptr %one_character_s561
  %t15 = add i32 0, 57
  %t16 = icmp sle i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t19 = icmp ne i8 %t13, 0
  %t20 = icmp ne i8 %t17, 0
  %t18 = and i1 %t19, %t20
  %t21 = zext i1 %t18 to i8
  %t22 = load i32, ptr %one_character_s561
  %t23 = add i32 0, 65
  %t24 = icmp sge i32 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = load i32, ptr %one_character_s561
  %t27 = add i32 0, 70
  %t28 = icmp sle i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t31 = icmp ne i8 %t25, 0
  %t32 = icmp ne i8 %t29, 0
  %t30 = and i1 %t31, %t32
  %t33 = zext i1 %t30 to i8
  %t35 = icmp ne i8 %t21, 0
  %t36 = icmp ne i8 %t33, 0
  %t34 = or i1 %t35, %t36
  %t37 = zext i1 %t34 to i8
  %t38 = load i32, ptr %one_character_s561
  %t39 = add i32 0, 97
  %t40 = icmp sge i32 %t38, %t39
  %t41 = zext i1 %t40 to i8
  %t42 = load i32, ptr %one_character_s561
  %t43 = add i32 0, 102
  %t44 = icmp sle i32 %t42, %t43
  %t45 = zext i1 %t44 to i8
  %t47 = icmp ne i8 %t41, 0
  %t48 = icmp ne i8 %t45, 0
  %t46 = and i1 %t47, %t48
  %t49 = zext i1 %t46 to i8
  %t51 = icmp ne i8 %t37, 0
  %t52 = icmp ne i8 %t49, 0
  %t50 = or i1 %t51, %t52
  %t53 = zext i1 %t50 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L2522, label %L2523  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2522:
  ; [turboada-runtime.ada:1523:13]
  ; ASSIGN After_Digit :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_digit_s562  ; assignment
  br label %L2521

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1524:11]
L2523:
  %t57 = load i32, ptr %one_character_s561
  %t58 = add i32 0, 95
  %t59 = icmp eq i32 %t57, %t58
  %t60 = zext i1 %t59 to i8
  %t61 = load i8, ptr %after_digit_s562, !range !9
  %t63 = icmp ne i8 %t60, 0
  %t64 = icmp ne i8 %t61, 0
  %t62 = and i1 %t63, %t64
  %t65 = zext i1 %t62 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L2524, label %L2525  ; ELSIF cond
L2524:
  ; [turboada-runtime.ada:1525:13]
  ; ASSIGN After_Digit :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_digit_s562  ; assignment
  br label %L2521
L2525:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1527:13]
  ; EXIT (innermost loop)
  br label %L2520  ; unconditional exit
  ; -- END IF
L2521:
  ; [turboada-runtime.ada:1529:11]
  ; ASSIGN Cc :=
  ; apply Raw_Get (function)
  %t69 = load i32, ptr %__frame.table_slot_s534
  %t70 = call i32 @text_io__raw_get_s2598070833(i32 %t69)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t70, ptr %__frame.cc_s548  ; assignment
  ; [turboada-runtime.ada:1529:39]
  ; CALL Store
  ; apply Store (procedure)
  %t72 = load i32, ptr %__frame.cc_s548
  call void @store_s549(ptr %__parent_frame, i32 %t72)
  ; -- back to loop header
  br label %L2518
  ; -- END LOOP (L2520)
L2520:
  ret void
}


; ============================================================
; PROCEDURE Load_Digits (nested)
  ; [turboada-runtime.ada:1494:5]
; ============================================================
define linkonce_odr void @load_digits_s556(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(1) %p0) {
entry:
  %one_character_s558 = alloca i32
  %after_digit_s559 = alloca i8, align 4
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2527, label %L2526, !prof !1  ; stack extent probe
L2526:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2527
L2527:
  %__frame.table_slot_s534 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.cc_s548 = getelementptr i8, ptr %__parent_frame, i64 384
  %got_s557 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [turboada-runtime.ada:1495:7]
  ; VAR One_Character : i32
  ; apply Raw_Peek (function)
  %t5 = load i32, ptr %__frame.table_slot_s534
  %t6 = call i32 @text_io__raw_peek_s2598070833(i32 %t5)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t6, ptr %one_character_s558
  ; [turboada-runtime.ada:1496:7]
  ; VAR After_Digit : i8
  ; [turboada-runtime.ada:1498:9]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr %one_character_s558
  %t8 = add i32 0, 48
  %t9 = icmp sge i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = load i32, ptr %one_character_s558
  %t12 = add i32 0, 57
  %t13 = icmp sle i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t16 = icmp ne i8 %t10, 0
  %t17 = icmp ne i8 %t14, 0
  %t15 = and i1 %t16, %t17
  %t18 = zext i1 %t15 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L2529, label %L2530  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2529:
  ; [turboada-runtime.ada:1499:11]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %got_s557  ; assignment
  ; [turboada-runtime.ada:1499:24]
  ; ASSIGN After_Digit :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_digit_s559  ; assignment
  ; [turboada-runtime.ada:1500:11]
  ; ASSIGN Cc :=
  ; apply Raw_Get (function)
  %t24 = load i32, ptr %__frame.table_slot_s534
  %t25 = call i32 @text_io__raw_get_s2598070833(i32 %t24)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t25, ptr %__frame.cc_s548  ; assignment
  ; [turboada-runtime.ada:1500:39]
  ; CALL Store
  ; apply Store (procedure)
  %t27 = load i32, ptr %__frame.cc_s548
  call void @store_s549(ptr %__parent_frame, i32 %t27)
  ; [turboada-runtime.ada:1501:11]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2531
  ; -- loop header (L2531)
L2531:
  br label %L2532
  ; -- loop body (L2532)
L2532:
  ; [turboada-runtime.ada:1502:13]
  ; ASSIGN One_Character :=
  ; apply Raw_Peek (function)
  %t29 = load i32, ptr %__frame.table_slot_s534
  %t30 = call i32 @text_io__raw_peek_s2598070833(i32 %t29)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t30, ptr %one_character_s558  ; assignment
  ; [turboada-runtime.ada:1503:13]
  ; IF statement
  ; -- evaluate condition
  %t32 = load i32, ptr %one_character_s558
  %t33 = add i32 0, 48
  %t34 = icmp sge i32 %t32, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = load i32, ptr %one_character_s558
  %t37 = add i32 0, 57
  %t38 = icmp sle i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t41 = icmp ne i8 %t35, 0
  %t42 = icmp ne i8 %t39, 0
  %t40 = and i1 %t41, %t42
  %t43 = zext i1 %t40 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L2535, label %L2536  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2535:
  ; [turboada-runtime.ada:1504:15]
  ; ASSIGN After_Digit :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_digit_s559  ; assignment
  ; [turboada-runtime.ada:1504:36]
  ; ASSIGN Cc :=
  ; apply Raw_Get (function)
  %t47 = load i32, ptr %__frame.table_slot_s534
  %t48 = call i32 @text_io__raw_get_s2598070833(i32 %t47)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t48, ptr %__frame.cc_s548  ; assignment
  ; [turboada-runtime.ada:1504:64]
  ; CALL Store
  ; apply Store (procedure)
  %t50 = load i32, ptr %__frame.cc_s548
  call void @store_s549(ptr %__parent_frame, i32 %t50)
  br label %L2534

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1505:13]
L2536:
  %t51 = load i32, ptr %one_character_s558
  %t52 = add i32 0, 95
  %t53 = icmp eq i32 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = load i8, ptr %after_digit_s559, !range !9
  %t57 = icmp ne i8 %t54, 0
  %t58 = icmp ne i8 %t55, 0
  %t56 = and i1 %t57, %t58
  %t59 = zext i1 %t56 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L2537, label %L2538  ; ELSIF cond
L2537:
  ; [turboada-runtime.ada:1506:15]
  ; ASSIGN After_Digit :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_digit_s559  ; assignment
  ; [turboada-runtime.ada:1506:37]
  ; ASSIGN Cc :=
  ; apply Raw_Get (function)
  %t63 = load i32, ptr %__frame.table_slot_s534
  %t64 = call i32 @text_io__raw_get_s2598070833(i32 %t63)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t64, ptr %__frame.cc_s548  ; assignment
  ; [turboada-runtime.ada:1506:65]
  ; CALL Store
  ; apply Store (procedure)
  %t66 = load i32, ptr %__frame.cc_s548
  call void @store_s549(ptr %__parent_frame, i32 %t66)
  br label %L2534
L2538:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1508:15]
  ; EXIT (innermost loop)
  br label %L2533  ; unconditional exit
  ; -- END IF
L2534:
  ; -- back to loop header
  br label %L2531
  ; -- END LOOP (L2533)
L2533:
  br label %L2528
L2530:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1512:11]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %got_s557  ; assignment
  br label %L2528
  ; -- END IF
L2528:
  ret void
}


; ============================================================
; PROCEDURE Load_Char (nested)
  ; [turboada-runtime.ada:1485:5]
; ============================================================
define linkonce_odr void @load_char_s551(ptr %__parent_frame, i32 %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %c1_s552 = alloca i32
  %c2_s553 = alloca i32
  %one_character_s555 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2540, label %L2539, !prof !1  ; stack extent probe
L2539:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2540
L2540:
  %__frame.table_slot_s534 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.cc_s548 = getelementptr i8, ptr %__parent_frame, i64 384
  store i32 %p0, ptr %c1_s552
  store i32 %p1, ptr %c2_s553
  %got_s554 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [turboada-runtime.ada:1486:7]
  ; VAR One_Character : i32
  ; apply Raw_Peek (function)
  %t5 = load i32, ptr %__frame.table_slot_s534
  %t6 = call i32 @text_io__raw_peek_s2598070833(i32 %t5)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t6, ptr %one_character_s555
  ; [turboada-runtime.ada:1488:9]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr %one_character_s555
  %t8 = load i32, ptr %c1_s552
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = load i32, ptr %c2_s553
  %t12 = add i32 0, 0
  %t13 = icmp sge i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = load i32, ptr %one_character_s555
  %t16 = load i32, ptr %c2_s553
  %t17 = icmp eq i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t20 = icmp ne i8 %t14, 0
  %t21 = icmp ne i8 %t18, 0
  %t19 = and i1 %t20, %t21
  %t22 = zext i1 %t19 to i8
  %t24 = icmp ne i8 %t10, 0
  %t25 = icmp ne i8 %t22, 0
  %t23 = or i1 %t24, %t25
  %t26 = zext i1 %t23 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L2542, label %L2543  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2542:
  ; [turboada-runtime.ada:1489:11]
  ; ASSIGN Cc :=
  ; apply Raw_Get (function)
  %t28 = load i32, ptr %__frame.table_slot_s534
  %t29 = call i32 @text_io__raw_get_s2598070833(i32 %t28)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t29, ptr %__frame.cc_s548  ; assignment
  ; [turboada-runtime.ada:1489:39]
  ; CALL Store
  ; apply Store (procedure)
  %t31 = load i32, ptr %__frame.cc_s548
  call void @store_s549(ptr %__parent_frame, i32 %t31)
  ; [turboada-runtime.ada:1489:51]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %got_s554  ; assignment
  br label %L2541
L2543:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1491:11]
  ; ASSIGN Got :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %got_s554  ; assignment
  br label %L2541
  ; -- END IF
L2541:
  ret void
}


; ============================================================
; PROCEDURE Store (nested)
  ; [turboada-runtime.ada:1480:5]
; ============================================================
define linkonce_odr void @store_s549(ptr %__parent_frame, i32 %p0) {
entry:
  %one_character_s550 = alloca i32
  %__frame.table_slot_s534 = getelementptr i8, ptr %__parent_frame, i64 48
  %__frame.local_s539 = getelementptr i8, ptr %__parent_frame, i64 96
  %__frame.p_s540 = getelementptr i8, ptr %__parent_frame, i64 352
  store i32 %p0, ptr %one_character_s550
  ; [turboada-runtime.ada:1482:9]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %__frame.p_s540
  %t6 = add i32 0, 256  ; Last'LAST(1)
  %t7 = icmp slt i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L2547, label %L2548  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2547:
  ; [turboada-runtime.ada:1482:32]
  ; ASSIGN P :=
  %t10 = load i32, ptr %__frame.p_s540
  %t11 = add i32 0, 1
  %t13 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t10, i32 %t11)
  %t14 = extractvalue {i32, i1} %t13, 0
  %t15 = extractvalue {i32, i1} %t13, 1
  br i1 %t15, label %L2549, label %L2550, !prof !0
L2549:
  br label %L2551
L2551:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; arithmetic overflow
  unreachable
L2550:
  store i32 %t14, ptr %__frame.p_s540  ; assignment
  ; [turboada-runtime.ada:1482:44]
  ; ASSIGN indexed/slice :=
  %t19 = load i32, ptr %__frame.p_s540
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 256
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L2552, label %L2553, !prof !0
L2552:
  br label %L2551  ; index check failed
L2553:
  %t23 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t23, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %__frame.local_s539, i64 %elt.offset  ; &A (I)
  %t27 = load i32, ptr %one_character_s550
  %t28 = icmp slt i32 %t27, 0
  br i1 %t28, label %L2556, label %L2554, !prof !0
L2554:
  %t29 = icmp sgt i32 %t27, 127
  br i1 %t29, label %L2556, label %L2555, !prof !0
L2556:
  br label %L2551  ; 'VAL
L2555:
  %t30 = trunc i32 %t27 to i8
  store i8 %t30, ptr %a.elt.addr  ; assignment
  br label %L2546
L2548:
  br label %L2546
  ; -- END IF
L2546:
  ; [turboada-runtime.ada:1483:9]
  ; ASSIGN .Col :=
  %t32 = load i32, ptr %__frame.table_slot_s534
  %index.below.first.33 = icmp slt i32 %t32, 0
  %index.above.last.34 = icmp sgt i32 %t32, 99
  %t35 = or i1 %index.below.first.33, %index.above.last.34
  br i1 %t35, label %L2557, label %L2558, !prof !0
L2557:
  br label %L2551  ; index check failed
L2558:
  %t36 = zext i32 %t32 to i64
  %a.elt.addr.37 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t36  ; &A (I) (composite component)
  %t38 = getelementptr i8, ptr %a.elt.addr.37, i64 1298  ; field
  %t40 = load i32, ptr %__frame.table_slot_s534
  %index.below.first.41 = icmp slt i32 %t40, 0
  %index.above.last.42 = icmp sgt i32 %t40, 99
  %t43 = or i1 %index.below.first.41, %index.above.last.42
  br i1 %t43, label %L2559, label %L2560, !prof !0
L2559:
  br label %L2551  ; index check failed
L2560:
  %t44 = zext i32 %t40 to i64
  %a.elt.addr.45 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t44  ; &A (I) (composite component)
  %t46 = getelementptr i8, ptr %a.elt.addr.45, i64 1298  ; field
  %t47 = load i32, ptr %t46  ; .Col
  %t48 = add i32 0, 1
  %t50 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t47, i32 %t48)
  %t51 = extractvalue {i32, i1} %t50, 0
  %t52 = extractvalue {i32, i1} %t50, 1
  br i1 %t52, label %L2561, label %L2562, !prof !0
L2561:
  br label %L2551  ; arithmetic overflow
L2562:
  store i32 %t51, ptr %t38  ; assignment
  ret void
}


; ============================================================
; FUNCTION First_Nonblank
  ; [turboada-runtime.ada:1608:3]
; ============================================================
define linkonce_odr i32 @text_io__first_nonblank_s2847650380({ptr, ptr} %p0) {
entry:
  %from_s567 = alloca {ptr, ptr}
  %i_s568 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %from_s567
  ; [turboada-runtime.ada:1610:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t5 = load {ptr, ptr}, ptr %from_s567
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %I.range.null, label %L2568, label %L2565, !prof !5  ; -> loop.exit / loop.init
L2565:
  store i32 %a1.first, ptr %i_s568
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2566
L2566:
  %t13 = load i32, ptr %i_s568
  ; [turboada-runtime.ada:1611:9]
  ; IF statement
  ; -- evaluate condition
  ; apply From (symbol)
  %t14 = load {ptr, ptr}, ptr %from_s567
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds.16 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %t21 = load i32, ptr %i_s568
  %t22 = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first.18 to i64
  %elt.offset = sub nsw i64 %t22, %t23  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t27 = add i8 0, 32
  %t28 = icmp ne i8 %a.elt, %t27
  %t29 = zext i1 %t28 to i8
  ; apply From (symbol)
  %t30 = load {ptr, ptr}, ptr %from_s567
  %a.data.31 = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = load i32, ptr %i_s568
  %t38 = sext i32 %t37 to i64
  %t39 = sext i32 %a1.first.34 to i64
  %elt.offset.40 = sub nsw i64 %t38, %t39  ; index - A'FIRST
  %a.elt.addr.41 = getelementptr inbounds i8, ptr %a.data.31, i64 %elt.offset.40  ; &A (I)
  %a.elt.42 = load i8, ptr %a.elt.addr.41  ; A (I)
  %t44 = add i32 0, 9
  %t45 = icmp slt i32 %t44, 0
  br i1 %t45, label %L2572, label %L2570, !prof !0
L2570:
  %t46 = icmp sgt i32 %t44, 127
  br i1 %t46, label %L2572, label %L2571, !prof !0
L2572:
  br label %L2573
L2573:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; 'VAL
  unreachable
L2571:
  %t48 = trunc i32 %t44 to i8
  %t49 = icmp ne i8 %a.elt.42, %t48
  %t50 = zext i1 %t49 to i8
  %t52 = icmp ne i8 %t29, 0
  %t53 = icmp ne i8 %t50, 0
  %t51 = and i1 %t52, %t53
  %t54 = zext i1 %t51 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L2574, label %L2575  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2574:
  ; [turboada-runtime.ada:1612:11]
  ; RETURN from First_Nonblank
  %t56 = load i32, ptr %i_s568
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t56
L2575:
  br label %L2569
  ; -- END IF
L2569:
  br label %L2567
L2567:
  %I.at.last = icmp eq i32 %t13, %a1.last
  br i1 %I.at.last, label %L2568, label %L2576  ; -> loop.exit / loop.inc
L2576:
  %t58 = add nsw i32 %t13, 1
  store i32 %t58, ptr %i_s568
  br label %L2566
L2568:
  ; [turboada-runtime.ada:1615:7]
  ; RETURN from First_Nonblank
  %t60 = load {ptr, ptr}, ptr %from_s567
  %a.bounds.61 = extractvalue {ptr, ptr} %t60, 1
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = add i32 0, 1
  %t66 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.63, i32 %t64)
  %t67 = extractvalue {i32, i1} %t66, 0
  %t68 = extractvalue {i32, i1} %t66, 1
  br i1 %t68, label %L2577, label %L2578, !prof !0
L2577:
  br label %L2573  ; arithmetic overflow
L2578:
  ret i32 %t67
}


; ============================================================
; FUNCTION Without_Leading_Blank
  ; [turboada-runtime.ada:1617:3]
; ============================================================
; PROCEDURE Check_On_One_Line
  ; [turboada-runtime.ada:1624:3]
; ============================================================
define linkonce_odr void @text_io__check_on_one_line_s3194187344(ptr nonnull readonly nocapture dereferenceable(4) %p0, i32 %p1) {
entry:
  %length_s573 = alloca i32
  %table_slot_s574 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2596, label %L2595, !prof !1  ; stack extent probe
L2595:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2596
L2596:
  %file_s572 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %length_s573
  ; [turboada-runtime.ada:1625:5]
  ; VAR Table_Slot : i32
  %t6 = getelementptr i8, ptr %file_s572, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Handle
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %table_slot_s574
  ; [turboada-runtime.ada:1627:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %table_slot_s574
  %index.below.first = icmp slt i32 %t9, 0
  %index.above.last = icmp sgt i32 %t9, 99
  %t12 = or i1 %index.below.first, %index.above.last
  br i1 %t12, label %L2598, label %L2599, !prof !0
L2598:
  br label %L2600
L2600:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; index check failed
  unreachable
L2599:
  %t14 = zext i32 %t9 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t14  ; &A (I) (composite component)
  %t16 = getelementptr i8, ptr %a.elt.addr, i64 1310  ; field
  %t17 = load i16, ptr %t16  ; .Line_Length
  %t19 = icmp ne i16 %t17, 0
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L2601, label %L2602  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2601:
  ; [turboada-runtime.ada:1628:9]
  ; IF statement
  ; -- evaluate condition
  ; apply Count (type conversion)
  %t22 = load i32, ptr %length_s573
  %t25 = icmp sge i32 %t22, 0
  %t26 = icmp sle i32 %t22, 32767
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L2605, label %L2604, !prof !1
L2604:
  br label %L2600  ; bound check
L2605:
  %t28 = trunc i32 %t22 to i16
  %t30 = load i32, ptr %table_slot_s574
  %index.below.first.31 = icmp slt i32 %t30, 0
  %index.above.last.32 = icmp sgt i32 %t30, 99
  %t33 = or i1 %index.below.first.31, %index.above.last.32
  br i1 %t33, label %L2606, label %L2607, !prof !0
L2606:
  br label %L2600  ; index check failed
L2607:
  %t34 = zext i32 %t30 to i64
  %a.elt.addr.35 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t34  ; &A (I) (composite component)
  %t36 = getelementptr i8, ptr %a.elt.addr.35, i64 1310  ; field
  %t37 = load i16, ptr %t36  ; .Line_Length
  %t38 = icmp sgt i16 %t28, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L2608, label %L2609  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2608:
  ; [turboada-runtime.ada:1629:11]
  ; RAISE text_io__layout_error
  %t41 = ptrtoint ptr @__exc.text_io__layout_error to i64
  call void @__ada_raise(i64 %t41)  ; raise statement
  unreachable

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1630:9]
L2609:
  %t43 = load i32, ptr %table_slot_s574
  %index.below.first.44 = icmp slt i32 %t43, 0
  %index.above.last.45 = icmp sgt i32 %t43, 99
  %t46 = or i1 %index.below.first.44, %index.above.last.45
  br i1 %t46, label %L2610, label %L2611, !prof !0
L2610:
  br label %L2600  ; index check failed
L2611:
  %t47 = zext i32 %t43 to i64
  %a.elt.addr.48 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t47  ; &A (I) (composite component)
  %t49 = getelementptr i8, ptr %a.elt.addr.48, i64 1298  ; field
  %t50 = load i32, ptr %t49  ; .Col
  %t51 = load i32, ptr %length_s573
  %t53 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t50, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L2612, label %L2613, !prof !0
L2612:
  br label %L2600  ; arithmetic overflow
L2613:
  ; apply INTEGER (type conversion)
  %t57 = load i32, ptr %table_slot_s574
  %index.below.first.58 = icmp slt i32 %t57, 0
  %index.above.last.59 = icmp sgt i32 %t57, 99
  %t60 = or i1 %index.below.first.58, %index.above.last.59
  br i1 %t60, label %L2614, label %L2615, !prof !0
L2614:
  br label %L2600  ; index check failed
L2615:
  %t61 = zext i32 %t57 to i64
  %a.elt.addr.62 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t61  ; &A (I) (composite component)
  %t63 = getelementptr i8, ptr %a.elt.addr.62, i64 1310  ; field
  %t64 = load i16, ptr %t63  ; .Line_Length
  ; bound check omitted: the operands confine the value to INTEGER
  %t65 = sext i16 %t64 to i32
  %t66 = add i32 0, 1
  %t68 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t65, i32 %t66)
  %t69 = extractvalue {i32, i1} %t68, 0
  %t70 = extractvalue {i32, i1} %t68, 1
  br i1 %t70, label %L2616, label %L2617, !prof !0
L2616:
  br label %L2600  ; arithmetic overflow
L2617:
  %t71 = icmp sgt i32 %t54, %t69
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L2618, label %L2619  ; ELSIF cond
L2618:
  ; [turboada-runtime.ada:1631:11]
  ; CALL New_Line
  ; apply New_Line (procedure)
  %t75 = add i32 0, 1
  %t76 = trunc i32 %t75 to i16
  call void @text_io__new_line_s3628503823(ptr %file_s572, i16 %t76)
  br label %L2603
L2619:
  br label %L2603
  ; -- END IF
L2603:
  br label %L2597
L2602:
  br label %L2597
  ; -- END IF
L2597:
  ret void
}


; ============================================================
; PROCEDURE Put_Raw
  ; [turboada-runtime.ada:1635:3]
; ============================================================
define linkonce_odr void @text_io__put_raw_s3628167831(ptr nonnull readonly nocapture dereferenceable(4) %p0, {ptr, ptr} %p1) {
entry:
  %item_s577 = alloca {ptr, ptr}
  %table_slot_s578 = alloca i32
  %i_s579 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2621, label %L2620, !prof !1  ; stack extent probe
L2620:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2621
L2621:
  %file_s576 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %item_s577
  ; [turboada-runtime.ada:1636:5]
  ; VAR Table_Slot : i32
  %t6 = getelementptr i8, ptr %file_s576, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Handle
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t7, ptr %table_slot_s578
  ; [turboada-runtime.ada:1638:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = load {ptr, ptr}, ptr %item_s577
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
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
  %t21 = add i32 0, 0
  %t23 = sext i32 %t21 to i64
  %t22 = icmp eq i64 %t20, %t23
  %t24 = zext i1 %t22 to i8
  %t25 = icmp ne i8 %t24, 0
  br i1 %t25, label %L2623, label %L2624  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2623:
  ; [turboada-runtime.ada:1638:31]
  ; RETURN from Put_Raw
  ret void
L2624:
  br label %L2622
  ; -- END IF
L2622:
  ; [turboada-runtime.ada:1639:7]
  ; IF statement
  ; -- evaluate condition
  %t27 = load i32, ptr %table_slot_s578
  %index.below.first = icmp slt i32 %t27, 0
  %index.above.last = icmp sgt i32 %t27, 99
  %t30 = or i1 %index.below.first, %index.above.last
  br i1 %t30, label %L2626, label %L2627, !prof !0
L2626:
  br label %L2628
L2628:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; index check failed
  unreachable
L2627:
  %t32 = zext i32 %t27 to i64
  %a.elt.addr = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t32  ; &A (I) (composite component)
  %t34 = getelementptr i8, ptr %a.elt.addr, i64 1352  ; field
  %t35 = load i8, ptr %t34  ; .Shared
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L2629, label %L2630  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2629:
  ; [turboada-runtime.ada:1640:9]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t37 = load {ptr, ptr}, ptr %item_s577
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first.40, %a1.last.42
  br i1 %I.range.null, label %L2634, label %L2631, !prof !5  ; -> loop.exit / loop.init
L2631:
  store i32 %a1.first.40, ptr %i_s579
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2632
L2632:
  %t45 = load i32, ptr %i_s579
  ; [turboada-runtime.ada:1641:11]
  ; CALL Raw_Put
  ; apply Raw_Put (procedure)
  %t46 = load i32, ptr %table_slot_s578
  ; apply Item (symbol)
  %t48 = load {ptr, ptr}, ptr %item_s577
  %a.data = extractvalue {ptr, ptr} %t48, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %t55 = load i32, ptr %i_s579
  %t56 = sext i32 %t55 to i64
  %t57 = sext i32 %a1.first.52 to i64
  %elt.offset = sub nsw i64 %t56, %t57  ; index - A'FIRST
  %a.elt.addr.59 = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.59  ; A (I)
  %t61 = sext i8 %a.elt to i32
  call void @text_io__raw_put_s3593564459(i32 %t46, i32 %t61)
  br label %L2633
L2633:
  %I.at.last = icmp eq i32 %t45, %a1.last.42
  br i1 %I.at.last, label %L2634, label %L2635  ; -> loop.exit / loop.inc
L2635:
  %t63 = add nsw i32 %t45, 1
  store i32 %t63, ptr %i_s579
  br label %L2632
L2634:
  br label %L2625
L2630:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1644:9]
  ; CALL Raw_Write
  ; apply Raw_Write (procedure)
  %t64 = load i32, ptr %table_slot_s578
  %t65 = load {ptr, ptr}, ptr %item_s577
  call void @text_io__raw_write_s3132480974(i32 %t64, {ptr, ptr} %t65)
  br label %L2625
  ; -- END IF
L2625:
  ; [turboada-runtime.ada:1646:7]
  ; ASSIGN .Col :=
  %t67 = load i32, ptr %table_slot_s578
  %index.below.first.68 = icmp slt i32 %t67, 0
  %index.above.last.69 = icmp sgt i32 %t67, 99
  %t70 = or i1 %index.below.first.68, %index.above.last.69
  br i1 %t70, label %L2636, label %L2637, !prof !0
L2636:
  br label %L2628  ; index check failed
L2637:
  %t71 = zext i32 %t67 to i64
  %a.elt.addr.72 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t71  ; &A (I) (composite component)
  %t73 = getelementptr i8, ptr %a.elt.addr.72, i64 1298  ; field
  %t75 = load i32, ptr %table_slot_s578
  %index.below.first.76 = icmp slt i32 %t75, 0
  %index.above.last.77 = icmp sgt i32 %t75, 99
  %t78 = or i1 %index.below.first.76, %index.above.last.77
  br i1 %t78, label %L2638, label %L2639, !prof !0
L2638:
  br label %L2628  ; index check failed
L2639:
  %t79 = zext i32 %t75 to i64
  %a.elt.addr.80 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t79  ; &A (I) (composite component)
  %t81 = getelementptr i8, ptr %a.elt.addr.80, i64 1298  ; field
  %t82 = load i32, ptr %t81  ; .Col
  %t84 = load {ptr, ptr}, ptr %item_s577
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %t90 = sext i32 %a1.first.87 to i64
  %t91 = sext i32 %a1.last.89 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t97 = sext i32 %t82 to i64
  %t98 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t97, i64 %t95)
  %t99 = extractvalue {i64, i1} %t98, 0
  %t100 = extractvalue {i64, i1} %t98, 1
  br i1 %t100, label %L2640, label %L2641, !prof !0
L2640:
  br label %L2628  ; arithmetic overflow
L2641:
  %t103 = sext i32 -2147483648 to i64
  %t104 = sext i32 2147483647 to i64
  %t105 = icmp sge i64 %t99, %t103
  %t106 = icmp sle i64 %t99, %t104
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L2643, label %L2642, !prof !1
L2642:
  br label %L2628  ; bound check
L2643:
  %t108 = trunc i64 %t99 to i32
  store i32 %t108, ptr %t73  ; assignment
  ; [turboada-runtime.ada:1647:7]
  ; ASSIGN .Page_Active :=
  %t110 = load i32, ptr %table_slot_s578
  %index.below.first.111 = icmp slt i32 %t110, 0
  %index.above.last.112 = icmp sgt i32 %t110, 99
  %t113 = or i1 %index.below.first.111, %index.above.last.112
  br i1 %t113, label %L2644, label %L2645, !prof !0
L2644:
  br label %L2628  ; index check failed
L2645:
  %t114 = zext i32 %t110 to i64
  %a.elt.addr.115 = getelementptr inbounds [1357 x i8], ptr @text_io__file_control_blocks, i64 %t114  ; &A (I) (composite component)
  %t116 = getelementptr i8, ptr %a.elt.addr.115, i64 1351  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t116  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Put_Blanks
  ; [turboada-runtime.ada:1649:3]
; ============================================================
; PROCEDURE Put_Right_Justified
  ; [turboada-runtime.ada:1658:3]
; ============================================================
; PROCEDURE Put_Left_Justified
  ; [turboada-runtime.ada:1666:3]
; ============================================================
; FUNCTION Render_Real
  ; [turboada-runtime.ada:1674:3]
; ============================================================
define linkonce_odr {ptr, ptr} @text_io__render_real_s3424336924(double %p0, i32 %p1, i32 %p2, i32 %p3) {
entry:
  %plain_value_s596 = alloca double
  %fore_s597 = alloca i32
  %aft_s598 = alloca i32
  %exp_s599 = alloca i32
  %max_significant_digits_s600 = alloca i32
  %max_exact_digits_s601 = alloca i32
  %is_negative_s603 = alloca i8, align 4
  %magnitude_s604 = alloca double
  %decimal_exponent_s605 = alloca i32
  %rounded_digits_s606 = alloca [129 x i32]
  %significant_digit_count_s607 = alloca i32
  %fraction_digit_count_s608 = alloca i32
  %rounding_digit_s609 = alloca i32
  %carry_s610 = alloca i32
  %rounding_index_s611 = alloca i32
  %integer_digit_count_s612 = alloca i32
  %sign_character_count_s613 = alloca i32
  %source_digit_index_s614 = alloca i32
  %result_buffer_s615 = alloca [256 x i8], align 4
  %result_length_s616 = alloca i32
  %mantissa_s617 = alloca i64
  %binary_exponent_s618 = alloca i32
  %exact_digits_s619 = alloca [801 x i32]
  %exact_digit_count_s620 = alloca i32
  %decimal_scale_s621 = alloca i32
  %two_to_52_s622 = alloca double
  %two_to_53_s623 = alloca double
  %remaining_mantissa_s624 = alloca i64
  %scale_factor_s625 = alloca i32
  %scale_count_s626 = alloca i32
  %scale_step_s627 = alloca i32  ; loop parameter
  %digit_index_s628 = alloca i32  ; loop parameter
  %product_s629 = alloca i32
  %digit_index_s630 = alloca i32  ; loop parameter
  %digit_index_s631 = alloca i32  ; loop parameter
  %padding_position_s632 = alloca i32  ; loop parameter
  %digit_index_s633 = alloca i32  ; loop parameter
  %decimal_point_index_s634 = alloca i32
  %fraction_position_s635 = alloca i32  ; loop parameter
  %exponent_digits_s636 = alloca [16 x i32]
  %exponent_digit_count_s637 = alloca i32
  %remaining_exponent_s638 = alloca i32
  %padding_position_s639 = alloca i32  ; loop parameter
  %digit_index_s640 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store double %p0, ptr %plain_value_s596
  store i32 %p1, ptr %fore_s597
  store i32 %p2, ptr %aft_s598
  store i32 %p3, ptr %exp_s599
  ; [turboada-runtime.ada:1675:5]
  ; CONST Max_Significant_Digits : i32
  %t5 = add i32 0, 128
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t5, ptr %max_significant_digits_s600
  ; [turboada-runtime.ada:1676:5]
  ; CONST Max_Exact_Digits : i32
  %t6 = add i32 0, 800
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t6, ptr %max_exact_digits_s601
  ; [turboada-runtime.ada:1680:5]
  ; CONST Is_Negative : i8
  %t7 = load double, ptr %plain_value_s596
  %t9 = fcmp olt double %t7, 0x0000000000000000
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t10, ptr %is_negative_s603
  ; [turboada-runtime.ada:1681:5]
  ; VAR Magnitude : double
  %t11 = load double, ptr %plain_value_s596
  %t13 = fsub double 0.0, %t11
  %t14 = fcmp olt double %t11, 0.0
  %t12 = select i1 %t14, double %t13, double %t11
  store double %t12, ptr %magnitude_s604
  ; [turboada-runtime.ada:1683:5]
  ; VAR Decimal_Exponent : i32
  %t15 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t15, ptr %decimal_exponent_s605
  ; [turboada-runtime.ada:1685:5]
  ; VAR Rounded_Digits : ptr
  call void @llvm.memset.p0.i64(ptr %rounded_digits_s606, i8 0, i64 516, i1 false)  ; aggregate components 0 .. 128
  ; [turboada-runtime.ada:1687:5]
  ; VAR Significant_Digit_Count : i32
  ; [turboada-runtime.ada:1688:5]
  ; VAR Fraction_Digit_Count : i32
  %t18 = load i32, ptr %aft_s598
  %t19 = add i32 0, 1
  %t20 = icmp sgt i32 %t18, %t19
  %t17 = select i1 %t20, i32 %t18, i32 %t19  ; 'MAX
  store i32 %t17, ptr %fraction_digit_count_s608
  ; [turboada-runtime.ada:1690:5]
  ; VAR Rounding_Digit : i32
  ; [turboada-runtime.ada:1691:5]
  ; VAR Carry : i32
  ; [turboada-runtime.ada:1692:5]
  ; VAR Rounding_Index : i32
  ; [turboada-runtime.ada:1693:5]
  ; VAR Integer_Digit_Count : i32
  ; [turboada-runtime.ada:1694:5]
  ; VAR Sign_Character_Count : i32
  ; [turboada-runtime.ada:1695:5]
  ; VAR Source_Digit_Index : i32
  ; [turboada-runtime.ada:1697:5]
  ; VAR Result_Buffer : ptr
  ; [turboada-runtime.ada:1698:5]
  ; VAR Result_Length : i32
  %t21 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t21, ptr %result_length_s616
  ; [turboada-runtime.ada:1700:5]
  ; VAR Mantissa : i64
  %t22 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Mantissa_Integer
  %t23 = sext i32 %t22 to i64
  store i64 %t23, ptr %mantissa_s617
  ; [turboada-runtime.ada:1701:5]
  ; VAR Binary_Exponent : i32
  %t24 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t24, ptr %binary_exponent_s618
  ; [turboada-runtime.ada:1704:5]
  ; VAR Exact_Digits : ptr
  call void @llvm.memset.p0.i64(ptr %exact_digits_s619, i8 0, i64 3204, i1 false)  ; aggregate components 0 .. 800
  ; [turboada-runtime.ada:1706:5]
  ; VAR Exact_Digit_Count : i32
  %t26 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t26, ptr %exact_digit_count_s620
  ; [turboada-runtime.ada:1707:5]
  ; VAR Decimal_Scale : i32
  %t27 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t27, ptr %decimal_scale_s621
  ; [turboada-runtime.ada:1709:5]
  ; CONST Two_To_52 : double
  %t29 = add i32 0, 52
  %t31 = fcmp oeq double 0x4000000000000000, 0.0
  %t32 = icmp slt i32 %t29, 0
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L2693, label %L2692, !prof !0
L2693:
  br label %L2694
L2694:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; 0.0 ** negative
  unreachable
L2692:
  %t35 = sitofp i32 %t29 to double
  %t36 = call double @llvm.pow.f64(double 0x4000000000000000, double %t35)
  store double %t36, ptr %two_to_52_s622
  ; [turboada-runtime.ada:1710:5]
  ; CONST Two_To_53 : double
  %t38 = add i32 0, 53
  %t40 = fcmp oeq double 0x4000000000000000, 0.0
  %t41 = icmp slt i32 %t38, 0
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L2696, label %L2695, !prof !0
L2696:
  br label %L2694  ; 0.0 ** negative
L2695:
  %t43 = sitofp i32 %t38 to double
  %t44 = call double @llvm.pow.f64(double 0x4000000000000000, double %t43)
  store double %t44, ptr %two_to_53_s623
  ; [turboada-runtime.ada:1713:7]
  ; IF statement
  ; -- evaluate condition
  %t45 = load double, ptr %magnitude_s604
  %t47 = fcmp une double %t45, 0x0000000000000000
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br i1 %t49, label %L2698, label %L2699  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2698:
  ; [turboada-runtime.ada:1714:9]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2700
  ; -- loop header (L2700)
L2700:
  ; -- WHILE condition
  %t51 = load double, ptr %magnitude_s604
  %t53 = fcmp olt double %t51, 0x4330000000000000
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L2701, label %L2702  ; WHILE cond -> body/exit
  ; -- loop body (L2701)
L2701:
  ; [turboada-runtime.ada:1715:11]
  ; ASSIGN Magnitude :=
  %t56 = load double, ptr %magnitude_s604
  %t58 = fmul double %t56, 0x4000000000000000
  store double %t58, ptr %magnitude_s604  ; assignment
  ; [turboada-runtime.ada:1716:11]
  ; ASSIGN Binary_Exponent :=
  %t60 = load i32, ptr %binary_exponent_s618
  %t61 = add i32 0, 1
  %t63 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t60, i32 %t61)
  %t64 = extractvalue {i32, i1} %t63, 0
  %t65 = extractvalue {i32, i1} %t63, 1
  br i1 %t65, label %L2703, label %L2704, !prof !0
L2703:
  br label %L2694  ; arithmetic overflow
L2704:
  store i32 %t64, ptr %binary_exponent_s618  ; assignment
  ; -- back to loop header
  br label %L2700
  ; -- END LOOP (L2702)
L2702:
  ; [turboada-runtime.ada:1719:9]
  ; LOOP (anonymous)
  %iteration.mark.67 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2705
  ; -- loop header (L2705)
L2705:
  ; -- WHILE condition
  %t68 = load double, ptr %magnitude_s604
  %t70 = fcmp oge double %t68, 0x4340000000000000
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L2706, label %L2707  ; WHILE cond -> body/exit
  ; -- loop body (L2706)
L2706:
  ; [turboada-runtime.ada:1720:11]
  ; ASSIGN Magnitude :=
  %t73 = load double, ptr %magnitude_s604
  %t76 = fcmp oeq double 0x4000000000000000, 0.0
  br i1 %t76, label %L2708, label %L2709, !prof !0
L2708:
  br label %L2694  ; float division by zero
L2709:
  %t75 = fdiv double %t73, 0x4000000000000000
  store double %t75, ptr %magnitude_s604  ; assignment
  ; [turboada-runtime.ada:1721:11]
  ; ASSIGN Binary_Exponent :=
  %t78 = load i32, ptr %binary_exponent_s618
  %t79 = add i32 0, 1
  %t81 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t78, i32 %t79)
  %t82 = extractvalue {i32, i1} %t81, 0
  %t83 = extractvalue {i32, i1} %t81, 1
  br i1 %t83, label %L2710, label %L2711, !prof !0
L2710:
  br label %L2694  ; arithmetic overflow
L2711:
  store i32 %t82, ptr %binary_exponent_s618  ; assignment
  ; -- back to loop header
  br label %L2705
  ; -- END LOOP (L2707)
L2707:
  ; [turboada-runtime.ada:1724:9]
  ; ASSIGN Mantissa :=
  ; apply Mantissa_Integer (type conversion)
  %t85 = load double, ptr %magnitude_s604
  %t86 = call double @llvm.round.f64(double %t85)
  %t87 = fcmp oge double %t86, 0xC3E0000000000000
  %t88 = fcmp olt double %t86, 0x43E0000000000000
  %t89 = and i1 %t87, %t88
  br i1 %t89, label %L2713, label %L2712, !prof !1
L2712:
  br label %L2694  ; real value outside the integer target's representation
L2713:
  %t90 = fptosi double %t86 to i64
  %t93 = sext i32 0 to i64
  %t94 = icmp sge i64 %t90, %t93
  %t95 = icmp sle i64 %t90, 9007199254740992
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L2715, label %L2714, !prof !1
L2714:
  br label %L2694  ; bound check
L2715:
  ; bound check omitted: the operands confine the value to Mantissa_Integer
  store i64 %t90, ptr %mantissa_s617  ; assignment
  ; [turboada-runtime.ada:1726:9]
  ; LOOP (anonymous)
  %iteration.mark.98 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2716
  ; -- loop header (L2716)
L2716:
  ; -- WHILE condition
  %t99 = load i64, ptr %mantissa_s617, !range !17
  %t100 = add i32 0, 0
  %t102 = sext i32 %t100 to i64
  %t101 = icmp sgt i64 %t99, %t102
  %t103 = zext i1 %t101 to i8
  %t104 = icmp ne i8 %t103, 0
  br label %Landthen_check2721
Landthen_check2721:
  br i1 %t104, label %Landthen_right2719, label %Landthen_done2720
Landthen_right2719:
  %t105 = load i64, ptr %mantissa_s617, !range !17
  %t106 = add i32 0, 2
  %t108 = sext i32 %t106 to i64
  %t107 = and i64 %t105, 1  ; mod a power of two
  %t109 = add i32 0, 0
  %t111 = sext i32 %t109 to i64
  %t110 = icmp eq i64 %t107, %t111
  %t112 = zext i1 %t110 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_merge2722
Landthen_merge2722:
  br label %Landthen_done2720
Landthen_done2720:
  %t114 = phi i1 [ false, %Landthen_check2721 ], [ %t113, %Landthen_merge2722 ]
  %t115 = zext i1 %t114 to i8
  %t116 = icmp ne i8 %t115, 0
  br i1 %t116, label %L2717, label %L2718  ; WHILE cond -> body/exit
  ; -- loop body (L2717)
L2717:
  ; [turboada-runtime.ada:1727:11]
  ; ASSIGN Mantissa :=
  %t117 = load i64, ptr %mantissa_s617, !range !17
  %t118 = add i32 0, 2
  %t120 = sext i32 %t118 to i64
  %t119 = udiv i64 %t117, %t120
  ; bound check omitted: the operands confine the value to Mantissa_Integer
  store i64 %t119, ptr %mantissa_s617  ; assignment
  ; [turboada-runtime.ada:1728:11]
  ; ASSIGN Binary_Exponent :=
  %t122 = load i32, ptr %binary_exponent_s618
  %t123 = add i32 0, 1
  %t125 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t122, i32 %t123)
  %t126 = extractvalue {i32, i1} %t125, 0
  %t127 = extractvalue {i32, i1} %t125, 1
  br i1 %t127, label %L2723, label %L2724, !prof !0
L2723:
  br label %L2694  ; arithmetic overflow
L2724:
  store i32 %t126, ptr %binary_exponent_s618  ; assignment
  ; -- back to loop header
  br label %L2716
  ; -- END LOOP (L2718)
L2718:
  ; [turboada-runtime.ada:1731:9]
  ; ASSIGN Exact_Digit_Count :=
  %t129 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t129, ptr %exact_digit_count_s620  ; assignment
  ; [turboada-runtime.ada:1733:9]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:1734:11]
  ; VAR Remaining_Mantissa : i64
  %t131 = load i64, ptr %mantissa_s617, !range !17
  ; bound check omitted: the operands confine the value to Mantissa_Integer
  store i64 %t131, ptr %remaining_mantissa_s624
  ; [turboada-runtime.ada:1736:13]
  ; LOOP (anonymous)
  %iteration.mark.132 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2725
  ; -- loop header (L2725)
L2725:
  ; -- WHILE condition
  %t133 = load i64, ptr %remaining_mantissa_s624, !range !17
  %t134 = add i32 0, 0
  %t136 = sext i32 %t134 to i64
  %t135 = icmp sgt i64 %t133, %t136
  %t137 = zext i1 %t135 to i8
  %t138 = icmp ne i8 %t137, 0
  br i1 %t138, label %L2726, label %L2727  ; WHILE cond -> body/exit
  ; -- loop body (L2726)
L2726:
  ; [turboada-runtime.ada:1737:15]
  ; ASSIGN indexed/slice :=
  %t140 = load i32, ptr %exact_digit_count_s620
  %index.below.first = icmp slt i32 %t140, 0
  %index.above.last = icmp sgt i32 %t140, 800
  %t143 = or i1 %index.below.first, %index.above.last
  br i1 %t143, label %L2728, label %L2729, !prof !0
L2728:
  br label %L2694  ; index check failed
L2729:
  %t144 = zext i32 %t140 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %exact_digits_s619, i64 %t144  ; &A (I)
  ; apply INTEGER (type conversion)
  %t146 = load i64, ptr %remaining_mantissa_s624, !range !17
  %t147 = add i32 0, 10
  %t149 = sext i32 %t147 to i64
  %t148 = urem i64 %t146, %t149
  %t150 = icmp ne i64 %t148, 0
  %t151 = xor i64 %t148, %t149
  %t152 = icmp slt i64 %t151, 0
  %t153 = and i1 %t150, %t152
  %t154 = add i64 %t148, %t149
  %t155 = select i1 %t153, i64 %t154, i64 %t148
  ; bound check omitted: the operands confine the value to INTEGER
  %t156 = trunc i64 %t155 to i32
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t156, ptr %a.elt.addr  ; assignment
  ; [turboada-runtime.ada:1739:15]
  ; ASSIGN Exact_Digit_Count :=
  %t157 = load i32, ptr %exact_digit_count_s620
  %t158 = add i32 0, 1
  %t160 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t157, i32 %t158)
  %t161 = extractvalue {i32, i1} %t160, 0
  %t162 = extractvalue {i32, i1} %t160, 1
  br i1 %t162, label %L2730, label %L2731, !prof !0
L2730:
  br label %L2694  ; arithmetic overflow
L2731:
  store i32 %t161, ptr %exact_digit_count_s620  ; assignment
  ; [turboada-runtime.ada:1740:15]
  ; ASSIGN Remaining_Mantissa :=
  %t164 = load i64, ptr %remaining_mantissa_s624, !range !17
  %t165 = add i32 0, 10
  %t167 = sext i32 %t165 to i64
  %t166 = udiv i64 %t164, %t167
  ; bound check omitted: the operands confine the value to Mantissa_Integer
  store i64 %t166, ptr %remaining_mantissa_s624  ; assignment
  ; -- back to loop header
  br label %L2725
  ; -- END LOOP (L2727)
L2727:
  ; [turboada-runtime.ada:1744:9]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:1745:11]
  ; VAR Scale_Factor : i32
  %t169 = add i32 0, 2
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t169, ptr %scale_factor_s625
  ; [turboada-runtime.ada:1746:11]
  ; VAR Scale_Count : i32
  %t170 = load i32, ptr %binary_exponent_s618
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t170, ptr %scale_count_s626
  ; [turboada-runtime.ada:1748:13]
  ; IF statement
  ; -- evaluate condition
  %t171 = load i32, ptr %binary_exponent_s618
  %t172 = add i32 0, 0
  %t173 = icmp slt i32 %t171, %t172
  %t174 = zext i1 %t173 to i8
  %t175 = icmp ne i8 %t174, 0
  br i1 %t175, label %L2733, label %L2734  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2733:
  ; [turboada-runtime.ada:1749:15]
  ; ASSIGN Scale_Factor :=
  %t176 = add i32 0, 5
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t176, ptr %scale_factor_s625  ; assignment
  ; [turboada-runtime.ada:1750:15]
  ; ASSIGN Scale_Count :=
  %t178 = load i32, ptr %binary_exponent_s618
  %t181 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 0, i32 %t178)
  %t182 = extractvalue {i32, i1} %t181, 0
  %t183 = extractvalue {i32, i1} %t181, 1
  br i1 %t183, label %L2735, label %L2736, !prof !0
L2735:
  br label %L2694  ; arithmetic overflow
L2736:
  store i32 %t182, ptr %scale_count_s626  ; assignment
  ; [turboada-runtime.ada:1751:15]
  ; ASSIGN Decimal_Scale :=
  %t185 = load i32, ptr %binary_exponent_s618
  %t188 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 0, i32 %t185)
  %t189 = extractvalue {i32, i1} %t188, 0
  %t190 = extractvalue {i32, i1} %t188, 1
  br i1 %t190, label %L2737, label %L2738, !prof !0
L2737:
  br label %L2694  ; arithmetic overflow
L2738:
  store i32 %t189, ptr %decimal_scale_s621  ; assignment
  br label %L2732
L2734:
  br label %L2732
  ; -- END IF
L2732:
  ; [turboada-runtime.ada:1754:13]
  ; FOR Scale_Step IN  ... LOOP
  ; -- storage for loop parameter Scale_Step
  ; -- compute range bounds
  %t192 = add i32 0, 1
  %t193 = load i32, ptr %scale_count_s626
  ; -- loop.entry: no iteration at all if the range is null
  %Scale_Step.range.null = icmp sgt i32 %t192, %t193
  br i1 %Scale_Step.range.null, label %L2742, label %L2739, !prof !5  ; -> loop.exit / loop.init
L2739:
  store i32 %t192, ptr %scale_step_s627
  %iteration.mark.195 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2740
L2740:
  %t196 = load i32, ptr %scale_step_s627
  ; [turboada-runtime.ada:1755:15]
  ; ASSIGN Carry :=
  %t197 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t197, ptr %carry_s610  ; assignment
  ; [turboada-runtime.ada:1757:15]
  ; FOR Digit_Index IN  ... LOOP
  ; -- storage for loop parameter Digit_Index
  ; -- compute range bounds
  %t199 = add i32 0, 0
  %t200 = load i32, ptr %exact_digit_count_s620
  %t201 = add i32 0, 1
  %t203 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t200, i32 %t201)
  %t204 = extractvalue {i32, i1} %t203, 0
  %t205 = extractvalue {i32, i1} %t203, 1
  br i1 %t205, label %L2743, label %L2744, !prof !0
L2743:
  br label %L2694  ; arithmetic overflow
L2744:
  ; -- loop.entry: no iteration at all if the range is null
  %Digit_Index.range.null = icmp sgt i32 %t199, %t204
  br i1 %Digit_Index.range.null, label %L2748, label %L2745, !prof !5  ; -> loop.exit / loop.init
L2745:
  store i32 %t199, ptr %digit_index_s628
  %iteration.mark.207 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2746
L2746:
  %t208 = load i32, ptr %digit_index_s628
  ; [turboada-runtime.ada:1758:17]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:1759:19]
  ; CONST Product : i32
  ; apply Exact_Digits (symbol)
  %t210 = load i32, ptr %digit_index_s628
  %index.below.first.211 = icmp slt i32 %t210, 0
  %index.above.last.212 = icmp sgt i32 %t210, 800
  %t213 = or i1 %index.below.first.211, %index.above.last.212
  br i1 %t213, label %L2749, label %L2750, !prof !0
L2749:
  br label %L2694  ; index check failed
L2750:
  %t214 = zext i32 %t210 to i64
  %a.elt.addr.215 = getelementptr inbounds i32, ptr %exact_digits_s619, i64 %t214  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.215  ; A (I)
  %t217 = load i32, ptr %scale_factor_s625
  %t219 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %a.elt, i32 %t217)
  %t220 = extractvalue {i32, i1} %t219, 0
  %t221 = extractvalue {i32, i1} %t219, 1
  br i1 %t221, label %L2751, label %L2752, !prof !0
L2751:
  br label %L2694  ; arithmetic overflow
L2752:
  %t222 = load i32, ptr %carry_s610
  %t224 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t220, i32 %t222)
  %t225 = extractvalue {i32, i1} %t224, 0
  %t226 = extractvalue {i32, i1} %t224, 1
  br i1 %t226, label %L2753, label %L2754, !prof !0
L2753:
  br label %L2694  ; arithmetic overflow
L2754:
  store i32 %t225, ptr %product_s629
  ; [turboada-runtime.ada:1761:21]
  ; ASSIGN indexed/slice :=
  %t228 = load i32, ptr %digit_index_s628
  %index.below.first.229 = icmp slt i32 %t228, 0
  %index.above.last.230 = icmp sgt i32 %t228, 800
  %t231 = or i1 %index.below.first.229, %index.above.last.230
  br i1 %t231, label %L2755, label %L2756, !prof !0
L2755:
  br label %L2694  ; index check failed
L2756:
  %t232 = zext i32 %t228 to i64
  %a.elt.addr.233 = getelementptr inbounds i32, ptr %exact_digits_s619, i64 %t232  ; &A (I)
  %t234 = load i32, ptr %product_s629
  %t235 = add i32 0, 10
  %t237 = ashr i32 %t234, 31  ; all ones when the dividend is negative
  %t238 = xor i32 %t234, %t237  ; reflect a negative dividend
  %t239 = udiv i32 %t238, 10
  %t240 = xor i32 %t239, %t237  ; floor quotient
  %t241 = mul i32 %t240, 10
  %t236 = sub i32 %t234, %t241
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t236, ptr %a.elt.addr.233  ; assignment
  ; [turboada-runtime.ada:1762:21]
  ; ASSIGN Carry :=
  %t242 = load i32, ptr %product_s629
  %t243 = add i32 0, 10
  %t244 = sdiv i32 %t242, %t243
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t244, ptr %carry_s610  ; assignment
  br label %L2747
L2747:
  %Digit_Index.at.last = icmp eq i32 %t208, %t204
  br i1 %Digit_Index.at.last, label %L2748, label %L2757  ; -> loop.exit / loop.inc
L2757:
  %t247 = add nsw i32 %t208, 1
  store i32 %t247, ptr %digit_index_s628
  br label %L2746
L2748:
  ; [turboada-runtime.ada:1766:15]
  ; LOOP (anonymous)
  %iteration.mark.248 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2758
  ; -- loop header (L2758)
L2758:
  ; -- WHILE condition
  %t249 = load i32, ptr %carry_s610
  %t250 = add i32 0, 0
  %t251 = icmp sgt i32 %t249, %t250
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br i1 %t253, label %L2759, label %L2760  ; WHILE cond -> body/exit
  ; -- loop body (L2759)
L2759:
  ; [turboada-runtime.ada:1767:17]
  ; ASSIGN indexed/slice :=
  %t255 = load i32, ptr %exact_digit_count_s620
  %index.below.first.256 = icmp slt i32 %t255, 0
  %index.above.last.257 = icmp sgt i32 %t255, 800
  %t258 = or i1 %index.below.first.256, %index.above.last.257
  br i1 %t258, label %L2761, label %L2762, !prof !0
L2761:
  br label %L2694  ; index check failed
L2762:
  %t259 = zext i32 %t255 to i64
  %a.elt.addr.260 = getelementptr inbounds i32, ptr %exact_digits_s619, i64 %t259  ; &A (I)
  %t261 = load i32, ptr %carry_s610
  %t262 = add i32 0, 10
  %t264 = ashr i32 %t261, 31  ; all ones when the dividend is negative
  %t265 = xor i32 %t261, %t264  ; reflect a negative dividend
  %t266 = udiv i32 %t265, 10
  %t267 = xor i32 %t266, %t264  ; floor quotient
  %t268 = mul i32 %t267, 10
  %t263 = sub i32 %t261, %t268
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t263, ptr %a.elt.addr.260  ; assignment
  ; [turboada-runtime.ada:1768:17]
  ; ASSIGN Carry :=
  %t269 = load i32, ptr %carry_s610
  %t270 = add i32 0, 10
  %t271 = sdiv i32 %t269, %t270
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t271, ptr %carry_s610  ; assignment
  ; [turboada-runtime.ada:1769:17]
  ; ASSIGN Exact_Digit_Count :=
  %t273 = load i32, ptr %exact_digit_count_s620
  %t274 = add i32 0, 1
  %t276 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t273, i32 %t274)
  %t277 = extractvalue {i32, i1} %t276, 0
  %t278 = extractvalue {i32, i1} %t276, 1
  br i1 %t278, label %L2763, label %L2764, !prof !0
L2763:
  br label %L2694  ; arithmetic overflow
L2764:
  store i32 %t277, ptr %exact_digit_count_s620  ; assignment
  ; -- back to loop header
  br label %L2758
  ; -- END LOOP (L2760)
L2760:
  br label %L2741
L2741:
  %Scale_Step.at.last = icmp eq i32 %t196, %t193
  br i1 %Scale_Step.at.last, label %L2742, label %L2765  ; -> loop.exit / loop.inc
L2765:
  %t281 = add nsw i32 %t196, 1
  store i32 %t281, ptr %scale_step_s627
  br label %L2740
L2742:
  ; [turboada-runtime.ada:1774:9]
  ; ASSIGN Decimal_Exponent :=
  %t282 = load i32, ptr %exact_digit_count_s620
  %t283 = add i32 0, 1
  %t285 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t282, i32 %t283)
  %t286 = extractvalue {i32, i1} %t285, 0
  %t287 = extractvalue {i32, i1} %t285, 1
  br i1 %t287, label %L2766, label %L2767, !prof !0
L2766:
  br label %L2694  ; arithmetic overflow
L2767:
  %t288 = load i32, ptr %decimal_scale_s621
  %t290 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t286, i32 %t288)
  %t291 = extractvalue {i32, i1} %t290, 0
  %t292 = extractvalue {i32, i1} %t290, 1
  br i1 %t292, label %L2768, label %L2769, !prof !0
L2768:
  br label %L2694  ; arithmetic overflow
L2769:
  store i32 %t291, ptr %decimal_exponent_s605  ; assignment
  br label %L2697
L2699:
  br label %L2697
  ; -- END IF
L2697:
  ; [turboada-runtime.ada:1777:7]
  ; IF statement
  ; -- evaluate condition
  %t294 = load i32, ptr %exp_s599
  %t295 = add i32 0, 0
  %t296 = icmp sgt i32 %t294, %t295
  %t297 = zext i1 %t296 to i8
  %t298 = icmp ne i8 %t297, 0
  br i1 %t298, label %L2771, label %L2772  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2771:
  ; [turboada-runtime.ada:1778:9]
  ; ASSIGN Significant_Digit_Count :=
  %t299 = load i32, ptr %fraction_digit_count_s608
  %t300 = add i32 0, 1
  %t302 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t299, i32 %t300)
  %t303 = extractvalue {i32, i1} %t302, 0
  %t304 = extractvalue {i32, i1} %t302, 1
  br i1 %t304, label %L2773, label %L2774, !prof !0
L2773:
  br label %L2694  ; arithmetic overflow
L2774:
  store i32 %t303, ptr %significant_digit_count_s607  ; assignment
  br label %L2770

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1779:7]
L2772:
  %t306 = load i32, ptr %decimal_exponent_s605
  %t307 = add i32 0, 0
  %t308 = icmp sge i32 %t306, %t307
  %t309 = zext i1 %t308 to i8
  %t310 = icmp ne i8 %t309, 0
  br i1 %t310, label %L2775, label %L2776  ; ELSIF cond
L2775:
  ; [turboada-runtime.ada:1780:9]
  ; ASSIGN Significant_Digit_Count :=
  %t311 = load i32, ptr %decimal_exponent_s605
  %t312 = add i32 0, 1
  %t314 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t311, i32 %t312)
  %t315 = extractvalue {i32, i1} %t314, 0
  %t316 = extractvalue {i32, i1} %t314, 1
  br i1 %t316, label %L2777, label %L2778, !prof !0
L2777:
  br label %L2694  ; arithmetic overflow
L2778:
  %t317 = load i32, ptr %fraction_digit_count_s608
  %t319 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t315, i32 %t317)
  %t320 = extractvalue {i32, i1} %t319, 0
  %t321 = extractvalue {i32, i1} %t319, 1
  br i1 %t321, label %L2779, label %L2780, !prof !0
L2779:
  br label %L2694  ; arithmetic overflow
L2780:
  store i32 %t320, ptr %significant_digit_count_s607  ; assignment
  br label %L2770
L2776:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1782:9]
  ; ASSIGN Significant_Digit_Count :=
  %t323 = load i32, ptr %fraction_digit_count_s608
  %t324 = load i32, ptr %decimal_exponent_s605
  %t326 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t323, i32 %t324)
  %t327 = extractvalue {i32, i1} %t326, 0
  %t328 = extractvalue {i32, i1} %t326, 1
  br i1 %t328, label %L2781, label %L2782, !prof !0
L2781:
  br label %L2694  ; arithmetic overflow
L2782:
  %t329 = add i32 0, 1
  %t331 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t327, i32 %t329)
  %t332 = extractvalue {i32, i1} %t331, 0
  %t333 = extractvalue {i32, i1} %t331, 1
  br i1 %t333, label %L2783, label %L2784, !prof !0
L2783:
  br label %L2694  ; arithmetic overflow
L2784:
  store i32 %t332, ptr %significant_digit_count_s607  ; assignment
  br label %L2770
  ; -- END IF
L2770:
  ; [turboada-runtime.ada:1785:7]
  ; ASSIGN Significant_Digit_Count :=
  %t336 = add i32 0, 0
  %t338 = load i32, ptr %significant_digit_count_s607
  %t340 = icmp slt i32 %t338, 128
  %t337 = select i1 %t340, i32 %t338, i32 128  ; 'MIN
  %t341 = icmp sgt i32 %t336, %t337
  %t335 = select i1 %t341, i32 %t336, i32 %t337  ; 'MAX
  store i32 %t335, ptr %significant_digit_count_s607  ; assignment
  ; [turboada-runtime.ada:1787:7]
  ; FOR Digit_Index IN  ... LOOP
  ; -- storage for loop parameter Digit_Index
  ; -- compute range bounds
  %t343 = add i32 0, 0
  %t344 = load i32, ptr %significant_digit_count_s607
  %t345 = add i32 0, 1
  %t347 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t344, i32 %t345)
  %t348 = extractvalue {i32, i1} %t347, 0
  %t349 = extractvalue {i32, i1} %t347, 1
  br i1 %t349, label %L2785, label %L2786, !prof !0
L2785:
  br label %L2694  ; arithmetic overflow
L2786:
  ; -- loop.entry: no iteration at all if the range is null
  %Digit_Index.range.null.350 = icmp sgt i32 %t343, %t348
  br i1 %Digit_Index.range.null.350, label %L2790, label %L2787, !prof !5  ; -> loop.exit / loop.init
L2787:
  store i32 %t343, ptr %digit_index_s630
  %iteration.mark.351 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2788
L2788:
  %t352 = load i32, ptr %digit_index_s630
  ; [turboada-runtime.ada:1788:9]
  ; IF statement
  ; -- evaluate condition
  %t353 = load i32, ptr %digit_index_s630
  %t354 = load i32, ptr %exact_digit_count_s620
  %t355 = icmp slt i32 %t353, %t354
  %t356 = zext i1 %t355 to i8
  %t357 = icmp ne i8 %t356, 0
  br i1 %t357, label %L2792, label %L2793  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2792:
  ; [turboada-runtime.ada:1789:11]
  ; ASSIGN indexed/slice :=
  %t359 = load i32, ptr %digit_index_s630
  %index.below.first.360 = icmp slt i32 %t359, 0
  %index.above.last.361 = icmp sgt i32 %t359, 128
  %t362 = or i1 %index.below.first.360, %index.above.last.361
  br i1 %t362, label %L2794, label %L2795, !prof !0
L2794:
  br label %L2694  ; index check failed
L2795:
  %t363 = zext i32 %t359 to i64
  %a.elt.addr.364 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t363  ; &A (I)
  ; apply Exact_Digits (symbol)
  %t366 = load i32, ptr %exact_digit_count_s620
  %t367 = add i32 0, 1
  %t369 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t366, i32 %t367)
  %t370 = extractvalue {i32, i1} %t369, 0
  %t371 = extractvalue {i32, i1} %t369, 1
  br i1 %t371, label %L2796, label %L2797, !prof !0
L2796:
  br label %L2694  ; arithmetic overflow
L2797:
  %t372 = load i32, ptr %digit_index_s630
  %t374 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t370, i32 %t372)
  %t375 = extractvalue {i32, i1} %t374, 0
  %t376 = extractvalue {i32, i1} %t374, 1
  br i1 %t376, label %L2798, label %L2799, !prof !0
L2798:
  br label %L2694  ; arithmetic overflow
L2799:
  %index.below.first.377 = icmp slt i32 %t375, 0
  %index.above.last.378 = icmp sgt i32 %t375, 800
  %t379 = or i1 %index.below.first.377, %index.above.last.378
  br i1 %t379, label %L2800, label %L2801, !prof !0
L2800:
  br label %L2694  ; index check failed
L2801:
  %t380 = zext i32 %t375 to i64
  %a.elt.addr.381 = getelementptr inbounds i32, ptr %exact_digits_s619, i64 %t380  ; &A (I)
  %a.elt.382 = load i32, ptr %a.elt.addr.381  ; A (I)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %a.elt.382, ptr %a.elt.addr.364  ; assignment
  br label %L2791
L2793:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1791:11]
  ; ASSIGN indexed/slice :=
  %t384 = load i32, ptr %digit_index_s630
  %index.below.first.385 = icmp slt i32 %t384, 0
  %index.above.last.386 = icmp sgt i32 %t384, 128
  %t387 = or i1 %index.below.first.385, %index.above.last.386
  br i1 %t387, label %L2802, label %L2803, !prof !0
L2802:
  br label %L2694  ; index check failed
L2803:
  %t388 = zext i32 %t384 to i64
  %a.elt.addr.389 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t388  ; &A (I)
  %t390 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t390, ptr %a.elt.addr.389  ; assignment
  br label %L2791
  ; -- END IF
L2791:
  br label %L2789
L2789:
  %Digit_Index.at.last.391 = icmp eq i32 %t352, %t348
  br i1 %Digit_Index.at.last.391, label %L2790, label %L2804  ; -> loop.exit / loop.inc
L2804:
  %t392 = add nsw i32 %t352, 1
  store i32 %t392, ptr %digit_index_s630
  br label %L2788
L2790:
  ; [turboada-runtime.ada:1795:7]
  ; IF statement
  ; -- evaluate condition
  %t393 = load i32, ptr %significant_digit_count_s607
  %t394 = load i32, ptr %exact_digit_count_s620
  %t395 = icmp slt i32 %t393, %t394
  %t396 = zext i1 %t395 to i8
  %t397 = icmp ne i8 %t396, 0
  br i1 %t397, label %L2806, label %L2807  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2806:
  ; [turboada-runtime.ada:1796:9]
  ; ASSIGN Rounding_Digit :=
  ; apply Exact_Digits (symbol)
  %t399 = load i32, ptr %exact_digit_count_s620
  %t400 = add i32 0, 1
  %t402 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t399, i32 %t400)
  %t403 = extractvalue {i32, i1} %t402, 0
  %t404 = extractvalue {i32, i1} %t402, 1
  br i1 %t404, label %L2808, label %L2809, !prof !0
L2808:
  br label %L2694  ; arithmetic overflow
L2809:
  %t405 = load i32, ptr %significant_digit_count_s607
  %t407 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t403, i32 %t405)
  %t408 = extractvalue {i32, i1} %t407, 0
  %t409 = extractvalue {i32, i1} %t407, 1
  br i1 %t409, label %L2810, label %L2811, !prof !0
L2810:
  br label %L2694  ; arithmetic overflow
L2811:
  %index.below.first.410 = icmp slt i32 %t408, 0
  %index.above.last.411 = icmp sgt i32 %t408, 800
  %t412 = or i1 %index.below.first.410, %index.above.last.411
  br i1 %t412, label %L2812, label %L2813, !prof !0
L2812:
  br label %L2694  ; index check failed
L2813:
  %t413 = zext i32 %t408 to i64
  %a.elt.addr.414 = getelementptr inbounds i32, ptr %exact_digits_s619, i64 %t413  ; &A (I)
  %a.elt.415 = load i32, ptr %a.elt.addr.414  ; A (I)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %a.elt.415, ptr %rounding_digit_s609  ; assignment
  br label %L2805
L2807:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1798:9]
  ; ASSIGN Rounding_Digit :=
  %t417 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t417, ptr %rounding_digit_s609  ; assignment
  br label %L2805
  ; -- END IF
L2805:
  ; [turboada-runtime.ada:1801:7]
  ; IF statement
  ; -- evaluate condition
  %t419 = load i32, ptr %rounding_digit_s609
  %t420 = add i32 0, 5
  %t421 = icmp sge i32 %t419, %t420
  %t422 = zext i1 %t421 to i8
  %t423 = icmp ne i8 %t422, 0
  br i1 %t423, label %L2815, label %L2816  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2815:
  ; [turboada-runtime.ada:1802:9]
  ; ASSIGN Carry :=
  %t424 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t424, ptr %carry_s610  ; assignment
  ; [turboada-runtime.ada:1803:9]
  ; ASSIGN Rounding_Index :=
  %t426 = load i32, ptr %significant_digit_count_s607
  %t427 = add i32 0, 1
  %t429 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t426, i32 %t427)
  %t430 = extractvalue {i32, i1} %t429, 0
  %t431 = extractvalue {i32, i1} %t429, 1
  br i1 %t431, label %L2817, label %L2818, !prof !0
L2817:
  br label %L2694  ; arithmetic overflow
L2818:
  store i32 %t430, ptr %rounding_index_s611  ; assignment
  ; [turboada-runtime.ada:1805:9]
  ; LOOP (anonymous)
  %iteration.mark.433 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2819
  ; -- loop header (L2819)
L2819:
  ; -- WHILE condition
  %t434 = load i32, ptr %carry_s610
  %t435 = add i32 0, 1
  %t436 = icmp eq i32 %t434, %t435
  %t437 = zext i1 %t436 to i8
  %t438 = icmp ne i8 %t437, 0
  br label %Landthen_check2824
Landthen_check2824:
  br i1 %t438, label %Landthen_right2822, label %Landthen_done2823
Landthen_right2822:
  %t439 = load i32, ptr %rounding_index_s611
  %t440 = add i32 0, 0
  %t441 = icmp sge i32 %t439, %t440
  %t442 = zext i1 %t441 to i8
  %t443 = icmp ne i8 %t442, 0
  br label %Landthen_merge2825
Landthen_merge2825:
  br label %Landthen_done2823
Landthen_done2823:
  %t444 = phi i1 [ false, %Landthen_check2824 ], [ %t443, %Landthen_merge2825 ]
  %t445 = zext i1 %t444 to i8
  %t446 = icmp ne i8 %t445, 0
  br i1 %t446, label %L2820, label %L2821  ; WHILE cond -> body/exit
  ; -- loop body (L2820)
L2820:
  ; [turboada-runtime.ada:1806:11]
  ; ASSIGN indexed/slice :=
  %t448 = load i32, ptr %rounding_index_s611
  %index.below.first.449 = icmp slt i32 %t448, 0
  %index.above.last.450 = icmp sgt i32 %t448, 128
  %t451 = or i1 %index.below.first.449, %index.above.last.450
  br i1 %t451, label %L2826, label %L2827, !prof !0
L2826:
  br label %L2694  ; index check failed
L2827:
  %t452 = zext i32 %t448 to i64
  %a.elt.addr.453 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t452  ; &A (I)
  ; apply Rounded_Digits (symbol)
  %t455 = load i32, ptr %rounding_index_s611
  %index.below.first.456 = icmp slt i32 %t455, 0
  %index.above.last.457 = icmp sgt i32 %t455, 128
  %t458 = or i1 %index.below.first.456, %index.above.last.457
  br i1 %t458, label %L2828, label %L2829, !prof !0
L2828:
  br label %L2694  ; index check failed
L2829:
  %t459 = zext i32 %t455 to i64
  %a.elt.addr.460 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t459  ; &A (I)
  %a.elt.461 = load i32, ptr %a.elt.addr.460  ; A (I)
  %t462 = add i32 0, 1
  %t464 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a.elt.461, i32 %t462)
  %t465 = extractvalue {i32, i1} %t464, 0
  %t466 = extractvalue {i32, i1} %t464, 1
  br i1 %t466, label %L2830, label %L2831, !prof !0
L2830:
  br label %L2694  ; arithmetic overflow
L2831:
  store i32 %t465, ptr %a.elt.addr.453  ; assignment
  ; [turboada-runtime.ada:1808:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Rounded_Digits (symbol)
  %t468 = load i32, ptr %rounding_index_s611
  %index.below.first.469 = icmp slt i32 %t468, 0
  %index.above.last.470 = icmp sgt i32 %t468, 128
  %t471 = or i1 %index.below.first.469, %index.above.last.470
  br i1 %t471, label %L2833, label %L2834, !prof !0
L2833:
  br label %L2694  ; index check failed
L2834:
  %t472 = zext i32 %t468 to i64
  %a.elt.addr.473 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t472  ; &A (I)
  %a.elt.474 = load i32, ptr %a.elt.addr.473  ; A (I)
  %t475 = add i32 0, 10
  %t476 = icmp sge i32 %a.elt.474, %t475
  %t477 = zext i1 %t476 to i8
  %t478 = icmp ne i8 %t477, 0
  br i1 %t478, label %L2835, label %L2836  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2835:
  ; [turboada-runtime.ada:1809:13]
  ; ASSIGN indexed/slice :=
  %t480 = load i32, ptr %rounding_index_s611
  %index.below.first.481 = icmp slt i32 %t480, 0
  %index.above.last.482 = icmp sgt i32 %t480, 128
  %t483 = or i1 %index.below.first.481, %index.above.last.482
  br i1 %t483, label %L2837, label %L2838, !prof !0
L2837:
  br label %L2694  ; index check failed
L2838:
  %t484 = zext i32 %t480 to i64
  %a.elt.addr.485 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t484  ; &A (I)
  %t486 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t486, ptr %a.elt.addr.485  ; assignment
  br label %L2832
L2836:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1811:13]
  ; ASSIGN Carry :=
  %t487 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t487, ptr %carry_s610  ; assignment
  br label %L2832
  ; -- END IF
L2832:
  ; [turboada-runtime.ada:1814:11]
  ; ASSIGN Rounding_Index :=
  %t489 = load i32, ptr %rounding_index_s611
  %t490 = add i32 0, 1
  %t492 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t489, i32 %t490)
  %t493 = extractvalue {i32, i1} %t492, 0
  %t494 = extractvalue {i32, i1} %t492, 1
  br i1 %t494, label %L2839, label %L2840, !prof !0
L2839:
  br label %L2694  ; arithmetic overflow
L2840:
  store i32 %t493, ptr %rounding_index_s611  ; assignment
  ; -- back to loop header
  br label %L2819
  ; -- END LOOP (L2821)
L2821:
  ; [turboada-runtime.ada:1817:9]
  ; IF statement
  ; -- evaluate condition
  %t496 = load i32, ptr %carry_s610
  %t497 = add i32 0, 1
  %t498 = icmp eq i32 %t496, %t497
  %t499 = zext i1 %t498 to i8
  %t500 = icmp ne i8 %t499, 0
  br i1 %t500, label %L2842, label %L2843  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2842:
  ; [turboada-runtime.ada:1818:11]
  ; FOR Digit_Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Digit_Index
  ; -- compute range bounds
  %t501 = add i32 0, 1
  %t502 = load i32, ptr %significant_digit_count_s607
  %t503 = add i32 0, 1
  %t505 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t502, i32 %t503)
  %t506 = extractvalue {i32, i1} %t505, 0
  %t507 = extractvalue {i32, i1} %t505, 1
  br i1 %t507, label %L2844, label %L2845, !prof !0
L2844:
  br label %L2694  ; arithmetic overflow
L2845:
  ; -- loop.entry: no iteration at all if the range is null
  %Digit_Index.range.null.508 = icmp sgt i32 %t501, %t506
  br i1 %Digit_Index.range.null.508, label %L2849, label %L2846, !prof !5  ; -> loop.exit / loop.init
L2846:
  store i32 %t506, ptr %digit_index_s631
  %iteration.mark.509 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2847
L2847:
  %t510 = load i32, ptr %digit_index_s631
  ; [turboada-runtime.ada:1819:13]
  ; ASSIGN indexed/slice :=
  %t512 = load i32, ptr %digit_index_s631
  %index.below.first.513 = icmp slt i32 %t512, 0
  %index.above.last.514 = icmp sgt i32 %t512, 128
  %t515 = or i1 %index.below.first.513, %index.above.last.514
  br i1 %t515, label %L2850, label %L2851, !prof !0
L2850:
  br label %L2694  ; index check failed
L2851:
  %t516 = zext i32 %t512 to i64
  %a.elt.addr.517 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t516  ; &A (I)
  ; apply Rounded_Digits (symbol)
  %t519 = load i32, ptr %digit_index_s631
  %t520 = add i32 0, 1
  %t522 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t519, i32 %t520)
  %t523 = extractvalue {i32, i1} %t522, 0
  %t524 = extractvalue {i32, i1} %t522, 1
  br i1 %t524, label %L2852, label %L2853, !prof !0
L2852:
  br label %L2694  ; arithmetic overflow
L2853:
  %index.below.first.525 = icmp slt i32 %t523, 0
  %index.above.last.526 = icmp sgt i32 %t523, 128
  %t527 = or i1 %index.below.first.525, %index.above.last.526
  br i1 %t527, label %L2854, label %L2855, !prof !0
L2854:
  br label %L2694  ; index check failed
L2855:
  %t528 = zext i32 %t523 to i64
  %a.elt.addr.529 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t528  ; &A (I)
  %a.elt.530 = load i32, ptr %a.elt.addr.529  ; A (I)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %a.elt.530, ptr %a.elt.addr.517  ; assignment
  br label %L2848
L2848:
  %Digit_Index.at.last.531 = icmp eq i32 %t510, %t501
  br i1 %Digit_Index.at.last.531, label %L2849, label %L2856  ; -> loop.exit / loop.inc
L2856:
  %t532 = sub nsw i32 %t510, 1
  store i32 %t532, ptr %digit_index_s631
  br label %L2847
L2849:
  ; [turboada-runtime.ada:1822:11]
  ; IF statement
  ; -- evaluate condition
  %t533 = load i32, ptr %significant_digit_count_s607
  %t534 = add i32 0, 0
  %t535 = icmp sgt i32 %t533, %t534
  %t536 = zext i1 %t535 to i8
  %t537 = icmp ne i8 %t536, 0
  br i1 %t537, label %L2858, label %L2859  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2858:
  ; [turboada-runtime.ada:1823:13]
  ; ASSIGN indexed/slice :=
  %t539 = add i32 0, 0
  %t540 = zext i32 %t539 to i64
  %a.elt.addr.541 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t540  ; &A (I)
  %t542 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t542, ptr %a.elt.addr.541  ; assignment
  br label %L2857
L2859:
  br label %L2857
  ; -- END IF
L2857:
  ; [turboada-runtime.ada:1826:11]
  ; ASSIGN Decimal_Exponent :=
  %t543 = load i32, ptr %decimal_exponent_s605
  %t544 = add i32 0, 1
  %t546 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t543, i32 %t544)
  %t547 = extractvalue {i32, i1} %t546, 0
  %t548 = extractvalue {i32, i1} %t546, 1
  br i1 %t548, label %L2860, label %L2861, !prof !0
L2860:
  br label %L2694  ; arithmetic overflow
L2861:
  store i32 %t547, ptr %decimal_exponent_s605  ; assignment
  br label %L2841
L2843:
  br label %L2841
  ; -- END IF
L2841:
  br label %L2814
L2816:
  br label %L2814
  ; -- END IF
L2814:
  ; [turboada-runtime.ada:1830:7]
  ; IF statement
  ; -- evaluate condition
  %t550 = load i32, ptr %exp_s599
  %t551 = add i32 0, 0
  %t552 = icmp sgt i32 %t550, %t551
  %t553 = zext i1 %t552 to i8
  %t554 = icmp ne i8 %t553, 0
  br i1 %t554, label %L2863, label %L2864  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2863:
  ; [turboada-runtime.ada:1831:9]
  ; ASSIGN Integer_Digit_Count :=
  %t555 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t555, ptr %integer_digit_count_s612  ; assignment
  br label %L2862

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1832:7]
L2864:
  %t557 = load i32, ptr %decimal_exponent_s605
  %t558 = add i32 0, 0
  %t559 = icmp sge i32 %t557, %t558
  %t560 = zext i1 %t559 to i8
  %t561 = icmp ne i8 %t560, 0
  br i1 %t561, label %L2865, label %L2866  ; ELSIF cond
L2865:
  ; [turboada-runtime.ada:1833:9]
  ; ASSIGN Integer_Digit_Count :=
  %t562 = load i32, ptr %decimal_exponent_s605
  %t563 = add i32 0, 1
  %t565 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t562, i32 %t563)
  %t566 = extractvalue {i32, i1} %t565, 0
  %t567 = extractvalue {i32, i1} %t565, 1
  br i1 %t567, label %L2867, label %L2868, !prof !0
L2867:
  br label %L2694  ; arithmetic overflow
L2868:
  store i32 %t566, ptr %integer_digit_count_s612  ; assignment
  br label %L2862
L2866:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1835:9]
  ; ASSIGN Integer_Digit_Count :=
  %t569 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t569, ptr %integer_digit_count_s612  ; assignment
  br label %L2862
  ; -- END IF
L2862:
  ; [turboada-runtime.ada:1838:7]
  ; ASSIGN Sign_Character_Count :=
  %t572 = load i8, ptr %is_negative_s603, !range !9
  %t573 = sext i8 %t572 to i32
  store i32 %t573, ptr %sign_character_count_s613  ; assignment
  ; [turboada-runtime.ada:1840:7]
  ; FOR Padding_Position IN  ... LOOP
  ; -- storage for loop parameter Padding_Position
  ; -- compute range bounds
  %t575 = load i32, ptr %integer_digit_count_s612
  %t576 = load i32, ptr %sign_character_count_s613
  %t578 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t575, i32 %t576)
  %t579 = extractvalue {i32, i1} %t578, 0
  %t580 = extractvalue {i32, i1} %t578, 1
  br i1 %t580, label %L2869, label %L2870, !prof !0
L2869:
  br label %L2694  ; arithmetic overflow
L2870:
  %t581 = add i32 0, 1
  %t583 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t579, i32 %t581)
  %t584 = extractvalue {i32, i1} %t583, 0
  %t585 = extractvalue {i32, i1} %t583, 1
  br i1 %t585, label %L2871, label %L2872, !prof !0
L2871:
  br label %L2694  ; arithmetic overflow
L2872:
  %t586 = load i32, ptr %fore_s597
  ; -- loop.entry: no iteration at all if the range is null
  %Padding_Position.range.null = icmp sgt i32 %t584, %t586
  br i1 %Padding_Position.range.null, label %L2876, label %L2873, !prof !5  ; -> loop.exit / loop.init
L2873:
  store i32 %t584, ptr %padding_position_s632
  %iteration.mark.588 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2874
L2874:
  %t589 = load i32, ptr %padding_position_s632
  ; [turboada-runtime.ada:1841:9]
  ; ASSIGN Result_Length :=
  %t590 = load i32, ptr %result_length_s616
  %t591 = add i32 0, 1
  %t593 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t590, i32 %t591)
  %t594 = extractvalue {i32, i1} %t593, 0
  %t595 = extractvalue {i32, i1} %t593, 1
  br i1 %t595, label %L2877, label %L2878, !prof !0
L2877:
  br label %L2694  ; arithmetic overflow
L2878:
  store i32 %t594, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1842:9]
  ; ASSIGN indexed/slice :=
  %t598 = load i32, ptr %result_length_s616
  %index.below.first.599 = icmp slt i32 %t598, 1
  %index.above.last.600 = icmp sgt i32 %t598, 256
  %t601 = or i1 %index.below.first.599, %index.above.last.600
  br i1 %t601, label %L2879, label %L2880, !prof !0
L2879:
  br label %L2694  ; index check failed
L2880:
  %t602 = zext i32 %t598 to i64
  %elt.offset = sub nsw i64 %t602, 1  ; index - A'FIRST
  %a.elt.addr.604 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset  ; &A (I)
  %t605 = add i8 0, 32
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t605, ptr %a.elt.addr.604  ; assignment
  br label %L2875
L2875:
  %Padding_Position.at.last = icmp eq i32 %t589, %t586
  br i1 %Padding_Position.at.last, label %L2876, label %L2881  ; -> loop.exit / loop.inc
L2881:
  %t607 = add nsw i32 %t589, 1
  store i32 %t607, ptr %padding_position_s632
  br label %L2874
L2876:
  ; [turboada-runtime.ada:1845:7]
  ; IF statement
  ; -- evaluate condition
  %t608 = load i8, ptr %is_negative_s603, !range !9
  %t609 = icmp ne i8 %t608, 0
  br i1 %t609, label %L2883, label %L2884  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2883:
  ; [turboada-runtime.ada:1846:9]
  ; ASSIGN Result_Length :=
  %t610 = load i32, ptr %result_length_s616
  %t611 = add i32 0, 1
  %t613 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t610, i32 %t611)
  %t614 = extractvalue {i32, i1} %t613, 0
  %t615 = extractvalue {i32, i1} %t613, 1
  br i1 %t615, label %L2885, label %L2886, !prof !0
L2885:
  br label %L2694  ; arithmetic overflow
L2886:
  store i32 %t614, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1847:9]
  ; ASSIGN indexed/slice :=
  %t618 = load i32, ptr %result_length_s616
  %index.below.first.619 = icmp slt i32 %t618, 1
  %index.above.last.620 = icmp sgt i32 %t618, 256
  %t621 = or i1 %index.below.first.619, %index.above.last.620
  br i1 %t621, label %L2887, label %L2888, !prof !0
L2887:
  br label %L2694  ; index check failed
L2888:
  %t622 = zext i32 %t618 to i64
  %elt.offset.623 = sub nsw i64 %t622, 1  ; index - A'FIRST
  %a.elt.addr.624 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.623  ; &A (I)
  %t625 = add i8 0, 45
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t625, ptr %a.elt.addr.624  ; assignment
  br label %L2882
L2884:
  br label %L2882
  ; -- END IF
L2882:
  ; [turboada-runtime.ada:1850:7]
  ; IF statement
  ; -- evaluate condition
  %t626 = load i32, ptr %exp_s599
  %t627 = add i32 0, 0
  %t628 = icmp eq i32 %t626, %t627
  %t629 = zext i1 %t628 to i8
  %t630 = icmp ne i8 %t629, 0
  br label %Landthen_check2892
Landthen_check2892:
  br i1 %t630, label %Landthen_right2890, label %Landthen_done2891
Landthen_right2890:
  %t631 = load i32, ptr %decimal_exponent_s605
  %t632 = add i32 0, 0
  %t633 = icmp slt i32 %t631, %t632
  %t634 = zext i1 %t633 to i8
  %t635 = icmp ne i8 %t634, 0
  br label %Landthen_merge2893
Landthen_merge2893:
  br label %Landthen_done2891
Landthen_done2891:
  %t636 = phi i1 [ false, %Landthen_check2892 ], [ %t635, %Landthen_merge2893 ]
  %t637 = zext i1 %t636 to i8
  %t638 = icmp ne i8 %t637, 0
  br i1 %t638, label %L2894, label %L2895  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2894:
  ; [turboada-runtime.ada:1851:9]
  ; ASSIGN Result_Length :=
  %t639 = load i32, ptr %result_length_s616
  %t640 = add i32 0, 1
  %t642 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t639, i32 %t640)
  %t643 = extractvalue {i32, i1} %t642, 0
  %t644 = extractvalue {i32, i1} %t642, 1
  br i1 %t644, label %L2896, label %L2897, !prof !0
L2896:
  br label %L2694  ; arithmetic overflow
L2897:
  store i32 %t643, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1852:9]
  ; ASSIGN indexed/slice :=
  %t647 = load i32, ptr %result_length_s616
  %index.below.first.648 = icmp slt i32 %t647, 1
  %index.above.last.649 = icmp sgt i32 %t647, 256
  %t650 = or i1 %index.below.first.648, %index.above.last.649
  br i1 %t650, label %L2898, label %L2899, !prof !0
L2898:
  br label %L2694  ; index check failed
L2899:
  %t651 = zext i32 %t647 to i64
  %elt.offset.652 = sub nsw i64 %t651, 1  ; index - A'FIRST
  %a.elt.addr.653 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.652  ; &A (I)
  %t654 = add i8 0, 48
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t654, ptr %a.elt.addr.653  ; assignment
  br label %L2889
L2895:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1854:9]
  ; FOR Digit_Index IN  ... LOOP
  ; -- storage for loop parameter Digit_Index
  ; -- compute range bounds
  %t655 = add i32 0, 0
  %t656 = load i32, ptr %integer_digit_count_s612
  %t657 = add i32 0, 1
  %t659 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t656, i32 %t657)
  %t660 = extractvalue {i32, i1} %t659, 0
  %t661 = extractvalue {i32, i1} %t659, 1
  br i1 %t661, label %L2900, label %L2901, !prof !0
L2900:
  br label %L2694  ; arithmetic overflow
L2901:
  ; -- loop.entry: no iteration at all if the range is null
  %Digit_Index.range.null.662 = icmp sgt i32 %t655, %t660
  br i1 %Digit_Index.range.null.662, label %L2905, label %L2902, !prof !5  ; -> loop.exit / loop.init
L2902:
  store i32 %t655, ptr %digit_index_s633
  %iteration.mark.663 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2903
L2903:
  %t664 = load i32, ptr %digit_index_s633
  ; [turboada-runtime.ada:1855:11]
  ; ASSIGN Result_Length :=
  %t665 = load i32, ptr %result_length_s616
  %t666 = add i32 0, 1
  %t668 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t665, i32 %t666)
  %t669 = extractvalue {i32, i1} %t668, 0
  %t670 = extractvalue {i32, i1} %t668, 1
  br i1 %t670, label %L2906, label %L2907, !prof !0
L2906:
  br label %L2694  ; arithmetic overflow
L2907:
  store i32 %t669, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1857:11]
  ; ASSIGN indexed/slice :=
  %t673 = load i32, ptr %result_length_s616
  %index.below.first.674 = icmp slt i32 %t673, 1
  %index.above.last.675 = icmp sgt i32 %t673, 256
  %t676 = or i1 %index.below.first.674, %index.above.last.675
  br i1 %t676, label %L2908, label %L2909, !prof !0
L2908:
  br label %L2694  ; index check failed
L2909:
  %t677 = zext i32 %t673 to i64
  %elt.offset.678 = sub nsw i64 %t677, 1  ; index - A'FIRST
  %a.elt.addr.679 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.678  ; &A (I)
  %t682 = add i8 0, 48
  %t683 = sext i8 %t682 to i32
  ; apply Rounded_Digits (symbol)
  %t685 = load i32, ptr %digit_index_s633
  %index.below.first.686 = icmp slt i32 %t685, 0
  %index.above.last.687 = icmp sgt i32 %t685, 128
  %t688 = or i1 %index.below.first.686, %index.above.last.687
  br i1 %t688, label %L2910, label %L2911, !prof !0
L2910:
  br label %L2694  ; index check failed
L2911:
  %t689 = zext i32 %t685 to i64
  %a.elt.addr.690 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t689  ; &A (I)
  %a.elt.691 = load i32, ptr %a.elt.addr.690  ; A (I)
  %t693 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t683, i32 %a.elt.691)
  %t694 = extractvalue {i32, i1} %t693, 0
  %t695 = extractvalue {i32, i1} %t693, 1
  br i1 %t695, label %L2912, label %L2913, !prof !0
L2912:
  br label %L2694  ; arithmetic overflow
L2913:
  %t696 = icmp slt i32 %t694, 0
  br i1 %t696, label %L2916, label %L2914, !prof !0
L2914:
  %t697 = icmp sgt i32 %t694, 127
  br i1 %t697, label %L2916, label %L2915, !prof !0
L2916:
  br label %L2694  ; 'VAL
L2915:
  %t698 = trunc i32 %t694 to i8
  store i8 %t698, ptr %a.elt.addr.679  ; assignment
  br label %L2904
L2904:
  %Digit_Index.at.last.699 = icmp eq i32 %t664, %t660
  br i1 %Digit_Index.at.last.699, label %L2905, label %L2917  ; -> loop.exit / loop.inc
L2917:
  %t700 = add nsw i32 %t664, 1
  store i32 %t700, ptr %digit_index_s633
  br label %L2903
L2905:
  br label %L2889
  ; -- END IF
L2889:
  ; [turboada-runtime.ada:1861:7]
  ; ASSIGN Result_Length :=
  %t701 = load i32, ptr %result_length_s616
  %t702 = add i32 0, 1
  %t704 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t701, i32 %t702)
  %t705 = extractvalue {i32, i1} %t704, 0
  %t706 = extractvalue {i32, i1} %t704, 1
  br i1 %t706, label %L2918, label %L2919, !prof !0
L2918:
  br label %L2694  ; arithmetic overflow
L2919:
  store i32 %t705, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1862:7]
  ; ASSIGN indexed/slice :=
  %t709 = load i32, ptr %result_length_s616
  %index.below.first.710 = icmp slt i32 %t709, 1
  %index.above.last.711 = icmp sgt i32 %t709, 256
  %t712 = or i1 %index.below.first.710, %index.above.last.711
  br i1 %t712, label %L2920, label %L2921, !prof !0
L2920:
  br label %L2694  ; index check failed
L2921:
  %t713 = zext i32 %t709 to i64
  %elt.offset.714 = sub nsw i64 %t713, 1  ; index - A'FIRST
  %a.elt.addr.715 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.714  ; &A (I)
  %t716 = add i8 0, 46
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t716, ptr %a.elt.addr.715  ; assignment
  ; [turboada-runtime.ada:1864:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:1865:9]
  ; VAR Decimal_Point_Index : i32
  %t717 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t717, ptr %decimal_point_index_s634
  ; [turboada-runtime.ada:1867:11]
  ; IF statement
  ; -- evaluate condition
  %t718 = load i32, ptr %exp_s599
  %t719 = add i32 0, 0
  %t720 = icmp eq i32 %t718, %t719
  %t721 = zext i1 %t720 to i8
  %t722 = icmp ne i8 %t721, 0
  br i1 %t722, label %L2923, label %L2924  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2923:
  ; [turboada-runtime.ada:1868:13]
  ; ASSIGN Decimal_Point_Index :=
  %t723 = load i32, ptr %decimal_exponent_s605
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t723, ptr %decimal_point_index_s634  ; assignment
  br label %L2922
L2924:
  br label %L2922
  ; -- END IF
L2922:
  ; [turboada-runtime.ada:1871:11]
  ; FOR Fraction_Position IN  ... LOOP
  ; -- storage for loop parameter Fraction_Position
  ; -- compute range bounds
  %t725 = add i32 0, 1
  %t726 = load i32, ptr %fraction_digit_count_s608
  ; -- loop.entry: no iteration at all if the range is null
  %Fraction_Position.range.null = icmp sgt i32 %t725, %t726
  br i1 %Fraction_Position.range.null, label %L2928, label %L2925, !prof !5  ; -> loop.exit / loop.init
L2925:
  store i32 %t725, ptr %fraction_position_s635
  %iteration.mark.728 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2926
L2926:
  %t729 = load i32, ptr %fraction_position_s635
  ; [turboada-runtime.ada:1872:13]
  ; ASSIGN Source_Digit_Index :=
  %t730 = load i32, ptr %decimal_point_index_s634
  %t731 = load i32, ptr %fraction_position_s635
  %t733 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t730, i32 %t731)
  %t734 = extractvalue {i32, i1} %t733, 0
  %t735 = extractvalue {i32, i1} %t733, 1
  br i1 %t735, label %L2929, label %L2930, !prof !0
L2929:
  br label %L2694  ; arithmetic overflow
L2930:
  store i32 %t734, ptr %source_digit_index_s614  ; assignment
  ; [turboada-runtime.ada:1874:13]
  ; ASSIGN Result_Length :=
  %t737 = load i32, ptr %result_length_s616
  %t738 = add i32 0, 1
  %t740 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t737, i32 %t738)
  %t741 = extractvalue {i32, i1} %t740, 0
  %t742 = extractvalue {i32, i1} %t740, 1
  br i1 %t742, label %L2931, label %L2932, !prof !0
L2931:
  br label %L2694  ; arithmetic overflow
L2932:
  store i32 %t741, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1876:13]
  ; IF statement
  ; -- evaluate condition
  %t744 = load i32, ptr %source_digit_index_s614
  %t747 = icmp sge i32 %t744, 0
  %t748 = icmp sle i32 %t744, 128
  %t749 = and i1 %t747, %t748
  %t750 = zext i1 %t749 to i8
  %t751 = icmp ne i8 %t750, 0
  br i1 %t751, label %L2934, label %L2935  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2934:
  ; [turboada-runtime.ada:1877:15]
  ; ASSIGN indexed/slice :=
  %t753 = load i32, ptr %result_length_s616
  %index.below.first.754 = icmp slt i32 %t753, 1
  %index.above.last.755 = icmp sgt i32 %t753, 256
  %t756 = or i1 %index.below.first.754, %index.above.last.755
  br i1 %t756, label %L2936, label %L2937, !prof !0
L2936:
  br label %L2694  ; index check failed
L2937:
  %t757 = zext i32 %t753 to i64
  %elt.offset.758 = sub nsw i64 %t757, 1  ; index - A'FIRST
  %a.elt.addr.759 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.758  ; &A (I)
  %t762 = add i8 0, 48
  %t763 = sext i8 %t762 to i32
  ; apply Rounded_Digits (symbol)
  %t765 = load i32, ptr %source_digit_index_s614
  %index.below.first.766 = icmp slt i32 %t765, 0
  %index.above.last.767 = icmp sgt i32 %t765, 128
  %t768 = or i1 %index.below.first.766, %index.above.last.767
  br i1 %t768, label %L2938, label %L2939, !prof !0
L2938:
  br label %L2694  ; index check failed
L2939:
  %t769 = zext i32 %t765 to i64
  %a.elt.addr.770 = getelementptr inbounds i32, ptr %rounded_digits_s606, i64 %t769  ; &A (I)
  %a.elt.771 = load i32, ptr %a.elt.addr.770  ; A (I)
  %t773 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t763, i32 %a.elt.771)
  %t774 = extractvalue {i32, i1} %t773, 0
  %t775 = extractvalue {i32, i1} %t773, 1
  br i1 %t775, label %L2940, label %L2941, !prof !0
L2940:
  br label %L2694  ; arithmetic overflow
L2941:
  %t776 = icmp slt i32 %t774, 0
  br i1 %t776, label %L2944, label %L2942, !prof !0
L2942:
  %t777 = icmp sgt i32 %t774, 127
  br i1 %t777, label %L2944, label %L2943, !prof !0
L2944:
  br label %L2694  ; 'VAL
L2943:
  %t778 = trunc i32 %t774 to i8
  store i8 %t778, ptr %a.elt.addr.759  ; assignment
  br label %L2933
L2935:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1879:15]
  ; ASSIGN indexed/slice :=
  %t780 = load i32, ptr %result_length_s616
  %index.below.first.781 = icmp slt i32 %t780, 1
  %index.above.last.782 = icmp sgt i32 %t780, 256
  %t783 = or i1 %index.below.first.781, %index.above.last.782
  br i1 %t783, label %L2945, label %L2946, !prof !0
L2945:
  br label %L2694  ; index check failed
L2946:
  %t784 = zext i32 %t780 to i64
  %elt.offset.785 = sub nsw i64 %t784, 1  ; index - A'FIRST
  %a.elt.addr.786 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.785  ; &A (I)
  %t787 = add i8 0, 48
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t787, ptr %a.elt.addr.786  ; assignment
  br label %L2933
  ; -- END IF
L2933:
  br label %L2927
L2927:
  %Fraction_Position.at.last = icmp eq i32 %t729, %t726
  br i1 %Fraction_Position.at.last, label %L2928, label %L2947  ; -> loop.exit / loop.inc
L2947:
  %t789 = add nsw i32 %t729, 1
  store i32 %t789, ptr %fraction_position_s635
  br label %L2926
L2928:
  ; [turboada-runtime.ada:1884:7]
  ; IF statement
  ; -- evaluate condition
  %t790 = load i32, ptr %exp_s599
  %t791 = add i32 0, 0
  %t792 = icmp sgt i32 %t790, %t791
  %t793 = zext i1 %t792 to i8
  %t794 = icmp ne i8 %t793, 0
  br i1 %t794, label %L2949, label %L2950  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2949:
  ; [turboada-runtime.ada:1885:9]
  ; ASSIGN Result_Length :=
  %t795 = load i32, ptr %result_length_s616
  %t796 = add i32 0, 1
  %t798 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t795, i32 %t796)
  %t799 = extractvalue {i32, i1} %t798, 0
  %t800 = extractvalue {i32, i1} %t798, 1
  br i1 %t800, label %L2951, label %L2952, !prof !0
L2951:
  br label %L2694  ; arithmetic overflow
L2952:
  store i32 %t799, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1886:9]
  ; ASSIGN indexed/slice :=
  %t803 = load i32, ptr %result_length_s616
  %index.below.first.804 = icmp slt i32 %t803, 1
  %index.above.last.805 = icmp sgt i32 %t803, 256
  %t806 = or i1 %index.below.first.804, %index.above.last.805
  br i1 %t806, label %L2953, label %L2954, !prof !0
L2953:
  br label %L2694  ; index check failed
L2954:
  %t807 = zext i32 %t803 to i64
  %elt.offset.808 = sub nsw i64 %t807, 1  ; index - A'FIRST
  %a.elt.addr.809 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.808  ; &A (I)
  %t810 = add i8 0, 69
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t810, ptr %a.elt.addr.809  ; assignment
  ; [turboada-runtime.ada:1888:9]
  ; IF statement
  ; -- evaluate condition
  %t811 = load i32, ptr %decimal_exponent_s605
  %t812 = add i32 0, 0
  %t813 = icmp slt i32 %t811, %t812
  %t814 = zext i1 %t813 to i8
  %t815 = icmp ne i8 %t814, 0
  br i1 %t815, label %L2956, label %L2957  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2956:
  ; [turboada-runtime.ada:1889:11]
  ; ASSIGN Result_Length :=
  %t816 = load i32, ptr %result_length_s616
  %t817 = add i32 0, 1
  %t819 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t816, i32 %t817)
  %t820 = extractvalue {i32, i1} %t819, 0
  %t821 = extractvalue {i32, i1} %t819, 1
  br i1 %t821, label %L2958, label %L2959, !prof !0
L2958:
  br label %L2694  ; arithmetic overflow
L2959:
  store i32 %t820, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1890:11]
  ; ASSIGN indexed/slice :=
  %t824 = load i32, ptr %result_length_s616
  %index.below.first.825 = icmp slt i32 %t824, 1
  %index.above.last.826 = icmp sgt i32 %t824, 256
  %t827 = or i1 %index.below.first.825, %index.above.last.826
  br i1 %t827, label %L2960, label %L2961, !prof !0
L2960:
  br label %L2694  ; index check failed
L2961:
  %t828 = zext i32 %t824 to i64
  %elt.offset.829 = sub nsw i64 %t828, 1  ; index - A'FIRST
  %a.elt.addr.830 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.829  ; &A (I)
  %t831 = add i8 0, 45
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t831, ptr %a.elt.addr.830  ; assignment
  ; [turboada-runtime.ada:1891:11]
  ; ASSIGN Decimal_Exponent :=
  %t832 = load i32, ptr %decimal_exponent_s605
  %t835 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 0, i32 %t832)
  %t836 = extractvalue {i32, i1} %t835, 0
  %t837 = extractvalue {i32, i1} %t835, 1
  br i1 %t837, label %L2962, label %L2963, !prof !0
L2962:
  br label %L2694  ; arithmetic overflow
L2963:
  store i32 %t836, ptr %decimal_exponent_s605  ; assignment
  br label %L2955
L2957:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1893:11]
  ; ASSIGN Result_Length :=
  %t839 = load i32, ptr %result_length_s616
  %t840 = add i32 0, 1
  %t842 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t839, i32 %t840)
  %t843 = extractvalue {i32, i1} %t842, 0
  %t844 = extractvalue {i32, i1} %t842, 1
  br i1 %t844, label %L2964, label %L2965, !prof !0
L2964:
  br label %L2694  ; arithmetic overflow
L2965:
  store i32 %t843, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1894:11]
  ; ASSIGN indexed/slice :=
  %t847 = load i32, ptr %result_length_s616
  %index.below.first.848 = icmp slt i32 %t847, 1
  %index.above.last.849 = icmp sgt i32 %t847, 256
  %t850 = or i1 %index.below.first.848, %index.above.last.849
  br i1 %t850, label %L2966, label %L2967, !prof !0
L2966:
  br label %L2694  ; index check failed
L2967:
  %t851 = zext i32 %t847 to i64
  %elt.offset.852 = sub nsw i64 %t851, 1  ; index - A'FIRST
  %a.elt.addr.853 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.852  ; &A (I)
  %t854 = add i8 0, 43
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t854, ptr %a.elt.addr.853  ; assignment
  br label %L2955
  ; -- END IF
L2955:
  ; [turboada-runtime.ada:1897:9]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:1898:11]
  ; VAR Exponent_Digits : ptr
  call void @llvm.memset.p0.i64(ptr %exponent_digits_s636, i8 0, i64 64, i1 false)  ; aggregate components 0 .. 15
  ; [turboada-runtime.ada:1900:11]
  ; VAR Exponent_Digit_Count : i32
  %t856 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t856, ptr %exponent_digit_count_s637
  ; [turboada-runtime.ada:1901:11]
  ; VAR Remaining_Exponent : i32
  %t857 = load i32, ptr %decimal_exponent_s605
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t857, ptr %remaining_exponent_s638
  ; [turboada-runtime.ada:1903:13]
  ; IF statement
  ; -- evaluate condition
  %t858 = load i32, ptr %remaining_exponent_s638
  %t859 = add i32 0, 0
  %t860 = icmp eq i32 %t858, %t859
  %t861 = zext i1 %t860 to i8
  %t862 = icmp ne i8 %t861, 0
  br i1 %t862, label %L2969, label %L2970  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2969:
  ; [turboada-runtime.ada:1904:15]
  ; ASSIGN Exponent_Digit_Count :=
  %t863 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t863, ptr %exponent_digit_count_s637  ; assignment
  br label %L2968
L2970:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1906:15]
  ; LOOP (anonymous)
  %iteration.mark.865 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2971
  ; -- loop header (L2971)
L2971:
  ; -- WHILE condition
  %t866 = load i32, ptr %remaining_exponent_s638
  %t867 = add i32 0, 0
  %t868 = icmp sgt i32 %t866, %t867
  %t869 = zext i1 %t868 to i8
  %t870 = icmp ne i8 %t869, 0
  br i1 %t870, label %L2972, label %L2973  ; WHILE cond -> body/exit
  ; -- loop body (L2972)
L2972:
  ; [turboada-runtime.ada:1907:17]
  ; ASSIGN indexed/slice :=
  %t872 = load i32, ptr %exponent_digit_count_s637
  %index.below.first.873 = icmp slt i32 %t872, 0
  %index.above.last.874 = icmp sgt i32 %t872, 15
  %t875 = or i1 %index.below.first.873, %index.above.last.874
  br i1 %t875, label %L2974, label %L2975, !prof !0
L2974:
  br label %L2694  ; index check failed
L2975:
  %t876 = zext i32 %t872 to i64
  %a.elt.addr.877 = getelementptr inbounds i32, ptr %exponent_digits_s636, i64 %t876  ; &A (I)
  %t878 = load i32, ptr %remaining_exponent_s638
  %t879 = add i32 0, 10
  %t881 = ashr i32 %t878, 31  ; all ones when the dividend is negative
  %t882 = xor i32 %t878, %t881  ; reflect a negative dividend
  %t883 = udiv i32 %t882, 10
  %t884 = xor i32 %t883, %t881  ; floor quotient
  %t885 = mul i32 %t884, 10
  %t880 = sub i32 %t878, %t885
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t880, ptr %a.elt.addr.877  ; assignment
  ; [turboada-runtime.ada:1909:17]
  ; ASSIGN Exponent_Digit_Count :=
  %t886 = load i32, ptr %exponent_digit_count_s637
  %t887 = add i32 0, 1
  %t889 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t886, i32 %t887)
  %t890 = extractvalue {i32, i1} %t889, 0
  %t891 = extractvalue {i32, i1} %t889, 1
  br i1 %t891, label %L2976, label %L2977, !prof !0
L2976:
  br label %L2694  ; arithmetic overflow
L2977:
  store i32 %t890, ptr %exponent_digit_count_s637  ; assignment
  ; [turboada-runtime.ada:1911:17]
  ; ASSIGN Remaining_Exponent :=
  %t893 = load i32, ptr %remaining_exponent_s638
  %t894 = add i32 0, 10
  %t895 = sdiv i32 %t893, %t894
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t895, ptr %remaining_exponent_s638  ; assignment
  ; -- back to loop header
  br label %L2971
  ; -- END LOOP (L2973)
L2973:
  br label %L2968
  ; -- END IF
L2968:
  ; [turboada-runtime.ada:1915:13]
  ; FOR Padding_Position IN  ... LOOP
  ; -- storage for loop parameter Padding_Position
  ; -- compute range bounds
  %t897 = load i32, ptr %exponent_digit_count_s637
  %t898 = add i32 0, 1
  %t900 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t897, i32 %t898)
  %t901 = extractvalue {i32, i1} %t900, 0
  %t902 = extractvalue {i32, i1} %t900, 1
  br i1 %t902, label %L2978, label %L2979, !prof !0
L2978:
  br label %L2694  ; arithmetic overflow
L2979:
  %t903 = load i32, ptr %exp_s599
  ; -- loop.entry: no iteration at all if the range is null
  %Padding_Position.range.null.904 = icmp sgt i32 %t901, %t903
  br i1 %Padding_Position.range.null.904, label %L2983, label %L2980, !prof !5  ; -> loop.exit / loop.init
L2980:
  store i32 %t901, ptr %padding_position_s639
  %iteration.mark.905 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2981
L2981:
  %t906 = load i32, ptr %padding_position_s639
  ; [turboada-runtime.ada:1916:15]
  ; ASSIGN Result_Length :=
  %t907 = load i32, ptr %result_length_s616
  %t908 = add i32 0, 1
  %t910 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t907, i32 %t908)
  %t911 = extractvalue {i32, i1} %t910, 0
  %t912 = extractvalue {i32, i1} %t910, 1
  br i1 %t912, label %L2984, label %L2985, !prof !0
L2984:
  br label %L2694  ; arithmetic overflow
L2985:
  store i32 %t911, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1917:15]
  ; ASSIGN indexed/slice :=
  %t915 = load i32, ptr %result_length_s616
  %index.below.first.916 = icmp slt i32 %t915, 1
  %index.above.last.917 = icmp sgt i32 %t915, 256
  %t918 = or i1 %index.below.first.916, %index.above.last.917
  br i1 %t918, label %L2986, label %L2987, !prof !0
L2986:
  br label %L2694  ; index check failed
L2987:
  %t919 = zext i32 %t915 to i64
  %elt.offset.920 = sub nsw i64 %t919, 1  ; index - A'FIRST
  %a.elt.addr.921 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.920  ; &A (I)
  %t922 = add i8 0, 48
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t922, ptr %a.elt.addr.921  ; assignment
  br label %L2982
L2982:
  %Padding_Position.at.last.923 = icmp eq i32 %t906, %t903
  br i1 %Padding_Position.at.last.923, label %L2983, label %L2988  ; -> loop.exit / loop.inc
L2988:
  %t924 = add nsw i32 %t906, 1
  store i32 %t924, ptr %padding_position_s639
  br label %L2981
L2983:
  ; [turboada-runtime.ada:1920:13]
  ; FOR Digit_Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Digit_Index
  ; -- compute range bounds
  %t925 = add i32 0, 0
  %t926 = load i32, ptr %exponent_digit_count_s637
  %t927 = add i32 0, 1
  %t929 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t926, i32 %t927)
  %t930 = extractvalue {i32, i1} %t929, 0
  %t931 = extractvalue {i32, i1} %t929, 1
  br i1 %t931, label %L2989, label %L2990, !prof !0
L2989:
  br label %L2694  ; arithmetic overflow
L2990:
  ; -- loop.entry: no iteration at all if the range is null
  %Digit_Index.range.null.932 = icmp sgt i32 %t925, %t930
  br i1 %Digit_Index.range.null.932, label %L2994, label %L2991, !prof !5  ; -> loop.exit / loop.init
L2991:
  store i32 %t930, ptr %digit_index_s640
  %iteration.mark.933 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2992
L2992:
  %t934 = load i32, ptr %digit_index_s640
  ; [turboada-runtime.ada:1921:15]
  ; ASSIGN Result_Length :=
  %t935 = load i32, ptr %result_length_s616
  %t936 = add i32 0, 1
  %t938 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t935, i32 %t936)
  %t939 = extractvalue {i32, i1} %t938, 0
  %t940 = extractvalue {i32, i1} %t938, 1
  br i1 %t940, label %L2995, label %L2996, !prof !0
L2995:
  br label %L2694  ; arithmetic overflow
L2996:
  store i32 %t939, ptr %result_length_s616  ; assignment
  ; [turboada-runtime.ada:1923:15]
  ; ASSIGN indexed/slice :=
  %t943 = load i32, ptr %result_length_s616
  %index.below.first.944 = icmp slt i32 %t943, 1
  %index.above.last.945 = icmp sgt i32 %t943, 256
  %t946 = or i1 %index.below.first.944, %index.above.last.945
  br i1 %t946, label %L2997, label %L2998, !prof !0
L2997:
  br label %L2694  ; index check failed
L2998:
  %t947 = zext i32 %t943 to i64
  %elt.offset.948 = sub nsw i64 %t947, 1  ; index - A'FIRST
  %a.elt.addr.949 = getelementptr inbounds i8, ptr %result_buffer_s615, i64 %elt.offset.948  ; &A (I)
  %t952 = add i8 0, 48
  %t953 = sext i8 %t952 to i32
  ; apply Exponent_Digits (symbol)
  %t955 = load i32, ptr %digit_index_s640
  %index.below.first.956 = icmp slt i32 %t955, 0
  %index.above.last.957 = icmp sgt i32 %t955, 15
  %t958 = or i1 %index.below.first.956, %index.above.last.957
  br i1 %t958, label %L2999, label %L3000, !prof !0
L2999:
  br label %L2694  ; index check failed
L3000:
  %t959 = zext i32 %t955 to i64
  %a.elt.addr.960 = getelementptr inbounds i32, ptr %exponent_digits_s636, i64 %t959  ; &A (I)
  %a.elt.961 = load i32, ptr %a.elt.addr.960  ; A (I)
  %t963 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t953, i32 %a.elt.961)
  %t964 = extractvalue {i32, i1} %t963, 0
  %t965 = extractvalue {i32, i1} %t963, 1
  br i1 %t965, label %L3001, label %L3002, !prof !0
L3001:
  br label %L2694  ; arithmetic overflow
L3002:
  %t966 = icmp slt i32 %t964, 0
  br i1 %t966, label %L3005, label %L3003, !prof !0
L3003:
  %t967 = icmp sgt i32 %t964, 127
  br i1 %t967, label %L3005, label %L3004, !prof !0
L3005:
  br label %L2694  ; 'VAL
L3004:
  %t968 = trunc i32 %t964 to i8
  store i8 %t968, ptr %a.elt.addr.949  ; assignment
  br label %L2993
L2993:
  %Digit_Index.at.last.969 = icmp eq i32 %t934, %t925
  br i1 %Digit_Index.at.last.969, label %L2994, label %L3006  ; -> loop.exit / loop.inc
L3006:
  %t970 = sub nsw i32 %t934, 1
  store i32 %t970, ptr %digit_index_s640
  br label %L2992
L2994:
  br label %L2948
L2950:
  br label %L2948
  ; -- END IF
L2948:
  ; [turboada-runtime.ada:1928:7]
  ; RETURN from Render_Real
  ; apply Result_Buffer (symbol)
  %t972 = add i32 0, 1
  %t973 = load i32, ptr %result_length_s616
  %t976 = icmp slt i32 %t972, 1
  %t977 = icmp sgt i32 %t972, 256
  %t978 = or i1 %t976, %t977
  %t979 = icmp slt i32 %t973, 1
  %t980 = or i1 %t978, %t979
  %t981 = icmp sgt i32 %t973, 256
  %t982 = or i1 %t980, %t981
  %t983 = icmp sle i32 %t972, %t973
  %t984 = and i1 %t982, %t983
  br i1 %t984, label %L3007, label %L3008, !prof !0
L3007:
  br label %L2694  ; slice bound outside array
L3008:
  %t985 = sub i32 %t972, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %result_buffer_s615, i32 %t985  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t972, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t973, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.994 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.994
  %a1.last.addr.996 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.996
  %t998 = sext i32 %a1.first to i64
  %t999 = sext i32 %a1.last to i64
  %t1000 = sub i64 %t999, %t998
  %t1001 = add i64 %t1000, 1
  %t1002 = icmp sgt i64 %t998, %t999
  %t1003 = select i1 %t1002, i64 0, i64 %t1001
  %t1004 = mul i64 %t1003, 1
  %a.block.bytes = add i64 %t1004, 8  ; bounds and elements together
  %a.bounds.1006 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.1007 = getelementptr i8, ptr %a.bounds.1006, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.1006, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1007, ptr %a.data, i64 %t1004, i1 false)
  %fat.data.1008 = insertvalue {ptr, ptr} undef, ptr %a.data.1007, 0
  %fat.1009 = insertvalue {ptr, ptr} %fat.data.1008, ptr %a.bounds.1006, 1
  ret {ptr, ptr} %fat.1009
}


; ============================================================
; PROCEDURE Format_Real
  ; [turboada-runtime.ada:1930:3]
; ============================================================
define linkonce_odr void @text_io__format_real_s3605274110(ptr nonnull readonly nocapture dereferenceable(4) %p0, double %p1, i32 %p2, i32 %p3, i32 %p4) {
entry:
  %plain_value_s643 = alloca double
  %fore_s644 = alloca i32
  %aft_s645 = alloca i32
  %exp_s646 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %img_s647 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L3010, label %L3009, !prof !1  ; stack extent probe
L3009:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3010
L3010:
  %file_s642 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %plain_value_s643
  store i32 %p2, ptr %fore_s644
  store i32 %p3, ptr %aft_s645
  store i32 %p4, ptr %exp_s646
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [turboada-runtime.ada:1931:5]
  ; CONST Img : {ptr, ptr}
  ; apply Render_Real (function)
  %t7 = load double, ptr %plain_value_s643
  %t8 = load i32, ptr %fore_s644
  %t9 = load i32, ptr %aft_s645
  %t10 = load i32, ptr %exp_s646
  %t11 = call {ptr, ptr} @text_io__render_real_s3424336924(double %t7, i32 %t8, i32 %t9, i32 %t10)
  store {ptr, ptr} %t11, ptr %img_s647  ; the object IS the result
  ; [turboada-runtime.ada:1933:7]
  ; CALL Check_On_One_Line
  ; apply Check_On_One_Line (procedure)
  %t14 = load {ptr, ptr}, ptr %img_s647
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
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
  %t28 = sext i32 -2147483648 to i64
  %t29 = sext i32 2147483647 to i64
  %t30 = icmp sge i64 %t25, %t28
  %t31 = icmp sle i64 %t25, %t29
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L3012, label %L3011, !prof !1
L3011:
  br label %L3013
L3013:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; bound check
  unreachable
L3012:
  %t34 = trunc i64 %t25 to i32
  call void @text_io__check_on_one_line_s3194187344(ptr %file_s642, i32 %t34)
  ; [turboada-runtime.ada:1934:7]
  ; CALL Put_Raw
  ; apply Put_Raw (procedure)
  %t36 = load {ptr, ptr}, ptr %img_s647
  call void @text_io__put_raw_s3628167831(ptr %file_s642, {ptr, ptr} %t36)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Hex_Digit_Value
  ; [turboada-runtime.ada:1936:3]
; ============================================================
define linkonce_odr i32 @text_io__hex_digit_value_s3129635764(i8 %p0) {
entry:
  %c_s649 = alloca i8
  store i8 %p0, ptr %c_s649
  ; [turboada-runtime.ada:1938:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr %c_s649, !range !16
  %t6 = add i8 0, 48
  %t7 = icmp sge i8 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = load i8, ptr %c_s649, !range !16
  %t10 = add i8 0, 57
  %t11 = icmp sle i8 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t8, 0
  %t15 = icmp ne i8 %t12, 0
  %t13 = and i1 %t14, %t15
  %t16 = zext i1 %t13 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L3017, label %L3018  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3017:
  ; [turboada-runtime.ada:1938:37]
  ; RETURN from Hex_Digit_Value
  %t19 = load i8, ptr %c_s649, !range !16
  %t20 = sext i8 %t19 to i32
  %t21 = add i32 0, 48
  %t23 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L3019, label %L3020, !prof !0
L3019:
  br label %L3021
L3021:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L3020:
  ret i32 %t24

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1939:7]
L3018:
  %t27 = load i8, ptr %c_s649, !range !16
  %t28 = add i8 0, 65
  %t29 = icmp sge i8 %t27, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = load i8, ptr %c_s649, !range !16
  %t32 = add i8 0, 70
  %t33 = icmp sle i8 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t36 = icmp ne i8 %t30, 0
  %t37 = icmp ne i8 %t34, 0
  %t35 = and i1 %t36, %t37
  %t38 = zext i1 %t35 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L3022, label %L3023  ; ELSIF cond
L3022:
  ; [turboada-runtime.ada:1939:40]
  ; RETURN from Hex_Digit_Value
  %t41 = load i8, ptr %c_s649, !range !16
  %t42 = sext i8 %t41 to i32
  %t43 = add i32 0, 55
  %t45 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t42, i32 %t43)
  %t46 = extractvalue {i32, i1} %t45, 0
  %t47 = extractvalue {i32, i1} %t45, 1
  br i1 %t47, label %L3024, label %L3025, !prof !0
L3024:
  br label %L3021  ; arithmetic overflow
L3025:
  ret i32 %t46

  ; -- ELSIF #2
  ; [turboada-runtime.ada:1940:7]
L3023:
  %t48 = load i8, ptr %c_s649, !range !16
  %t49 = add i8 0, 97
  %t50 = icmp sge i8 %t48, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = load i8, ptr %c_s649, !range !16
  %t53 = add i8 0, 102
  %t54 = icmp sle i8 %t52, %t53
  %t55 = zext i1 %t54 to i8
  %t57 = icmp ne i8 %t51, 0
  %t58 = icmp ne i8 %t55, 0
  %t56 = and i1 %t57, %t58
  %t59 = zext i1 %t56 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L3026, label %L3027  ; ELSIF cond
L3026:
  ; [turboada-runtime.ada:1940:40]
  ; RETURN from Hex_Digit_Value
  %t62 = load i8, ptr %c_s649, !range !16
  %t63 = sext i8 %t62 to i32
  %t64 = add i32 0, 87
  %t66 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t63, i32 %t64)
  %t67 = extractvalue {i32, i1} %t66, 0
  %t68 = extractvalue {i32, i1} %t66, 1
  br i1 %t68, label %L3028, label %L3029, !prof !0
L3028:
  br label %L3021  ; arithmetic overflow
L3029:
  ret i32 %t67
L3027:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1941:12]
  ; RETURN from Hex_Digit_Value
  %t69 = add i32 0, 1
  %t72 = sub nsw i32 0, %t69  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to INTEGER
  ret i32 %t72
  ; -- END IF
L3016:
  br label %L3030
L3030:
  %t73 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t73)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Parse_Based_Real
  ; [turboada-runtime.ada:1943:3]
; ============================================================
define linkonce_odr double @text_io__parse_based_real_s3766005675({ptr, ptr} %p0) {
entry:
  %s_s651 = alloca {ptr, ptr}
  %i_s652 = alloca i32
  %last_s653 = alloca i32
  %neg_s654 = alloca i8, align 4
  %base_s655 = alloca i32
  %base_f_s656 = alloca double
  %mant_s657 = alloca double
  %scale_s658 = alloca double
  %marker_s659 = alloca i8, align 4
  %d_s660 = alloca i32
  %exp_s661 = alloca i32
  %exp_neg_s662 = alloca i8, align 4
  %after_s663 = alloca i8, align 4
  %p_s664 = alloca double
  %k_s665 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %s_s651
  ; [turboada-runtime.ada:1944:5]
  ; VAR I : i32
  %t6 = load {ptr, ptr}, ptr %s_s651
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %i_s652
  ; [turboada-runtime.ada:1945:5]
  ; VAR Last : i32
  %t11 = load {ptr, ptr}, ptr %s_s651
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s653
  ; [turboada-runtime.ada:1946:5]
  ; VAR Neg : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %neg_s654
  ; [turboada-runtime.ada:1947:5]
  ; VAR Base : i32
  %t16 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t16, ptr %base_s655
  ; [turboada-runtime.ada:1948:5]
  ; VAR Base_F : double
  ; [turboada-runtime.ada:1949:5]
  ; VAR Mant : double
  store double 0x0000000000000000, ptr %mant_s657
  ; [turboada-runtime.ada:1950:5]
  ; VAR Scale : double
  ; [turboada-runtime.ada:1951:5]
  ; VAR Marker : i8
  ; [turboada-runtime.ada:1952:5]
  ; VAR D : i32
  ; [turboada-runtime.ada:1953:5]
  ; VAR Exp : i32
  %t18 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t18, ptr %exp_s661
  ; [turboada-runtime.ada:1954:5]
  ; VAR Exp_Neg : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %exp_neg_s662
  ; [turboada-runtime.ada:1955:5]
  ; VAR After : i8
  ; [turboada-runtime.ada:1957:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3033
  ; -- loop header (L3033)
L3033:
  ; -- WHILE condition
  %t21 = load i32, ptr %i_s652
  %t22 = load i32, ptr %last_s653
  %t23 = icmp sle i32 %t21, %t22
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_check3038
Landthen_check3038:
  br i1 %t25, label %Landthen_right3036, label %Landthen_done3037
Landthen_right3036:
  ; apply S (symbol)
  %t26 = load {ptr, ptr}, ptr %s_s651
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = load i32, ptr %i_s652
  %a.last = sext i32 %t33 to i64
  %t35 = sext i32 %a1.first.30 to i64
  %t36 = sext i32 %a1.last.32 to i64
  %index.offset = sub i64 %a.last, %t35  ; index - first
  %t38 = sub i64 %t36, %t35
  %t39 = add i64 %t38, 1
  %t40 = icmp slt i64 %t39, 1
  %index.room = select i1 %t40, i64 0, i64 %t39  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L3039, label %L3040, !prof !0
L3039:
  br label %L3041
L3041:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t43)  ; index check failed
  unreachable
L3040:
  %t44 = sext i32 %t33 to i64
  %t45 = sext i32 %a1.first.30 to i64
  %elt.offset = sub nsw i64 %t44, %t45  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t49 = add i8 0, 32
  %t50 = icmp eq i8 %a.elt, %t49
  %t51 = zext i1 %t50 to i8
  ; apply S (symbol)
  %t52 = load {ptr, ptr}, ptr %s_s651
  %a.data.53 = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = load i32, ptr %i_s652
  %a.last.60 = sext i32 %t59 to i64
  %t61 = sext i32 %a1.first.56 to i64
  %t62 = sext i32 %a1.last.58 to i64
  %index.offset.63 = sub i64 %a.last.60, %t61  ; index - first
  %t64 = sub i64 %t62, %t61
  %t65 = add i64 %t64, 1
  %t66 = icmp slt i64 %t65, 1
  %index.room.67 = select i1 %t66, i64 0, i64 %t65  ; the elements
  %index.outside.68 = icmp uge i64 %index.offset.63, %index.room.67
  br i1 %index.outside.68, label %L3042, label %L3043, !prof !0
L3042:
  br label %L3041  ; index check failed
L3043:
  %t69 = sext i32 %t59 to i64
  %t70 = sext i32 %a1.first.56 to i64
  %elt.offset.71 = sub nsw i64 %t69, %t70  ; index - A'FIRST
  %a.elt.addr.72 = getelementptr inbounds i8, ptr %a.data.53, i64 %elt.offset.71  ; &A (I)
  %a.elt.73 = load i8, ptr %a.elt.addr.72  ; A (I)
  %t75 = add i32 0, 9
  %t76 = icmp slt i32 %t75, 0
  br i1 %t76, label %L3046, label %L3044, !prof !0
L3044:
  %t77 = icmp sgt i32 %t75, 127
  br i1 %t77, label %L3046, label %L3045, !prof !0
L3046:
  br label %L3041  ; 'VAL
L3045:
  %t78 = trunc i32 %t75 to i8
  %t79 = icmp eq i8 %a.elt.73, %t78
  %t80 = zext i1 %t79 to i8
  %t82 = icmp ne i8 %t51, 0
  %t83 = icmp ne i8 %t80, 0
  %t81 = or i1 %t82, %t83
  %t84 = zext i1 %t81 to i8
  %t85 = icmp ne i8 %t84, 0
  br label %Landthen_merge3047
Landthen_merge3047:
  br label %Landthen_done3037
Landthen_done3037:
  %t86 = phi i1 [ false, %Landthen_check3038 ], [ %t85, %Landthen_merge3047 ]
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L3034, label %L3035  ; WHILE cond -> body/exit
  ; -- loop body (L3034)
L3034:
  ; [turboada-runtime.ada:1957:80]
  ; ASSIGN I :=
  %t89 = load i32, ptr %i_s652
  %t90 = add i32 0, 1
  %t92 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t89, i32 %t90)
  %t93 = extractvalue {i32, i1} %t92, 0
  %t94 = extractvalue {i32, i1} %t92, 1
  br i1 %t94, label %L3048, label %L3049, !prof !0
L3048:
  br label %L3041  ; arithmetic overflow
L3049:
  store i32 %t93, ptr %i_s652  ; assignment
  ; -- back to loop header
  br label %L3033
  ; -- END LOOP (L3035)
L3035:
  ; [turboada-runtime.ada:1958:7]
  ; LOOP (anonymous)
  %iteration.mark.96 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3050
  ; -- loop header (L3050)
L3050:
  ; -- WHILE condition
  %t97 = load i32, ptr %last_s653
  %t98 = load i32, ptr %i_s652
  %t99 = icmp sge i32 %t97, %t98
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_check3055
Landthen_check3055:
  br i1 %t101, label %Landthen_right3053, label %Landthen_done3054
Landthen_right3053:
  ; apply S (symbol)
  %t102 = load {ptr, ptr}, ptr %s_s651
  %a.data.103 = extractvalue {ptr, ptr} %t102, 0
  %a.bounds.104 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = load i32, ptr %last_s653
  %a.last.110 = sext i32 %t109 to i64
  %t111 = sext i32 %a1.first.106 to i64
  %t112 = sext i32 %a1.last.108 to i64
  %index.offset.113 = sub i64 %a.last.110, %t111  ; index - first
  %t114 = sub i64 %t112, %t111
  %t115 = add i64 %t114, 1
  %t116 = icmp slt i64 %t115, 1
  %index.room.117 = select i1 %t116, i64 0, i64 %t115  ; the elements
  %index.outside.118 = icmp uge i64 %index.offset.113, %index.room.117
  br i1 %index.outside.118, label %L3056, label %L3057, !prof !0
L3056:
  br label %L3041  ; index check failed
L3057:
  %t119 = sext i32 %t109 to i64
  %t120 = sext i32 %a1.first.106 to i64
  %elt.offset.121 = sub nsw i64 %t119, %t120  ; index - A'FIRST
  %a.elt.addr.122 = getelementptr inbounds i8, ptr %a.data.103, i64 %elt.offset.121  ; &A (I)
  %a.elt.123 = load i8, ptr %a.elt.addr.122  ; A (I)
  %t124 = add i8 0, 32
  %t125 = icmp eq i8 %a.elt.123, %t124
  %t126 = zext i1 %t125 to i8
  ; apply S (symbol)
  %t127 = load {ptr, ptr}, ptr %s_s651
  %a.data.128 = extractvalue {ptr, ptr} %t127, 0
  %a.bounds.129 = extractvalue {ptr, ptr} %t127, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %t134 = load i32, ptr %last_s653
  %a.last.135 = sext i32 %t134 to i64
  %t136 = sext i32 %a1.first.131 to i64
  %t137 = sext i32 %a1.last.133 to i64
  %index.offset.138 = sub i64 %a.last.135, %t136  ; index - first
  %t139 = sub i64 %t137, %t136
  %t140 = add i64 %t139, 1
  %t141 = icmp slt i64 %t140, 1
  %index.room.142 = select i1 %t141, i64 0, i64 %t140  ; the elements
  %index.outside.143 = icmp uge i64 %index.offset.138, %index.room.142
  br i1 %index.outside.143, label %L3058, label %L3059, !prof !0
L3058:
  br label %L3041  ; index check failed
L3059:
  %t144 = sext i32 %t134 to i64
  %t145 = sext i32 %a1.first.131 to i64
  %elt.offset.146 = sub nsw i64 %t144, %t145  ; index - A'FIRST
  %a.elt.addr.147 = getelementptr inbounds i8, ptr %a.data.128, i64 %elt.offset.146  ; &A (I)
  %a.elt.148 = load i8, ptr %a.elt.addr.147  ; A (I)
  %t150 = add i32 0, 9
  %t151 = icmp slt i32 %t150, 0
  br i1 %t151, label %L3062, label %L3060, !prof !0
L3060:
  %t152 = icmp sgt i32 %t150, 127
  br i1 %t152, label %L3062, label %L3061, !prof !0
L3062:
  br label %L3041  ; 'VAL
L3061:
  %t153 = trunc i32 %t150 to i8
  %t154 = icmp eq i8 %a.elt.148, %t153
  %t155 = zext i1 %t154 to i8
  %t157 = icmp ne i8 %t126, 0
  %t158 = icmp ne i8 %t155, 0
  %t156 = or i1 %t157, %t158
  %t159 = zext i1 %t156 to i8
  %t160 = icmp ne i8 %t159, 0
  br label %Landthen_merge3063
Landthen_merge3063:
  br label %Landthen_done3054
Landthen_done3054:
  %t161 = phi i1 [ false, %Landthen_check3055 ], [ %t160, %Landthen_merge3063 ]
  %t162 = zext i1 %t161 to i8
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L3051, label %L3052  ; WHILE cond -> body/exit
  ; -- loop body (L3051)
L3051:
  ; [turboada-runtime.ada:1958:86]
  ; ASSIGN Last :=
  %t164 = load i32, ptr %last_s653
  %t165 = add i32 0, 1
  %t167 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t164, i32 %t165)
  %t168 = extractvalue {i32, i1} %t167, 0
  %t169 = extractvalue {i32, i1} %t167, 1
  br i1 %t169, label %L3064, label %L3065, !prof !0
L3064:
  br label %L3041  ; arithmetic overflow
L3065:
  store i32 %t168, ptr %last_s653  ; assignment
  ; -- back to loop header
  br label %L3050
  ; -- END LOOP (L3052)
L3052:
  ; [turboada-runtime.ada:1959:7]
  ; IF statement
  ; -- evaluate condition
  %t171 = load i32, ptr %i_s652
  %t172 = load i32, ptr %last_s653
  %t173 = icmp sgt i32 %t171, %t172
  %t174 = zext i1 %t173 to i8
  %t175 = icmp ne i8 %t174, 0
  br i1 %t175, label %L3067, label %L3068  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3067:
  ; [turboada-runtime.ada:1959:24]
  ; RAISE constraint_error
  %t176 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t176)  ; raise statement
  unreachable
L3068:
  br label %L3066
  ; -- END IF
L3066:
  ; [turboada-runtime.ada:1960:7]
  ; IF statement
  ; -- evaluate condition
  ; apply S (symbol)
  %t177 = load {ptr, ptr}, ptr %s_s651
  %a.data.178 = extractvalue {ptr, ptr} %t177, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %t177, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %t184 = load i32, ptr %i_s652
  %a.last.185 = sext i32 %t184 to i64
  %t186 = sext i32 %a1.first.181 to i64
  %t187 = sext i32 %a1.last.183 to i64
  %index.offset.188 = sub i64 %a.last.185, %t186  ; index - first
  %t189 = sub i64 %t187, %t186
  %t190 = add i64 %t189, 1
  %t191 = icmp slt i64 %t190, 1
  %index.room.192 = select i1 %t191, i64 0, i64 %t190  ; the elements
  %index.outside.193 = icmp uge i64 %index.offset.188, %index.room.192
  br i1 %index.outside.193, label %L3070, label %L3071, !prof !0
L3070:
  br label %L3041  ; index check failed
L3071:
  %t194 = sext i32 %t184 to i64
  %t195 = sext i32 %a1.first.181 to i64
  %elt.offset.196 = sub nsw i64 %t194, %t195  ; index - A'FIRST
  %a.elt.addr.197 = getelementptr inbounds i8, ptr %a.data.178, i64 %elt.offset.196  ; &A (I)
  %a.elt.198 = load i8, ptr %a.elt.addr.197  ; A (I)
  %t199 = add i8 0, 43
  %t200 = icmp eq i8 %a.elt.198, %t199
  %t201 = zext i1 %t200 to i8
  %t202 = icmp ne i8 %t201, 0
  br i1 %t202, label %L3072, label %L3073  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3072:
  ; [turboada-runtime.ada:1960:27]
  ; ASSIGN I :=
  %t203 = load i32, ptr %i_s652
  %t204 = add i32 0, 1
  %t206 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t203, i32 %t204)
  %t207 = extractvalue {i32, i1} %t206, 0
  %t208 = extractvalue {i32, i1} %t206, 1
  br i1 %t208, label %L3074, label %L3075, !prof !0
L3074:
  br label %L3041  ; arithmetic overflow
L3075:
  store i32 %t207, ptr %i_s652  ; assignment
  br label %L3069

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1960:39]
L3073:
  ; apply S (symbol)
  %t210 = load {ptr, ptr}, ptr %s_s651
  %a.data.211 = extractvalue {ptr, ptr} %t210, 0
  %a.bounds.212 = extractvalue {ptr, ptr} %t210, 1
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.212, i32 0
  %a1.first.214 = load i32, ptr %a1.first.addr.213
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.212, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  %t217 = load i32, ptr %i_s652
  %a.last.218 = sext i32 %t217 to i64
  %t219 = sext i32 %a1.first.214 to i64
  %t220 = sext i32 %a1.last.216 to i64
  %index.offset.221 = sub i64 %a.last.218, %t219  ; index - first
  %t222 = sub i64 %t220, %t219
  %t223 = add i64 %t222, 1
  %t224 = icmp slt i64 %t223, 1
  %index.room.225 = select i1 %t224, i64 0, i64 %t223  ; the elements
  %index.outside.226 = icmp uge i64 %index.offset.221, %index.room.225
  br i1 %index.outside.226, label %L3076, label %L3077, !prof !0
L3076:
  br label %L3041  ; index check failed
L3077:
  %t227 = sext i32 %t217 to i64
  %t228 = sext i32 %a1.first.214 to i64
  %elt.offset.229 = sub nsw i64 %t227, %t228  ; index - A'FIRST
  %a.elt.addr.230 = getelementptr inbounds i8, ptr %a.data.211, i64 %elt.offset.229  ; &A (I)
  %a.elt.231 = load i8, ptr %a.elt.addr.230  ; A (I)
  %t232 = add i8 0, 45
  %t233 = icmp eq i8 %a.elt.231, %t232
  %t234 = zext i1 %t233 to i8
  %t235 = icmp ne i8 %t234, 0
  br i1 %t235, label %L3078, label %L3079  ; ELSIF cond
L3078:
  ; [turboada-runtime.ada:1960:62]
  ; ASSIGN Neg :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %neg_s654  ; assignment
  ; [turboada-runtime.ada:1960:75]
  ; ASSIGN I :=
  %t238 = load i32, ptr %i_s652
  %t239 = add i32 0, 1
  %t241 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t238, i32 %t239)
  %t242 = extractvalue {i32, i1} %t241, 0
  %t243 = extractvalue {i32, i1} %t241, 1
  br i1 %t243, label %L3080, label %L3081, !prof !0
L3080:
  br label %L3041  ; arithmetic overflow
L3081:
  store i32 %t242, ptr %i_s652  ; assignment
  br label %L3069
L3079:
  br label %L3069
  ; -- END IF
L3069:
  ; [turboada-runtime.ada:1961:7]
  ; IF statement
  ; -- evaluate condition
  %t245 = load i32, ptr %i_s652
  %t246 = load i32, ptr %last_s653
  %t247 = icmp sgt i32 %t245, %t246
  %t248 = zext i1 %t247 to i8
  %t249 = icmp ne i8 %t248, 0
  br label %Lorelse_check3085
Lorelse_check3085:
  br i1 %t249, label %Lorelse_done3084, label %Lorelse_right3083
Lorelse_right3083:
  ; apply S (symbol)
  %t250 = load {ptr, ptr}, ptr %s_s651
  %a.data.251 = extractvalue {ptr, ptr} %t250, 0
  %a.bounds.252 = extractvalue {ptr, ptr} %t250, 1
  %a1.first.addr.253 = getelementptr inbounds i32, ptr %a.bounds.252, i32 0
  %a1.first.254 = load i32, ptr %a1.first.addr.253
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.252, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %t257 = load i32, ptr %i_s652
  %a.last.258 = sext i32 %t257 to i64
  %t259 = sext i32 %a1.first.254 to i64
  %t260 = sext i32 %a1.last.256 to i64
  %index.offset.261 = sub i64 %a.last.258, %t259  ; index - first
  %t262 = sub i64 %t260, %t259
  %t263 = add i64 %t262, 1
  %t264 = icmp slt i64 %t263, 1
  %index.room.265 = select i1 %t264, i64 0, i64 %t263  ; the elements
  %index.outside.266 = icmp uge i64 %index.offset.261, %index.room.265
  br i1 %index.outside.266, label %L3086, label %L3087, !prof !0
L3086:
  br label %L3041  ; index check failed
L3087:
  %t267 = sext i32 %t257 to i64
  %t268 = sext i32 %a1.first.254 to i64
  %elt.offset.269 = sub nsw i64 %t267, %t268  ; index - A'FIRST
  %a.elt.addr.270 = getelementptr inbounds i8, ptr %a.data.251, i64 %elt.offset.269  ; &A (I)
  %a.elt.271 = load i8, ptr %a.elt.addr.270  ; A (I)
  %t272 = add i8 0, 48
  %t273 = icmp sge i8 %a.elt.271, %t272
  %t274 = zext i1 %t273 to i8
  ; apply S (symbol)
  %t275 = load {ptr, ptr}, ptr %s_s651
  %a.data.276 = extractvalue {ptr, ptr} %t275, 0
  %a.bounds.277 = extractvalue {ptr, ptr} %t275, 1
  %a1.first.addr.278 = getelementptr inbounds i32, ptr %a.bounds.277, i32 0
  %a1.first.279 = load i32, ptr %a1.first.addr.278
  %a1.last.addr.280 = getelementptr inbounds i32, ptr %a.bounds.277, i32 1
  %a1.last.281 = load i32, ptr %a1.last.addr.280
  %t282 = load i32, ptr %i_s652
  %a.last.283 = sext i32 %t282 to i64
  %t284 = sext i32 %a1.first.279 to i64
  %t285 = sext i32 %a1.last.281 to i64
  %index.offset.286 = sub i64 %a.last.283, %t284  ; index - first
  %t287 = sub i64 %t285, %t284
  %t288 = add i64 %t287, 1
  %t289 = icmp slt i64 %t288, 1
  %index.room.290 = select i1 %t289, i64 0, i64 %t288  ; the elements
  %index.outside.291 = icmp uge i64 %index.offset.286, %index.room.290
  br i1 %index.outside.291, label %L3088, label %L3089, !prof !0
L3088:
  br label %L3041  ; index check failed
L3089:
  %t292 = sext i32 %t282 to i64
  %t293 = sext i32 %a1.first.279 to i64
  %elt.offset.294 = sub nsw i64 %t292, %t293  ; index - A'FIRST
  %a.elt.addr.295 = getelementptr inbounds i8, ptr %a.data.276, i64 %elt.offset.294  ; &A (I)
  %a.elt.296 = load i8, ptr %a.elt.addr.295  ; A (I)
  %t297 = add i8 0, 57
  %t298 = icmp sle i8 %a.elt.296, %t297
  %t299 = zext i1 %t298 to i8
  %t301 = icmp ne i8 %t274, 0
  %t302 = icmp ne i8 %t299, 0
  %t300 = and i1 %t301, %t302
  %t303 = zext i1 %t300 to i8
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br label %Lorelse_merge3090
Lorelse_merge3090:
  br label %Lorelse_done3084
Lorelse_done3084:
  %t308 = phi i1 [ true, %Lorelse_check3085 ], [ %t307, %Lorelse_merge3090 ]
  %t309 = zext i1 %t308 to i8
  %t310 = icmp ne i8 %t309, 0
  br i1 %t310, label %L3091, label %L3092  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3091:
  ; [turboada-runtime.ada:1961:68]
  ; RAISE constraint_error
  %t311 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t311)  ; raise statement
  unreachable
L3092:
  br label %L3082
  ; -- END IF
L3082:
  ; [turboada-runtime.ada:1962:7]
  ; LOOP (anonymous)
  %iteration.mark.312 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3093
  ; -- loop header (L3093)
L3093:
  ; -- WHILE condition
  %t313 = load i32, ptr %i_s652
  %t314 = load i32, ptr %last_s653
  %t315 = icmp sle i32 %t313, %t314
  %t316 = zext i1 %t315 to i8
  %t317 = icmp ne i8 %t316, 0
  br label %Landthen_check3098
Landthen_check3098:
  br i1 %t317, label %Landthen_right3096, label %Landthen_done3097
Landthen_right3096:
  ; apply S (symbol)
  %t318 = load {ptr, ptr}, ptr %s_s651
  %a.data.319 = extractvalue {ptr, ptr} %t318, 0
  %a.bounds.320 = extractvalue {ptr, ptr} %t318, 1
  %a1.first.addr.321 = getelementptr inbounds i32, ptr %a.bounds.320, i32 0
  %a1.first.322 = load i32, ptr %a1.first.addr.321
  %a1.last.addr.323 = getelementptr inbounds i32, ptr %a.bounds.320, i32 1
  %a1.last.324 = load i32, ptr %a1.last.addr.323
  %t325 = load i32, ptr %i_s652
  %a.last.326 = sext i32 %t325 to i64
  %t327 = sext i32 %a1.first.322 to i64
  %t328 = sext i32 %a1.last.324 to i64
  %index.offset.329 = sub i64 %a.last.326, %t327  ; index - first
  %t330 = sub i64 %t328, %t327
  %t331 = add i64 %t330, 1
  %t332 = icmp slt i64 %t331, 1
  %index.room.333 = select i1 %t332, i64 0, i64 %t331  ; the elements
  %index.outside.334 = icmp uge i64 %index.offset.329, %index.room.333
  br i1 %index.outside.334, label %L3099, label %L3100, !prof !0
L3099:
  br label %L3041  ; index check failed
L3100:
  %t335 = sext i32 %t325 to i64
  %t336 = sext i32 %a1.first.322 to i64
  %elt.offset.337 = sub nsw i64 %t335, %t336  ; index - A'FIRST
  %a.elt.addr.338 = getelementptr inbounds i8, ptr %a.data.319, i64 %elt.offset.337  ; &A (I)
  %a.elt.339 = load i8, ptr %a.elt.addr.338  ; A (I)
  %t340 = add i8 0, 48
  %t341 = icmp sge i8 %a.elt.339, %t340
  %t342 = zext i1 %t341 to i8
  ; apply S (symbol)
  %t343 = load {ptr, ptr}, ptr %s_s651
  %a.data.344 = extractvalue {ptr, ptr} %t343, 0
  %a.bounds.345 = extractvalue {ptr, ptr} %t343, 1
  %a1.first.addr.346 = getelementptr inbounds i32, ptr %a.bounds.345, i32 0
  %a1.first.347 = load i32, ptr %a1.first.addr.346
  %a1.last.addr.348 = getelementptr inbounds i32, ptr %a.bounds.345, i32 1
  %a1.last.349 = load i32, ptr %a1.last.addr.348
  %t350 = load i32, ptr %i_s652
  %a.last.351 = sext i32 %t350 to i64
  %t352 = sext i32 %a1.first.347 to i64
  %t353 = sext i32 %a1.last.349 to i64
  %index.offset.354 = sub i64 %a.last.351, %t352  ; index - first
  %t355 = sub i64 %t353, %t352
  %t356 = add i64 %t355, 1
  %t357 = icmp slt i64 %t356, 1
  %index.room.358 = select i1 %t357, i64 0, i64 %t356  ; the elements
  %index.outside.359 = icmp uge i64 %index.offset.354, %index.room.358
  br i1 %index.outside.359, label %L3101, label %L3102, !prof !0
L3101:
  br label %L3041  ; index check failed
L3102:
  %t360 = sext i32 %t350 to i64
  %t361 = sext i32 %a1.first.347 to i64
  %elt.offset.362 = sub nsw i64 %t360, %t361  ; index - A'FIRST
  %a.elt.addr.363 = getelementptr inbounds i8, ptr %a.data.344, i64 %elt.offset.362  ; &A (I)
  %a.elt.364 = load i8, ptr %a.elt.addr.363  ; A (I)
  %t365 = add i8 0, 57
  %t366 = icmp sle i8 %a.elt.364, %t365
  %t367 = zext i1 %t366 to i8
  %t369 = icmp ne i8 %t342, 0
  %t370 = icmp ne i8 %t367, 0
  %t368 = and i1 %t369, %t370
  %t371 = zext i1 %t368 to i8
  %t372 = icmp ne i8 %t371, 0
  br label %Landthen_merge3103
Landthen_merge3103:
  br label %Landthen_done3097
Landthen_done3097:
  %t373 = phi i1 [ false, %Landthen_check3098 ], [ %t372, %Landthen_merge3103 ]
  %t374 = zext i1 %t373 to i8
  %t375 = icmp ne i8 %t374, 0
  br i1 %t375, label %L3094, label %L3095  ; WHILE cond -> body/exit
  ; -- loop body (L3094)
L3094:
  ; [turboada-runtime.ada:1963:9]
  ; ASSIGN Base :=
  %t376 = load i32, ptr %base_s655
  %t377 = add i32 0, 10
  %t379 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t376, i32 %t377)
  %t380 = extractvalue {i32, i1} %t379, 0
  %t381 = extractvalue {i32, i1} %t379, 1
  br i1 %t381, label %L3104, label %L3105, !prof !0
L3104:
  br label %L3041  ; arithmetic overflow
L3105:
  ; apply S (symbol)
  %t383 = load {ptr, ptr}, ptr %s_s651
  %a.data.384 = extractvalue {ptr, ptr} %t383, 0
  %a.bounds.385 = extractvalue {ptr, ptr} %t383, 1
  %a1.first.addr.386 = getelementptr inbounds i32, ptr %a.bounds.385, i32 0
  %a1.first.387 = load i32, ptr %a1.first.addr.386
  %a1.last.addr.388 = getelementptr inbounds i32, ptr %a.bounds.385, i32 1
  %a1.last.389 = load i32, ptr %a1.last.addr.388
  %t390 = load i32, ptr %i_s652
  %a.last.391 = sext i32 %t390 to i64
  %t392 = sext i32 %a1.first.387 to i64
  %t393 = sext i32 %a1.last.389 to i64
  %index.offset.394 = sub i64 %a.last.391, %t392  ; index - first
  %t395 = sub i64 %t393, %t392
  %t396 = add i64 %t395, 1
  %t397 = icmp slt i64 %t396, 1
  %index.room.398 = select i1 %t397, i64 0, i64 %t396  ; the elements
  %index.outside.399 = icmp uge i64 %index.offset.394, %index.room.398
  br i1 %index.outside.399, label %L3106, label %L3107, !prof !0
L3106:
  br label %L3041  ; index check failed
L3107:
  %t400 = sext i32 %t390 to i64
  %t401 = sext i32 %a1.first.387 to i64
  %elt.offset.402 = sub nsw i64 %t400, %t401  ; index - A'FIRST
  %a.elt.addr.403 = getelementptr inbounds i8, ptr %a.data.384, i64 %elt.offset.402  ; &A (I)
  %a.elt.404 = load i8, ptr %a.elt.addr.403  ; A (I)
  %t405 = sext i8 %a.elt.404 to i32
  %t406 = add i32 0, 48
  %t408 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t405, i32 %t406)
  %t409 = extractvalue {i32, i1} %t408, 0
  %t410 = extractvalue {i32, i1} %t408, 1
  br i1 %t410, label %L3108, label %L3109, !prof !0
L3108:
  br label %L3041  ; arithmetic overflow
L3109:
  %t412 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t380, i32 %t409)
  %t413 = extractvalue {i32, i1} %t412, 0
  %t414 = extractvalue {i32, i1} %t412, 1
  br i1 %t414, label %L3110, label %L3111, !prof !0
L3110:
  br label %L3041  ; arithmetic overflow
L3111:
  store i32 %t413, ptr %base_s655  ; assignment
  ; [turboada-runtime.ada:1963:59]
  ; ASSIGN I :=
  %t416 = load i32, ptr %i_s652
  %t417 = add i32 0, 1
  %t419 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t416, i32 %t417)
  %t420 = extractvalue {i32, i1} %t419, 0
  %t421 = extractvalue {i32, i1} %t419, 1
  br i1 %t421, label %L3112, label %L3113, !prof !0
L3112:
  br label %L3041  ; arithmetic overflow
L3113:
  store i32 %t420, ptr %i_s652  ; assignment
  ; -- back to loop header
  br label %L3093
  ; -- END LOOP (L3095)
L3095:
  ; [turboada-runtime.ada:1965:7]
  ; IF statement
  ; -- evaluate condition
  %t423 = load i32, ptr %base_s655
  %t424 = add i32 0, 2
  %t425 = icmp slt i32 %t423, %t424
  %t426 = zext i1 %t425 to i8
  %t427 = load i32, ptr %base_s655
  %t428 = add i32 0, 16
  %t429 = icmp sgt i32 %t427, %t428
  %t430 = zext i1 %t429 to i8
  %t432 = icmp ne i8 %t426, 0
  %t433 = icmp ne i8 %t430, 0
  %t431 = or i1 %t432, %t433
  %t434 = zext i1 %t431 to i8
  %t435 = icmp ne i8 %t434, 0
  br i1 %t435, label %L3115, label %L3116  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3115:
  ; [turboada-runtime.ada:1965:37]
  ; RAISE constraint_error
  %t436 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t436)  ; raise statement
  unreachable
L3116:
  br label %L3114
  ; -- END IF
L3114:
  ; [turboada-runtime.ada:1966:7]
  ; ASSIGN Base_F :=
  ; apply Long_Real (type conversion)
  %t437 = load i32, ptr %base_s655
  %t438 = sitofp i32 %t437 to double
  store double %t438, ptr %base_f_s656  ; assignment
  ; [turboada-runtime.ada:1967:7]
  ; IF statement
  ; -- evaluate condition
  %t440 = load i32, ptr %i_s652
  %t441 = load i32, ptr %last_s653
  %t442 = icmp sgt i32 %t440, %t441
  %t443 = zext i1 %t442 to i8
  %t444 = icmp ne i8 %t443, 0
  br i1 %t444, label %L3118, label %L3119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3118:
  ; [turboada-runtime.ada:1967:24]
  ; RAISE constraint_error
  %t445 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t445)  ; raise statement
  unreachable
L3119:
  br label %L3117
  ; -- END IF
L3117:
  ; [turboada-runtime.ada:1968:7]
  ; ASSIGN Marker :=
  ; apply S (symbol)
  %t446 = load {ptr, ptr}, ptr %s_s651
  %a.data.447 = extractvalue {ptr, ptr} %t446, 0
  %a.bounds.448 = extractvalue {ptr, ptr} %t446, 1
  %a1.first.addr.449 = getelementptr inbounds i32, ptr %a.bounds.448, i32 0
  %a1.first.450 = load i32, ptr %a1.first.addr.449
  %a1.last.addr.451 = getelementptr inbounds i32, ptr %a.bounds.448, i32 1
  %a1.last.452 = load i32, ptr %a1.last.addr.451
  %t453 = load i32, ptr %i_s652
  %a.last.454 = sext i32 %t453 to i64
  %t455 = sext i32 %a1.first.450 to i64
  %t456 = sext i32 %a1.last.452 to i64
  %index.offset.457 = sub i64 %a.last.454, %t455  ; index - first
  %t458 = sub i64 %t456, %t455
  %t459 = add i64 %t458, 1
  %t460 = icmp slt i64 %t459, 1
  %index.room.461 = select i1 %t460, i64 0, i64 %t459  ; the elements
  %index.outside.462 = icmp uge i64 %index.offset.457, %index.room.461
  br i1 %index.outside.462, label %L3120, label %L3121, !prof !0
L3120:
  br label %L3041  ; index check failed
L3121:
  %t463 = sext i32 %t453 to i64
  %t464 = sext i32 %a1.first.450 to i64
  %elt.offset.465 = sub nsw i64 %t463, %t464  ; index - A'FIRST
  %a.elt.addr.466 = getelementptr inbounds i8, ptr %a.data.447, i64 %elt.offset.465  ; &A (I)
  %a.elt.467 = load i8, ptr %a.elt.addr.466  ; A (I)
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %a.elt.467, ptr %marker_s659  ; assignment
  ; [turboada-runtime.ada:1969:7]
  ; IF statement
  ; -- evaluate condition
  %t469 = load i8, ptr %marker_s659, !range !16
  %t470 = add i8 0, 35
  %t471 = icmp ne i8 %t469, %t470
  %t472 = zext i1 %t471 to i8
  %t473 = load i8, ptr %marker_s659, !range !16
  %t474 = add i8 0, 58
  %t475 = icmp ne i8 %t473, %t474
  %t476 = zext i1 %t475 to i8
  %t478 = icmp ne i8 %t472, 0
  %t479 = icmp ne i8 %t476, 0
  %t477 = and i1 %t478, %t479
  %t480 = zext i1 %t477 to i8
  %t481 = icmp ne i8 %t480, 0
  br i1 %t481, label %L3123, label %L3124  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3123:
  ; [turboada-runtime.ada:1969:47]
  ; RAISE constraint_error
  %t482 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t482)  ; raise statement
  unreachable
L3124:
  br label %L3122
  ; -- END IF
L3122:
  ; [turboada-runtime.ada:1970:7]
  ; ASSIGN I :=
  %t483 = load i32, ptr %i_s652
  %t484 = add i32 0, 1
  %t486 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t483, i32 %t484)
  %t487 = extractvalue {i32, i1} %t486, 0
  %t488 = extractvalue {i32, i1} %t486, 1
  br i1 %t488, label %L3125, label %L3126, !prof !0
L3125:
  br label %L3041  ; arithmetic overflow
L3126:
  store i32 %t487, ptr %i_s652  ; assignment
  ; [turboada-runtime.ada:1971:7]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:1972:7]
  ; LOOP (anonymous)
  %iteration.mark.492 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3127
  ; -- loop header (L3127)
L3127:
  br label %L3128
  ; -- loop body (L3128)
L3128:
  ; [turboada-runtime.ada:1973:9]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t493 = load i32, ptr %i_s652
  %t494 = load i32, ptr %last_s653
  %t495 = icmp sgt i32 %t493, %t494
  %t496 = zext i1 %t495 to i8
  %t497 = icmp ne i8 %t496, 0
  br i1 %t497, label %L3129, label %L3130
L3130:
  ; [turboada-runtime.ada:1974:9]
  ; ASSIGN D :=
  ; apply Hex_Digit_Value (function)
  ; apply S (symbol)
  %t498 = load {ptr, ptr}, ptr %s_s651
  %a.data.499 = extractvalue {ptr, ptr} %t498, 0
  %a.bounds.500 = extractvalue {ptr, ptr} %t498, 1
  %a1.first.addr.501 = getelementptr inbounds i32, ptr %a.bounds.500, i32 0
  %a1.first.502 = load i32, ptr %a1.first.addr.501
  %a1.last.addr.503 = getelementptr inbounds i32, ptr %a.bounds.500, i32 1
  %a1.last.504 = load i32, ptr %a1.last.addr.503
  %t505 = load i32, ptr %i_s652
  %a.last.506 = sext i32 %t505 to i64
  %t507 = sext i32 %a1.first.502 to i64
  %t508 = sext i32 %a1.last.504 to i64
  %index.offset.509 = sub i64 %a.last.506, %t507  ; index - first
  %t510 = sub i64 %t508, %t507
  %t511 = add i64 %t510, 1
  %t512 = icmp slt i64 %t511, 1
  %index.room.513 = select i1 %t512, i64 0, i64 %t511  ; the elements
  %index.outside.514 = icmp uge i64 %index.offset.509, %index.room.513
  br i1 %index.outside.514, label %L3131, label %L3132, !prof !0
L3131:
  br label %L3041  ; index check failed
L3132:
  %t515 = sext i32 %t505 to i64
  %t516 = sext i32 %a1.first.502 to i64
  %elt.offset.517 = sub nsw i64 %t515, %t516  ; index - A'FIRST
  %a.elt.addr.518 = getelementptr inbounds i8, ptr %a.data.499, i64 %elt.offset.517  ; &A (I)
  %a.elt.519 = load i8, ptr %a.elt.addr.518  ; A (I)
  %t520 = call i32 @text_io__hex_digit_value_s3129635764(i8 %a.elt.519)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t520, ptr %d_s660  ; assignment
  ; [turboada-runtime.ada:1975:9]
  ; IF statement
  ; -- evaluate condition
  %t522 = load i32, ptr %d_s660
  %t523 = add i32 0, 0
  %t524 = icmp sge i32 %t522, %t523
  %t525 = zext i1 %t524 to i8
  %t526 = icmp ne i8 %t525, 0
  br i1 %t526, label %L3134, label %L3135  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3134:
  ; [turboada-runtime.ada:1976:11]
  ; IF statement
  ; -- evaluate condition
  %t527 = load i32, ptr %d_s660
  %t528 = load i32, ptr %base_s655
  %t529 = icmp sge i32 %t527, %t528
  %t530 = zext i1 %t529 to i8
  %t531 = icmp ne i8 %t530, 0
  br i1 %t531, label %L3137, label %L3138  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3137:
  ; [turboada-runtime.ada:1976:29]
  ; RAISE constraint_error
  %t532 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t532)  ; raise statement
  unreachable
L3138:
  br label %L3136
  ; -- END IF
L3136:
  ; [turboada-runtime.ada:1977:11]
  ; ASSIGN Mant :=
  %t533 = load double, ptr %mant_s657
  %t534 = load double, ptr %base_f_s656
  %t535 = fmul double %t533, %t534
  ; apply Long_Real (type conversion)
  %t536 = load i32, ptr %d_s660
  %t537 = sitofp i32 %t536 to double
  %t538 = fadd double %t535, %t537
  store double %t538, ptr %mant_s657  ; assignment
  ; [turboada-runtime.ada:1977:50]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:1977:65]
  ; ASSIGN I :=
  %t542 = load i32, ptr %i_s652
  %t543 = add i32 0, 1
  %t545 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t542, i32 %t543)
  %t546 = extractvalue {i32, i1} %t545, 0
  %t547 = extractvalue {i32, i1} %t545, 1
  br i1 %t547, label %L3139, label %L3140, !prof !0
L3139:
  br label %L3041  ; arithmetic overflow
L3140:
  store i32 %t546, ptr %i_s652  ; assignment
  br label %L3133

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1978:9]
L3135:
  ; apply S (symbol)
  %t549 = load {ptr, ptr}, ptr %s_s651
  %a.data.550 = extractvalue {ptr, ptr} %t549, 0
  %a.bounds.551 = extractvalue {ptr, ptr} %t549, 1
  %a1.first.addr.552 = getelementptr inbounds i32, ptr %a.bounds.551, i32 0
  %a1.first.553 = load i32, ptr %a1.first.addr.552
  %a1.last.addr.554 = getelementptr inbounds i32, ptr %a.bounds.551, i32 1
  %a1.last.555 = load i32, ptr %a1.last.addr.554
  %t556 = load i32, ptr %i_s652
  %a.last.557 = sext i32 %t556 to i64
  %t558 = sext i32 %a1.first.553 to i64
  %t559 = sext i32 %a1.last.555 to i64
  %index.offset.560 = sub i64 %a.last.557, %t558  ; index - first
  %t561 = sub i64 %t559, %t558
  %t562 = add i64 %t561, 1
  %t563 = icmp slt i64 %t562, 1
  %index.room.564 = select i1 %t563, i64 0, i64 %t562  ; the elements
  %index.outside.565 = icmp uge i64 %index.offset.560, %index.room.564
  br i1 %index.outside.565, label %L3141, label %L3142, !prof !0
L3141:
  br label %L3041  ; index check failed
L3142:
  %t566 = sext i32 %t556 to i64
  %t567 = sext i32 %a1.first.553 to i64
  %elt.offset.568 = sub nsw i64 %t566, %t567  ; index - A'FIRST
  %a.elt.addr.569 = getelementptr inbounds i8, ptr %a.data.550, i64 %elt.offset.568  ; &A (I)
  %a.elt.570 = load i8, ptr %a.elt.addr.569  ; A (I)
  %t571 = add i8 0, 95
  %t572 = icmp eq i8 %a.elt.570, %t571
  %t573 = zext i1 %t572 to i8
  %t574 = load i8, ptr %after_s663, !range !9
  %t576 = icmp ne i8 %t573, 0
  %t577 = icmp ne i8 %t574, 0
  %t575 = and i1 %t576, %t577
  %t578 = zext i1 %t575 to i8
  %t579 = icmp ne i8 %t578, 0
  br i1 %t579, label %L3143, label %L3144  ; ELSIF cond
L3143:
  ; [turboada-runtime.ada:1978:42]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:1978:58]
  ; ASSIGN I :=
  %t582 = load i32, ptr %i_s652
  %t583 = add i32 0, 1
  %t585 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t582, i32 %t583)
  %t586 = extractvalue {i32, i1} %t585, 0
  %t587 = extractvalue {i32, i1} %t585, 1
  br i1 %t587, label %L3145, label %L3146, !prof !0
L3145:
  br label %L3041  ; arithmetic overflow
L3146:
  store i32 %t586, ptr %i_s652  ; assignment
  br label %L3133
L3144:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1979:14]
  ; EXIT (innermost loop)
  br label %L3129  ; unconditional exit
  ; -- END IF
L3133:
  ; -- back to loop header
  br label %L3127
  ; -- END LOOP (L3129)
L3129:
  ; [turboada-runtime.ada:1981:7]
  ; IF statement
  ; -- evaluate condition
  %t589 = load i8, ptr %after_s663, !range !9
  %t591 = icmp ne i8 %t589, 0
  %t592 = xor i1 %t591, 1
  %t590 = zext i1 %t592 to i8
  %t593 = icmp ne i8 %t590, 0
  br i1 %t593, label %L3148, label %L3149  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3148:
  ; [turboada-runtime.ada:1981:25]
  ; RAISE constraint_error
  %t594 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t594)  ; raise statement
  unreachable
L3149:
  br label %L3147
  ; -- END IF
L3147:
  ; [turboada-runtime.ada:1982:7]
  ; IF statement
  ; -- evaluate condition
  %t595 = load i32, ptr %i_s652
  %t596 = load i32, ptr %last_s653
  %t597 = icmp sle i32 %t595, %t596
  %t598 = zext i1 %t597 to i8
  %t599 = icmp ne i8 %t598, 0
  br label %Landthen_check3153
Landthen_check3153:
  br i1 %t599, label %Landthen_right3151, label %Landthen_done3152
Landthen_right3151:
  ; apply S (symbol)
  %t600 = load {ptr, ptr}, ptr %s_s651
  %a.data.601 = extractvalue {ptr, ptr} %t600, 0
  %a.bounds.602 = extractvalue {ptr, ptr} %t600, 1
  %a1.first.addr.603 = getelementptr inbounds i32, ptr %a.bounds.602, i32 0
  %a1.first.604 = load i32, ptr %a1.first.addr.603
  %a1.last.addr.605 = getelementptr inbounds i32, ptr %a.bounds.602, i32 1
  %a1.last.606 = load i32, ptr %a1.last.addr.605
  %t607 = load i32, ptr %i_s652
  %a.last.608 = sext i32 %t607 to i64
  %t609 = sext i32 %a1.first.604 to i64
  %t610 = sext i32 %a1.last.606 to i64
  %index.offset.611 = sub i64 %a.last.608, %t609  ; index - first
  %t612 = sub i64 %t610, %t609
  %t613 = add i64 %t612, 1
  %t614 = icmp slt i64 %t613, 1
  %index.room.615 = select i1 %t614, i64 0, i64 %t613  ; the elements
  %index.outside.616 = icmp uge i64 %index.offset.611, %index.room.615
  br i1 %index.outside.616, label %L3154, label %L3155, !prof !0
L3154:
  br label %L3041  ; index check failed
L3155:
  %t617 = sext i32 %t607 to i64
  %t618 = sext i32 %a1.first.604 to i64
  %elt.offset.619 = sub nsw i64 %t617, %t618  ; index - A'FIRST
  %a.elt.addr.620 = getelementptr inbounds i8, ptr %a.data.601, i64 %elt.offset.619  ; &A (I)
  %a.elt.621 = load i8, ptr %a.elt.addr.620  ; A (I)
  %t622 = add i8 0, 46
  %t623 = icmp eq i8 %a.elt.621, %t622
  %t624 = zext i1 %t623 to i8
  %t625 = icmp ne i8 %t624, 0
  br label %Landthen_merge3156
Landthen_merge3156:
  br label %Landthen_done3152
Landthen_done3152:
  %t626 = phi i1 [ false, %Landthen_check3153 ], [ %t625, %Landthen_merge3156 ]
  %t627 = zext i1 %t626 to i8
  %t628 = icmp ne i8 %t627, 0
  br i1 %t628, label %L3157, label %L3158  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3157:
  ; [turboada-runtime.ada:1983:9]
  ; ASSIGN I :=
  %t629 = load i32, ptr %i_s652
  %t630 = add i32 0, 1
  %t632 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t629, i32 %t630)
  %t633 = extractvalue {i32, i1} %t632, 0
  %t634 = extractvalue {i32, i1} %t632, 1
  br i1 %t634, label %L3159, label %L3160, !prof !0
L3159:
  br label %L3041  ; arithmetic overflow
L3160:
  store i32 %t633, ptr %i_s652  ; assignment
  ; [turboada-runtime.ada:1983:21]
  ; ASSIGN Scale :=
  store double 0x3FF0000000000000, ptr %scale_s658  ; assignment
  ; [turboada-runtime.ada:1983:35]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:1984:9]
  ; LOOP (anonymous)
  %iteration.mark.640 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3161
  ; -- loop header (L3161)
L3161:
  br label %L3162
  ; -- loop body (L3162)
L3162:
  ; [turboada-runtime.ada:1985:11]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t641 = load i32, ptr %i_s652
  %t642 = load i32, ptr %last_s653
  %t643 = icmp sgt i32 %t641, %t642
  %t644 = zext i1 %t643 to i8
  %t645 = icmp ne i8 %t644, 0
  br i1 %t645, label %L3163, label %L3164
L3164:
  ; [turboada-runtime.ada:1986:11]
  ; ASSIGN D :=
  ; apply Hex_Digit_Value (function)
  ; apply S (symbol)
  %t646 = load {ptr, ptr}, ptr %s_s651
  %a.data.647 = extractvalue {ptr, ptr} %t646, 0
  %a.bounds.648 = extractvalue {ptr, ptr} %t646, 1
  %a1.first.addr.649 = getelementptr inbounds i32, ptr %a.bounds.648, i32 0
  %a1.first.650 = load i32, ptr %a1.first.addr.649
  %a1.last.addr.651 = getelementptr inbounds i32, ptr %a.bounds.648, i32 1
  %a1.last.652 = load i32, ptr %a1.last.addr.651
  %t653 = load i32, ptr %i_s652
  %a.last.654 = sext i32 %t653 to i64
  %t655 = sext i32 %a1.first.650 to i64
  %t656 = sext i32 %a1.last.652 to i64
  %index.offset.657 = sub i64 %a.last.654, %t655  ; index - first
  %t658 = sub i64 %t656, %t655
  %t659 = add i64 %t658, 1
  %t660 = icmp slt i64 %t659, 1
  %index.room.661 = select i1 %t660, i64 0, i64 %t659  ; the elements
  %index.outside.662 = icmp uge i64 %index.offset.657, %index.room.661
  br i1 %index.outside.662, label %L3165, label %L3166, !prof !0
L3165:
  br label %L3041  ; index check failed
L3166:
  %t663 = sext i32 %t653 to i64
  %t664 = sext i32 %a1.first.650 to i64
  %elt.offset.665 = sub nsw i64 %t663, %t664  ; index - A'FIRST
  %a.elt.addr.666 = getelementptr inbounds i8, ptr %a.data.647, i64 %elt.offset.665  ; &A (I)
  %a.elt.667 = load i8, ptr %a.elt.addr.666  ; A (I)
  %t668 = call i32 @text_io__hex_digit_value_s3129635764(i8 %a.elt.667)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t668, ptr %d_s660  ; assignment
  ; [turboada-runtime.ada:1987:11]
  ; IF statement
  ; -- evaluate condition
  %t670 = load i32, ptr %d_s660
  %t671 = add i32 0, 0
  %t672 = icmp sge i32 %t670, %t671
  %t673 = zext i1 %t672 to i8
  %t674 = icmp ne i8 %t673, 0
  br i1 %t674, label %L3168, label %L3169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3168:
  ; [turboada-runtime.ada:1988:13]
  ; IF statement
  ; -- evaluate condition
  %t675 = load i32, ptr %d_s660
  %t676 = load i32, ptr %base_s655
  %t677 = icmp sge i32 %t675, %t676
  %t678 = zext i1 %t677 to i8
  %t679 = icmp ne i8 %t678, 0
  br i1 %t679, label %L3171, label %L3172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3171:
  ; [turboada-runtime.ada:1988:31]
  ; RAISE constraint_error
  %t680 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t680)  ; raise statement
  unreachable
L3172:
  br label %L3170
  ; -- END IF
L3170:
  ; [turboada-runtime.ada:1989:13]
  ; ASSIGN Scale :=
  %t681 = load double, ptr %scale_s658
  %t682 = load double, ptr %base_f_s656
  %t684 = fcmp oeq double %t682, 0.0
  br i1 %t684, label %L3173, label %L3174, !prof !0
L3173:
  br label %L3041  ; float division by zero
L3174:
  %t683 = fdiv double %t681, %t682
  store double %t683, ptr %scale_s658  ; assignment
  ; [turboada-runtime.ada:1989:38]
  ; ASSIGN Mant :=
  %t686 = load double, ptr %mant_s657
  ; apply Long_Real (type conversion)
  %t687 = load i32, ptr %d_s660
  %t688 = sitofp i32 %t687 to double
  %t689 = load double, ptr %scale_s658
  %t690 = fmul double %t688, %t689
  %t691 = fadd double %t686, %t690
  store double %t691, ptr %mant_s657  ; assignment
  ; [turboada-runtime.ada:1990:13]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:1990:28]
  ; ASSIGN I :=
  %t695 = load i32, ptr %i_s652
  %t696 = add i32 0, 1
  %t698 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t695, i32 %t696)
  %t699 = extractvalue {i32, i1} %t698, 0
  %t700 = extractvalue {i32, i1} %t698, 1
  br i1 %t700, label %L3175, label %L3176, !prof !0
L3175:
  br label %L3041  ; arithmetic overflow
L3176:
  store i32 %t699, ptr %i_s652  ; assignment
  br label %L3167

  ; -- ELSIF #1
  ; [turboada-runtime.ada:1991:11]
L3169:
  ; apply S (symbol)
  %t702 = load {ptr, ptr}, ptr %s_s651
  %a.data.703 = extractvalue {ptr, ptr} %t702, 0
  %a.bounds.704 = extractvalue {ptr, ptr} %t702, 1
  %a1.first.addr.705 = getelementptr inbounds i32, ptr %a.bounds.704, i32 0
  %a1.first.706 = load i32, ptr %a1.first.addr.705
  %a1.last.addr.707 = getelementptr inbounds i32, ptr %a.bounds.704, i32 1
  %a1.last.708 = load i32, ptr %a1.last.addr.707
  %t709 = load i32, ptr %i_s652
  %a.last.710 = sext i32 %t709 to i64
  %t711 = sext i32 %a1.first.706 to i64
  %t712 = sext i32 %a1.last.708 to i64
  %index.offset.713 = sub i64 %a.last.710, %t711  ; index - first
  %t714 = sub i64 %t712, %t711
  %t715 = add i64 %t714, 1
  %t716 = icmp slt i64 %t715, 1
  %index.room.717 = select i1 %t716, i64 0, i64 %t715  ; the elements
  %index.outside.718 = icmp uge i64 %index.offset.713, %index.room.717
  br i1 %index.outside.718, label %L3177, label %L3178, !prof !0
L3177:
  br label %L3041  ; index check failed
L3178:
  %t719 = sext i32 %t709 to i64
  %t720 = sext i32 %a1.first.706 to i64
  %elt.offset.721 = sub nsw i64 %t719, %t720  ; index - A'FIRST
  %a.elt.addr.722 = getelementptr inbounds i8, ptr %a.data.703, i64 %elt.offset.721  ; &A (I)
  %a.elt.723 = load i8, ptr %a.elt.addr.722  ; A (I)
  %t724 = add i8 0, 95
  %t725 = icmp eq i8 %a.elt.723, %t724
  %t726 = zext i1 %t725 to i8
  %t727 = load i8, ptr %after_s663, !range !9
  %t729 = icmp ne i8 %t726, 0
  %t730 = icmp ne i8 %t727, 0
  %t728 = and i1 %t729, %t730
  %t731 = zext i1 %t728 to i8
  %t732 = icmp ne i8 %t731, 0
  br i1 %t732, label %L3179, label %L3180  ; ELSIF cond
L3179:
  ; [turboada-runtime.ada:1991:44]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:1991:60]
  ; ASSIGN I :=
  %t735 = load i32, ptr %i_s652
  %t736 = add i32 0, 1
  %t738 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t735, i32 %t736)
  %t739 = extractvalue {i32, i1} %t738, 0
  %t740 = extractvalue {i32, i1} %t738, 1
  br i1 %t740, label %L3181, label %L3182, !prof !0
L3181:
  br label %L3041  ; arithmetic overflow
L3182:
  store i32 %t739, ptr %i_s652  ; assignment
  br label %L3167
L3180:
  ; -- ELSE branch
  ; [turboada-runtime.ada:1992:16]
  ; EXIT (innermost loop)
  br label %L3163  ; unconditional exit
  ; -- END IF
L3167:
  ; -- back to loop header
  br label %L3161
  ; -- END LOOP (L3163)
L3163:
  ; [turboada-runtime.ada:1994:9]
  ; IF statement
  ; -- evaluate condition
  %t742 = load i8, ptr %after_s663, !range !9
  %t744 = icmp ne i8 %t742, 0
  %t745 = xor i1 %t744, 1
  %t743 = zext i1 %t745 to i8
  %t746 = icmp ne i8 %t743, 0
  br i1 %t746, label %L3184, label %L3185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3184:
  ; [turboada-runtime.ada:1994:27]
  ; RAISE constraint_error
  %t747 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t747)  ; raise statement
  unreachable
L3185:
  br label %L3183
  ; -- END IF
L3183:
  br label %L3150
L3158:
  br label %L3150
  ; -- END IF
L3150:
  ; [turboada-runtime.ada:1996:7]
  ; IF statement
  ; -- evaluate condition
  %t748 = load i32, ptr %i_s652
  %t749 = load i32, ptr %last_s653
  %t750 = icmp sgt i32 %t748, %t749
  %t751 = zext i1 %t750 to i8
  %t752 = icmp ne i8 %t751, 0
  br label %Lorelse_check3189
Lorelse_check3189:
  br i1 %t752, label %Lorelse_done3188, label %Lorelse_right3187
Lorelse_right3187:
  ; apply S (symbol)
  %t753 = load {ptr, ptr}, ptr %s_s651
  %a.data.754 = extractvalue {ptr, ptr} %t753, 0
  %a.bounds.755 = extractvalue {ptr, ptr} %t753, 1
  %a1.first.addr.756 = getelementptr inbounds i32, ptr %a.bounds.755, i32 0
  %a1.first.757 = load i32, ptr %a1.first.addr.756
  %a1.last.addr.758 = getelementptr inbounds i32, ptr %a.bounds.755, i32 1
  %a1.last.759 = load i32, ptr %a1.last.addr.758
  %t760 = load i32, ptr %i_s652
  %a.last.761 = sext i32 %t760 to i64
  %t762 = sext i32 %a1.first.757 to i64
  %t763 = sext i32 %a1.last.759 to i64
  %index.offset.764 = sub i64 %a.last.761, %t762  ; index - first
  %t765 = sub i64 %t763, %t762
  %t766 = add i64 %t765, 1
  %t767 = icmp slt i64 %t766, 1
  %index.room.768 = select i1 %t767, i64 0, i64 %t766  ; the elements
  %index.outside.769 = icmp uge i64 %index.offset.764, %index.room.768
  br i1 %index.outside.769, label %L3190, label %L3191, !prof !0
L3190:
  br label %L3041  ; index check failed
L3191:
  %t770 = sext i32 %t760 to i64
  %t771 = sext i32 %a1.first.757 to i64
  %elt.offset.772 = sub nsw i64 %t770, %t771  ; index - A'FIRST
  %a.elt.addr.773 = getelementptr inbounds i8, ptr %a.data.754, i64 %elt.offset.772  ; &A (I)
  %a.elt.774 = load i8, ptr %a.elt.addr.773  ; A (I)
  %t775 = load i8, ptr %marker_s659, !range !16
  %t776 = icmp ne i8 %a.elt.774, %t775
  %t777 = zext i1 %t776 to i8
  %t778 = icmp ne i8 %t777, 0
  br label %Lorelse_merge3192
Lorelse_merge3192:
  br label %Lorelse_done3188
Lorelse_done3188:
  %t779 = phi i1 [ true, %Lorelse_check3189 ], [ %t778, %Lorelse_merge3192 ]
  %t780 = zext i1 %t779 to i8
  %t781 = icmp ne i8 %t780, 0
  br i1 %t781, label %L3193, label %L3194  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3193:
  ; [turboada-runtime.ada:1996:48]
  ; RAISE constraint_error
  %t782 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t782)  ; raise statement
  unreachable
L3194:
  br label %L3186
  ; -- END IF
L3186:
  ; [turboada-runtime.ada:1997:7]
  ; ASSIGN I :=
  %t783 = load i32, ptr %i_s652
  %t784 = add i32 0, 1
  %t786 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t783, i32 %t784)
  %t787 = extractvalue {i32, i1} %t786, 0
  %t788 = extractvalue {i32, i1} %t786, 1
  br i1 %t788, label %L3195, label %L3196, !prof !0
L3195:
  br label %L3041  ; arithmetic overflow
L3196:
  store i32 %t787, ptr %i_s652  ; assignment
  ; [turboada-runtime.ada:1998:7]
  ; IF statement
  ; -- evaluate condition
  %t790 = load i32, ptr %i_s652
  %t791 = load i32, ptr %last_s653
  %t792 = icmp sle i32 %t790, %t791
  %t793 = zext i1 %t792 to i8
  %t794 = icmp ne i8 %t793, 0
  br label %Landthen_check3200
Landthen_check3200:
  br i1 %t794, label %Landthen_right3198, label %Landthen_done3199
Landthen_right3198:
  ; apply S (symbol)
  %t795 = load {ptr, ptr}, ptr %s_s651
  %a.data.796 = extractvalue {ptr, ptr} %t795, 0
  %a.bounds.797 = extractvalue {ptr, ptr} %t795, 1
  %a1.first.addr.798 = getelementptr inbounds i32, ptr %a.bounds.797, i32 0
  %a1.first.799 = load i32, ptr %a1.first.addr.798
  %a1.last.addr.800 = getelementptr inbounds i32, ptr %a.bounds.797, i32 1
  %a1.last.801 = load i32, ptr %a1.last.addr.800
  %t802 = load i32, ptr %i_s652
  %a.last.803 = sext i32 %t802 to i64
  %t804 = sext i32 %a1.first.799 to i64
  %t805 = sext i32 %a1.last.801 to i64
  %index.offset.806 = sub i64 %a.last.803, %t804  ; index - first
  %t807 = sub i64 %t805, %t804
  %t808 = add i64 %t807, 1
  %t809 = icmp slt i64 %t808, 1
  %index.room.810 = select i1 %t809, i64 0, i64 %t808  ; the elements
  %index.outside.811 = icmp uge i64 %index.offset.806, %index.room.810
  br i1 %index.outside.811, label %L3201, label %L3202, !prof !0
L3201:
  br label %L3041  ; index check failed
L3202:
  %t812 = sext i32 %t802 to i64
  %t813 = sext i32 %a1.first.799 to i64
  %elt.offset.814 = sub nsw i64 %t812, %t813  ; index - A'FIRST
  %a.elt.addr.815 = getelementptr inbounds i8, ptr %a.data.796, i64 %elt.offset.814  ; &A (I)
  %a.elt.816 = load i8, ptr %a.elt.addr.815  ; A (I)
  %t817 = add i8 0, 69
  %t818 = icmp eq i8 %a.elt.816, %t817
  %t819 = zext i1 %t818 to i8
  ; apply S (symbol)
  %t820 = load {ptr, ptr}, ptr %s_s651
  %a.data.821 = extractvalue {ptr, ptr} %t820, 0
  %a.bounds.822 = extractvalue {ptr, ptr} %t820, 1
  %a1.first.addr.823 = getelementptr inbounds i32, ptr %a.bounds.822, i32 0
  %a1.first.824 = load i32, ptr %a1.first.addr.823
  %a1.last.addr.825 = getelementptr inbounds i32, ptr %a.bounds.822, i32 1
  %a1.last.826 = load i32, ptr %a1.last.addr.825
  %t827 = load i32, ptr %i_s652
  %a.last.828 = sext i32 %t827 to i64
  %t829 = sext i32 %a1.first.824 to i64
  %t830 = sext i32 %a1.last.826 to i64
  %index.offset.831 = sub i64 %a.last.828, %t829  ; index - first
  %t832 = sub i64 %t830, %t829
  %t833 = add i64 %t832, 1
  %t834 = icmp slt i64 %t833, 1
  %index.room.835 = select i1 %t834, i64 0, i64 %t833  ; the elements
  %index.outside.836 = icmp uge i64 %index.offset.831, %index.room.835
  br i1 %index.outside.836, label %L3203, label %L3204, !prof !0
L3203:
  br label %L3041  ; index check failed
L3204:
  %t837 = sext i32 %t827 to i64
  %t838 = sext i32 %a1.first.824 to i64
  %elt.offset.839 = sub nsw i64 %t837, %t838  ; index - A'FIRST
  %a.elt.addr.840 = getelementptr inbounds i8, ptr %a.data.821, i64 %elt.offset.839  ; &A (I)
  %a.elt.841 = load i8, ptr %a.elt.addr.840  ; A (I)
  %t842 = add i8 0, 101
  %t843 = icmp eq i8 %a.elt.841, %t842
  %t844 = zext i1 %t843 to i8
  %t846 = icmp ne i8 %t819, 0
  %t847 = icmp ne i8 %t844, 0
  %t845 = or i1 %t846, %t847
  %t848 = zext i1 %t845 to i8
  %t849 = icmp ne i8 %t848, 0
  br label %Landthen_merge3205
Landthen_merge3205:
  br label %Landthen_done3199
Landthen_done3199:
  %t850 = phi i1 [ false, %Landthen_check3200 ], [ %t849, %Landthen_merge3205 ]
  %t851 = zext i1 %t850 to i8
  %t852 = icmp ne i8 %t851, 0
  br i1 %t852, label %L3206, label %L3207  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3206:
  ; [turboada-runtime.ada:1999:9]
  ; ASSIGN I :=
  %t853 = load i32, ptr %i_s652
  %t854 = add i32 0, 1
  %t856 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t853, i32 %t854)
  %t857 = extractvalue {i32, i1} %t856, 0
  %t858 = extractvalue {i32, i1} %t856, 1
  br i1 %t858, label %L3208, label %L3209, !prof !0
L3208:
  br label %L3041  ; arithmetic overflow
L3209:
  store i32 %t857, ptr %i_s652  ; assignment
  ; [turboada-runtime.ada:2000:9]
  ; IF statement
  ; -- evaluate condition
  %t860 = load i32, ptr %i_s652
  %t861 = load i32, ptr %last_s653
  %t862 = icmp sle i32 %t860, %t861
  %t863 = zext i1 %t862 to i8
  %t864 = icmp ne i8 %t863, 0
  br label %Landthen_check3213
Landthen_check3213:
  br i1 %t864, label %Landthen_right3211, label %Landthen_done3212
Landthen_right3211:
  ; apply S (symbol)
  %t865 = load {ptr, ptr}, ptr %s_s651
  %a.data.866 = extractvalue {ptr, ptr} %t865, 0
  %a.bounds.867 = extractvalue {ptr, ptr} %t865, 1
  %a1.first.addr.868 = getelementptr inbounds i32, ptr %a.bounds.867, i32 0
  %a1.first.869 = load i32, ptr %a1.first.addr.868
  %a1.last.addr.870 = getelementptr inbounds i32, ptr %a.bounds.867, i32 1
  %a1.last.871 = load i32, ptr %a1.last.addr.870
  %t872 = load i32, ptr %i_s652
  %a.last.873 = sext i32 %t872 to i64
  %t874 = sext i32 %a1.first.869 to i64
  %t875 = sext i32 %a1.last.871 to i64
  %index.offset.876 = sub i64 %a.last.873, %t874  ; index - first
  %t877 = sub i64 %t875, %t874
  %t878 = add i64 %t877, 1
  %t879 = icmp slt i64 %t878, 1
  %index.room.880 = select i1 %t879, i64 0, i64 %t878  ; the elements
  %index.outside.881 = icmp uge i64 %index.offset.876, %index.room.880
  br i1 %index.outside.881, label %L3214, label %L3215, !prof !0
L3214:
  br label %L3041  ; index check failed
L3215:
  %t882 = sext i32 %t872 to i64
  %t883 = sext i32 %a1.first.869 to i64
  %elt.offset.884 = sub nsw i64 %t882, %t883  ; index - A'FIRST
  %a.elt.addr.885 = getelementptr inbounds i8, ptr %a.data.866, i64 %elt.offset.884  ; &A (I)
  %a.elt.886 = load i8, ptr %a.elt.addr.885  ; A (I)
  %t887 = add i8 0, 43
  %t888 = icmp eq i8 %a.elt.886, %t887
  %t889 = zext i1 %t888 to i8
  %t890 = icmp ne i8 %t889, 0
  br label %Landthen_merge3216
Landthen_merge3216:
  br label %Landthen_done3212
Landthen_done3212:
  %t891 = phi i1 [ false, %Landthen_check3213 ], [ %t890, %Landthen_merge3216 ]
  %t892 = zext i1 %t891 to i8
  %t893 = icmp ne i8 %t892, 0
  br i1 %t893, label %L3217, label %L3218  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3217:
  ; [turboada-runtime.ada:2000:48]
  ; ASSIGN I :=
  %t894 = load i32, ptr %i_s652
  %t895 = add i32 0, 1
  %t897 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t894, i32 %t895)
  %t898 = extractvalue {i32, i1} %t897, 0
  %t899 = extractvalue {i32, i1} %t897, 1
  br i1 %t899, label %L3219, label %L3220, !prof !0
L3219:
  br label %L3041  ; arithmetic overflow
L3220:
  store i32 %t898, ptr %i_s652  ; assignment
  br label %L3210

  ; -- ELSIF #1
  ; [turboada-runtime.ada:2001:9]
L3218:
  %t901 = load i32, ptr %i_s652
  %t902 = load i32, ptr %last_s653
  %t903 = icmp sle i32 %t901, %t902
  %t904 = zext i1 %t903 to i8
  %t905 = icmp ne i8 %t904, 0
  br label %Landthen_check3223
Landthen_check3223:
  br i1 %t905, label %Landthen_right3221, label %Landthen_done3222
Landthen_right3221:
  ; apply S (symbol)
  %t906 = load {ptr, ptr}, ptr %s_s651
  %a.data.907 = extractvalue {ptr, ptr} %t906, 0
  %a.bounds.908 = extractvalue {ptr, ptr} %t906, 1
  %a1.first.addr.909 = getelementptr inbounds i32, ptr %a.bounds.908, i32 0
  %a1.first.910 = load i32, ptr %a1.first.addr.909
  %a1.last.addr.911 = getelementptr inbounds i32, ptr %a.bounds.908, i32 1
  %a1.last.912 = load i32, ptr %a1.last.addr.911
  %t913 = load i32, ptr %i_s652
  %a.last.914 = sext i32 %t913 to i64
  %t915 = sext i32 %a1.first.910 to i64
  %t916 = sext i32 %a1.last.912 to i64
  %index.offset.917 = sub i64 %a.last.914, %t915  ; index - first
  %t918 = sub i64 %t916, %t915
  %t919 = add i64 %t918, 1
  %t920 = icmp slt i64 %t919, 1
  %index.room.921 = select i1 %t920, i64 0, i64 %t919  ; the elements
  %index.outside.922 = icmp uge i64 %index.offset.917, %index.room.921
  br i1 %index.outside.922, label %L3224, label %L3225, !prof !0
L3224:
  br label %L3041  ; index check failed
L3225:
  %t923 = sext i32 %t913 to i64
  %t924 = sext i32 %a1.first.910 to i64
  %elt.offset.925 = sub nsw i64 %t923, %t924  ; index - A'FIRST
  %a.elt.addr.926 = getelementptr inbounds i8, ptr %a.data.907, i64 %elt.offset.925  ; &A (I)
  %a.elt.927 = load i8, ptr %a.elt.addr.926  ; A (I)
  %t928 = add i8 0, 45
  %t929 = icmp eq i8 %a.elt.927, %t928
  %t930 = zext i1 %t929 to i8
  %t931 = icmp ne i8 %t930, 0
  br label %Landthen_merge3226
Landthen_merge3226:
  br label %Landthen_done3222
Landthen_done3222:
  %t932 = phi i1 [ false, %Landthen_check3223 ], [ %t931, %Landthen_merge3226 ]
  %t933 = zext i1 %t932 to i8
  %t934 = icmp ne i8 %t933, 0
  br i1 %t934, label %L3227, label %L3228  ; ELSIF cond
L3227:
  ; [turboada-runtime.ada:2001:51]
  ; ASSIGN Exp_Neg :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %exp_neg_s662  ; assignment
  ; [turboada-runtime.ada:2001:68]
  ; ASSIGN I :=
  %t937 = load i32, ptr %i_s652
  %t938 = add i32 0, 1
  %t940 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t937, i32 %t938)
  %t941 = extractvalue {i32, i1} %t940, 0
  %t942 = extractvalue {i32, i1} %t940, 1
  br i1 %t942, label %L3229, label %L3230, !prof !0
L3229:
  br label %L3041  ; arithmetic overflow
L3230:
  store i32 %t941, ptr %i_s652  ; assignment
  br label %L3210
L3228:
  br label %L3210
  ; -- END IF
L3210:
  ; [turboada-runtime.ada:2002:9]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:2003:9]
  ; LOOP (anonymous)
  %iteration.mark.946 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3231
  ; -- loop header (L3231)
L3231:
  br label %L3232
  ; -- loop body (L3232)
L3232:
  ; [turboada-runtime.ada:2004:11]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t947 = load i32, ptr %i_s652
  %t948 = load i32, ptr %last_s653
  %t949 = icmp sgt i32 %t947, %t948
  %t950 = zext i1 %t949 to i8
  %t951 = icmp ne i8 %t950, 0
  br i1 %t951, label %L3233, label %L3234
L3234:
  ; [turboada-runtime.ada:2005:11]
  ; IF statement
  ; -- evaluate condition
  ; apply S (symbol)
  %t952 = load {ptr, ptr}, ptr %s_s651
  %a.data.953 = extractvalue {ptr, ptr} %t952, 0
  %a.bounds.954 = extractvalue {ptr, ptr} %t952, 1
  %a1.first.addr.955 = getelementptr inbounds i32, ptr %a.bounds.954, i32 0
  %a1.first.956 = load i32, ptr %a1.first.addr.955
  %a1.last.addr.957 = getelementptr inbounds i32, ptr %a.bounds.954, i32 1
  %a1.last.958 = load i32, ptr %a1.last.addr.957
  %t959 = load i32, ptr %i_s652
  %a.last.960 = sext i32 %t959 to i64
  %t961 = sext i32 %a1.first.956 to i64
  %t962 = sext i32 %a1.last.958 to i64
  %index.offset.963 = sub i64 %a.last.960, %t961  ; index - first
  %t964 = sub i64 %t962, %t961
  %t965 = add i64 %t964, 1
  %t966 = icmp slt i64 %t965, 1
  %index.room.967 = select i1 %t966, i64 0, i64 %t965  ; the elements
  %index.outside.968 = icmp uge i64 %index.offset.963, %index.room.967
  br i1 %index.outside.968, label %L3236, label %L3237, !prof !0
L3236:
  br label %L3041  ; index check failed
L3237:
  %t969 = sext i32 %t959 to i64
  %t970 = sext i32 %a1.first.956 to i64
  %elt.offset.971 = sub nsw i64 %t969, %t970  ; index - A'FIRST
  %a.elt.addr.972 = getelementptr inbounds i8, ptr %a.data.953, i64 %elt.offset.971  ; &A (I)
  %a.elt.973 = load i8, ptr %a.elt.addr.972  ; A (I)
  %t974 = add i8 0, 48
  %t975 = icmp sge i8 %a.elt.973, %t974
  %t976 = zext i1 %t975 to i8
  ; apply S (symbol)
  %t977 = load {ptr, ptr}, ptr %s_s651
  %a.data.978 = extractvalue {ptr, ptr} %t977, 0
  %a.bounds.979 = extractvalue {ptr, ptr} %t977, 1
  %a1.first.addr.980 = getelementptr inbounds i32, ptr %a.bounds.979, i32 0
  %a1.first.981 = load i32, ptr %a1.first.addr.980
  %a1.last.addr.982 = getelementptr inbounds i32, ptr %a.bounds.979, i32 1
  %a1.last.983 = load i32, ptr %a1.last.addr.982
  %t984 = load i32, ptr %i_s652
  %a.last.985 = sext i32 %t984 to i64
  %t986 = sext i32 %a1.first.981 to i64
  %t987 = sext i32 %a1.last.983 to i64
  %index.offset.988 = sub i64 %a.last.985, %t986  ; index - first
  %t989 = sub i64 %t987, %t986
  %t990 = add i64 %t989, 1
  %t991 = icmp slt i64 %t990, 1
  %index.room.992 = select i1 %t991, i64 0, i64 %t990  ; the elements
  %index.outside.993 = icmp uge i64 %index.offset.988, %index.room.992
  br i1 %index.outside.993, label %L3238, label %L3239, !prof !0
L3238:
  br label %L3041  ; index check failed
L3239:
  %t994 = sext i32 %t984 to i64
  %t995 = sext i32 %a1.first.981 to i64
  %elt.offset.996 = sub nsw i64 %t994, %t995  ; index - A'FIRST
  %a.elt.addr.997 = getelementptr inbounds i8, ptr %a.data.978, i64 %elt.offset.996  ; &A (I)
  %a.elt.998 = load i8, ptr %a.elt.addr.997  ; A (I)
  %t999 = add i8 0, 57
  %t1000 = icmp sle i8 %a.elt.998, %t999
  %t1001 = zext i1 %t1000 to i8
  %t1003 = icmp ne i8 %t976, 0
  %t1004 = icmp ne i8 %t1001, 0
  %t1002 = and i1 %t1003, %t1004
  %t1005 = zext i1 %t1002 to i8
  %t1006 = icmp ne i8 %t1005, 0
  br i1 %t1006, label %L3240, label %L3241  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3240:
  ; [turboada-runtime.ada:2006:13]
  ; ASSIGN Exp :=
  %t1007 = load i32, ptr %exp_s661
  %t1008 = add i32 0, 10
  %t1010 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t1007, i32 %t1008)
  %t1011 = extractvalue {i32, i1} %t1010, 0
  %t1012 = extractvalue {i32, i1} %t1010, 1
  br i1 %t1012, label %L3242, label %L3243, !prof !0
L3242:
  br label %L3041  ; arithmetic overflow
L3243:
  ; apply S (symbol)
  %t1014 = load {ptr, ptr}, ptr %s_s651
  %a.data.1015 = extractvalue {ptr, ptr} %t1014, 0
  %a.bounds.1016 = extractvalue {ptr, ptr} %t1014, 1
  %a1.first.addr.1017 = getelementptr inbounds i32, ptr %a.bounds.1016, i32 0
  %a1.first.1018 = load i32, ptr %a1.first.addr.1017
  %a1.last.addr.1019 = getelementptr inbounds i32, ptr %a.bounds.1016, i32 1
  %a1.last.1020 = load i32, ptr %a1.last.addr.1019
  %t1021 = load i32, ptr %i_s652
  %a.last.1022 = sext i32 %t1021 to i64
  %t1023 = sext i32 %a1.first.1018 to i64
  %t1024 = sext i32 %a1.last.1020 to i64
  %index.offset.1025 = sub i64 %a.last.1022, %t1023  ; index - first
  %t1026 = sub i64 %t1024, %t1023
  %t1027 = add i64 %t1026, 1
  %t1028 = icmp slt i64 %t1027, 1
  %index.room.1029 = select i1 %t1028, i64 0, i64 %t1027  ; the elements
  %index.outside.1030 = icmp uge i64 %index.offset.1025, %index.room.1029
  br i1 %index.outside.1030, label %L3244, label %L3245, !prof !0
L3244:
  br label %L3041  ; index check failed
L3245:
  %t1031 = sext i32 %t1021 to i64
  %t1032 = sext i32 %a1.first.1018 to i64
  %elt.offset.1033 = sub nsw i64 %t1031, %t1032  ; index - A'FIRST
  %a.elt.addr.1034 = getelementptr inbounds i8, ptr %a.data.1015, i64 %elt.offset.1033  ; &A (I)
  %a.elt.1035 = load i8, ptr %a.elt.addr.1034  ; A (I)
  %t1036 = sext i8 %a.elt.1035 to i32
  %t1037 = add i32 0, 48
  %t1039 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1036, i32 %t1037)
  %t1040 = extractvalue {i32, i1} %t1039, 0
  %t1041 = extractvalue {i32, i1} %t1039, 1
  br i1 %t1041, label %L3246, label %L3247, !prof !0
L3246:
  br label %L3041  ; arithmetic overflow
L3247:
  %t1043 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1011, i32 %t1040)
  %t1044 = extractvalue {i32, i1} %t1043, 0
  %t1045 = extractvalue {i32, i1} %t1043, 1
  br i1 %t1045, label %L3248, label %L3249, !prof !0
L3248:
  br label %L3041  ; arithmetic overflow
L3249:
  store i32 %t1044, ptr %exp_s661  ; assignment
  ; [turboada-runtime.ada:2006:61]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:2006:76]
  ; ASSIGN I :=
  %t1049 = load i32, ptr %i_s652
  %t1050 = add i32 0, 1
  %t1052 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1049, i32 %t1050)
  %t1053 = extractvalue {i32, i1} %t1052, 0
  %t1054 = extractvalue {i32, i1} %t1052, 1
  br i1 %t1054, label %L3250, label %L3251, !prof !0
L3250:
  br label %L3041  ; arithmetic overflow
L3251:
  store i32 %t1053, ptr %i_s652  ; assignment
  br label %L3235

  ; -- ELSIF #1
  ; [turboada-runtime.ada:2007:11]
L3241:
  ; apply S (symbol)
  %t1056 = load {ptr, ptr}, ptr %s_s651
  %a.data.1057 = extractvalue {ptr, ptr} %t1056, 0
  %a.bounds.1058 = extractvalue {ptr, ptr} %t1056, 1
  %a1.first.addr.1059 = getelementptr inbounds i32, ptr %a.bounds.1058, i32 0
  %a1.first.1060 = load i32, ptr %a1.first.addr.1059
  %a1.last.addr.1061 = getelementptr inbounds i32, ptr %a.bounds.1058, i32 1
  %a1.last.1062 = load i32, ptr %a1.last.addr.1061
  %t1063 = load i32, ptr %i_s652
  %a.last.1064 = sext i32 %t1063 to i64
  %t1065 = sext i32 %a1.first.1060 to i64
  %t1066 = sext i32 %a1.last.1062 to i64
  %index.offset.1067 = sub i64 %a.last.1064, %t1065  ; index - first
  %t1068 = sub i64 %t1066, %t1065
  %t1069 = add i64 %t1068, 1
  %t1070 = icmp slt i64 %t1069, 1
  %index.room.1071 = select i1 %t1070, i64 0, i64 %t1069  ; the elements
  %index.outside.1072 = icmp uge i64 %index.offset.1067, %index.room.1071
  br i1 %index.outside.1072, label %L3252, label %L3253, !prof !0
L3252:
  br label %L3041  ; index check failed
L3253:
  %t1073 = sext i32 %t1063 to i64
  %t1074 = sext i32 %a1.first.1060 to i64
  %elt.offset.1075 = sub nsw i64 %t1073, %t1074  ; index - A'FIRST
  %a.elt.addr.1076 = getelementptr inbounds i8, ptr %a.data.1057, i64 %elt.offset.1075  ; &A (I)
  %a.elt.1077 = load i8, ptr %a.elt.addr.1076  ; A (I)
  %t1078 = add i8 0, 95
  %t1079 = icmp eq i8 %a.elt.1077, %t1078
  %t1080 = zext i1 %t1079 to i8
  %t1081 = load i8, ptr %after_s663, !range !9
  %t1083 = icmp ne i8 %t1080, 0
  %t1084 = icmp ne i8 %t1081, 0
  %t1082 = and i1 %t1083, %t1084
  %t1085 = zext i1 %t1082 to i8
  %t1086 = icmp ne i8 %t1085, 0
  br i1 %t1086, label %L3254, label %L3255  ; ELSIF cond
L3254:
  ; [turboada-runtime.ada:2007:44]
  ; ASSIGN After :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %after_s663  ; assignment
  ; [turboada-runtime.ada:2007:60]
  ; ASSIGN I :=
  %t1089 = load i32, ptr %i_s652
  %t1090 = add i32 0, 1
  %t1092 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1089, i32 %t1090)
  %t1093 = extractvalue {i32, i1} %t1092, 0
  %t1094 = extractvalue {i32, i1} %t1092, 1
  br i1 %t1094, label %L3256, label %L3257, !prof !0
L3256:
  br label %L3041  ; arithmetic overflow
L3257:
  store i32 %t1093, ptr %i_s652  ; assignment
  br label %L3235
L3255:
  ; -- ELSE branch
  ; [turboada-runtime.ada:2008:16]
  ; EXIT (innermost loop)
  br label %L3233  ; unconditional exit
  ; -- END IF
L3235:
  ; -- back to loop header
  br label %L3231
  ; -- END LOOP (L3233)
L3233:
  ; [turboada-runtime.ada:2010:9]
  ; IF statement
  ; -- evaluate condition
  %t1096 = load i8, ptr %after_s663, !range !9
  %t1098 = icmp ne i8 %t1096, 0
  %t1099 = xor i1 %t1098, 1
  %t1097 = zext i1 %t1099 to i8
  %t1100 = icmp ne i8 %t1097, 0
  br i1 %t1100, label %L3259, label %L3260  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3259:
  ; [turboada-runtime.ada:2010:27]
  ; RAISE constraint_error
  %t1101 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t1101)  ; raise statement
  unreachable
L3260:
  br label %L3258
  ; -- END IF
L3258:
  br label %L3197
L3207:
  br label %L3197
  ; -- END IF
L3197:
  ; [turboada-runtime.ada:2012:7]
  ; IF statement
  ; -- evaluate condition
  %t1102 = load i32, ptr %i_s652
  %t1103 = load i32, ptr %last_s653
  %t1104 = icmp sle i32 %t1102, %t1103
  %t1105 = zext i1 %t1104 to i8
  %t1106 = icmp ne i8 %t1105, 0
  br i1 %t1106, label %L3262, label %L3263  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3262:
  ; [turboada-runtime.ada:2012:25]
  ; RAISE constraint_error
  %t1107 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t1107)  ; raise statement
  unreachable
L3263:
  br label %L3261
  ; -- END IF
L3261:
  ; [turboada-runtime.ada:2013:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [turboada-runtime.ada:2014:9]
  ; VAR P : double
  store double 0x3FF0000000000000, ptr %p_s664
  ; [turboada-runtime.ada:2016:11]
  ; FOR K IN  ... LOOP
  ; -- storage for loop parameter K
  ; -- compute range bounds
  %t1109 = add i32 0, 1
  %t1110 = load i32, ptr %exp_s661
  ; -- loop.entry: no iteration at all if the range is null
  %K.range.null = icmp sgt i32 %t1109, %t1110
  br i1 %K.range.null, label %L3267, label %L3264, !prof !5  ; -> loop.exit / loop.init
L3264:
  store i32 %t1109, ptr %k_s665
  %iteration.mark.1112 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3265
L3265:
  %t1113 = load i32, ptr %k_s665
  ; [turboada-runtime.ada:2016:32]
  ; ASSIGN P :=
  %t1114 = load double, ptr %p_s664
  %t1115 = load double, ptr %base_f_s656
  %t1116 = fmul double %t1114, %t1115
  store double %t1116, ptr %p_s664  ; assignment
  br label %L3266
L3266:
  %K.at.last = icmp eq i32 %t1113, %t1110
  br i1 %K.at.last, label %L3267, label %L3268  ; -> loop.exit / loop.inc
L3268:
  %t1119 = add nsw i32 %t1113, 1
  store i32 %t1119, ptr %k_s665
  br label %L3265
L3267:
  ; [turboada-runtime.ada:2017:11]
  ; IF statement
  ; -- evaluate condition
  %t1120 = load i8, ptr %exp_neg_s662, !range !9
  %t1121 = icmp ne i8 %t1120, 0
  br i1 %t1121, label %L3270, label %L3271  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3270:
  ; [turboada-runtime.ada:2017:27]
  ; ASSIGN Mant :=
  %t1122 = load double, ptr %mant_s657
  %t1123 = load double, ptr %p_s664
  %t1125 = fcmp oeq double %t1123, 0.0
  br i1 %t1125, label %L3272, label %L3273, !prof !0
L3272:
  br label %L3041  ; float division by zero
L3273:
  %t1124 = fdiv double %t1122, %t1123
  store double %t1124, ptr %mant_s657  ; assignment
  br label %L3269
L3271:
  ; -- ELSE branch
  ; [turboada-runtime.ada:2017:50]
  ; ASSIGN Mant :=
  %t1127 = load double, ptr %mant_s657
  %t1128 = load double, ptr %p_s664
  %t1129 = fmul double %t1127, %t1128
  store double %t1129, ptr %mant_s657  ; assignment
  br label %L3269
  ; -- END IF
L3269:
  ; [turboada-runtime.ada:2019:7]
  ; IF statement
  ; -- evaluate condition
  %t1131 = load i8, ptr %neg_s654, !range !9
  %t1132 = icmp ne i8 %t1131, 0
  br i1 %t1132, label %L3275, label %L3276  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3275:
  ; [turboada-runtime.ada:2019:19]
  ; ASSIGN Mant :=
  %t1133 = load double, ptr %mant_s657
  %t1134 = fsub double 0.0, %t1133
  store double %t1134, ptr %mant_s657  ; assignment
  br label %L3274
L3276:
  br label %L3274
  ; -- END IF
L3274:
  ; [turboada-runtime.ada:2020:7]
  ; RETURN from Parse_Based_Real
  %t1136 = load double, ptr %mant_s657
  ret double %t1136
}


; ============================================================
; FUNCTION Real_Value
  ; [turboada-runtime.ada:2024:3]
; ============================================================
define linkonce_odr double @text_io__real_value_s3766005675({ptr, ptr} %p0) {
entry:
  %s_s668 = alloca {ptr, ptr}
  %dot_s669 = alloca i32
  %i_s670 = alloca i32  ; loop parameter
  %i_s671 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L3278, label %L3277, !prof !1  ; stack extent probe
L3277:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3278
L3278:
  store {ptr, ptr} %p0, ptr %s_s668
  ; [turboada-runtime.ada:2025:5]
  ; VAR Dot : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t5, ptr %dot_s669
  ; [turboada-runtime.ada:2027:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t6 = load {ptr, ptr}, ptr %s_s668
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %I.range.null, label %L3282, label %L3279, !prof !5  ; -> loop.exit / loop.init
L3279:
  store i32 %a1.first, ptr %i_s670
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3280
L3280:
  %t14 = load i32, ptr %i_s670
  ; [turboada-runtime.ada:2028:9]
  ; IF statement
  ; -- evaluate condition
  ; apply S (symbol)
  %t15 = load {ptr, ptr}, ptr %s_s668
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %t22 = load i32, ptr %i_s670
  %t23 = sext i32 %t22 to i64
  %t24 = sext i32 %a1.first.19 to i64
  %elt.offset = sub nsw i64 %t23, %t24  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t28 = add i8 0, 35
  %t29 = icmp eq i8 %a.elt, %t28
  %t30 = zext i1 %t29 to i8
  ; apply S (symbol)
  %t31 = load {ptr, ptr}, ptr %s_s668
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %a.bounds.33 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = load i32, ptr %i_s670
  %t39 = sext i32 %t38 to i64
  %t40 = sext i32 %a1.first.35 to i64
  %elt.offset.41 = sub nsw i64 %t39, %t40  ; index - A'FIRST
  %a.elt.addr.42 = getelementptr inbounds i8, ptr %a.data.32, i64 %elt.offset.41  ; &A (I)
  %a.elt.43 = load i8, ptr %a.elt.addr.42  ; A (I)
  %t44 = add i8 0, 58
  %t45 = icmp eq i8 %a.elt.43, %t44
  %t46 = zext i1 %t45 to i8
  %t48 = icmp ne i8 %t30, 0
  %t49 = icmp ne i8 %t46, 0
  %t47 = or i1 %t48, %t49
  %t50 = zext i1 %t47 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L3284, label %L3285  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3284:
  ; [turboada-runtime.ada:2028:44]
  ; RETURN from Real_Value
  ; apply Parse_Based_Real (function)
  %t52 = load {ptr, ptr}, ptr %s_s668
  %t53 = call double @text_io__parse_based_real_s3766005675({ptr, ptr} %t52)
  ret double %t53
L3285:
  br label %L3283
  ; -- END IF
L3283:
  br label %L3281
L3281:
  %I.at.last = icmp eq i32 %t14, %a1.last
  br i1 %I.at.last, label %L3282, label %L3286  ; -> loop.exit / loop.inc
L3286:
  %t55 = add nsw i32 %t14, 1
  store i32 %t55, ptr %i_s670
  br label %L3280
L3282:
  ; [turboada-runtime.ada:2030:7]
  ; FOR I IN  ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t56 = load {ptr, ptr}, ptr %s_s668
  %a.bounds.57 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null.62 = icmp sgt i32 %a1.first.59, %a1.last.61
  br i1 %I.range.null.62, label %L3290, label %L3287, !prof !5  ; -> loop.exit / loop.init
L3287:
  store i32 %a1.first.59, ptr %i_s671
  %iteration.mark.63 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L3288
L3288:
  %t64 = load i32, ptr %i_s671
  ; [turboada-runtime.ada:2031:9]
  ; IF statement
  ; -- evaluate condition
  ; apply S (symbol)
  %t65 = load {ptr, ptr}, ptr %s_s668
  %a.data.66 = extractvalue {ptr, ptr} %t65, 0
  %a.bounds.67 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = load i32, ptr %i_s671
  %t73 = sext i32 %t72 to i64
  %t74 = sext i32 %a1.first.69 to i64
  %elt.offset.75 = sub nsw i64 %t73, %t74  ; index - A'FIRST
  %a.elt.addr.76 = getelementptr inbounds i8, ptr %a.data.66, i64 %elt.offset.75  ; &A (I)
  %a.elt.77 = load i8, ptr %a.elt.addr.76  ; A (I)
  %t78 = add i8 0, 46
  %t79 = icmp eq i8 %a.elt.77, %t78
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L3292, label %L3293  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3292:
  ; [turboada-runtime.ada:2031:29]
  ; ASSIGN Dot :=
  %t82 = load i32, ptr %i_s671
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t82, ptr %dot_s669  ; assignment
  ; [turboada-runtime.ada:2031:39]
  ; EXIT (innermost loop)
  br label %L3290  ; unconditional exit
L3293:
  br label %L3291
  ; -- END IF
L3291:
  br label %L3289
L3289:
  %I.at.last.84 = icmp eq i32 %t64, %a1.last.61
  br i1 %I.at.last.84, label %L3290, label %L3294  ; -> loop.exit / loop.inc
L3294:
  %t85 = add nsw i32 %t64, 1
  store i32 %t85, ptr %i_s671
  br label %L3288
L3290:
  ; [turboada-runtime.ada:2033:7]
  ; IF statement
  ; -- evaluate condition
  %t86 = load i32, ptr %dot_s669
  %t87 = add i32 0, 0
  %t88 = icmp eq i32 %t86, %t87
  %t89 = zext i1 %t88 to i8
  %t90 = icmp ne i8 %t89, 0
  br label %Lorelse_check3298
Lorelse_check3298:
  br i1 %t90, label %Lorelse_done3297, label %Lorelse_right3296
Lorelse_right3296:
  %t91 = load i32, ptr %dot_s669
  %t93 = load {ptr, ptr}, ptr %s_s668
  %a.bounds.94 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %t97 = icmp eq i32 %t91, %a1.first.96
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br label %Lorelse_merge3299
Lorelse_merge3299:
  br label %Lorelse_done3297
Lorelse_done3297:
  %t100 = phi i1 [ true, %Lorelse_check3298 ], [ %t99, %Lorelse_merge3299 ]
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Lorelse_check3302
Lorelse_check3302:
  br i1 %t102, label %Lorelse_done3301, label %Lorelse_right3300
Lorelse_right3300:
  ; apply S (symbol)
  %t103 = load {ptr, ptr}, ptr %s_s668
  %a.data.104 = extractvalue {ptr, ptr} %t103, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %t103, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = load i32, ptr %dot_s669
  %t111 = add i32 0, 1
  %t113 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t110, i32 %t111)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L3303, label %L3304, !prof !0
L3303:
  br label %L3305
L3305:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t116)  ; arithmetic overflow
  unreachable
L3304:
  %a.last = sext i32 %t114 to i64
  %t118 = sext i32 %a1.first.107 to i64
  %t119 = sext i32 %a1.last.109 to i64
  %index.offset = sub i64 %a.last, %t118  ; index - first
  %t121 = sub i64 %t119, %t118
  %t122 = add i64 %t121, 1
  %t123 = icmp slt i64 %t122, 1
  %index.room = select i1 %t123, i64 0, i64 %t122  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L3306, label %L3307, !prof !0
L3306:
  br label %L3305  ; index check failed
L3307:
  %t126 = sext i32 %t114 to i64
  %t127 = sext i32 %a1.first.107 to i64
  %elt.offset.128 = sub nsw i64 %t126, %t127  ; index - A'FIRST
  %a.elt.addr.129 = getelementptr inbounds i8, ptr %a.data.104, i64 %elt.offset.128  ; &A (I)
  %a.elt.130 = load i8, ptr %a.elt.addr.129  ; A (I)
  %t131 = add i8 0, 48
  %t132 = icmp slt i8 %a.elt.130, %t131
  %t133 = zext i1 %t132 to i8
  %t134 = icmp ne i8 %t133, 0
  br label %Lorelse_merge3308
Lorelse_merge3308:
  br label %Lorelse_done3301
Lorelse_done3301:
  %t135 = phi i1 [ true, %Lorelse_check3302 ], [ %t134, %Lorelse_merge3308 ]
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br label %Lorelse_check3311
Lorelse_check3311:
  br i1 %t137, label %Lorelse_done3310, label %Lorelse_right3309
Lorelse_right3309:
  ; apply S (symbol)
  %t138 = load {ptr, ptr}, ptr %s_s668
  %a.data.139 = extractvalue {ptr, ptr} %t138, 0
  %a.bounds.140 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = load i32, ptr %dot_s669
  %t146 = add i32 0, 1
  %t148 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t145, i32 %t146)
  %t149 = extractvalue {i32, i1} %t148, 0
  %t150 = extractvalue {i32, i1} %t148, 1
  br i1 %t150, label %L3312, label %L3313, !prof !0
L3312:
  br label %L3305  ; arithmetic overflow
L3313:
  %a.last.151 = sext i32 %t149 to i64
  %t152 = sext i32 %a1.first.142 to i64
  %t153 = sext i32 %a1.last.144 to i64
  %index.offset.154 = sub i64 %a.last.151, %t152  ; index - first
  %t155 = sub i64 %t153, %t152
  %t156 = add i64 %t155, 1
  %t157 = icmp slt i64 %t156, 1
  %index.room.158 = select i1 %t157, i64 0, i64 %t156  ; the elements
  %index.outside.159 = icmp uge i64 %index.offset.154, %index.room.158
  br i1 %index.outside.159, label %L3314, label %L3315, !prof !0
L3314:
  br label %L3305  ; index check failed
L3315:
  %t160 = sext i32 %t149 to i64
  %t161 = sext i32 %a1.first.142 to i64
  %elt.offset.162 = sub nsw i64 %t160, %t161  ; index - A'FIRST
  %a.elt.addr.163 = getelementptr inbounds i8, ptr %a.data.139, i64 %elt.offset.162  ; &A (I)
  %a.elt.164 = load i8, ptr %a.elt.addr.163  ; A (I)
  %t165 = add i8 0, 57
  %t166 = icmp sgt i8 %a.elt.164, %t165
  %t167 = zext i1 %t166 to i8
  %t168 = icmp ne i8 %t167, 0
  br label %Lorelse_merge3316
Lorelse_merge3316:
  br label %Lorelse_done3310
Lorelse_done3310:
  %t169 = phi i1 [ true, %Lorelse_check3311 ], [ %t168, %Lorelse_merge3316 ]
  %t170 = zext i1 %t169 to i8
  %t171 = icmp ne i8 %t170, 0
  br label %Lorelse_check3319
Lorelse_check3319:
  br i1 %t171, label %Lorelse_done3318, label %Lorelse_right3317
Lorelse_right3317:
  %t172 = load i32, ptr %dot_s669
  %t174 = load {ptr, ptr}, ptr %s_s668
  %a.bounds.175 = extractvalue {ptr, ptr} %t174, 1
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t178 = icmp eq i32 %t172, %a1.last.177
  %t179 = zext i1 %t178 to i8
  %t180 = icmp ne i8 %t179, 0
  br label %Lorelse_merge3320
Lorelse_merge3320:
  br label %Lorelse_done3318
Lorelse_done3318:
  %t181 = phi i1 [ true, %Lorelse_check3319 ], [ %t180, %Lorelse_merge3320 ]
  %t182 = zext i1 %t181 to i8
  %t183 = icmp ne i8 %t182, 0
  br label %Lorelse_check3323
Lorelse_check3323:
  br i1 %t183, label %Lorelse_done3322, label %Lorelse_right3321
Lorelse_right3321:
  ; apply S (symbol)
  %t184 = load {ptr, ptr}, ptr %s_s668
  %a.data.185 = extractvalue {ptr, ptr} %t184, 0
  %a.bounds.186 = extractvalue {ptr, ptr} %t184, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = load i32, ptr %dot_s669
  %t192 = add i32 0, 1
  %t194 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t191, i32 %t192)
  %t195 = extractvalue {i32, i1} %t194, 0
  %t196 = extractvalue {i32, i1} %t194, 1
  br i1 %t196, label %L3324, label %L3325, !prof !0
L3324:
  br label %L3305  ; arithmetic overflow
L3325:
  %a.last.197 = sext i32 %t195 to i64
  %t198 = sext i32 %a1.first.188 to i64
  %t199 = sext i32 %a1.last.190 to i64
  %index.offset.200 = sub i64 %a.last.197, %t198  ; index - first
  %t201 = sub i64 %t199, %t198
  %t202 = add i64 %t201, 1
  %t203 = icmp slt i64 %t202, 1
  %index.room.204 = select i1 %t203, i64 0, i64 %t202  ; the elements
  %index.outside.205 = icmp uge i64 %index.offset.200, %index.room.204
  br i1 %index.outside.205, label %L3326, label %L3327, !prof !0
L3326:
  br label %L3305  ; index check failed
L3327:
  %t206 = sext i32 %t195 to i64
  %t207 = sext i32 %a1.first.188 to i64
  %elt.offset.208 = sub nsw i64 %t206, %t207  ; index - A'FIRST
  %a.elt.addr.209 = getelementptr inbounds i8, ptr %a.data.185, i64 %elt.offset.208  ; &A (I)
  %a.elt.210 = load i8, ptr %a.elt.addr.209  ; A (I)
  %t211 = add i8 0, 48
  %t212 = icmp slt i8 %a.elt.210, %t211
  %t213 = zext i1 %t212 to i8
  %t214 = icmp ne i8 %t213, 0
  br label %Lorelse_merge3328
Lorelse_merge3328:
  br label %Lorelse_done3322
Lorelse_done3322:
  %t215 = phi i1 [ true, %Lorelse_check3323 ], [ %t214, %Lorelse_merge3328 ]
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br label %Lorelse_check3331
Lorelse_check3331:
  br i1 %t217, label %Lorelse_done3330, label %Lorelse_right3329
Lorelse_right3329:
  ; apply S (symbol)
  %t218 = load {ptr, ptr}, ptr %s_s668
  %a.data.219 = extractvalue {ptr, ptr} %t218, 0
  %a.bounds.220 = extractvalue {ptr, ptr} %t218, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.224 = load i32, ptr %a1.last.addr.223
  %t225 = load i32, ptr %dot_s669
  %t226 = add i32 0, 1
  %t228 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t225, i32 %t226)
  %t229 = extractvalue {i32, i1} %t228, 0
  %t230 = extractvalue {i32, i1} %t228, 1
  br i1 %t230, label %L3332, label %L3333, !prof !0
L3332:
  br label %L3305  ; arithmetic overflow
L3333:
  %a.last.231 = sext i32 %t229 to i64
  %t232 = sext i32 %a1.first.222 to i64
  %t233 = sext i32 %a1.last.224 to i64
  %index.offset.234 = sub i64 %a.last.231, %t232  ; index - first
  %t235 = sub i64 %t233, %t232
  %t236 = add i64 %t235, 1
  %t237 = icmp slt i64 %t236, 1
  %index.room.238 = select i1 %t237, i64 0, i64 %t236  ; the elements
  %index.outside.239 = icmp uge i64 %index.offset.234, %index.room.238
  br i1 %index.outside.239, label %L3334, label %L3335, !prof !0
L3334:
  br label %L3305  ; index check failed
L3335:
  %t240 = sext i32 %t229 to i64
  %t241 = sext i32 %a1.first.222 to i64
  %elt.offset.242 = sub nsw i64 %t240, %t241  ; index - A'FIRST
  %a.elt.addr.243 = getelementptr inbounds i8, ptr %a.data.219, i64 %elt.offset.242  ; &A (I)
  %a.elt.244 = load i8, ptr %a.elt.addr.243  ; A (I)
  %t245 = add i8 0, 57
  %t246 = icmp sgt i8 %a.elt.244, %t245
  %t247 = zext i1 %t246 to i8
  %t248 = icmp ne i8 %t247, 0
  br label %Lorelse_merge3336
Lorelse_merge3336:
  br label %Lorelse_done3330
Lorelse_done3330:
  %t249 = phi i1 [ true, %Lorelse_check3331 ], [ %t248, %Lorelse_merge3336 ]
  %t250 = zext i1 %t249 to i8
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L3337, label %L3338  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L3337:
  ; [turboada-runtime.ada:2037:9]
  ; RAISE text_io__data_error
  %t252 = ptrtoint ptr @__exc.text_io__data_error to i64
  call void @__ada_raise(i64 %t252)  ; raise statement
  unreachable
L3338:
  br label %L3295
  ; -- END IF
L3295:
  ; [turboada-runtime.ada:2039:7]
  ; RETURN from Real_Value
  ; apply Decimal_Real_Value (function)
  %t253 = load {ptr, ptr}, ptr %s_s668
  %t254 = call double @__ada_float_value({ptr, ptr} %t253)
  ret double %t254
}


; Package body elaboration
define linkonce_odr void @text_io___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L3340, label %L3339, !prof !1  ; stack extent probe
L3339:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3340
L3340:
  ; elaborate Initialized
  store i8 0, ptr @text_io__initialized
  ; elaborate Null_Address
  store i64 0, ptr @text_io__null_address
  store i1 true, ptr @text_io__c_fwrite_s3823014960.elab  ; C_Fwrite body elaborated
  store i1 true, ptr @text_io__c_ftell_s3478564698.elab  ; C_Ftell body elaborated
  store i1 true, ptr @text_io__c_fseek_s2688204228.elab  ; C_Fseek body elaborated
  store i1 true, ptr @text_io__c_memchr_s2321037573.elab  ; C_Memchr body elaborated
  store i1 true, ptr @text_io__c_strlen_s3478564698.elab  ; C_Strlen body elaborated
  store i1 true, ptr @text_io__create_s3126654196.elab  ; Create body elaborated
  store i1 true, ptr @text_io__open_s3126654196.elab  ; Open body elaborated
  store i1 true, ptr @text_io__close_s3198298725.elab  ; Close body elaborated
  store i1 true, ptr @text_io__delete_s3198298725.elab  ; Delete body elaborated
  store i1 true, ptr @text_io__reset_s3426128404.elab  ; Reset body elaborated
  store i1 true, ptr @text_io__reset_s3198298725.elab  ; Reset body elaborated
  store i1 true, ptr @text_io__mode_s4089074622.elab  ; Mode body elaborated
  store i1 true, ptr @text_io__name_s3560546357.elab  ; Name body elaborated
  store i1 true, ptr @text_io__form_s3560546357.elab  ; Form body elaborated
  store i1 true, ptr @text_io__is_open_s2501626704.elab  ; Is_Open body elaborated
  store i1 true, ptr @text_io__set_input_s3198298725.elab  ; Set_Input body elaborated
  store i1 true, ptr @text_io__set_output_s3198298725.elab  ; Set_Output body elaborated
  store i1 true, ptr @text_io__set_error_s3198298725.elab  ; Set_Error body elaborated
  store i1 true, ptr @text_io__standard_input_s2606581701.elab  ; Standard_Input body elaborated
  store i1 true, ptr @text_io__standard_output_s2606581701.elab  ; Standard_Output body elaborated
  store i1 true, ptr @text_io__standard_error_s2606581701.elab  ; Standard_Error body elaborated
  store i1 true, ptr @text_io__current_input_s2606581701.elab  ; Current_Input body elaborated
  store i1 true, ptr @text_io__current_output_s2606581701.elab  ; Current_Output body elaborated
  store i1 true, ptr @text_io__current_error_s2606581701.elab  ; Current_Error body elaborated
  store i1 true, ptr @text_io__flush_s3198298725.elab  ; Flush body elaborated
  store i1 true, ptr @text_io__flush_s3825267641.elab  ; Flush body elaborated
  store i1 true, ptr @text_io__set_line_length_s3628503823.elab  ; Set_Line_Length body elaborated
  store i1 true, ptr @text_io__set_line_length_s3417719477.elab  ; Set_Line_Length body elaborated
  store i1 true, ptr @text_io__set_page_length_s3628503823.elab  ; Set_Page_Length body elaborated
  store i1 true, ptr @text_io__set_page_length_s3417719477.elab  ; Set_Page_Length body elaborated
  store i1 true, ptr @text_io__line_length_s2523414985.elab  ; Line_Length body elaborated
  store i1 true, ptr @text_io__line_length_s2492836565.elab  ; Line_Length body elaborated
  store i1 true, ptr @text_io__page_length_s2523414985.elab  ; Page_Length body elaborated
  store i1 true, ptr @text_io__page_length_s2492836565.elab  ; Page_Length body elaborated
  store i1 true, ptr @text_io__raw_put_s3593564459.elab  ; Raw_Put body elaborated
  store i1 true, ptr @text_io__new_line_s3628503823.elab  ; New_Line body elaborated
  store i1 true, ptr @text_io__new_line_s3417719477.elab  ; New_Line body elaborated
  store i1 true, ptr @text_io__skip_line_s3628503823.elab  ; Skip_Line body elaborated
  store i1 true, ptr @text_io__skip_line_s3417719477.elab  ; Skip_Line body elaborated
  store i1 true, ptr @text_io__end_of_line_s2501626704.elab  ; End_Of_Line body elaborated
  store i1 true, ptr @text_io__end_of_line_s2215151940.elab  ; End_Of_Line body elaborated
  store i1 true, ptr @text_io__new_page_s3198298725.elab  ; New_Page body elaborated
  store i1 true, ptr @text_io__new_page_s3825267641.elab  ; New_Page body elaborated
  store i1 true, ptr @text_io__skip_page_s3198298725.elab  ; Skip_Page body elaborated
  store i1 true, ptr @text_io__skip_page_s3825267641.elab  ; Skip_Page body elaborated
  store i1 true, ptr @text_io__end_of_page_s2501626704.elab  ; End_Of_Page body elaborated
  store i1 true, ptr @text_io__end_of_page_s2215151940.elab  ; End_Of_Page body elaborated
  store i1 true, ptr @text_io__end_of_file_s2501626704.elab  ; End_Of_File body elaborated
  store i1 true, ptr @text_io__end_of_file_s2215151940.elab  ; End_Of_File body elaborated
  store i1 true, ptr @text_io__set_col_s3628503823.elab  ; Set_Col body elaborated
  store i1 true, ptr @text_io__set_col_s3417719477.elab  ; Set_Col body elaborated
  store i1 true, ptr @text_io__set_line_s3628503823.elab  ; Set_Line body elaborated
  store i1 true, ptr @text_io__set_line_s3417719477.elab  ; Set_Line body elaborated
  store i1 true, ptr @text_io__col_s2523414985.elab  ; Col body elaborated
  store i1 true, ptr @text_io__col_s2492836565.elab  ; Col body elaborated
  store i1 true, ptr @text_io__line_s2523414985.elab  ; Line body elaborated
  store i1 true, ptr @text_io__line_s2492836565.elab  ; Line body elaborated
  store i1 true, ptr @text_io__page_s2523414985.elab  ; Page body elaborated
  store i1 true, ptr @text_io__page_s2492836565.elab  ; Page body elaborated
  store i1 true, ptr @text_io__get_s2718081009.elab  ; Get body elaborated
  store i1 true, ptr @text_io__get_s3124822967.elab  ; Get body elaborated
  store i1 true, ptr @text_io__put_s2718081009.elab  ; Put body elaborated
  store i1 true, ptr @text_io__put_s3124822967.elab  ; Put body elaborated
  store i1 true, ptr @text_io__get_s3628167831.elab  ; Get body elaborated
  store i1 true, ptr @text_io__get_s3583055905.elab  ; Get body elaborated
  store i1 true, ptr @text_io__put_s3628167831.elab  ; Put body elaborated
  store i1 true, ptr @text_io__put_s3583055905.elab  ; Put body elaborated
  store i1 true, ptr @text_io__get_line_s2243436098.elab  ; Get_Line body elaborated
  store i1 true, ptr @text_io__get_line_s3665665662.elab  ; Get_Line body elaborated
  store i1 true, ptr @text_io__put_line_s3628167831.elab  ; Put_Line body elaborated
  store i1 true, ptr @text_io__put_line_s3583055905.elab  ; Put_Line body elaborated
  store i1 true, ptr @text_io__integer_io.elab  ; Integer_IO body elaborated
  store i1 true, ptr @text_io__modular_io.elab  ; Modular_IO body elaborated
  store i1 true, ptr @text_io__float_io.elab  ; Float_IO body elaborated
  store i1 true, ptr @text_io__fixed_io.elab  ; Fixed_IO body elaborated
  store i1 true, ptr @text_io__enumeration_io.elab  ; Enumeration_IO body elaborated
  ; [turboada-runtime.ada:2491:3]
  ; CALL Init_Standard_Files
  ; apply Init_Standard_Files (procedure)
  call void @text_io__init_standard_files_s3825267641()
  ; [turboada-runtime.ada:2492:3]
  ; ASSIGN Initialized :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr @text_io__initialized  ; assignment
  store i1 true, ptr @text_io.elab  ; Text_IO body elaborated
  ret void
}

declare i32 @fputc(i32, i64)
declare i32 @fgetc(i64)
declare i64 @fwrite(i64, i64, i64, i64)
declare i32 @fflush(i64)
declare i64 @ftell(i64)
declare i32 @fseek(i64, i64, i32)

; String constants
@text_io.elab = linkonce_odr global i1 false
@text_io__close_s3198298725.elab = linkonce_odr global i1 false
@text_io__col_s2523414985.elab = linkonce_odr global i1 false
@text_io__col_s2492836565.elab = linkonce_odr global i1 false
@text_io__create_s3126654196.elab = linkonce_odr global i1 false
@text_io__current_error_s2606581701.elab = linkonce_odr global i1 false
@text_io__current_input_s2606581701.elab = linkonce_odr global i1 false
@text_io__current_output_s2606581701.elab = linkonce_odr global i1 false
@text_io__delete_s3198298725.elab = linkonce_odr global i1 false
@text_io__end_of_file_s2501626704.elab = linkonce_odr global i1 false
@text_io__end_of_file_s2215151940.elab = linkonce_odr global i1 false
@text_io__end_of_line_s2501626704.elab = linkonce_odr global i1 false
@text_io__end_of_line_s2215151940.elab = linkonce_odr global i1 false
@text_io__end_of_page_s2501626704.elab = linkonce_odr global i1 false
@text_io__end_of_page_s2215151940.elab = linkonce_odr global i1 false
@text_io__flush_s3198298725.elab = linkonce_odr global i1 false
@text_io__flush_s3825267641.elab = linkonce_odr global i1 false
@text_io__form_s3560546357.elab = linkonce_odr global i1 false
@text_io__get_s2718081009.elab = linkonce_odr global i1 false
@text_io__get_s3628167831.elab = linkonce_odr global i1 false
@text_io__get_s3124822967.elab = linkonce_odr global i1 false
@text_io__get_s3583055905.elab = linkonce_odr global i1 false
@text_io__get_line_s2243436098.elab = linkonce_odr global i1 false
@text_io__get_line_s3665665662.elab = linkonce_odr global i1 false
@text_io__is_open_s2501626704.elab = linkonce_odr global i1 false
@text_io__line_s2523414985.elab = linkonce_odr global i1 false
@text_io__line_s2492836565.elab = linkonce_odr global i1 false
@text_io__line_length_s2523414985.elab = linkonce_odr global i1 false
@text_io__line_length_s2492836565.elab = linkonce_odr global i1 false
@text_io__mode_s4089074622.elab = linkonce_odr global i1 false
@text_io__name_s3560546357.elab = linkonce_odr global i1 false
@text_io__new_line_s3628503823.elab = linkonce_odr global i1 false
@text_io__new_line_s3417719477.elab = linkonce_odr global i1 false
@text_io__new_page_s3198298725.elab = linkonce_odr global i1 false
@text_io__new_page_s3825267641.elab = linkonce_odr global i1 false
@text_io__open_s3126654196.elab = linkonce_odr global i1 false
@text_io__page_s2523414985.elab = linkonce_odr global i1 false
@text_io__page_s2492836565.elab = linkonce_odr global i1 false
@text_io__page_length_s2523414985.elab = linkonce_odr global i1 false
@text_io__page_length_s2492836565.elab = linkonce_odr global i1 false
@text_io__put_s2718081009.elab = linkonce_odr global i1 false
@text_io__put_s3628167831.elab = linkonce_odr global i1 false
@text_io__put_s3124822967.elab = linkonce_odr global i1 false
@text_io__put_s3583055905.elab = linkonce_odr global i1 false
@text_io__put_line_s3628167831.elab = linkonce_odr global i1 false
@text_io__put_line_s3583055905.elab = linkonce_odr global i1 false
@text_io__reset_s3198298725.elab = linkonce_odr global i1 false
@text_io__reset_s3426128404.elab = linkonce_odr global i1 false
@text_io__set_col_s3628503823.elab = linkonce_odr global i1 false
@text_io__set_col_s3417719477.elab = linkonce_odr global i1 false
@text_io__set_error_s3198298725.elab = linkonce_odr global i1 false
@text_io__set_input_s3198298725.elab = linkonce_odr global i1 false
@text_io__set_line_s3628503823.elab = linkonce_odr global i1 false
@text_io__set_line_s3417719477.elab = linkonce_odr global i1 false
@text_io__set_line_length_s3628503823.elab = linkonce_odr global i1 false
@text_io__set_line_length_s3417719477.elab = linkonce_odr global i1 false
@text_io__set_output_s3198298725.elab = linkonce_odr global i1 false
@text_io__set_page_length_s3628503823.elab = linkonce_odr global i1 false
@text_io__set_page_length_s3417719477.elab = linkonce_odr global i1 false
@text_io__skip_line_s3628503823.elab = linkonce_odr global i1 false
@text_io__skip_line_s3417719477.elab = linkonce_odr global i1 false
@text_io__skip_page_s3198298725.elab = linkonce_odr global i1 false
@text_io__skip_page_s3825267641.elab = linkonce_odr global i1 false
@text_io__standard_error_s2606581701.elab = linkonce_odr global i1 false
@text_io__standard_input_s2606581701.elab = linkonce_odr global i1 false
@text_io__standard_output_s2606581701.elab = linkonce_odr global i1 false
@text_io__integer_io.elab = linkonce_odr global i1 false
@text_io__modular_io.elab = linkonce_odr global i1 false
@text_io__float_io.elab = linkonce_odr global i1 false
@text_io__fixed_io.elab = linkonce_odr global i1 false
@text_io__enumeration_io.elab = linkonce_odr global i1 false
@text_io__c_fwrite_s3823014960.elab = linkonce_odr global i1 false
@text_io__c_ftell_s3478564698.elab = linkonce_odr global i1 false
@text_io__c_fseek_s2688204228.elab = linkonce_odr global i1 false
@text_io__c_memchr_s2321037573.elab = linkonce_odr global i1 false
@text_io__c_strlen_s3478564698.elab = linkonce_odr global i1 false
@text_io__raw_put_s3593564459.elab = linkonce_odr global i1 false
@is_dig_s520.elab = linkonce_odr global i1 false
@is_ext_s522.elab = linkonce_odr global i1 false
@skip_digits_s524.elab = linkonce_odr global i1 false
@skip_extended_s527.elab = linkonce_odr global i1 false
@match_s529.elab = linkonce_odr global i1 false
@store_s549.elab = linkonce_odr global i1 false
@load_char_s551.elab = linkonce_odr global i1 false
@load_digits_s556.elab = linkonce_odr global i1 false
@load_extended_s560.elab = linkonce_odr global i1 false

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
  br i1 %stack.fits, label %L3760, label %L3759, !prof !1  ; stack extent probe
L3759:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L3760
L3760:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L3762, label %L3761, !prof !1
L3761:
  br label %L3763
L3763:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L3762:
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
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i8 0, i8 65}
!9 = !{i8 0, i8 2}
!10 = !{i32 14, i32 17}
!11 = !{i32 0, i32 -2147483648}
!12 = !{i8 0, i8 3}
!13 = !{i32 4, i32 100}
!14 = !{i16 0, i16 -32768}
!15 = !{i16 1, i16 -32768}
!16 = !{i8 0, i8 -128}
!17 = !{i64 0, i64 9007199254740993}
