import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_styles.dart';
import 'app_text_sizes.dart';

/// يحدد المقاسات والزوايا الموحدة لأزرار التطبيق.
class AppButtonStyles {
  AppButtonStyles._();

  static const double controlHeight = AppStyles.controlHeight;
  static const double borderRadius = AppStyles.controlRadius;

  /// النمط القياسي للأزرار الإجرائية مع لون اختياري لحالة الضغط.
  static ButtonStyle primary(Color color, {Color? pressedColor}) =>
      ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: AppColors.white,
        disabledBackgroundColor: color.withValues(alpha: AppStyles.buttonDisabledOpacity),
        disabledForegroundColor: Colors.white70,
        minimumSize: const Size.fromHeight(controlHeight),
        elevation: AppStyles.buttonElevation,
        padding: AppStyles.buttonPadding,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        textStyle: const TextStyle(
          fontSize: AppTextSizes.button,
          fontWeight: AppStyles.mediumWeight,
        ),
      ).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return pressedColor ?? color;
          }
          if (states.contains(WidgetState.disabled)) {
            return color.withValues(alpha: AppStyles.buttonDisabledOpacity);
          }
          return color;
        }),
      );

  /// نمط الأزرار المحددة بإطار، مع الحفاظ على ارتفاع موحد.
  static ButtonStyle outlined({
    Color foregroundColor = AppColors.textPrimary,
    Color backgroundColor = AppStyles.inputBackground,
    Color borderColor = AppStyles.inputBorder,
  }) =>
      OutlinedButton.styleFrom(
        foregroundColor: foregroundColor,
        backgroundColor: backgroundColor,
        minimumSize: const Size.fromHeight(controlHeight),
        padding: AppStyles.buttonPadding,
        side: BorderSide(
          color: borderColor,
          width: AppStyles.buttonBorderWidth,
        ),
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
        minimumSize: const Size.fromHeight(AppStyles.homeButtonHeight),
        elevation: AppStyles.buttonElevation,
        padding: AppStyles.buttonPadding,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        textStyle: const TextStyle(
          fontSize: AppTextSizes.button,
          fontWeight: FontWeight.w600,
        ),
      );
}