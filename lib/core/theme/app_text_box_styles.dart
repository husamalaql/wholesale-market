import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text_sizes.dart';

/// أنماط النصوص المعروضة داخل عناصر الواجهة.
class AppTextBoxStyles {
  AppTextBoxStyles._();

  static TextStyle get version => const TextStyle(
        fontSize: AppTextSizes.version,
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w500,
      );
}