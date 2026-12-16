import 'package:flutter/material.dart';

import '../../../shared/widgets/app_svg_icon.dart';

/// زر رجوع موحد يستخدم في صفحات التطبيق بنفس تنسيق شريط العنوان.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('رجوع'),
            SizedBox(width: 8),
            const AppSvgIcon(name: 'arrow-right', size: 20),
          ],
        ),
      );
}
