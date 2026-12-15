import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_control_spacing.dart';
import '../../core/theme/app_dialog_styles.dart';
import '../../core/theme/app_text_sizes.dart';

enum MessageDialogType { information, success, warning, danger }

/// نافذة رسائل موحدة تحاكي نافذة Quiz وتستخدمها جميع رسائل التطبيق.
class AppMessageDialog {
  AppMessageDialog._();

  static Future<bool> show({
    required BuildContext context,
    required String title,
    required String message,
    required String confirmText,
    String? cancelText,
    MessageDialogType type = MessageDialogType.information,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0x7A081222),
      builder: (dialogContext) {
        final media = MediaQuery.of(dialogContext);
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: Dialog(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppDialogStyles.maxWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: AppDialogStyles.topOffset,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: double.infinity,
                        constraints: BoxConstraints(
                          maxHeight: media.size.height * 0.65,
                        ),
                        padding: AppDialogStyles.panelPadding,
                        decoration: AppDialogStyles.panelDecoration,
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: AppDialogStyles.title,
                              ),
                              const SizedBox(height: 11),
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                textDirection: TextDirection.rtl,
                                style: AppDialogStyles.body,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      _buildActions(
                        dialogContext,
                        confirmText: confirmText,
                        cancelText: cancelText,
                        color: _color(type),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    return result ?? false;
  }

  static Widget _buildActions(
    BuildContext context, {
    required String confirmText,
    required Color color,
    String? cancelText,
  }) {
    if (cancelText == null) {
      return _DialogAction(
        label: confirmText,
        color: color,
        foregroundColor: AppColors.white,
        radius: const BorderRadius.vertical(
          bottom: Radius.circular(AppDialogStyles.panelRadius),
        ),
        onPressed: () => Navigator.pop(context, true),
      );
    }

    return Row(
      textDirection: TextDirection.rtl,
      children: [
        Expanded(
          child: _DialogAction(
            label: confirmText,
            color: color,
            foregroundColor: AppColors.white,
            radius: const BorderRadius.only(
              bottomRight: Radius.circular(AppDialogStyles.panelRadius),
            ),
            onPressed: () => Navigator.pop(context, true),
          ),
        ),
        const SizedBox(width: 0),
        Expanded(
          child: _DialogAction(
            label: cancelText,
            color: const Color(0xFFedf1f6),
            foregroundColor: const Color(0xFF536176),
            radius: const BorderRadius.only(
              bottomLeft: Radius.circular(AppDialogStyles.panelRadius),
            ),
            onPressed: () => Navigator.pop(context, false),
          ),
        ),
      ],
    );
  }

  static Color _color(MessageDialogType type) {
    switch (type) {
      case MessageDialogType.information:
        return AppColors.info;
      case MessageDialogType.success:
        return AppColors.success;
      case MessageDialogType.warning:
        return const Color(0xFFb77912);
      case MessageDialogType.danger:
        return const Color(0xFFbd3549);
    }
  }
}

class _DialogAction extends StatelessWidget {
  const _DialogAction({
    required this.label,
    required this.color,
    required this.foregroundColor,
    required this.radius,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final Color foregroundColor;
  final BorderRadius radius;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AppControlSpacing.wrap(Material(
        color: color,
        borderRadius: radius,
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: SizedBox(
            height: AppDialogStyles.actionHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: foregroundColor,
                    fontSize: AppTextSizes.dialogButton,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
}
