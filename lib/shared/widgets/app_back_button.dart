import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'app_toast.dart';

/// زر رجوع موحد يستخدم أيقونة Material المضمّنة في Flutter.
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
        icon: const Icon(
          Icons.arrow_forward_rounded,
          size: 24,
          color: AppColors.dashboardBarIcon,
        ),
      );
}

