import 'package:flutter/material.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../data/message_center_repository.dart';
import '../services/sms_gateway_service.dart';
import '../services/whatsapp_gateway_service.dart';
import 'whatsapp_settings_page.dart';

/// تعرض مستلمي الرسائل وتتيح معاينة الرسائل وإرسالها وتسجيل نتائجها.
class MessageComposerPage extends StatefulWidget {
  const MessageComposerPage({super.key, required this.channel});

  final String channel;

  @override
  State<MessageComposerPage> createState() => _MessageComposerPageState();
}

class _MessageComposerPageState extends State<MessageComposerPage> {
  final _repository = MessageCenterRepository();
  final _sms = SmsGatewayService();
  final _whatsapp = WhatsappGatewayService();
  final _customMessage = TextEditingController();

  String _group = 'customers';
  String _template = 'daily_invoice';
  List<Map<String, Object?>> _recipients = [];
  final Set<String> _selected = {};
  bool _loading = true;
  bool _busy = false;
  int _sent = 0;
  int _failed = 0;
  int _processed = 0;
  String _backendUrl = '';
  String _backendToken = '';

  bool get _isSms => widget.channel == 'sms';

  @override
  void initState() {
    super.initState();
    _loadRecipients();
    if (!_isSms) _loadBackend();
  }

  @override
  void dispose() {
    _customMessage.dispose();
    super.dispose();
  }

  Future<void> _loadBackend() async {
    _backendUrl = await _repository.setting('whatsapp_backend_url');
    _backendToken = await _whatsapp.readToken();
    if (mounted) setState(() {});
  }

