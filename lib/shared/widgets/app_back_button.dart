import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'app_toast.dart';

/// زر رجوع موحد يستخدم في صفحات التطبيق بنفس تنسيق شريط العنوان.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed ?? () async {
          final didPop = await Navigator.of(context).maybePop();
          if (!didPop && context.mounted) {
            AppToast.show(context, message: 'لا توجد صفحة سابقة');
          }
        },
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
