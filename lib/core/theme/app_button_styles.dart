import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text_sizes.dart';

/// النمط المشترك لزر التحديث مع دعم تغيير اللون حسب الحالة.
class AppButtonStyles {
  AppButtonStyles._();
  static ButtonStyle primary(Color color) => ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: AppColors.white,
        minimumSize: const Size.fromHeight(50),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontSize: AppTextSizes.button,
          fontWeight: FontWeight.w600,
        ),
      );
}
