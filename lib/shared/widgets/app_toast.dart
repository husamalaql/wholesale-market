import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_text_sizes.dart';
import '../../core/theme/app_styles.dart';
import '../../core/theme/app_toast_styles.dart';

/// يعرض إشعاراً علوياً موحداً يمكن سحبه جانبياً لإخفائه.
class AppToast {
  AppToast._();

  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(
    BuildContext context, {
    required String message,
    ToastType type = ToastType.info,
    bool shake = false,
  }) {
    _timer?.cancel();
    _entry?.remove();

    final overlay = Overlay.of(context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastOverlay(
        message: message,
        type: type,
        shake: shake,
        onDismiss: () {
          if (_entry == entry) _dismiss();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(const Duration(seconds: 5), () {
      if (_entry == entry) _dismiss();
    });
  }

  static void _dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }
}

class _ToastOverlay extends StatefulWidget {
  const _ToastOverlay({
    required this.message,
    required this.type,
    required this.shake,
    required this.onDismiss,
  });

  final String message;
  final ToastType type;
  final bool shake;
  final VoidCallback onDismiss;

  @override
  State<_ToastOverlay> createState() => _ToastOverlayState();
}

class _ToastOverlayState extends State<_ToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _shake;
  double _horizontalDrag = 0;
  bool _isDismissing = false;
  double _dismissDirection = 1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -7), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -7, end: 7), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 7, end: -5), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -5, end: 5), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 5, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    if (widget.shake) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 12,
        right: 12,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onHorizontalDragUpdate: (details) {
              if (_isDismissing) return;
              setState(() => _horizontalDrag += details.delta.dx);
            },
            onHorizontalDragEnd: (_) {
              if (_horizontalDrag.abs() >= 35) {
                setState(() {
                  _dismissDirection = _horizontalDrag.isNegative ? -1 : 1;
                  _isDismissing = true;
                });
              } else {
                setState(() => _horizontalDrag = 0);
              }
            },
            child: AnimatedSlide(
              offset: _isDismissing ? Offset(_dismissDirection * 2, 0) : Offset.zero,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeIn,
              onEnd: () {
                if (_isDismissing) widget.onDismiss();
              },
              child: AnimatedBuilder(
                animation: _shake,
                builder: (context, child) => Transform.translate(
                  offset: Offset(_horizontalDrag + _shake.value, 0),
                  child: child,
                ),
                child: Container(
                  padding: AppStyles.toastPadding,
                  decoration: BoxDecoration(
                    color: AppToastStyles.background(widget.type),
                    borderRadius: BorderRadius.circular(AppStyles.toastRadius),
                    boxShadow: const [
                      BoxShadow(
                        color: AppStyles.toastShadow,
                        blurRadius: AppStyles.toastShadowBlur,
                        offset: AppStyles.toastShadowOffset,
                      ),
                    ],
                  ),
                  child: Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: AppTextSizes.toast,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
