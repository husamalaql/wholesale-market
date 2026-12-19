import 'dart:convert';
import 'dart:ui' as ui;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_text_form_field.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/views/account_entry_page.dart';
import '../data/voucher_operations_repository.dart';
import 'voucher_operations_table_page.dart';

/// يدير إدخال سندات القبض والقيود مع سجل مستقل ومسودات لكل نوع.
class VoucherOperationsPage extends StatefulWidget {
  const VoucherOperationsPage({super.key, required this.type});
  final String type;
  @override
  State<VoucherOperationsPage> createState() => _VoucherOperationsPageState();
}

class _VoucherOperationsPageState extends State<VoucherOperationsPage> {
  final _repo = VoucherOperationsRepository();
  final _amount = TextEditingController();
  final _statement = TextEditingController();
  final _reference = TextEditingController();
  Map<String, List<Map<String, Object?>>> _lookups = {};
  List<Map<String, Object?>> _items = [], _records = [];
  String? _cashBoxId, _accountKey, _recordId, _draftId, _baseline;
  String _side = 'debit';
  int? _code;
  DateTime _date = DateTime.now();
  bool _loading = true, _busy = false, _sharing = false;

  bool get _receipt => widget.type == 'receipt';
  bool get _editing => _recordId != null;
  bool get _isDraft => _draftId != null;
  String get _title => _receipt ? 'المقبوضات' : 'القيود';
  double get _debit => _sum('debit');
  double get _credit => _sum('credit');
  double get _total => _items.fold<double>(0, (s, r) => s + (r['amount'] as num).toDouble());
  double _sum(String side) => _items.where((r) => r['side'] == side)
      .fold<double>(0, (s, r) => s + (r['amount'] as num).toDouble());

  @override
  void initState() { super.initState(); _loadInitial(); }
  @override
  void dispose() { _amount.dispose(); _statement.dispose(); _reference.dispose(); super.dispose(); }

