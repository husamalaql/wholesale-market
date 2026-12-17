import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dialog_styles.dart';

enum MessageDialogType { information, success, warning, danger }

/// يعرض نافذة رسائل موحدة بثلاثة صفوف: الرسالة والفاصل ومنطقة الأزرار.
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
      barrierColor: AppDialogStyles.barrier,
      builder: (dialogContext) {
        final media = MediaQuery.of(dialogContext);
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: AppDialogStyles.blurSigma,
            sigmaY: AppDialogStyles.blurSigma,
          ),
          child: Dialog(
            backgroundColor: AppDialogStyles.transparent,
            surfaceTintColor: AppDialogStyles.transparent,
            shadowColor: AppDialogStyles.transparent,
            elevation: AppDialogStyles.dialogElevation,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: AppDialogStyles.horizontalInset,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppDialogStyles.maxWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      constraints: BoxConstraints(
                        maxHeight: media.size.height *
                            AppDialogStyles.maxMessageHeightFactor,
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
                            const SizedBox(
                              height: AppDialogStyles.titleMessageGap,
                            ),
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
                    const SizedBox(height: AppDialogStyles.sectionGap),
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
        foregroundColor: AppDialogStyles.confirmForeground,
        radius: AppDialogStyles.singleActionRadius,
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
            foregroundColor: AppDialogStyles.confirmForeground,
            radius: AppDialogStyles.confirmActionRadius,
            onPressed: () => Navigator.pop(context, true),
          ),
        ),
        const SizedBox(width: AppDialogStyles.actionColumnGap),
        Expanded(
          child: _DialogAction(
            label: cancelText,
            color: AppDialogStyles.cancelBackground,
            foregroundColor: AppDialogStyles.cancelForeground,
            radius: AppDialogStyles.cancelActionRadius,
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
        return AppDialogStyles.warningAction;
      case MessageDialogType.danger:
        return AppDialogStyles.dangerAction;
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
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: radius,
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: SizedBox(
            height: AppDialogStyles.actionHeight,
            child: Center(
              child: Padding(
                padding: AppDialogStyles.actionTextPadding,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppDialogStyles.actionText(foregroundColor),
                ),
              ),
            ),
          ),
        ),
      );
}
