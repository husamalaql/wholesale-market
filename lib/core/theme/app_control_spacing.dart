import 'package:flutter/material.dart';

/// يحدد الهامش الخارجي الموحد لعناصر الأزرار وحقول الإدخال.
class AppControlSpacing {
  AppControlSpacing._();

  static const double margin = 6;

  /// يحيط عنصر التحكم بهامش متساوٍ من الجهات الأربع.
  static Widget wrap(Widget child) => Padding(
        padding: const EdgeInsets.all(margin),
        child: child,
      );
}
