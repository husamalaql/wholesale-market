import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text_sizes.dart';

/// يحدد المقاسات والزوايا الموحدة لأزرار التطبيق.
class AppButtonStyles {
  AppButtonStyles._();

  static const double controlHeight = 56;
  static const double borderRadius = 12;

  /// النمط القياسي للأزرار الإجرائية في صفحات التطبيق.
  static ButtonStyle primary(Color color) => ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: AppColors.white,
        disabledBackgroundColor: color.withValues(alpha: .35),
        disabledForegroundColor: Colors.white70,
        minimumSize: const Size.fromHeight(controlHeight),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        textStyle: const TextStyle(
          fontSize: AppTextSizes.button,
          fontWeight: FontWeight.w600,
        ),
      );

  /// نمط الأزرار المحددة بإطار، مع الحفاظ على ارتفاع موحد.
  static ButtonStyle outlined({
    Color foregroundColor = AppColors.textPrimary,
    Color backgroundColor = const Color(0xFFF1F4F2),
    Color borderColor = const Color(0xFF87968E),
  }) =>
      OutlinedButton.styleFrom(
        foregroundColor: foregroundColor,
        backgroundColor: backgroundColor,
        minimumSize: const Size.fromHeight(controlHeight),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        side: BorderSide(color: borderColor, width: 1.3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        textStyle: const TextStyle(
          fontSize: AppTextSizes.button,
          fontWeight: FontWeight.w600,
        ),
      );

  /// يحتفظ بمظهر أزرار لوحة الصفحة الرئيسية بعيداً عن النمط القياسي.
  static ButtonStyle homePrimary(Color color) => ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: AppColors.white,
        minimumSize: const Size.fromHeight(50),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontSize: AppTextSizes.button,
          fontWeight: FontWeight.w600,
        ),
      );
}
