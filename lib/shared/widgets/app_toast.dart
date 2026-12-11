import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_text_sizes.dart';
import '../../core/theme/app_toast_styles.dart';

/// يعرض رسالة قصيرة أعلى الشاشة بلون يطابق نوعها.
class AppToast {
  AppToast._();
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(
    BuildContext context, {
    required String message,
    ToastType type = ToastType.info,
  }) {
    _timer?.cancel();
    _entry?.remove();
    final overlay = Overlay.of(context);
    _entry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 12,
        right: 12,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: AppToastStyles.background(type),
              borderRadius: BorderRadius.circular(11),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: AppTextSizes.toast,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_entry!);
    _timer = Timer(const Duration(seconds: 4), () {
      _entry?.remove();
      _entry = null;
    });
  }
}
