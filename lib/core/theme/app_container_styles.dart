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
        border: Border.all(color: AppStyles.authCardBorder),
        boxShadow: const [
          BoxShadow(
            color: AppStyles.authCardShadow,
            blurRadius: AppStyles.authCardShadowBlur,
            offset: AppStyles.authCardShadowOffset,
          ),
        ],
      );
}