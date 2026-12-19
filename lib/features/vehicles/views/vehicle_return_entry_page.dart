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
import '../data/vehicle_returns_repository.dart';
import 'vehicle_return_table_page.dart';

/// تعرض نموذج مردود المركبة وتربط كل صنف بالكمية المتبقية من تسجيله الأصلي.
class VehicleReturnEntryPage extends StatefulWidget {
  const VehicleReturnEntryPage({super.key});

  @override
  State<VehicleReturnEntryPage> createState() => _VehicleReturnEntryPageState();
}

class _VehicleReturnEntryPageState extends State<VehicleReturnEntryPage> {
  final _repository = VehicleReturnsRepository();
  final _reference = TextEditingController();
  final _statement = TextEditingController();
  final _quantity = TextEditingController();
  final _quantityKey = GlobalKey<AppTextFormFieldState>();

  List<Map<String, Object?>> _vehicles = [];
  List<Map<String, Object?>> _availableItems = [];
  List<Map<String, Object?>> _items = [];
  List<Map<String, Object?>> _records = [];
  String? _vehicleId;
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
  bool get _hasData => _vehicleId != null || _reference.text.trim().isNotEmpty ||
      _statement.text.trim().isNotEmpty || _items.isNotEmpty;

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
        _repository.lookups(), _repository.nextCode(), _repository.all(),
      ]);
      if (!mounted) return;
      final lookups = results[0] as Map<String, List<Map<String, Object?>>>;
      setState(() {
        _vehicles = lookups['vehicles']!;
        _code = results[1] as int;
        _records = results[2] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات مردود المركبة', type: ToastType.error);
    }
  }

  String _snapshot() => jsonEncode({
    'vehicle': _vehicleId,
    'reference': _reference.text,
    'statement': _statement.text,
    'date': _date.toIso8601String(),
    'items': _items.map((e) => {
      'vehicle_item_id': e['vehicle_item_id'],
      'quantity': e['quantity'],
    }).toList(),
  });

  void _captureBaseline() => _baseline = _snapshot();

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

  String _errorText(Object error) =>
      error.toString().replaceFirst('Bad state: ', '').replaceFirst('Exception: ', '');

  Future<void> _reset() async {
    setState(() {
      _recordId = null;
      _draftId = null;
      _vehicleId = null;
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
      final values = await Future.wait([_repository.nextCode(), _repository.all()]);
      if (!mounted) return;
      setState(() {
        _code = values[0] as int;
        _records = values[1] as List<Map<String, Object?>>;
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

  Map<String, Object?>? get _selectedVehicle {
    for (final row in _vehicles) {
      if (row['id'] == _vehicleId) return row;
    }
    return null;
  }

  Future<void> _selectVehicle(String? id) async {
    if (id == null) return;
    try {
      final rows = await _repository.availableItems(id, excludeReturnId: _recordId);
      if (!mounted) return;
      setState(() {
        _vehicleId = id;
        _availableItems = rows;
        _itemId = null;
        _items = [];
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تحميل أصناف المركبة', type: ToastType.error);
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
    final source = _availableItems.firstWhere((row) => row['vehicle_item_id'] == _itemId);
    final already = _items.where((row) => row['vehicle_item_id'] == _itemId)
        .fold<double>(0, (sum, row) => sum + (row['quantity'] as num).toDouble());
    final remaining = (source['remaining_quantity'] as num).toDouble();
    if (quantity + already > remaining + 0.000000001) {
      _quantityKey.currentState?.showInvalid('الكمية أكبر من المتبقي: ${AppNumberFormat.format(remaining - already)}');
      return;
    }
    setState(() {
      _items.add({
        'vehicle_item_id': source['vehicle_item_id'],
        'item_id': source['item_id'],
        'item_name': source['item_name'],
        'item_unit': source['item_unit'],
        'quantity': quantity,
        'remaining_quantity': remaining,
      });
      _itemId = null;
      _quantity.clear();
    });
  }

  Future<String> _saveDraft({String? id}) => _repository.saveDraft(
    id: id,
    vehicleId: _vehicleId,
    reference: _reference.text,
    statement: _statement.text,
    date: _date,
    items: _items,
  );

  Future<void> _save() async {
    if (_busy) return;
    if (_vehicleId == null) {
      AppToast.show(context, message: 'اختر رقم تسجيل المركبة', type: ToastType.error);
      return;
    }
    if (_items.isEmpty) {
      AppToast.show(context, message: 'أضف صنفاً واحداً على الأقل', type: ToastType.error);
      return;
    }
    final accepted = await AppMessageDialog.show(
      context: context,
      title: _isDraft ? 'حفظ مردود المركبة' : (_editing ? 'تأكيد تعديل المردود' : 'تأكيد حفظ المردود'),
      message: _isDraft ? 'هل تريد تحويل المسودة إلى مردود محفوظ؟' :
          (_editing ? 'هل تريد حفظ تعديلات المردود؟' : 'هل تريد حفظ مردود المركبة؟'),
      confirmText: 'حفظ',
      cancelText: 'إلغاء',
      type: MessageDialogType.information,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      if (_isDraft) {
        final savedId = await _repository.promoteDraft(
          _draftId!,
          vehicleId: _vehicleId!,
          reference: _reference.text,
          statement: _statement.text,
          date: _date,
          items: _items,
        );
        if (!mounted) return;
        AppToast.show(context, message: 'تم حفظ مردود المركبة', type: ToastType.success);
        await _loadRecord(savedId);
      } else {
        final savedId = await _repository.save(
          id: _recordId,
          code: _code,
          vehicleId: _vehicleId!,
          reference: _reference.text,
          statement: _statement.text,
          date: _date,
          items: _items,
        );
        if (!mounted) return;
        AppToast.show(context, message: _editing ? 'تم تعديل المردود' : 'تم حفظ مردود المركبة', type: ToastType.success);
        await _loadRecord(savedId);
      }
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
      final vehicleId = record['vehicle_id'] as String;
      final available = await _repository.availableItems(vehicleId, excludeReturnId: id);
      if (!mounted) return;
      setState(() {
        _recordId = id;
        _draftId = null;
        _code = record['code'] as int;
        _vehicleId = vehicleId;
        _reference.text = record['reference']?.toString() ?? '';
        _statement.text = record['statement']?.toString() ?? '';
        _date = DateTime.tryParse(record['date']?.toString() ?? '') ?? DateTime.now();
        _availableItems = available;
        _items = List<Map<String, Object?>>.from(record['items'] as List).map((row) {
          final source = available.firstWhere(
            (item) => item['vehicle_item_id'] == row['vehicle_item_id'],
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
        AppToast.show(context, message: 'تعذر تحميل المردود', type: ToastType.error);
      }
    }
  }

  Future<void> _loadDraft(String id) async {
    setState(() => _loading = true);
    try {
      final record = await _repository.draftById(id);
      if (!mounted || record == null) return;
      final vehicleId = record['vehicle_id'] as String?;
      final available = vehicleId == null ? <Map<String, Object?>>[] :
          await _repository.availableItems(vehicleId);
      if (!mounted) return;
      setState(() {
        _recordId = null;
        _draftId = id;
        _code = record['code'] as int;
        _vehicleId = vehicleId;
        _reference.text = record['reference']?.toString() ?? '';
        _statement.text = record['statement']?.toString() ?? '';
        _date = DateTime.tryParse(record['date']?.toString() ?? '') ?? DateTime.now();
        _availableItems = available;
        _items = List<Map<String, Object?>>.from(record['items'] as List).map((row) {
          final source = available.firstWhere(
            (item) => item['vehicle_item_id'] == row['vehicle_item_id'],
            orElse: () => <String, Object?>{},
          );
          return {...row, 'remaining_quantity': source['remaining_quantity'] ?? row['quantity']};
        }).toList();
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل المسودة', type: ToastType.error);
      }
    }
  }

  Future<void> _openHistory() async {
    if (_busy) return;
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => const VehicleReturnTablePage()),
    );
    if (!mounted || selected == null || !await _resolvePending() || !mounted) return;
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
      title: isDraft ? 'حذف المسودة' : 'حذف المردود',
      message: isDraft ? 'هل تريد حذف هذه المسودة؟' : 'هل تريد حذف مردود المركبة؟',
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

  /// يعرض أزرار التنقل بين مردودات المركبات بنفس اتجاه وأبعاد شاشة المركبات.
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
    final vehicle = _selectedVehicle;
    final supplier = vehicle?['supplier_name']?.toString() ?? '';
    final phone = vehicle?['supplier_phone']?.toString() ?? '';
    final index = _recordIndex;
    final canNext = !_isDraft && (!_editing || index >= 0);
    final canPrevious = !_isDraft && (!_editing
        ? _records.isNotEmpty
        : index >= 0 && index < _records.length - 1);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: const Text('مردود المركبة'),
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
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppControlSpacing.wrap(AppSelectionField(
                          label: 'رقم تسجيل المركبة',
                          selectedValue: _vehicleId,
                          selectedText: vehicle == null ? null :
                              '#${vehicle['code']} - ${vehicle['supplier_name']}',
                          options: _vehicles.map((row) => AppSelectionOption(
                            value: row['id'] as String,
                            label: '#${row['code']} - ${row['supplier_name']}',
                            cells: [row['code']?.toString() ?? '', row['vehicle_number']?.toString() ?? '', row['supplier_name']?.toString() ?? '', row['supplier_phone']?.toString() ?? '—'],
                          )).toList(),
                          columnHeaders: const ['رقم التسجيل', 'رقم المركبة', 'المورد', 'الهاتف'],
                          onChanged: (value) { if (!_busy) _selectVehicle(value); },
                          decoration: _decoration('رقم تسجيل المركبة'),
                          textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
                        )),
                      ),
                      Expanded(
                        child: AppControlSpacing.wrap(InputDecorator(
                          decoration: _decoration('المورد'),
                          child: Text(
                            vehicle == null ? 'يظهر المورد تلقائياً بعد اختيار المركبة' :
                                (phone.isEmpty ? supplier : '$supplier - $phone'),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: AppInputStyles.inputText.copyWith(
                              color: vehicle == null ? AppColors.textSecondary : AppColors.textPrimary,
                              fontSize: 18,
                            ),
                          ),
                        )),
                      ),
                    ],
                  ),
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
                        value: row['vehicle_item_id'] as String,
                        label: row['item_name']?.toString() ?? '',
                        cells: [
                          row['item_code']?.toString() ?? '',
                          row['item_name']?.toString() ?? '',
                          row['item_unit']?.toString() ?? '',
                          AppNumberFormat.format(row['original_quantity']),
                          AppNumberFormat.format(row['sold_quantity']),
                          AppNumberFormat.format(row['returned_quantity']),
                          AppNumberFormat.format(row['remaining_quantity']),
                        ],
                      )).toList(),
                      columnHeaders: const ['#', 'الصنف', 'الوحدة', 'الأصلية', 'المباع', 'المردود', 'المتبقي'],
                      onChanged: (value) => setState(() => _itemId = value),
                      decoration: _decoration('الصنف'),
                      textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
                    ))),
                    Expanded(flex: 2, child: _field(
                      _quantity, 'كمية المردود',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [ThousandsDecimalInputFormatter()],
                      key: _quantityKey,
                    )),
                    AppControlSpacing.wrap(SizedBox(
                      width: 43, height: 56,
                      child: ElevatedButton(
                        onPressed: _busy || _vehicleId == null ? null : _addItem,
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
                            _header('المتبقي', width: 76),
                            _header('المردود', width: 76),
                            _header('حذف', width: 42),
                          ]),
                        ),
                        if (_items.isEmpty)
                          const SizedBox(height: 44, child: Center(child: Text('لم تتم إضافة أصناف مردودة')))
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
                                _cell(AppNumberFormat.format(_items[i]['remaining_quantity']), width: 76),
                                _cell(AppNumberFormat.format(_items[i]['quantity']), width: 76),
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
                            _cell('—', width: 76),
                            _cell(AppNumberFormat.format(_items.fold<double>(
                              0, (sum, row) => sum + (row['quantity'] as num).toDouble(),
                            )), width: 76),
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
    width: width,
    height: 40,
    child: Center(child: Text(value, style: AppVehicleTableStyles.headerText)),
  );

  Widget _cell(String value, {double? width}) => SizedBox(
    width: width,
    child: Center(child: Text(value, style: AppVehicleTableStyles.cellText)),
  );
}
