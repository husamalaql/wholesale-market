import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'app_toast.dart';

/// زر رجوع موحد يرسم سهمه مباشرة لتجنب الاعتماد على خطوط الأيقونات.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'رجوع',
        onPressed: onPressed ?? () async {
          final didPop = await Navigator.of(context).maybePop();
          if (!didPop && context.mounted) {
            AppToast.show(context, message: 'لا توجد صفحة سابقة');
          }
        },
        icon: CustomPaint(
          size: const Size(22, 22),
          painter: _BackArrowPainter(color: AppColors.dashboardBarIcon),
        ),
      );
}

/// يرسم سهماً متجهاً إلى اليمين دون استخدام محارف أو ملفات أيقونات.
class _BackArrowPainter extends CustomPainter {
  const _BackArrowPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final centerY = size.height / 2;
    final path = Path()
      ..moveTo(3, centerY)
      ..lineTo(size.width - 3, centerY)
      ..moveTo(size.width - 9, centerY - 6)
      ..lineTo(size.width - 3, centerY)
      ..lineTo(size.width - 9, centerY + 6);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BackArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}
