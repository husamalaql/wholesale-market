import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// زر رجوع موحد يستخدم في صفحات التطبيق بنفس تنسيق شريط العنوان.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
        style: TextButton.styleFrom(foregroundColor: AppColors.dashboardBarIcon),
      child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('رجوع'),
            SizedBox(width: 8),
            Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.dashboardBarIcon),
          ],
        ),
      );
}
