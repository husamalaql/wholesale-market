import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_text_form_field.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/sales_returns_repository.dart';
import 'sales_return_table_page.dart';

/// تعرض نموذج مرتجع المبيعات وتربط الكميات بسطر الفاتورة الأصلية.
class SalesReturnEntryPage extends StatefulWidget {
  const SalesReturnEntryPage({super.key});

  @override
  State<SalesReturnEntryPage> createState() => _SalesReturnEntryPageState();
}

class _SalesReturnEntryPageState extends State<SalesReturnEntryPage> {
  final _repository = SalesReturnsRepository();
  final _reference = TextEditingController();
  final _statement = TextEditingController();
  final _quantity = TextEditingController();
  final _quantityKey = GlobalKey<AppTextFormFieldState>();

  List<Map<String, Object?>> _invoices = [];
  List<Map<String, Object?>> _availableItems = [];
  List<Map<String, Object?>> _items = [];
  List<Map<String, Object?>> _records = [];
  String? _salesId;
  String? _itemId;
  String? _recordId;
  String? _draftId;
  String? _baseline;
  int? _code;
  DateTime _date = DateTime.now();
  bool _loading = true;
  bool _busy = false;

  bool get _editing => _recordId != null;
  bool get _isDraft => _draftId != null;
  bool get _hasChanges => _baseline != null && _snapshot() != _baseline;
  bool get _hasData => _salesId != null || _reference.text.trim().isNotEmpty ||
      _statement.text.trim().isNotEmpty || _items.isNotEmpty;
  double get _totalQuantity => _items.fold<double>(
    0, (sum, row) => sum + (row['quantity'] as num).toDouble(),
  );
  double get _totalAmount => _items.fold<double>(
    0, (sum, row) => sum + (row['quantity'] as num).toDouble() *
        (row['selling_price'] as num).toDouble(),
  );

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _reference.dispose();
    _statement.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final results = await Future.wait([
        _repository.invoices(), _repository.nextCode(), _repository.all(),
      ]);
      if (!mounted) return;
      setState(() {
        _invoices = results[0] as List<Map<String, Object?>>;
        _code = results[1] as int;
        _records = results[2] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات مرتجع المبيعات', type: ToastType.error);
    }
  }

  Map<String, Object?>? get _selectedInvoice {
    for (final row in _invoices) {
      if (row['id'] == _salesId) return row;
    }
    return null;
  }

  String _snapshot() => jsonEncode({
    'sales': _salesId,
    'reference': _reference.text,
    'statement': _statement.text,
    'date': _date.toIso8601String(),
    'items': _items.map((row) => {
      'sales_item_id': row['sales_item_id'],
      'quantity': row['quantity'],
    }).toList(),
  });

  void _captureBaseline() => _baseline = _snapshot();

  String _errorText(Object error) =>
      error.toString().replaceFirst('Bad state: ', '').replaceFirst('Exception: ', '');

  Future<bool> _resolvePending() async {
    if (_isDraft && _hasChanges) {
      final accepted = await AppMessageDialog.show(
        context: context,
        title: 'تحديث المسودة',
        message: 'هل تريد حفظ التعديلات على المسودة الحالية؟',
        confirmText: 'نعم',
        cancelText: 'لا',
        type: MessageDialogType.information,
      );
      if (!mounted) return false;
      if (accepted) {
        try {
          await _saveDraft(id: _draftId);
          if (!mounted) return false;
          AppToast.show(context, message: 'تم تحديث المسودة', type: ToastType.success);
        } catch (error) {
          if (!mounted) return false;
          AppToast.show(context, message: _errorText(error), type: ToastType.error);
          return false;
        }
      }
      return true;
    }
    if (!_editing && !_isDraft && _hasData) {
      final accepted = await AppMessageDialog.show(
        context: context,
        title: 'حفظ كمسودة',
        message: 'هل تريد حفظ البيانات الحالية كمسودة؟',
        confirmText: 'نعم',
        cancelText: 'لا',
        type: MessageDialogType.information,
      );
      if (!mounted) return false;
      if (accepted) {
        try {
          await _saveDraft();
          if (!mounted) return false;
          AppToast.show(context, message: 'تم حفظ المسودة', type: ToastType.success);
        } catch (error) {
          if (!mounted) return false;
          AppToast.show(context, message: _errorText(error), type: ToastType.error);
          return false;
        }
      }
    }
    return true;
  }

