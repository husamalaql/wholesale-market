import 'package:flutter/material.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_text_box_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../viewmodels/update_view_model.dart';

/// صفحة فارغة يتوضع زر التحديث ورقم الإصدار في أسفلها.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.viewModel});
  final UpdateViewModel viewModel;

  Future<void> _onUpdatePressed(BuildContext context) async {
    final state = viewModel.state;

    if (state == UpdateUiState.patchAvailable) {
      AppToast.show(context, message: 'تطبيق التحديث', type: ToastType.warning);
      await viewModel.applyPatch();
      if (context.mounted && viewModel.state == UpdateUiState.updated) {
        AppToast.show(
          context,
          message: 'تم التحديث. سيُفعّل عند إعادة فتح التطبيق',
          type: ToastType.success,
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
        confirmText: 'تنزيل وتثبيت',
        cancelText: 'إلغاء',
        type: MessageDialogType.warning,
      );
      if (!accepted || !context.mounted) return;
      AppToast.show(context, message: 'جار تنزيل تحديث التطبيق');
      await viewModel.installApk();
      if (!context.mounted) return;
      if (viewModel.state == UpdateUiState.updated) {
        AppToast.show(
          context,
          message: 'تم فتح مثبت Android لإكمال التثبيت',
          type: ToastType.success,
        );
      } else if (viewModel.state == UpdateUiState.error) {
        AppToast.show(
          context,
          message: 'تعذر تنزيل التحديث',
          type: ToastType.error,
        );
      }
      return;
    }

    AppToast.show(context, message: 'جار البحث عن تحديث', type: ToastType.info);
    await viewModel.checkForUpdates();
    if (!context.mounted) return;

    switch (viewModel.state) {
      case UpdateUiState.patchAvailable:
      case UpdateUiState.apkAvailable:
        AppToast.show(context, message: 'هناك تحديث جديد', type: ToastType.warning);
      case UpdateUiState.upToDate:
        AppToast.show(context, message: 'أنت في آخر إصدار', type: ToastType.success);
      case UpdateUiState.error:
        AppToast.show(context, message: 'تعذر البحث عن التحديث', type: ToastType.error);
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Expanded(child: SizedBox.expand()),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: AnimatedBuilder(
                animation: viewModel,
                builder: (context, _) => SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: AppButtonStyles.primary(viewModel.buttonColor),
                    onPressed: viewModel.isBusy ? null : () => _onUpdatePressed(context),
                    child: Text(viewModel.buttonLabel),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'الإصدار : ${viewModel.version}',
                style: AppTextBoxStyles.version,
                textDirection: TextDirection.rtl,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
