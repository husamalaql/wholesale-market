import 'package:flutter/material.dart';

/// يحدد الهامش الخارجي الموحد لعناصر الأزرار وحقول الإدخال.
class AppControlSpacing {
  AppControlSpacing._();

  static const double margin = 4;
  static const double horizontalMargin = 2;
  static const double verticalMargin = 4;

  /// يحيط عنصر التحكم بهامش أفقي ورأسي موحد.
  static Widget wrap(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: horizontalMargin,
          vertical: verticalMargin,
        ),
        child: child,
      );
}
