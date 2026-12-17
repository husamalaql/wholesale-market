import 'package:flutter/material.dart';

import 'app_colors.dart';

enum ToastType { info, success, warning, error }

/// يحدد ألوان رسائل Toast حسب نوع الرسالة.
class AppToastStyles {
  AppToastStyles._();

  static Color background(ToastType type) {
    switch (type) {
      case ToastType.info:
        return AppColors.info;
      case ToastType.success:
        return AppColors.success;
      case ToastType.warning:
        return AppColors.warning;
      case ToastType.error:
        return AppColors.error;
    }
  }
}