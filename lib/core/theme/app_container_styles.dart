import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_styles.dart';

/// يحدد الشكل الموحد للحاويات التي تضم نماذج التسجيل والدخول.
class AppContainerStyles {
  AppContainerStyles._();

  static const double controlRadius = AppStyles.authCardRadius;

  static BoxDecoration get authCard => BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.32)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      );
}