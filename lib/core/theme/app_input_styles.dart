import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_styles.dart';
import 'app_text_sizes.dart';

/// يجمع تنسيق الإطار والعنوان والخلفية لجميع مربعات الإدخال.
class AppInputStyles {
  AppInputStyles._();

  static const double fieldHeight = AppStyles.controlHeight;
  static const double borderRadius = AppStyles.controlRadius;

  /// يحدد تنسيق القيمة المعروضة داخل حقول اختيار التاريخ.
  static const TextStyle dateValueText = TextStyle(
    color: AppColors.textPrimary,
    fontSize: AppTextSizes.input,
    fontWeight: FontWeight.w700,
  );

  /// ينشئ زخرفة الحقل مع دعم حالة الخطأ.
  static InputDecoration decoration({
    required String label,
    String? hint,
    bool error = false,
  }) {
    final borderColor = error ? AppColors.error : AppStyles.inputBorder;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(
        color: borderColor,
        width: error ? AppStyles.inputErrorBorderWidth : AppStyles.inputBorderWidth,
      ),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      filled: true,
      fillColor: AppStyles.inputBackground,
      constraints: const BoxConstraints(minHeight: fieldHeight),
      contentPadding: AppStyles.inputPadding,
      labelStyle: const TextStyle(
        color: AppStyles.inputLabel,
        fontSize: AppTextSizes.input,
        fontWeight: FontWeight.w400,
      ),
      hintStyle: const TextStyle(
        color: AppStyles.inputHint,
        fontSize: AppTextSizes.input,
        letterSpacing: 0,
      ),
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: AppStyles.inputFocusBorderWidth,
        ),
      ),
      errorBorder: border.copyWith(
        borderSide: const BorderSide(
          color: AppColors.error,
          width: AppStyles.inputErrorBorderWidth,
        ),
      ),
      focusedErrorBorder: border.copyWith(
        borderSide: const BorderSide(
          color: AppColors.error,
          width: AppStyles.inputErrorBorderWidth,
        ),
      ),
    );
  }

  /// يعيد نمط النص نفسه لحقل كلمة المرور الرقمي أو النصي.
  static TextStyle passwordTextStyle({required bool numeric}) =>
      inputText.copyWith(
        fontSize: numeric ? AppStyles.numericPasswordFontSize : inputText.fontSize,
        letterSpacing: numeric ? AppStyles.numericPasswordLetterSpacing : 0,
      );

  /// ينشئ زخرفة كلمة المرور مع إخفاء عداد الأحرف.
  static InputDecoration passwordDecoration({
    required String label,
    required int? digitCount,
    bool error = false,
  }) {
    final numeric = digitCount != null;
    return decoration(
      label: label,
      hint: numeric
          ? List<String>.filled(digitCount, '●').join('  ')
          : 'أدخل كلمة المرور',
      error: error,
    ).copyWith(
      counterText: '',
      hintStyle: numeric
          ? const TextStyle(
              color: AppStyles.inputHint,
              fontSize: AppStyles.numericPasswordHintFontSize,
              letterSpacing: AppStyles.numericPasswordLetterSpacing,
            )
          : null,
    );
  }

  static const TextStyle inputText = TextStyle(
    color: AppStyles.inputText,
    fontSize: AppTextSizes.input,
    fontWeight: FontWeight.w700,
  );
}