  Future<void> _loadRecipients() async {
    setState(() => _loading = true);
    try {
      final rows = await _repository.recipients(_group);
      if (!mounted) return;
      setState(() {
        _recipients = rows;
        _selected
          ..clear()
          ..addAll(rows.map((row) => row['id'].toString()));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل الحسابات: $error', type: ToastType.error);
    }
  }

  Future<String> _preview(Map<String, Object?> recipient) =>
      _repository.compose(
        type: _group,
        recipient: recipient,
        template: _template,
        customText: _customMessage.text,
      );

  Future<void> _send() async {
    final targets = _recipients
        .where((row) => _selected.contains(row['id'].toString()))
        .toList();
    if (targets.isEmpty) {
      AppToast.show(context, message: 'حدد حساباً واحداً على الأقل', type: ToastType.warning);
      return;
    }
    if (_template == 'custom' && _customMessage.text.trim().isEmpty) {
      AppToast.show(context, message: 'اكتب نص الرسالة أولاً', type: ToastType.warning);
      return;
    }
    if (!_isSms && _backendUrl.trim().isEmpty) {
      AppToast.show(context, message: 'اضبط اتصال WhatsApp أولاً', type: ToastType.warning);
      return;
    }
    if (_isSms) {
      final granted = await _sms.requestPermission();
      if (!granted || !mounted) {
        if (mounted) AppToast.show(context, message: 'لم يتم منح صلاحية إرسال SMS', type: ToastType.error);
        return;
      }
    }
    final confirmed = await AppMessageDialog.show(
      context: context,
      title: 'تأكيد الإرسال',
      message: 'سيتم إرسال الرسائل إلى ${targets.length} حساب. هل تريد المتابعة؟',
      confirmText: 'إرسال',
      cancelText: 'إلغاء',
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _sent = 0;
      _failed = 0;
      _processed = 0;
    });
    for (final recipient in targets) {
      final phone = (recipient['phone'] ?? '').toString().trim();
      var message = '';
      try {
        message = await _preview(recipient);
        if (_isSms) {
          await _sms.send(phone: phone, message: message);
        } else {
          await _whatsapp.send(
            baseUrl: _backendUrl,
            token: _backendToken,
            phone: phone,
            name: (recipient['name'] ?? '').toString(),
            message: message,
            template: _template,
          );
        }
        await _repository.saveLog(
          channel: widget.channel,
          type: _group,
          recipient: recipient,
          message: message,
          status: 'submitted',
        );
        _sent++;
      } catch (error) {
        await _repository.saveLog(
          channel: widget.channel,
          type: _group,
          recipient: recipient,
          message: message,
          status: 'failed',
          error: error.toString(),
        );
        _failed++;
      }
      _processed++;
      if (mounted) setState(() {});
    }
    if (!mounted) return;
    setState(() => _busy = false);
    AppToast.show(
      context,
      message: 'انتهى الإرسال: تم قبول $_sent وفشل $_failed',
      type: _failed == 0 ? ToastType.success : ToastType.warning,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(_isSms ? 'رسائل SMS' : 'رسائل WhatsApp'),
          centerTitle: true,
          actions: [
            if (!_isSms)
              IconButton(
                tooltip: 'إعداد الاتصال',
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WhatsappSettingsPage(),
                    ),
                  );
                  _loadBackend();
                },
                icon: const Icon(Icons.settings_rounded),
              ),
            const AppBackButton(),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              DropdownButtonFormField<String>(
                value: _group,
                decoration: const InputDecoration(labelText: 'مجموعة الحسابات'),
                items: MessageCenterRepository.groups
                    .map((entry) => DropdownMenuItem(value: entry.$1, child: Text(entry.$2)))
                    .toList(),
                onChanged: _busy ? null : (value) {
                  if (value == null) return;
                  setState(() => _group = value);
                  _loadRecipients();
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _template,
                decoration: const InputDecoration(labelText: 'نوع الرسالة'),
                items: const [
                  DropdownMenuItem(value: 'daily_invoice', child: Text('ملخص حركة اليوم')),
                  DropdownMenuItem(value: 'final_balance', child: Text('الرصيد النهائي')),
                  DropdownMenuItem(value: 'collections', child: Text('التحصيلات اليومية')),
                  DropdownMenuItem(value: 'custom', child: Text('رسالة مخصصة')),
                ],
                onChanged: _busy ? null : (value) => setState(() => _template = value ?? 'daily_invoice'),
              ),
              if (_template == 'custom') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _customMessage,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'نص الرسالة',
                    hintText: 'استخدم {{name}} للاسم و{{date}} للتاريخ',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text('المستلمون ${_selected.length} من ${_recipients.length}',
                      style: const TextStyle(fontSize: AppStyles.fontSize, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                    onPressed: _busy || _loading ? null : () => setState(() {
                      if (_selected.length == _recipients.length) {
                        _selected.clear();
                      } else {
                        _selected.addAll(_recipients.map((row) => row['id'].toString()));
                      }
                    }),
                    child: Text(_selected.length == _recipients.length ? 'إلغاء تحديد الكل' : 'تحديد الكل'),
                  ),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFDCE4DE)),
                  borderRadius: BorderRadius.circular(10),
                ),
                constraints: const BoxConstraints(maxHeight: 280),
                child: _loading
                    ? const Center(child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ))
                    : _recipients.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(18),
                            child: Center(child: Text('لا توجد حسابات نشطة بأرقام هاتف')),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: _recipients.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final row = _recipients[index];
                              final id = row['id'].toString();
                              return CheckboxListTile(
                                dense: true,
                                value: _selected.contains(id),
                                onChanged: _busy ? null : (value) => setState(() {
                                  if (value == true) {
                                    _selected.add(id);
                                  } else {
                                    _selected.remove(id);
                                  }
                                }),
                                title: Text((row['name'] ?? '').toString()),
                                subtitle: Text((row['phone'] ?? '').toString()),
                                controlAffinity: ListTileControlAffinity.leading,
                              );
                            },
                          ),
              ),
              if (_recipients.isNotEmpty) ...[
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('معاينة الرسالة الأولى'),
                  children: [
                    FutureBuilder<String>(
                      future: _preview(_recipients.first),
                      builder: (context, snapshot) => Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F4F1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(snapshot.data ?? 'جارٍ تجهيز المعاينة...'),
                      ),
                    ),
                  ],
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: _recipients.isEmpty ? 0 : _processed / _recipients.where((row) => _selected.contains(row['id'].toString())).length),
                const SizedBox(height: 6),
                Text('تمت معالجة $_processed، مقبول $_sent، فشل $_failed'),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _busy || _loading ? null : _send,
                  style: AppButtonStyles.primary(AppColors.primary),
                  icon: const Icon(Icons.send_rounded, color: Colors.white),
                  label: Text(_busy ? 'جارٍ الإرسال...' : 'إرسال الرسائل'),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MessageLogsPage(channel: widget.channel),
                  ),
                ),
                icon: const Icon(Icons.history_rounded),
                label: const Text('سجل الرسائل'),
              ),
              if (!_isSms)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'يتطلب الإرسال اتصال خدمة خلفية متوافقة مع Meta WhatsApp Cloud API، وقوالب معتمدة للرسائل التي تبدأ محادثة جديدة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// تعرض سجل الإرسال المحلي مع حالة كل رسالة.
class MessageLogsPage extends StatefulWidget {
  const MessageLogsPage({super.key, required this.channel});
  final String channel;

  @override
  State<MessageLogsPage> createState() => _MessageLogsPageState();
}

class _MessageLogsPageState extends State<MessageLogsPage> {
  final _repository = MessageCenterRepository();
  late Future<List<Map<String, Object?>>> _logs;

  @override
  void initState() {
    super.initState();
    _logs = _repository.logs(channel: widget.channel);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('سجل الرسائل'),
          centerTitle: true,
          actions: const [AppBackButton()],
        ),
        body: FutureBuilder<List<Map<String, Object?>>>(
          future: _logs,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = snapshot.data!;
            if (rows.isEmpty) return const Center(child: Text('لا توجد رسائل مسجلة'));
            return ListView.separated(
              padding: const EdgeInsets.all(10),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final row = rows[index];
                final failed = row['status'] == 'failed';
                return ListTile(
                  leading: Icon(
                    failed ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                    color: failed ? AppColors.error : AppColors.success,
                  ),
                  title: Text((row['account_name'] ?? '').toString()),
                  subtitle: Text('${row['phone']} • ${row['created_at']}\n${row['error'] ?? row['message']}',
                    maxLines: 3, overflow: TextOverflow.ellipsis),
                  isThreeLine: true,
                );
              },
            );
          },
        ),
      );
}
