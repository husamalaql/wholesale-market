import 'package:flutter/material.dart';

import 'app_styles.dart';

/// يطبق الهوامش الخارجية الموحدة لعناصر التحكم.
class AppControlSpacing {
  AppControlSpacing._();

  static const double margin =
      AppStyles.controlHorizontalMargin + AppStyles.controlVerticalMargin;
  static const double horizontalMargin = AppStyles.controlHorizontalMargin;
  static const double verticalMargin = AppStyles.controlVerticalMargin;

  /// يحيط عنصر التحكم بالمسافات المحددة مركزياً.
  static Widget wrap(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: horizontalMargin,
          vertical: verticalMargin,
        ),
        child: child,
      );
}