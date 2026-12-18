import 'package:flutter/material.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../data/message_center_repository.dart';
import '../services/whatsapp_gateway_service.dart';

/// تحفظ عنوان الخدمة الخلفية ومفتاح الوصول وتختبر جاهزية نقطة الاتصال.
class WhatsappSettingsPage extends StatefulWidget {
  const WhatsappSettingsPage({super.key});

  @override
  State<WhatsappSettingsPage> createState() => _WhatsappSettingsPageState();
}

class _WhatsappSettingsPageState extends State<WhatsappSettingsPage> {
  final _repository = MessageCenterRepository();
  final _gateway = WhatsappGatewayService();
  final _url = TextEditingController();
  final _token = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  bool _hideToken = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _url.text = await _repository.setting('whatsapp_backend_url');
    _token.text = await _gateway.readToken();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final uri = Uri.tryParse(_url.text.trim());
    if (uri == null || !['https', 'http'].contains(uri.scheme) || uri.host.isEmpty) {
      AppToast.show(context, message: 'أدخل عنوان خدمة صحيحاً', type: ToastType.warning);
      return;
    }
    await _repository.saveSetting('whatsapp_backend_url', _url.text.trim().replaceFirst(RegExp(r'/+$'), ''));
    await _gateway.saveToken(_token.text);
    if (!mounted) return;
    AppToast.show(context, message: 'تم حفظ إعدادات الاتصال', type: ToastType.success);
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    try {
      await _save();
      await _gateway.testConnection(baseUrl: _url.text, token: _token.text);
      if (!mounted) return;
      AppToast.show(context, message: 'اتصال الخدمة الخلفية ناجح', type: ToastType.success);
    } catch (error) {
      if (!mounted) return;
      AppToast.show(context, message: 'تعذر الاتصال بالخدمة: $error', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('إعداد WhatsApp'),
          centerTitle: true,
          actions: const [AppBackButton()],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  const Text(
                    'بيانات الخدمة الخلفية',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'عنوان الخدمة (Base URL)',
                      hintText: 'https://your-server.example',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _token,
                    obscureText: _hideToken,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'مفتاح الوصول',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hideToken = !_hideToken),
                        icon: Icon(_hideToken ? Icons.visibility : Icons.visibility_off),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'تتوقع الواجهة نقطة GET /health للإختبار ونقطة POST /v1/whatsapp/messages للإرسال. يجب أن تتولى الخدمة الخلفية حفظ مفاتيح Meta وإدارة قوالب WhatsApp وحالات التسليم؛ لا تُحفظ مفاتيح Meta داخل التطبيق.',
                    textDirection: TextDirection.rtl,
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _busy ? null : _save,
                      style: AppButtonStyles.primary(AppColors.primary),
                      child: const Text('حفظ الإعدادات'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _test,
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.wifi_tethering_rounded),
                      label: const Text('اختبار الاتصال'),
                    ),
                  ),
                ],
              ),
      );
}
