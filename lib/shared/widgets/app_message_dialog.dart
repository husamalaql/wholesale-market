import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dialog_styles.dart';

enum MessageDialogType { information, success, warning, danger }

/// نافذة رسائل موحدة لا تغلق بالنقر خارجها.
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
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 4),
        contentPadding: AppDialogStyles.contentPadding,
        title: Text(title, style: AppDialogStyles.title),
        content: Text(message, style: AppDialogStyles.body),
        actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        actions: [
          if (cancelText != null)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(cancelText),
            ),
          ElevatedButton(
            style: AppDialogStyles.action(_color(type)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static Color _color(MessageDialogType type) {
    switch (type) {
      case MessageDialogType.information: return AppColors.info;
      case MessageDialogType.success: return AppColors.success;
      case MessageDialogType.warning: return AppColors.warning;
      case MessageDialogType.danger: return AppColors.error;
    }
  }
}
