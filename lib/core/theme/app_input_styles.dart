import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text_sizes.dart';

/// يجمع تنسيق الإطار والعنوان والخلفية لجميع مربعات الإدخال.
class AppInputStyles {
  AppInputStyles._();

  static const double fieldHeight = 56;
  static const double borderRadius = 12;

  /// يحدد تنسيق القيمة المعروضة داخل حقول اختيار التاريخ.
  static const TextStyle dateValueText = TextStyle(
    color: AppColors.textPrimary,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static InputDecoration decoration({
    required String label,
    String? hint,
    bool error = false,
  }) {
    final borderColor = error ? AppColors.error : const Color(0xFF718178);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(color: borderColor, width: error ? 1.9 : 1.45),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      filled: true,
      fillColor: const Color(0xFFF1F4F2),
      constraints: const BoxConstraints(minHeight: fieldHeight),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
      labelStyle: const TextStyle(
        color: Color(0xFF8A9690),
        fontSize: AppTextSizes.input,
        fontWeight: FontWeight.w400,
      ),
      hintStyle: const TextStyle(
        color: Color(0xFFB8C2BC),
        fontSize: AppTextSizes.input,
        letterSpacing: 0,
      ),
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: AppColors.primary, width: 2.1),
      ),
      errorBorder: border.copyWith(
        borderSide: const BorderSide(color: AppColors.error, width: 1.8),
      ),
      focusedErrorBorder: border.copyWith(
        borderSide: const BorderSide(color: AppColors.error, width: 1.8),
      ),
    );
  }

  static const TextStyle inputText = TextStyle(
    color: Color(0xFF111111),
    fontSize: AppTextSizes.input,
    fontWeight: FontWeight.w700,
  );
}