  Future<void> _loadInitial() async {
    try {
      final values = await Future.wait([_repo.lookups(widget.type), _repo.nextCode(widget.type), _repo.all(widget.type)]);
      if (!mounted) return;
      setState(() {
        _lookups = values[0] as Map<String, List<Map<String, Object?>>>;
        _code = values[1] as int;
        _records = values[2] as List<Map<String, Object?>>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات $_title', type: ToastType.error);
    }
  }

  String? get _cashBoxName {
    for (final row in _lookups['cash_boxes'] ?? const <Map<String, Object?>>[]) {
      if (row['id'] == _cashBoxId) return row['name']?.toString();
    }
    return null;
  }

  String _typeLabel(String type) => const {
    'customers': 'عميل', 'suppliers': 'مورد', 'cash_boxes': 'صندوق',
    'employees': 'بائع', 'revenues': 'إيراد', 'expenses': 'مصروف',
  }[type] ?? type;

  List<Map<String, Object?>> get _availableAccounts {
    final types = _receipt ? VoucherOperationsRepository.receiptAccountTypes : VoucherOperationsRepository.journalAccountTypes;
    return [
      for (final type in types)
        for (final row in _lookups[type] ?? const <Map<String, Object?>>[])
          {'key': type + '|' + row['id'].toString(), 'type': type, 'id': row['id'], 'name': row['name'], 'label': _typeLabel(type)}
    ];
  }

  InputDecoration _dec(String label) => AppInputStyles.decoration(label: label)
      .copyWith(constraints: const BoxConstraints(minHeight: 56, maxHeight: 56));
  // يترك للحقل الموحد تطبيق هوامش ملف الاستايل مرة واحدة فقط.
  Widget _field(TextEditingController c, String label, {TextInputType? keyboardType}) => AppTextFormField(
    controller: c, label: label, keyboardType: keyboardType, decoration: _dec(label),
    style: AppInputStyles.inputText.copyWith(fontSize: 18),
  );
  Widget _action(String label, String icon, Color color, VoidCallback? fn) => AppControlSpacing.wrap(
    SizedBox(height: 56, child: ElevatedButton.icon(onPressed: fn,
      style: AppButtonStyles.primary(color),
      icon: AppSvgIcon(name: icon, color: Colors.white, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)))));
  Widget _dateField() => AppControlSpacing.wrap(IntrinsicWidth(child: InkWell(
    onTap: _busy ? null : () async {
      final d = await showDatePicker(context: context, initialDate: _date,
        firstDate: DateTime(2000), lastDate: DateTime(2100));
      if (d != null && mounted) setState(() => _date = d);
    },
    child: InputDecorator(
      decoration: _dec('').copyWith(labelText: null, floatingLabelBehavior: FloatingLabelBehavior.never),
      child: Text(_date.year.toString() + '/' + _date.month.toString().padLeft(2, '0') + '/' +
        _date.day.toString().padLeft(2, '0'), textDirection: TextDirection.ltr,
        style: AppInputStyles.inputText.copyWith(fontSize: 18)),
    ),
  )));
  Widget _codeField() => AppControlSpacing.wrap(SizedBox(width: 100, child: InputDecorator(
    decoration: _dec('').copyWith(labelText: null, floatingLabelBehavior: FloatingLabelBehavior.never),
    child: Text('# ' + (_code?.toString() ?? '—') + ' #', textAlign: TextAlign.center,
      style: AppInputStyles.inputText.copyWith(fontSize: 18)),
  )));
  Widget _navigationButton({required bool forward}) {
    final index = _records.indexWhere((r) => r['id'] == _recordId);
    final enabled = !_isDraft && (forward
        ? (!_editing || index >= 0)
        : (!_editing ? _records.isNotEmpty : index >= 0 && index < _records.length - 1));
    return AppControlSpacing.wrap(SizedBox(width: 48, height: 56, child: OutlinedButton(
      onPressed: enabled && !_busy ? () => _navigate(forward: forward) : null,
      style: AppButtonStyles.outlined(foregroundColor: AppColors.primary,
        backgroundColor: const Color(0xFFF1F4F2)).copyWith(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: const WidgetStatePropertyAll(Size.zero),
        fixedSize: const WidgetStatePropertyAll(Size(48, 56)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact),
      child: Transform.flip(flipX: forward,
        child: const AppSvgIcon(name: 'angle', size: 19, color: AppColors.primary)),
    )));
  }

  /// يفتح صفحة إضافة الحساب المحدد ثم يحدّث خيارات السند بعد حفظه.
  Future<String?> _addLookupRecord(String table, BuildContext dialogContext) async {
    final type = AccountType.all.firstWhere((item) => item.table == table);
    final created = await Navigator.of(dialogContext).push<Map<String, Object?>>(
      MaterialPageRoute<Map<String, Object?>>(
        builder: (_) => AccountEntryPage(type: type, returnCreatedOnSave: true),
      ),
    );
    if (created == null || !mounted) return null;
    final lookups = await _repo.lookups(widget.type);
    if (!mounted) return null;
    setState(() => _lookups = lookups);
    return created['id'] as String?;
  }

  /// يتيح إضافة حساب جديد عند كون قائمة الاختيار تجمع أكثر من نوع حساب.
  Future<String?> _addAccountFromPicker(BuildContext dialogContext) async {
    final types = _receipt
        ? VoucherOperationsRepository.receiptAccountTypes
        : VoucherOperationsRepository.journalAccountTypes;
    final selectedType = await AppSelectionDialog.show(
      context: dialogContext,
      title: 'نوع الحساب المراد إضافته',
      options: types.map((table) {
        final type = AccountType.all.firstWhere((item) => item.table == table);
        return AppSelectionOption(value: table, label: type.label);
      }).toList(),
    );
    if (selectedType == null || !dialogContext.mounted) return null;
    return _addLookupRecord(selectedType, dialogContext);
  }

  Widget _accountPicker() {
    final options = _availableAccounts.map((r) => AppSelectionOption(
      value: r['key'].toString(), label: r['label'].toString() + ': ' + r['name'].toString(),
      cells: [r['label'].toString(), r['name'].toString()],
    )).toList();
    final selected = _availableAccounts.where((r) => r['key'] == _accountKey);
    return AppControlSpacing.wrap(AppSelectionField(
      label: _receipt ? 'حساب المقبوضات' : 'الحساب',
      selectedValue: _accountKey,
      selectedText: selected.isEmpty ? null : selected.first['label'].toString() + ': ' + selected.first['name'].toString(),
      options: options, columnHeaders: const ['نوع الحساب', 'اسم الحساب'],
      onAdd: _busy ? null : _addAccountFromPicker,
      onChanged: (v) => setState(() => _accountKey = v),
      decoration: _dec(_receipt ? 'حساب المقبوضات' : 'الحساب'),
      textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
    ));
  }

  void _addItem() {
    final matches = _availableAccounts.where((r) => r['key'] == _accountKey);
    if (matches.isEmpty) {
      AppToast.show(context, message: 'اختر الحساب', type: ToastType.error); return;
    }
    final amount = AppNumberFormat.parse(_amount.text);
    if (amount == null || !amount.isFinite || amount <= 0) {
      AppToast.show(context, message: 'أدخل مبلغاً صحيحاً', type: ToastType.error); return;
    }
    final account = matches.first;
    setState(() {
      _items.add({
        'account_type': account['type'], 'account_id': account['id'],
        'account_name': account['name'], 'amount': amount,
        if (!_receipt) 'side': _side,
        'statement': _statement.text.trim(), 'reference': _reference.text.trim(),
      });
      _accountKey = null; _amount.clear(); _statement.clear(); _reference.clear();
    });
  }

  String _snapshot() => jsonEncode({
    'cash_box': _cashBoxId, 'date': _date.toIso8601String(),
    'items': _items.map((r) => [r['account_type'], r['account_id'], r['amount'],
      r['side'], r['statement'], r['reference']]).toList(),
  });
  bool get _hasChanges => _baseline != null && _snapshot() != _baseline;
  bool get _hasData => _cashBoxId != null || _items.isNotEmpty ||
    _amount.text.trim().isNotEmpty || _statement.text.trim().isNotEmpty || _reference.text.trim().isNotEmpty;

  Future<void> _saveDraft({String? id}) async {
    final savedId = await _repo.saveDraft(
      id: id, type: widget.type, cashBoxId: _cashBoxId, date: _date, items: _items,
    );
    final saved = await _repo.draftById(savedId, widget.type);
    if (!mounted) return;
    setState(() {
      _draftId = savedId;
      _recordId = null;
      if (saved != null) _code = saved['code'] as int?;
    });
    _baseline = _snapshot();
  }

  Future<bool> _resolvePending() async {
    if ((_editing || _isDraft) && !_hasChanges) return true;
    if (_editing && _hasChanges) {
      final yes = await AppMessageDialog.show(context: context, title: 'حفظ التعديلات',
        message: 'هل تريد حفظ التعديلات على العملية قبل الانتقال؟',
        confirmText: 'حفظ', cancelText: 'متابعة دون حفظ', type: MessageDialogType.information);
      if (!mounted) return false;
      if (yes) {
        try {
          await _repo.save(id: _recordId, type: widget.type, cashBoxId: _cashBoxId,
            date: _date, items: _items);
          _baseline = _snapshot();
        } catch (error) {
          if (mounted) AppToast.show(context,
            message: error.toString().replaceFirst('Bad state: ', ''),
            type: ToastType.error);
          return false;
        }
      }
      return true;
    }
    if (_isDraft && _hasChanges) {
      final yes = await AppMessageDialog.show(context: context, title: 'تحديث المسودة',
        message: 'هل تريد حفظ التغييرات على المسودة الحالية؟',
        confirmText: 'تحديث', cancelText: 'متابعة دون تحديث', type: MessageDialogType.information);
      if (!mounted) return false;
      if (yes) {
        try {
          await _saveDraft(id: _draftId);
        } catch (error) {
          if (mounted) AppToast.show(context, message: error.toString(), type: ToastType.error);
          return false;
        }
      }
      return true;
    }
    if (!_hasData) return true;
    final yes = await AppMessageDialog.show(context: context, title: 'حفظ كمسودة',
      message: 'هل تريد حفظ البيانات الحالية كمسودة قبل الانتقال؟',
      confirmText: 'حفظ مسودة', cancelText: 'تجاهل', type: MessageDialogType.information);
    if (!mounted) return false;
    if (yes) {
      try {
        await _saveDraft();
        if (mounted) AppToast.show(context, message: 'تم حفظ المسودة', type: ToastType.success);
      } catch (error) {
        if (mounted) AppToast.show(context, message: error.toString(), type: ToastType.error);
        return false;
      }
    }
    return true;
  }

  Future<void> _reset() async {
    setState(() {
      _recordId = null; _draftId = null; _cashBoxId = null; _accountKey = null;
      _items = []; _amount.clear(); _statement.clear(); _reference.clear();
      _side = 'debit'; _date = DateTime.now(); _baseline = null; _loading = true;
    });
    try {
      final values = await Future.wait([_repo.nextCode(widget.type), _repo.all(widget.type)]);
      if (mounted) setState(() {
        _code = values[0] as int; _records = values[1] as List<Map<String, Object?>>; _loading = false;
      });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_receipt && _cashBoxId == null) {
      AppToast.show(context, message: 'اختر الصندوق', type: ToastType.error); return;
    }
    if (_items.isEmpty) {
      AppToast.show(context, message: 'أضف بنداً واحداً على الأقل', type: ToastType.error); return;
    }
    if (!_receipt && (_debit <= 0 || _credit <= 0 || (_debit - _credit).abs() > 0.000001)) {
      AppToast.show(context, message: 'لا يمكن حفظ القيد لوجود فرق بين المدين والدائن', type: ToastType.error); return;
    }
    final yes = await AppMessageDialog.show(context: context, title: 'حفظ $_title',
      message: _isDraft ? 'هل تريد تحويل المسودة إلى عملية محفوظة؟' : 'هل تريد حفظ العملية؟',
      confirmText: 'حفظ', cancelText: 'إلغاء', type: MessageDialogType.information);
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    try {
      final id = await _repo.save(id: _recordId, draftId: _draftId, type: widget.type,
        cashBoxId: _cashBoxId, date: _date, items: _items);
      if (mounted) { AppToast.show(context, message: 'تم حفظ $_title', type: ToastType.success); await _loadRecord(id, false); }
    } catch (e) {
      if (mounted) AppToast.show(context, message: e.toString().replaceFirst('Bad state: ', ''), type: ToastType.error);
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _loadRecord(String id, bool draft) async {
    setState(() => _loading = true);
    try {
      final row = draft ? await _repo.draftById(id, widget.type) : await _repo.byId(id, widget.type);
      final records = await _repo.all(widget.type);
      if (!mounted || row == null) return;
      setState(() {
        _recordId = draft ? null : id; _draftId = draft ? id : null;
        _code = row['code'] as int; _cashBoxId = row['cash_box_id'] as String?;
        _date = DateTime.tryParse(row['date']?.toString() ?? '') ?? DateTime.now();
        _items = (row['items'] as List).map((r) => Map<String, Object?>.from(r as Map)).toList();
        _records = records; _accountKey = null; _amount.clear(); _statement.clear(); _reference.clear();
        _loading = false;
      });
      _baseline = _snapshot();
    } catch (_) {
      if (mounted) { setState(() => _loading = false); AppToast.show(context, message: 'تعذر تحميل العملية', type: ToastType.error); }
    }
  }

  Future<void> _navigate({required bool forward}) async {
    if (_busy || _isDraft || !await _resolvePending() || !mounted) return;
    final index = _records.indexWhere((r) => r['id'] == _recordId);
    if (forward) {
      if (!_editing || index == 0) await _reset();
      else if (index > 0) await _loadRecord(_records[index - 1]['id'] as String, false);
      return;
    }
    if (!_editing) {
      if (_records.isNotEmpty) await _loadRecord(_records.first['id'] as String, false);
      return;
    }
    if (index >= 0 && index < _records.length - 1) await _loadRecord(_records[index + 1]['id'] as String, false);
  }

  Future<void> _history() async {
    if (_busy || !await _resolvePending() || !mounted) return;
    final result = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => VoucherOperationsTablePage(type: widget.type)));
    if (mounted && result != null) await _loadRecord(result['id'] as String, result['is_draft'] == true);
  }

  Future<void> _delete() async {
    if (_busy || (!_editing && !_isDraft)) return;
    final yes = await AppMessageDialog.show(context: context, title: 'حذف $_title',
      message: 'هل تريد حذف العملية المحددة؟', confirmText: 'حذف',
      cancelText: 'إلغاء', type: MessageDialogType.danger);
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.delete(_isDraft ? _draftId! : _recordId!, widget.type, draft: _isDraft);
      if (mounted) { AppToast.show(context, message: 'تم الحذف', type: ToastType.success); await _reset(); }
    } catch (e) {
      if (mounted) AppToast.show(context, message: e.toString(), type: ToastType.error);
    } finally { if (mounted) setState(() => _busy = false); }
  }

  /// يجهز نسخة PDF من السند أو القيد مع رسم النص العربي عبر محرك Flutter.
  Future<void> _exportPdf() async {
    if (_sharing || _code == null) return;
    setState(() => _sharing = true);
    try {
      const pageWidth = 595.28, pageHeight = 841.89, scale = 2.0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      var y = 34.0;
      void draw(String value, {double size = 12, bool bold = false}) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: TextStyle(
            color: const ui.Color(0xFF263238), fontSize: size,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          )),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: pageWidth - 56);
        painter.paint(canvas, ui.Offset(pageWidth - 28 - painter.width, y));
        y += painter.height + 9;
      }

