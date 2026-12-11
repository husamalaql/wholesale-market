import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text_sizes.dart';

/// يجمع تنسيق الإطار والعنوان والخلفية لجميع مربعات الإدخال.
class AppInputStyles {
  AppInputStyles._();

  static InputDecoration decoration({
    required String label,
    String? hint,
    bool error = false,
  }) {
    final borderColor = error ? AppColors.error : AppColors.primary;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: borderColor, width: error ? 1.8 : 1.2),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      filled: true,
      fillColor: borderColor.withValues(alpha: 0.035),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      labelStyle: TextStyle(
        color: borderColor,
        fontSize: AppTextSizes.input,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: const TextStyle(
        color: Color(0xFFB8C2BC),
        fontSize: AppTextSizes.input,
        letterSpacing: 1.2,
      ),
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: borderColor, width: 1.8),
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
    color: AppColors.textPrimary,
    fontSize: AppTextSizes.input,
    fontWeight: FontWeight.w500,
  );
}