  Future<void> _reset({String? preserveSalesId}) async {
    setState(() {
      _recordId = null;
      _draftId = null;
      _salesId = preserveSalesId;
      _itemId = null;
      _items = [];
      _availableItems = [];
      _reference.clear();
      _statement.clear();
      _quantity.clear();
      _date = DateTime.now();
      _loading = true;
    });
    try {
      final values = await Future.wait([
        _repository.nextCode(),
        _repository.all(),
        if (preserveSalesId != null)
          _repository.availableItems(preserveSalesId),
      ]);
      if (!mounted) return;
      setState(() {
        _code = values[0] as int;
        _records = values[1] as List<Map<String, Object?>>;
        _availableItems = preserveSalesId == null
            ? []
            : values[2] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newRecord() async {
    if (_busy || !await _resolvePending() || !mounted) return;
    await _reset();
  }

  Future<void> _selectInvoice(String? id) async {
    if (id == null) return;
    try {
      final rows = await _repository.availableItems(id, excludeReturnId: _recordId);
      if (!mounted) return;
      setState(() {
        _salesId = id;
        _availableItems = rows;
        _itemId = null;
        _items = [];
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تحميل أصناف الفاتورة', type: ToastType.error);
    }
  }

  void _addItem() {
    if (_itemId == null) {
      AppToast.show(context, message: 'اختر الصنف', type: ToastType.error);
      return;
    }
    final quantity = AppNumberFormat.parse(_quantity.text);
    if (quantity == null || quantity <= 0) {
      _quantityKey.currentState?.showInvalid('أدخل كمية صحيحة');
      return;
    }
    final source = _availableItems.firstWhere((row) => row['sales_item_id'] == _itemId);
    final already = _items.where((row) => row['sales_item_id'] == _itemId)
        .fold<double>(0, (sum, row) => sum + (row['quantity'] as num).toDouble());
    final remaining = (source['remaining_quantity'] as num).toDouble();
    if (quantity + already > remaining + 0.000000001) {
      _quantityKey.currentState?.showInvalid(
        'الكمية أكبر من المتبقي: ${AppNumberFormat.format(remaining - already)}',
      );
      return;
    }
    final price = (source['selling_price'] as num).toDouble();
    setState(() {
      _items.add({
        'sales_item_id': source['sales_item_id'],
        'item_id': source['item_id'],
        'item_name': source['item_name'],
        'item_unit': source['item_unit'],
        'quantity': quantity,
        'selling_price': price,
        'remaining_quantity': remaining,
      });
      _itemId = null;
      _quantity.clear();
    });
  }

  Future<String> _saveDraft({String? id}) => _repository.saveDraft(
    id: id,
    salesId: _salesId,
    reference: _reference.text,
    statement: _statement.text,
    date: _date,
    items: _items,
  );

  Future<void> _save() async {
    if (_busy) return;
    if (_salesId == null) {
      AppToast.show(context, message: 'اختر فاتورة تسجيل المبيعات', type: ToastType.error);
      return;
    }
    if (_items.isEmpty) {
      AppToast.show(context, message: 'أضف صنفاً واحداً على الأقل', type: ToastType.error);
      return;
    }
    final accepted = await AppMessageDialog.show(
      context: context,
      title: _isDraft ? 'حفظ مرتجع المبيعات' : (_editing ? 'تأكيد تعديل المرتجع' : 'تأكيد حفظ المرتجع'),
      message: _isDraft ? 'هل تريد تحويل المسودة إلى مرتجع محفوظ؟' :
          (_editing ? 'هل تريد حفظ تعديلات المرتجع؟' : 'هل تريد حفظ مرتجع المبيعات؟'),
      confirmText: 'حفظ',
      cancelText: 'إلغاء',
      type: MessageDialogType.information,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      if (_isDraft) {
        await _repository.promoteDraft(
          _draftId!,
          salesId: _salesId!,
          reference: _reference.text,
          statement: _statement.text,
          date: _date,
          items: _items,
        );
      } else {
        await _repository.save(
          id: _recordId,
          code: _code,
          salesId: _salesId!,
          reference: _reference.text,
          statement: _statement.text,
          date: _date,
          items: _items,
        );
      }
      if (!mounted) return;
      AppToast.show(
        context,
        message: _editing ? 'تم تعديل مرتجع المبيعات' : 'تم حفظ مرتجع المبيعات',
        type: ToastType.success,
      );
      await _reset(preserveSalesId: _salesId);
    } catch (error) {
      if (mounted) AppToast.show(context, message: _errorText(error), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadRecord(String id) async {
    setState(() => _loading = true);
    try {
      final record = await _repository.byId(id);
      final records = await _repository.all();
      if (!mounted || record == null) return;
      final salesId = record['sales_id'] as String;
      final available = await _repository.availableItems(salesId, excludeReturnId: id);
      if (!mounted) return;
      setState(() {
        _recordId = id;
        _draftId = null;
        _code = record['code'] as int;
        _salesId = salesId;
        _reference.text = record['reference']?.toString() ?? '';
        _statement.text = record['statement']?.toString() ?? '';
        _date = DateTime.tryParse(record['date']?.toString() ?? '') ?? DateTime.now();
        _availableItems = available;
        _items = List<Map<String, Object?>>.from(record['items'] as List).map((row) {
          final source = available.firstWhere(
            (item) => item['sales_item_id'] == row['sales_item_id'],
            orElse: () => <String, Object?>{},
          );
          return {
            ...row,
            'remaining_quantity': source['remaining_quantity'] ?? row['quantity'],
          };
        }).toList();
        _records = records;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل مرتجع المبيعات', type: ToastType.error);
      }
    }
  }

  Future<void> _loadDraft(String id) async {
    setState(() => _loading = true);
    try {
      final record = await _repository.draftById(id);
      if (!mounted || record == null) return;
      final salesId = record['sales_id'] as String?;
      final available = salesId == null
          ? <Map<String, Object?>>[]
          : await _repository.availableItems(salesId);
      if (!mounted) return;
      setState(() {
        _recordId = null;
        _draftId = id;
        _code = record['code'] as int;
        _salesId = salesId;
        _reference.text = record['reference']?.toString() ?? '';
        _statement.text = record['statement']?.toString() ?? '';
        _date = DateTime.tryParse(record['date']?.toString() ?? '') ?? DateTime.now();
        _availableItems = available;
        _items = List<Map<String, Object?>>.from(record['items'] as List).map((row) {
          final source = available.firstWhere(
            (item) => item['sales_item_id'] == row['sales_item_id'],
            orElse: () => <String, Object?>{},
          );
          return {
            ...row,
            'remaining_quantity': source['remaining_quantity'] ?? row['quantity'],
          };
        }).toList();
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل مسودة المرتجع', type: ToastType.error);
      }
    }
  }

  Future<void> _openHistory() async {
    if (_busy || !await _resolvePending() || !mounted) return;
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => const SalesReturnTablePage()),
    );
    if (!mounted || selected == null) return;
    if (selected['is_draft'] == true) {
      await _loadDraft(selected['id'] as String);
    } else {
      await _loadRecord(selected['id'] as String);
    }
  }

  Future<void> _delete() async {
    if ((!_editing && !_isDraft) || _busy) return;
    final isDraft = _isDraft;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: isDraft ? 'حذف المسودة' : 'حذف المرتجع',
      message: isDraft ? 'هل تريد حذف هذه المسودة؟' : 'هل تريد حذف مرتجع المبيعات؟',
      confirmText: 'حذف',
      cancelText: 'إلغاء',
      type: MessageDialogType.danger,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      if (isDraft) {
        await _repository.deleteDraft(_draftId!);
      } else {
        await _repository.delete(_recordId!);
      }
      if (!mounted) return;
      AppToast.show(context, message: 'تم الحذف', type: ToastType.success);
      await _reset();
    } catch (error) {
      if (mounted) AppToast.show(context, message: _errorText(error), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _recordIndex => _records.indexWhere((row) => row['id'] == _recordId);

  Future<void> _navigate(bool next) async {
    if (_busy || _isDraft || !await _resolvePending() || !mounted) return;
    final current = _recordIndex;
    if (next) {
      if (!_editing || current == 0) await _reset();
      else if (current > 0) await _loadRecord(_records[current - 1]['id'] as String);
      return;
    }
    if (!_editing) {
      if (_records.isNotEmpty) await _loadRecord(_records.first['id'] as String);
      return;
    }
    if (current >= 0 && current < _records.length - 1) await _loadRecord(_records[current + 1]['id'] as String);
  }

  String _dateText() =>
      '${_date.year.toString().padLeft(4, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.day.toString().padLeft(2, '0')}';

  InputDecoration _decoration(String label) => AppInputStyles.decoration(label: label).copyWith(
    constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
  );

  Widget _field(TextEditingController controller, String label, {
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    GlobalKey<AppTextFormFieldState>? key,
  }) => AppTextFormField(
    key: key,
    controller: controller,
    label: label,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    decoration: _decoration(label),
    style: AppInputStyles.inputText.copyWith(fontSize: 18),
  );

  Widget _action(String label, String icon, Color color, VoidCallback? onPressed) =>
      AppControlSpacing.wrap(SizedBox(
        height: 56,
        child: ElevatedButton.icon(
          onPressed: onPressed,
          icon: AppSvgIcon(name: icon, color: Colors.white, size: 18),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          style: AppButtonStyles.primary(color),
        ),
      ));

  Widget _recordNavigationButton({required bool forward, required bool enabled}) =>
      AppControlSpacing.wrap(SizedBox(
        width: 48,
        height: 56,
        child: OutlinedButton(
          onPressed: enabled && !_busy ? () => _navigate(forward) : null,
          style: AppButtonStyles.outlined(
            foregroundColor: AppColors.primary,
            backgroundColor: const Color(0xFFF1F4F2),
          ).copyWith(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            minimumSize: const WidgetStatePropertyAll(Size.zero),
            fixedSize: const WidgetStatePropertyAll(Size(48, 56)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          child: Transform.flip(
            flipX: forward,
            child: const AppSvgIcon(name: 'angle', size: 19, color: AppColors.primary),
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final invoice = _selectedInvoice;
    final deferred = invoice?['sale_type'] == 'deferred';
    final accountLabel = deferred ? 'العميل' : 'الصندوق';
    final index = _recordIndex;
    final canNext = !_isDraft && (!_editing || index >= 0);
    final canPrevious = !_isDraft && (!_editing
        ? _records.isNotEmpty
        : index >= 0 && index < _records.length - 1);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: const Text('مرتجع المبيعات'),
        actions: const [AppBackButton()],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(9, 1, 9, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: _action(_editing ? 'تعديل' : 'حفظ', _editing ? 'pencil' : 'save', AppColors.primary, _busy ? null : _save)),
                    Expanded(child: _action('السجل', 'table', const Color(0xFF287C83), _busy ? null : _openHistory)),
                    Expanded(child: _action('حذف', 'trash', AppColors.error, _busy || (!_editing && !_isDraft) ? null : _delete)),
                    Expanded(child: _action('جديد', 'plus', const Color(0xFF9A6A20), _busy ? null : _newRecord)),
                  ]),
                  Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      AppControlSpacing.wrap(IntrinsicWidth(
                        child: InkWell(
                          onTap: () async {
                            final date = await showDatePicker(
                              context: context, initialDate: _date,
                              firstDate: DateTime(2000), lastDate: DateTime(2100),
                            );
                            if (date != null && mounted) setState(() => _date = date);
                          },
                          child: InputDecorator(
                            decoration: _decoration(''),
                            child: Text(_dateText(), textDirection: TextDirection.ltr,
                                style: AppInputStyles.inputText.copyWith(fontSize: 18)),
                          ),
                        ),
                      )),
                      const Spacer(),
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _recordNavigationButton(forward: true, enabled: canNext),
                            Container(
                              constraints: const BoxConstraints(minWidth: 100, minHeight: 56),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                border: Border.all(color: AppStyles.inputBorder),
                                borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
                              ),
                              child: Text('# ${_code ?? '—'} #', style: AppInputStyles.inputText.copyWith(fontSize: 18)),
                            ),
                            _recordNavigationButton(forward: false, enabled: canPrevious),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AppControlSpacing.wrap(AppSelectionField(
                    label: 'فاتورة تسجيل المبيعات',
                    selectedValue: _salesId,
                    selectedText: invoice == null ? null :
                        'فاتورة #${invoice['code']} - ${invoice['account_name']}',
                    options: _invoices.map((row) => AppSelectionOption(
                      value: row['id'] as String,
                      label: 'فاتورة #${row['code']} - ${row['account_name']}',
                      cells: [
                        row['code']?.toString() ?? '',
                        row['account_name']?.toString() ?? '',
                        row['sale_type'] == 'deferred' ? 'آجل' : 'نقد',
                        row['employee_name']?.toString() ?? '',
                        row['vehicle_number']?.toString() ?? '',
                        row['date']?.toString().split('T').first ?? '',
                      ],
                    )).toList(),
                    columnHeaders: const ['رقم الفاتورة', 'العميل / الصندوق', 'النوع', 'البائع', 'المركبة', 'التاريخ'],
                    onChanged: (value) { if (!_busy) _selectInvoice(value); },
                    decoration: _decoration('فاتورة تسجيل المبيعات'),
                    textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
                  )),
                  Row(children: [
                    Expanded(flex: 3, child: AppControlSpacing.wrap(InputDecorator(
                      decoration: _decoration('اسم البائع'),
                      child: Text(
                        invoice?['employee_name']?.toString() ?? 'يظهر البائع تلقائياً بعد اختيار الفاتورة',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppInputStyles.inputText.copyWith(
                          color: invoice == null ? AppColors.textSecondary : AppColors.textPrimary,
                          fontSize: 18,
                        ),
                      ),
                    ))),
                    Expanded(flex: 3, child: AppControlSpacing.wrap(InputDecorator(
                      decoration: _decoration(accountLabel),
                      child: Text(
                        invoice?['account_name']?.toString() ?? 'يظهر الحساب تلقائياً بعد اختيار الفاتورة',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: AppInputStyles.inputText.copyWith(
                          color: invoice == null ? AppColors.textSecondary : AppColors.textPrimary,
                          fontSize: 18,
                        ),
                      ),
                    ))),
                    Expanded(flex: 1, child: AppControlSpacing.wrap(Container(
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: invoice == null ? AppColors.pageBackground :
                            (deferred ? const Color(0xFFFFEEEE) : const Color(0xFFEAF6EF)),
                        border: Border.all(color: invoice == null ? AppStyles.inputBorder :
                            (deferred ? AppColors.error : AppColors.success)),
                        borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
                      ),
                      child: Text(
                        invoice == null ? '—' : (deferred ? 'آجل' : 'نقد'),
                        style: TextStyle(
                          color: deferred ? AppColors.error : AppColors.success,
                          fontWeight: FontWeight.w800, fontSize: 17,
                        ),
                      ),
                    ))),
                  ]),
                  Row(children: [
                    Expanded(flex: 3, child: _field(_statement, 'البيان')),
                    Expanded(flex: 1, child: _field(_reference, 'المرجع')),
                  ]),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text('إضافة الأصناف المرتجعة', style: TextStyle(
                      color: AppColors.primary, fontSize: AppStyles.fontSize, fontWeight: FontWeight.w800,
                    )),
                  ),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 4, child: AppControlSpacing.wrap(AppSelectionField(
                      label: 'الصنف',
                      selectedValue: _itemId,
                      options: _availableItems.where((row) =>
                        (row['remaining_quantity'] as num).toDouble() > 0
                      ).map((row) => AppSelectionOption(
                        value: row['sales_item_id'] as String,
                        label: row['item_name']?.toString() ?? '',
                        cells: [
                          row['item_code']?.toString() ?? '',
                          row['item_name']?.toString() ?? '',
                          row['item_unit']?.toString() ?? '',
                          AppNumberFormat.format(row['original_quantity']),
                          AppNumberFormat.format(row['returned_quantity']),
                          AppNumberFormat.format(row['remaining_quantity']),
                          AppNumberFormat.format(row['selling_price']),
                        ],
                      )).toList(),
                      columnHeaders: const ['#', 'الصنف', 'الوحدة', 'كمية الفاتورة', 'المردود سابقاً', 'المتبقي', 'سعر البيع'],
                      onChanged: (value) => setState(() => _itemId = value),
                      decoration: _decoration('الصنف'),
                      textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
                    ))),
                    Expanded(flex: 2, child: _field(
                      _quantity, 'كمية المرتجع',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [ThousandsDecimalInputFormatter()],
                      key: _quantityKey,
                    )),
                    AppControlSpacing.wrap(SizedBox(
                      width: 43, height: 56,
                      child: ElevatedButton(
                        onPressed: _busy || _salesId == null ? null : _addItem,
                        style: AppButtonStyles.primary(AppColors.primary).copyWith(
                          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                          minimumSize: const WidgetStatePropertyAll(Size.zero),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const AppSvgIcon(name: 'plus', color: Colors.white, size: 21),
                      ),
                    )),
                  ]),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: AppVehicleTableStyles.outerBorder,
                      borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppVehicleTableStyles.clipRadius),
                      child: Column(children: [
                        Container(
                          height: 40,
                          color: AppVehicleTableStyles.headerBackground,
                          child: Row(children: [
                            Expanded(child: _header('الصنف')),
                            _header('المتبقي', width: 68),
                            _header('المرتجع', width: 68),
                            _header('السعر', width: 68),
                            _header('المبلغ', width: 78),
                            _header('حذف', width: 42),
                          ]),
                        ),
                        if (_items.isEmpty)
                          const SizedBox(height: 44, child: Center(child: Text('لم تتم إضافة أصناف مرتجعة')))
                        else
                          for (var i = 0; i < _items.length; i++)
                            Container(
                              height: 42,
                              color: i.isEven ? AppVehicleTableStyles.rowBackground : AppVehicleTableStyles.alternateRowBackground,
                              child: Row(children: [
                                Expanded(child: Center(child: Text(
                                  _items[i]['item_name']?.toString() ?? '',
                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: AppVehicleTableStyles.cellText,
                                ))),
                                _cell(AppNumberFormat.format(_items[i]['remaining_quantity']), width: 68),
                                _cell(AppNumberFormat.format(_items[i]['quantity']), width: 68),
                                _cell(AppNumberFormat.format(_items[i]['selling_price']), width: 68),
                                _cell(AppNumberFormat.format(
                                  (_items[i]['quantity'] as num).toDouble() *
                                  (_items[i]['selling_price'] as num).toDouble(),
                                ), width: 78),
                                SizedBox(
                                  width: 42,
                                  child: IconButton(
                                    onPressed: _busy ? null : () => setState(() => _items.removeAt(i)),
                                    padding: EdgeInsets.zero,
                                    icon: const AppSvgIcon(name: 'trash', color: AppColors.error, size: 17),
                                  ),
                                ),
                              ]),
                            ),
                        Container(
                          height: 42,
                          color: const Color(0xFFE8F1EC),
                          child: Row(children: [
                            Expanded(child: _cell('الإجمالي')),
                            _cell('—', width: 68),
                            _cell(AppNumberFormat.format(_totalQuantity), width: 68),
                            _cell('—', width: 68),
                            _cell(AppNumberFormat.format(_totalAmount), width: 78),
                            const SizedBox(width: 42),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _header(String value, {double? width}) => SizedBox(
    width: width, height: 40,
    child: Center(child: Text(value, style: AppVehicleTableStyles.headerText)),
  );

  Widget _cell(String value, {double? width}) => SizedBox(
    width: width,
    child: Center(child: Text(value, style: AppVehicleTableStyles.cellText)),
  );
}
