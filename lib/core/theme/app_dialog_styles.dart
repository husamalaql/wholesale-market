import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text_sizes.dart';

/// التنسيق الموحد لنوافذ الرسائل وأزرارها.
class AppDialogStyles {
  AppDialogStyles._();
  static const EdgeInsets contentPadding = EdgeInsets.fromLTRB(22, 18, 22, 8);
  static TextStyle get title => const TextStyle(
        color: AppColors.textPrimary,
        fontSize: AppTextSizes.dialogTitle,
        fontWeight: FontWeight.w700,
      );
  static TextStyle get body => const TextStyle(
        color: AppColors.textSecondary,
        fontSize: AppTextSizes.dialogBody,
        height: 1.6,
      );
  static ButtonStyle action(Color color) => ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: AppColors.white,
        elevation: 0,
        textStyle: const TextStyle(
          fontSize: AppTextSizes.dialogButton,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );
}
