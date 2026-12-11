import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text_sizes.dart';

/// يحدد قياسات وألوان وتفاصيل نافذة الرسائل المشتركة.
class AppDialogStyles {
  AppDialogStyles._();

  static const EdgeInsets panelPadding = EdgeInsets.fromLTRB(16, 18, 16, 14);
  static const double panelRadius = 14;
  static const double maxWidth = 390;
  static const double topOffset = 25;
  static const double actionHeight = 51;

  static BoxDecoration get panelDecoration => BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: const Color(0xFFdce4ee)),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(panelRadius),
        ),
      );

  static TextStyle get title => const TextStyle(
        color: Color(0xFF1d2b42),
        fontSize: AppTextSizes.dialogTitle,
        fontWeight: FontWeight.w800,
      );

  static TextStyle get body => const TextStyle(
        color: Color(0xFF4c5c72),
        fontSize: AppTextSizes.dialogBody,
        fontWeight: FontWeight.w600,
        height: 1.85,
      );

  static TextStyle get secondaryAction => const TextStyle(
        color: Color(0xFF536176),
        fontSize: AppTextSizes.dialogButton,
        fontWeight: FontWeight.w800,
      );

  static Color actionColor(Color color) => color;
}
