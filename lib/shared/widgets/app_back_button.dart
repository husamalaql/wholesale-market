import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'app_svg_icon.dart';
import 'app_toast.dart';

/// زر رجوع موحد بأيقونة واضحة فقط لجميع صفحات التطبيق.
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
        icon: const AppSvgIcon(
          name: 'arrow-right',
          size: 22,
          color: AppColors.dashboardBarIcon,
        ),
      );
}
