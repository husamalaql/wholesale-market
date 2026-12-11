import 'package:flutter/material.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_box_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../viewmodels/update_view_model.dart';

/// صفحة إعدادات التطبيق، وتضم التحكم الوحيد بتحديثات التطبيق.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.viewModel});

  final UpdateViewModel viewModel;

  Future<void> _onUpdatePressed(BuildContext context) async {
    final state = viewModel.state;

    if (state == UpdateUiState.patchAvailable) {
      await viewModel.applyPatch();
      if (!context.mounted) return;
      if (viewModel.state == UpdateUiState.updated) {
        AppToast.show(
          context,
          message: 'تم التحديث. سيُفعّل عند إعادة فتح التطبيق',
          type: ToastType.success,
        );
      } else if (viewModel.state == UpdateUiState.error) {
        AppToast.show(
          context,
          message: 'تعذر تطبيق التحديث',
          type: ToastType.error,
        );
      }
      return;
    }

    if (state == UpdateUiState.apkAvailable) {
      final manifest = viewModel.apkManifest;
      if (manifest == null) return;
      final accepted = await AppMessageDialog.show(
        context: context,
        title: 'تحديث التطبيق',
        message: 'يتوفر إصدار جديد ${manifest.version}\n'
            'حجم الملف: ${manifest.formattedSize}\n\n'
            '${manifest.releaseNotes}',
        confirmText: 'تنزيل التحديث',
        cancelText: 'إلغاء',
        type: MessageDialogType.warning,
      );
      if (!accepted || !context.mounted) return;
      await viewModel.installApk();
      if (!context.mounted) return;
      if (viewModel.state == UpdateUiState.error) {
        AppToast.show(
          context,
          message: 'تعذر تنزيل التحديث',
          type: ToastType.error,
        );
      }
      return;
    }

    if (state == UpdateUiState.apkDownloaded) {
      await viewModel.installApk();
      if (!context.mounted) return;
      if (viewModel.state == UpdateUiState.error) {
        AppToast.show(
          context,
          message: 'تعذر فتح مثبت التحديث',
          type: ToastType.error,
        );
      }
      return;
    }

    if (state == UpdateUiState.error && viewModel.apkManifest != null) {
      await viewModel.installApk();
      return;
    }

    await viewModel.checkForUpdates();
    if (!context.mounted) return;
    switch (viewModel.state) {
      case UpdateUiState.patchAvailable:
      case UpdateUiState.apkAvailable:
      case UpdateUiState.apkDownloaded:
        AppToast.show(
          context,
          message: 'هناك تحديث جديد',
          type: ToastType.warning,
        );
      case UpdateUiState.upToDate:
        AppToast.show(
          context,
          message: 'أنت في آخر إصدار',
          type: ToastType.success,
        );
      case UpdateUiState.error:
        AppToast.show(
          context,
          message: 'تعذر البحث عن التحديث',
          type: ToastType.error,
        );
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('الإعدادات'),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                AnimatedBuilder(
                  animation: viewModel,
                  builder: (context, _) => ElevatedButton(
                    style: AppButtonStyles.primary(viewModel.buttonColor),
                    onPressed: viewModel.isBusy
                        ? null
                        : () => _onUpdatePressed(context),
                    child: Text(
                      viewModel.buttonLabel,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'الإصدار : ${viewModel.version}',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: AppTextBoxStyles.version,
                ),
                const SizedBox(height: 18),
                const Divider(color: Color(0xFFE0E6E2)),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.info_outline, color: AppColors.primary),
                  title: Text('سوق الجملة'),
                  subtitle: Text('إدارة التطبيق والتحديثات'),
                ),
              ],
            ),
          ),
        ),
      );
}
