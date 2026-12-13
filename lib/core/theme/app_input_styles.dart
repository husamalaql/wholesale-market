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
    final borderColor = error ? AppColors.error : const Color(0xFF718178);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: borderColor, width: error ? 1.9 : 1.45),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      filled: true,
      fillColor: const Color(0xFFF1F4F2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      labelStyle: TextStyle(
        color: const Color(0xFF8A9690),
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
        borderSide: BorderSide(color: AppColors.primary, width: 2.1),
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
    color: const Color(0xFF111111),
    fontSize: AppTextSizes.input,
    fontWeight: FontWeight.w700,
  );
}