      draw(_title + ' رقم ' + _code.toString(), size: 19, bold: true);
      draw('التاريخ: ' + _date.year.toString() + '/' +
          _date.month.toString().padLeft(2, '0') + '/' + _date.day.toString().padLeft(2, '0'));
      if (_receipt) {
        final box = _cashBoxName ?? '—';
        draw('الصندوق: ' + box);
      }
      y += 8;
      draw('التفاصيل', size: 15, bold: true);
      for (final row in _items) {
        draw(_typeLabel(row['account_type'].toString()) + ': ' + row['account_name'].toString() +
            ' | ' + (_receipt ? '' : (row['side'] == 'debit' ? 'مدين | ' : 'دائن | ')) +
            AppNumberFormat.format(row['amount']));
        if ((row['statement'] ?? '').toString().isNotEmpty) draw('البيان: ' + row['statement'].toString());
        if ((row['reference'] ?? '').toString().isNotEmpty) draw('المرجع: ' + row['reference'].toString());
      }
      if (_receipt) {
        draw('الإجمالي: ' + AppNumberFormat.format(_total), size: 14, bold: true);
      } else {
        draw('إجمالي المدين: ' + AppNumberFormat.format(_debit), size: 14, bold: true);
        draw('إجمالي الدائن: ' + AppNumberFormat.format(_credit), size: 14, bold: true);
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage((pageWidth * scale).round(), (pageHeight * scale).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء PDF');
      final document = pw.Document();
      document.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(data.buffer.asUint8List()), fit: pw.BoxFit.contain),
      ));
      await Printing.sharePdf(bytes: await document.save(),
          filename: _title + '-' + _code.toString() + '.pdf');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير PDF', type: ToastType.error);
    } finally { if (mounted) setState(() => _sharing = false); }
  }

  Future<void> _new() async { if (_busy || !await _resolvePending() || !mounted) return; await _reset(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(automaticallyImplyLeading: false, title: Text(_title),
      actions: [
        IconButton(onPressed: _loading || _sharing ? null : _exportPdf, tooltip: 'PDF',
          icon: _sharing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const AppSvgIcon(name: 'file-pdf', color: AppStyles.exportPdf, size: 23)),
        const AppBackButton(),
      ]),
    body: _loading ? const Center(child: CircularProgressIndicator()) :
      SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: _action('حفظ', 'save', AppColors.primary, _busy ? null : _save)),
            Expanded(child: _action('السجل', 'table', const Color(0xFF287C83), _busy ? null : _history)),
            Expanded(child: _action('حذف', 'trash', AppColors.error, _busy || (!_editing && !_isDraft) ? null : _delete)),
            Expanded(child: _action('جديد', 'plus', const Color(0xFF9A6A20), _busy ? null : _new)),
          ]),
          Row(textDirection: TextDirection.ltr, children: [
            _dateField(), const Spacer(),
            Directionality(textDirection: TextDirection.rtl, child: Row(mainAxisSize: MainAxisSize.min, children: [
              _navigationButton(forward: true), _codeField(), _navigationButton(forward: false),
            ])),
          ]),
          if (_receipt) AppControlSpacing.wrap(AppSelectionField(
            label: 'الصندوق', selectedValue: _cashBoxId,
            selectedText: _cashBoxName,
            options: (_lookups['cash_boxes'] ?? []).map((r) => AppSelectionOption(
              value: r['id'].toString(), label: r['name'].toString())).toList(),
            onAdd: _busy ? null : (dialogContext) => _addLookupRecord('cash_boxes', dialogContext),
            onChanged: (v) => setState(() => _cashBoxId = v),
            decoration: _dec('الصندوق'), textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
          )),
          const Align(alignment: Alignment.centerRight, child: Text('إضافة التفاصيل',
            style: TextStyle(color: AppColors.primary, fontSize: AppStyles.fontSize, fontWeight: FontWeight.w800))),
          // يضع المبلغ بجوار الحساب في المقبوضات وبجوار نوع القيد في القيود.
          if (_receipt)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: _accountPicker()),
              Expanded(flex: 2, child: _field(_amount, 'المبلغ',
                keyboardType: const TextInputType.numberWithOptions(decimal: true))),
            ])
          else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: AppControlSpacing.wrap(DropdownButtonFormField<String>(
                initialValue: _side, decoration: _dec('نوع القيد'),
                items: const [
                  DropdownMenuItem(value: 'debit', child: Text('مدين')),
                  DropdownMenuItem(value: 'credit', child: Text('دائن')),
                ],
                onChanged: _busy ? null : (v) { if (v != null) setState(() => _side = v); },
              ))),
              Expanded(flex: 2, child: _field(_amount, 'المبلغ',
                keyboardType: const TextInputType.numberWithOptions(decimal: true))),
            ]),
          if (!_receipt) _accountPicker(),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: _field(_statement, 'البيان')),
            Expanded(flex: 2, child: _field(_reference, 'المرجع')),
            AppControlSpacing.wrap(SizedBox(width: 43, height: 56, child: ElevatedButton(
              onPressed: _busy ? null : _addItem,
              style: AppButtonStyles.primary(AppColors.primary).copyWith(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                minimumSize: const WidgetStatePropertyAll(Size.zero),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact),
              child: const AppSvgIcon(name: 'plus', color: Colors.white, size: 20),
            ))),
          ]),
          Container(
            decoration: BoxDecoration(color: Colors.white, border: AppVehicleTableStyles.outerBorder,
              borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius)),
            child: ClipRRect(borderRadius: BorderRadius.circular(AppVehicleTableStyles.clipRadius),
              child: SingleChildScrollView(scrollDirection: Axis.horizontal,
                child: SizedBox(width: _receipt ? 650 : 760, child: Column(children: [
                  _tableHeader(),
                  if (_items.isEmpty) SizedBox(height: 42, child: Center(child: Text('لم تتم إضافة ' + (_receipt ? 'مقبوضات' : 'قيود')))),
                  for (var i = 0; i < _items.length; i++) _tableRow(i),
                  _totalRow(),
                ])),
              ),
            ),
          ),
        ]),
      ),
  );

  Widget _tableHeader() => Container(
    height: AppVehicleTableStyles.headerHeight,
    color: AppVehicleTableStyles.headerBackground,
    child: Row(children: [
      Expanded(flex: 3, child: Center(child: Text('الحساب', style: AppVehicleTableStyles.headerText))),
      if (_receipt)
        const SizedBox(width: 105, child: Center(child: Text('المبلغ')))
      else ...[
        SizedBox(width: 90, child: Center(child: Text('مدين', style: AppVehicleTableStyles.headerText))),
        SizedBox(width: 90, child: Center(child: Text('دائن', style: AppVehicleTableStyles.headerText))),
      ],
      Expanded(flex: 2, child: Center(child: Text('البيان', style: AppVehicleTableStyles.headerText))),
      Expanded(flex: 2, child: Center(child: Text('المرجع', style: AppVehicleTableStyles.headerText))),
      SizedBox(width: 42, child: Center(child: Text('حذف', style: AppVehicleTableStyles.headerText))),
    ]),
  );

  Widget _tableRow(int i) {
    final row = _items[i];
    final amount = AppNumberFormat.format(row['amount']);
    return Container(
      height: AppVehicleTableStyles.rowHeight,
      color: i.isEven ? AppVehicleTableStyles.rowBackground : AppVehicleTableStyles.alternateRowBackground,
      child: Row(children: [
        Expanded(flex: 3, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Text(_typeLabel(row['account_type'].toString()) + ': ' + row['account_name'].toString(),
            maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: AppVehicleTableStyles.cellText),
        )),
        if (_receipt)
          SizedBox(width: 105, child: Text(amount, textAlign: TextAlign.center,
            style: AppVehicleTableStyles.cellText))
        else ...[
          SizedBox(width: 90, child: Text(row['side'] == 'debit' ? amount : '',
            textAlign: TextAlign.center, style: AppVehicleTableStyles.cellText)),
          SizedBox(width: 90, child: Text(row['side'] == 'credit' ? amount : '',
            textAlign: TextAlign.center, style: AppVehicleTableStyles.cellText)),
        ],
        Expanded(flex: 2, child: Text((row['statement'] ?? '').toString(),
          maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
          style: AppVehicleTableStyles.cellText)),
        Expanded(flex: 2, child: Text((row['reference'] ?? '').toString(),
          maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
          style: AppVehicleTableStyles.cellText)),
        SizedBox(width: 42, child: IconButton(
          onPressed: _busy ? null : () => setState(() => _items.removeAt(i)),
          padding: EdgeInsets.zero,
          icon: const AppSvgIcon(name: 'trash', color: AppColors.error, size: 18),
        )),
      ]),
    );
  }

  Widget _totalRow() => Container(
    height: AppVehicleTableStyles.rowHeight,
    color: const Color(0xFFE8F1EC),
    child: Row(children: [
      const Expanded(flex: 3, child: Text('الإجمالي', textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
      if (_receipt)
        SizedBox(width: 105, child: Text(AppNumberFormat.format(_total),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900)))
      else ...[
        SizedBox(width: 90, child: Text(AppNumberFormat.format(_debit),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
        SizedBox(width: 90, child: Text(AppNumberFormat.format(_credit),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
      ],
      const Expanded(flex: 4, child: SizedBox()),
      const SizedBox(width: 42),
    ]),
  );
}
