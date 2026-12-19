import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/app_text_form_field.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/views/account_entry_page.dart';
import '../data/vehicles_repository.dart';
import 'vehicle_table_page.dart';

/// تعرض نموذج تسجيل المركبة وأصنافها، وتدعم الحفظ والتعديل والحذف.
class VehicleEntryPage extends StatefulWidget {
  const VehicleEntryPage({
    super.key,
    this.returnCreatedOnSave = false,
    this.initialVehicleId,
  });

  final bool returnCreatedOnSave;
  final String? initialVehicleId;

  @override
  State<VehicleEntryPage> createState() => _VehicleEntryPageState();
}

class _VehicleEntryPageState extends State<VehicleEntryPage> {
  final _repository = VehiclesRepository();
  final _vehicleNumber = TextEditingController();
  // يحتفظ بنص المورد المعروض أثناء البحث والاختيار.
  final _supplierSearch = TextEditingController();
  final _driverName = TextEditingController();
  final _reference = TextEditingController();
  final _statement = TextEditingController();
  final _quantity = TextEditingController();
  final _sellingPrice = TextEditingController();
  final _vehicleNumberFieldKey = GlobalKey<AppTextFormFieldState>();
  final _driverNameFieldKey = GlobalKey<AppTextFormFieldState>();
  final _quantityFieldKey = GlobalKey<AppTextFormFieldState>();
  final _sellingPriceFieldKey = GlobalKey<AppTextFormFieldState>();

  Map<String, List<Map<String, Object?>>> _lookups = {};
  List<Map<String, Object?>> _vehicleItems = [];
  // يحتفظ بالسجلات مرتبة حسب رقم التسجيل لتسهيل التنقل بينها.
  List<Map<String, Object?>> _records = [];
  String? _supplierId;
  String? _itemId;
  String? _recordCurrencyName;
  String? _recordCurrencySymbol;
  String? _recordId;
  String? _draftId;
  String? _baselineSnapshot;
  int? _code;
  DateTime _date = DateTime.now();
  bool _loading = true;
  bool _busy = false;
  bool _sharingPdf = false;

  bool get _editing => _recordId != null;
  bool get _isDraft => _draftId != null;
  bool get _hasChanges => _baselineSnapshot != null && _snapshot() != _baselineSnapshot;
  bool get _hasNewData => _supplierId != null || _vehicleNumber.text.trim().isNotEmpty ||
      _driverName.text.trim().isNotEmpty || _reference.text.trim().isNotEmpty ||
      _statement.text.trim().isNotEmpty || _vehicleItems.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    for (final controller in [
      _vehicleNumber, _supplierSearch, _driverName, _reference, _statement,
      _quantity, _sellingPrice,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final results = await Future.wait([
        _repository.lookups(),
        _repository.nextCode(),
        _repository.all(),
      ]);
      if (!mounted) return;
      final lookups = results[0] as Map<String, List<Map<String, Object?>>>;
      setState(() {
        _lookups = lookups;
        _recordCurrencyName = lookups['currency']?.isEmpty == true ? null : lookups['currency']?.first['currency_name']?.toString();
        _recordCurrencySymbol = lookups['currency']?.isEmpty == true ? null : lookups['currency']?.first['currency_symbol']?.toString();
        _code = results[1] as int;
        _records = results[2] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
      final initialId = widget.initialVehicleId;
      if (initialId != null && initialId.isNotEmpty) {
        await _loadRecord(initialId);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات التسجيل', type: ToastType.error);
    }
  }


  Future<void> _newRecord() async {
    if (_busy) return;
    final proceed = await _resolvePendingData();
    if (!proceed || !mounted) return;
    await _resetRecord();
  }

  Future<void> _resetRecord() async {
    setState(() {
      _recordId = null;
      _draftId = null;
      _recordCurrencyName = _lookups['currency']?.isEmpty == true ? null : _lookups['currency']?.first['currency_name']?.toString();
      _recordCurrencySymbol = _lookups['currency']?.isEmpty == true ? null : _lookups['currency']?.first['currency_symbol']?.toString();
      _baselineSnapshot = null;
      _vehicleItems = [];
      _supplierId = null;
      _itemId = null;
      _date = DateTime.now();
      _vehicleNumber.clear();
      _supplierSearch.clear();
      _driverName.clear();
      _reference.clear();
      _statement.clear();
      _quantity.clear();
      _sellingPrice.clear();
      _loading = true;
    });
    try {
      final values = await Future.wait([
        _repository.nextCode(), _repository.all(),
      ]);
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

  String _snapshot() => jsonEncode({
    'supplier': _supplierId,
    'vehicle': _vehicleNumber.text,
    'driver': _driverName.text,
    'reference': _reference.text,
    'statement': _statement.text,
    'date': _date.toIso8601String(),
    'items': _vehicleItems.map((item) => {
      'item_id': item['item_id'],
      'quantity': item['quantity'],
      'selling_price': item['selling_price'],
    }).toList(),
  });

  void _captureBaseline() => _baselineSnapshot = _snapshot();

  Future<String> _saveCurrentAsDraft({String? id}) => _repository.saveDraft(
    id: id,
    supplierId: _supplierId,
    vehicleNumber: _vehicleNumber.text,
    driverName: _driverName.text,
    reference: _reference.text,
    statement: _statement.text,
    date: _date,
    items: _vehicleItems,
  );

  Future<bool> _resolvePendingData() async {
    if (_isDraft && _hasChanges) {
      final update = await AppMessageDialog.show(
        context: context,
        title: 'تعديل المسودة',
        message: 'هل تريد تعديل المسودة الحالية؟',
        confirmText: 'نعم',
        cancelText: 'لا',
        type: MessageDialogType.information,
      );
      if (!mounted) return false;
      if (update) {
        try {
          await _saveCurrentAsDraft(id: _draftId);
          if (!mounted) return false;
          AppToast.show(context, message: 'تم تحديث المسودة', type: ToastType.success);
        } catch (_) {
          if (!mounted) return false;
          AppToast.show(context, message: 'تعذر تحديث المسودة', type: ToastType.error);
          return false;
        }
      }
      return true;
    }
    if (!_editing && !_isDraft && _hasNewData) {
      final saveDraft = await AppMessageDialog.show(
        context: context,
        title: 'حفظ كمسودة',
        message: 'هل تريد حفظ البيانات الحالية كمسودة؟',
        confirmText: 'نعم',
        cancelText: 'لا',
        type: MessageDialogType.information,
      );
      if (!mounted) return false;
      if (saveDraft) {
        try {
          await _saveCurrentAsDraft();
          if (!mounted) return false;
          AppToast.show(context, message: 'تم حفظ المسودة', type: ToastType.success);
        } catch (_) {
          if (!mounted) return false;
          AppToast.show(context, message: 'تعذر حفظ المسودة', type: ToastType.error);
          return false;
        }
      }
    }
    return true;
  }

  void _addItem() {
    if (_itemId == null) {
      AppToast.show(context, message: 'اختر الصنف', type: ToastType.error);
      return;
    }
    if (_quantity.text.trim().isEmpty) {
      _quantityFieldKey.currentState?.showInvalid('أدخل الكمية');
      return;
    }
    if (_sellingPrice.text.trim().isEmpty) {
      _sellingPriceFieldKey.currentState?.showInvalid('أدخل سعر البيع');
      return;
    }
    final quantity = double.tryParse(_quantity.text.trim());
    final price = AppNumberFormat.parse(_sellingPrice.text);
    if (quantity == null || quantity <= 0) {
      _quantityFieldKey.currentState?.showInvalid('أدخل كمية صحيحة');
      return;
    }
    if (price == null || price < 0) {
      _sellingPriceFieldKey.currentState?.showInvalid('أدخل سعر بيع صحيحاً');
      return;
    }
    final item = _lookups['items']!.firstWhere((row) => row['id'] == _itemId);
    setState(() {
      _vehicleItems.add({
        'item_id': _itemId,
        'item_name': item['name'],
        'item_unit': item['unit'],
        'quantity': quantity,
        'selling_price': price,
      });
      _itemId = null;
      _quantity.clear();
      _sellingPrice.clear();
    });
  }


  Future<void> _save() async {
    if (_busy) return;
    if (_supplierId == null) {
      AppToast.show(context, message: 'اختر المورد', type: ToastType.error);
      return;
    }
    if (_vehicleNumber.text.trim().isEmpty) {
      _vehicleNumberFieldKey.currentState?.showInvalid('أدخل رقم المركبة');
      return;
    }
    if (_driverName.text.trim().isEmpty) {
      _driverNameFieldKey.currentState?.showInvalid('أدخل اسم السائق');
      return;
    }
    if (_vehicleItems.isEmpty) {
      AppToast.show(context, message: 'أضف صنفاً واحداً على الأقل', type: ToastType.error);
      return;
    }
    final confirmed = await AppMessageDialog.show(
      context: context,
      title: _isDraft ? 'حفظ تسجيل المركبة' : (_editing ? 'تأكيد التعديل' : 'تأكيد الحفظ'),
      message: _isDraft
          ? 'هل تريد تحويل المسودة إلى تسجيل مركبة محفوظ؟'
          : (_editing ? 'هل تريد حفظ التعديلات على تسجيل المركبة؟' : 'هل تريد حفظ تسجيل المركبة؟'),
      confirmText: 'حفظ',
      cancelText: 'إلغاء',
      type: MessageDialogType.information,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      if (_isDraft) {
        final draftId = _draftId!;
        await _repository.promoteDraft(
          draftId,
          supplierId: _supplierId!,
          vehicleNumber: _vehicleNumber.text,
          driverName: _driverName.text,
          reference: _reference.text,
          statement: _statement.text,
          date: _date,
          items: _vehicleItems,
        );
        if (!mounted) return;
        _draftId = null;
        final rows = await _repository.all();
        if (!mounted) return;
        if (rows.isNotEmpty) await _loadRecord(rows.first['id'] as String);
        if (!mounted) return;
        AppToast.show(context, message: 'تم حفظ تسجيل المركبة بنجاح', type: ToastType.success);
        return;
      }
      final savedId = await _repository.save(
        id: _recordId,
        code: _code,
        supplierId: _supplierId!,
        vehicleNumber: _vehicleNumber.text,
        driverName: _driverName.text,
        reference: _reference.text,
        statement: _statement.text,
        date: _date,
        items: _vehicleItems,
      );
      if (!mounted) return;
      AppToast.show(context,
        message: _editing ? 'تم تعديل تسجيل المركبة بنجاح' : 'تم حفظ تسجيل المركبة بنجاح',
        type: ToastType.success);
      if (widget.returnCreatedOnSave && !_editing) {
        final supplier = (_lookups['suppliers'] ?? const <Map<String, Object?>>[])
            .where((row) => row['id'] == _supplierId);
        final supplierName = supplier.isEmpty ? '' : (supplier.first['name'] ?? '').toString();
        final itemNames = _vehicleItems.map((item) {
          final quantity = AppNumberFormat.format(item['quantity']);
          return '$quantity${item['item_name']}';
        }).join('،');
        Navigator.of(context).pop(<String, Object?>{
          'id': savedId,
          'code': _code,
          'supplier_name': supplierName,
          'item_names': itemNames,
          'statement': _statement.text.trim(),
          'vehicle_number': _vehicleNumber.text.trim(),
          'driver_name': _driverName.text.trim(),
          'date': _date.toIso8601String(),
        });
        return;
      }
      await _resetRecord();
    } catch (error) {
      if (!mounted) return;
      AppToast.show(context,
        message: error.toString().replaceFirst('Bad state: ', ''),
        type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHistory() async {
    if (_busy) return;
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => const VehicleTablePage()),
    );
    if (!mounted || selected == null) return;
    final proceed = await _resolvePendingData();
    if (!proceed || !mounted) return;
    if (selected['is_draft'] == true) {
      await _loadDraft(selected['id'] as String);
    } else {
      await _loadRecord(selected['id'] as String);
    }
  }

  Future<void> _loadDraft(String id) async {
    setState(() => _loading = true);
    try {
      final record = await _repository.draftById(id);
      if (!mounted || record == null) return;
      setState(() {
        _recordId = null;
        _draftId = id;
        _code = record['code'] as int;
        _supplierId = record['supplier_id'] as String?;
        _supplierSearch.text = _supplierDisplay(_supplierId);
        _vehicleNumber.text = record['vehicle_number'] as String? ?? '';
        _driverName.text = record['driver_name'] as String? ?? '';
        _reference.text = record['reference'] as String? ?? '';
        _statement.text = record['statement'] as String? ?? '';
        _date = DateTime.tryParse(record['date'] as String? ?? '') ?? DateTime.now();
        _vehicleItems = List<Map<String, Object?>>.from(record['items'] as List);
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

  Future<void> _loadRecord(String id) async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([_repository.byId(id), _repository.all()]);
      final record = results[0] as Map<String, Object?>?;
      if (!mounted || record == null) return;
      setState(() {
        _recordId = record['id'] as String;
        _draftId = null;
        _code = record['code'] as int;
        _supplierId = record['supplier_id'] as String;
        _supplierSearch.text = _supplierDisplay(_supplierId);
        _vehicleNumber.text = record['vehicle_number'] as String? ?? '';
        _driverName.text = record['driver_name'] as String? ?? '';
        _reference.text = record['reference'] as String? ?? '';
        _statement.text = record['statement'] as String? ?? '';
        _date = DateTime.tryParse(record['date'] as String? ?? '') ?? DateTime.now();
        _vehicleItems = List<Map<String, Object?>>.from(record['items'] as List);
        _records = results[1] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل تسجيل المركبة', type: ToastType.error);
      }
    }
  }

  int get _currentRecordIndex => _records.indexWhere((row) => row['id'] == _recordId);

  bool get _canMovePrevious {
    if (!_editing) return !_isDraft && _records.isNotEmpty;
    final index = _currentRecordIndex;
    return index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => !_isDraft && (!_editing || _currentRecordIndex >= 0);

  // ينتقل بين التسجيلات المحفوظة ويعيد النموذج الجديد عند تجاوز أحدث سجل.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || _isDraft || !await _resolvePendingData() || !mounted) return;
    final index = _currentRecordIndex;
    if (forward) {
      if (!_editing || index == 0) await _resetRecord();
      else if (index > 0) await _loadRecord(_records[index - 1]['id'] as String);
      return;
    }
    if (!_editing) {
      if (_records.isNotEmpty) await _loadRecord(_records.first['id'] as String);
      return;
    }
    if (index >= 0 && index < _records.length - 1) await _loadRecord(_records[index + 1]['id'] as String);
  }

  Future<void> _delete() async {
    final id = _recordId;
    if ((id == null && _draftId == null) || _busy) return;
    final draftId = _draftId;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: draftId != null ? 'حذف المسودة' : 'حذف تسجيل المركبة',
      message: draftId != null ? 'هل تريد حذف هذه المسودة؟' : 'هل تريد حذف تسجيل المركبة وأصنافها؟',
      confirmText: 'حذف',
      cancelText: 'إلغاء',
      type: MessageDialogType.danger,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      if (draftId != null) {
        await _repository.deleteDraft(draftId);
      } else {
        await _repository.delete(id!);
      }
      if (!mounted) return;
      AppToast.show(context, message: draftId != null ? 'تم حذف المسودة' : 'تم حذف التسجيل بنجاح', type: ToastType.success);
      await _resetRecord();
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر حذف تسجيل المركبة', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // يعرض اسم المورد وهاتفه ويبحث في الحقلين معاً قبل اعتماد معرّف المورد.
  String _supplierDisplay(String? id) {
    final rows = _lookups['suppliers'] ?? const <Map<String, Object?>>[];
    for (final row in rows) {
      if (row['id'] == id) {
        final phone = (row['phone'] ?? '').toString().trim();
        return phone.isEmpty ? row['name'].toString() : '${row['name']} - $phone';
      }
    }
    return '';
  }

  InputDecoration _compactDecoration(String label) =>
      AppInputStyles.decoration(label: label).copyWith(
        constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
        labelStyle: const TextStyle(color: Color(0xFF8A9690), fontSize: 18, fontWeight: FontWeight.w400),
        hintStyle: const TextStyle(color: Color(0xFFB8C2BC), fontSize: 18),
      );

  Widget _recordCodeField() => AppControlSpacing.wrap(SizedBox(
        width: 100,
        child: InputDecorator(
          isFocused: false,
          decoration: _compactDecoration('').copyWith(
            labelText: null,
            floatingLabelBehavior: FloatingLabelBehavior.never,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('#', style: TextStyle(color: AppColors.primary, fontSize: 18, fontWeight: FontWeight.w300)),
              const SizedBox(width: 3),
              Text(_code?.toString() ?? '—', style: AppInputStyles.inputText.copyWith(fontSize: 18)),
              const SizedBox(width: 3),
              const Text('#', style: TextStyle(color: AppColors.primary, fontSize: 18, fontWeight: FontWeight.w300)),
            ],
          ),
        ),
      ));

  /// يعرض زري التنقل خارج مربع رقم التسجيل وبأيقونة زاوية معكوسة.
  Widget _recordNavigationButton({required bool forward}) {
    final enabled = forward ? _canMoveNext : _canMovePrevious;
    return AppControlSpacing.wrap(SizedBox(
      width: 48,
      height: 56,
      child: Tooltip(
        message: forward ? 'التسجيل التالي' : 'التسجيل السابق',
        child: OutlinedButton(
          onPressed: enabled && !_busy
              ? () => _navigateRecord(forward: forward)
              : null,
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
      ),
    ));
  }

  /// يفتح نموذج السجل الأساسي ويعيد تحميل الخيارات بعد حفظ سجل جديد.
  Future<String?> _addLookupRecord(String table) async {
    final type = AccountType.all.firstWhere((item) => item.table == table);
    final created = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute<Map<String, Object?>>(
        builder: (_) => AccountEntryPage(
          type: type,
          returnCreatedOnSave: true,
        ),
      ),
    );
    if (!mounted || created == null) return null;
    final lookups = await _repository.lookups();
    if (!mounted) return null;
    setState(() => _lookups = lookups);
    return created['id'] as String?;
  }

  /// يعرض الموردين في نافذة الاختيار المشتركة مع دعم البحث بالاسم والهاتف.
  Widget _supplierAutocomplete() => AppControlSpacing.wrap(
        AppSelectionField(
          label: 'المورد',
          selectedValue: _supplierId,
          selectedText: _supplierDisplay(_supplierId),
          options: (_lookups['suppliers'] ?? const <Map<String, Object?>>[])
              .map((row) {
            final phone = (row['phone'] ?? '').toString().trim();
            final name = (row['name'] ?? '').toString();
            return AppSelectionOption(
              value: row['id'] as String,
              label: phone.isEmpty ? name : '$name - $phone',
              cells: [name, phone.isEmpty ? '—' : phone],
            );
          }).toList(),
          columnHeaders: const ['المورد', 'الهاتف'],
          onAdd: (_) => _addLookupRecord('suppliers'),
          onChanged: (id) => setState(() => _supplierId = id),
          decoration: _compactDecoration('المورد'),
          textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
        ),
      );

  /// يحول بيانات القائمة إلى خيارات في نافذة الاختيار المشتركة.
  Widget _dropdown({
    required String label,
    required String? value,
    required List<Map<String, Object?>> rows,
    required ValueChanged<String?> onChanged,
    List<String>? columnHeaders,
    List<String> Function(Map<String, Object?> row)? cellValues,
    String? addType,
  }) => AppControlSpacing.wrap(
        AppSelectionField(
          label: label,
          selectedValue: value,
          options: rows.map((row) => AppSelectionOption(
            value: row['id'] as String,
            label: (row['name'] ?? '').toString(),
            cells: cellValues?.call(row) ?? [(row['name'] ?? '').toString()],
          )).toList(),
          columnHeaders: columnHeaders,
          onAdd: addType == null ? null : (_) => _addLookupRecord(addType),
          onChanged: onChanged,
          decoration: _compactDecoration(label),
          textStyle: const TextStyle(
            color: Color(0xFF202824), fontSize: 18, fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _dateField() {
    final dateText =
        '${_date.year.toString().padLeft(4, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.day.toString().padLeft(2, '0')}';
    return AppControlSpacing.wrap(
      IntrinsicWidth(
        child: SizedBox(
          child: InkWell(
            borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
            onTap: () async {
              final selected = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (selected != null) setState(() => _date = selected);
            },
            child: InputDecorator(
              decoration: _compactDecoration('').copyWith(
                labelText: null,
                floatingLabelBehavior: FloatingLabelBehavior.never,
              ),
              child: Text(
                dateText,
                textDirection: TextDirection.ltr,
                style: AppInputStyles.inputText.copyWith(fontSize: 18),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(String label, String icon, Color color, VoidCallback? action) =>
      AppControlSpacing.wrap(SizedBox(
        height: 56,
        child: ElevatedButton.icon(
          onPressed: action,
          icon: AppSvgIcon(name: icon, color: Colors.white, size: 18),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          style: AppButtonStyles.primary(color),
        ),
      ));

  Future<void> _sharePdf() async {
    if (_loading || _sharingPdf || _code == null || !_editing) return;
    setState(() => _sharingPdf = true);
    try {
      const width = 595.28;
      const height = 841.89;
      const scale = 2.0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, width, height),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      var y = 38.0;
      void draw(String text, {double fontSize = 13, bool bold = false}) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: TextStyle(
            color: const ui.Color(0xFF263238), fontSize: fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: width - 64);
        painter.paint(canvas, ui.Offset(width - 32 - painter.width, y));
        y += painter.height + 13;
      }
      draw('تسجيل المركبة رقم $_code', fontSize: 20, bold: true);
      draw('تاريخ التسجيل: ${_date.toString().split(' ').first}');
      draw('المورد: ${_selectedName('suppliers', _supplierId)}');
      draw('رقم المركبة: ${_vehicleNumber.text}');
      draw('اسم السائق: ${_driverName.text}');
      draw('المرجع: ${_reference.text}');
      draw('البيان: ${_statement.text}');
      draw('العملة: $_currencyText');
      y += 8;
      draw('الأصناف', fontSize: 16, bold: true);
      for (var i = 0; i < _vehicleItems.length; i++) {
        final item = _vehicleItems[i];
        draw('${i + 1}. ${item['item_name']} — الكمية: ${item['quantity']} — سعر البيع: ${AppNumberFormat.format(item['selling_price'])}');
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage((width * scale).round(), (height * scale).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء ملف PDF');
      final document = pw.Document();
      document.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(data.buffer.asUint8List()), fit: pw.BoxFit.contain),
      ));
      await Printing.sharePdf(bytes: await document.save(), filename: 'تسجيل-المركبة-$_code.pdf');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف PDF', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _sharingPdf = false);
    }
  }

  String get _priceLabel => 'سعر البيع';

  String get _amountLabel => 'المبلغ';

  String get _currencyText {
    final name = _recordCurrencyName ?? '';
    final symbol = _recordCurrencySymbol ?? '';
    return '$name ($symbol)';
  }

  String _selectedName(String key, String? id) {
    final rows = _lookups[key] ?? const <Map<String, Object?>>[];
    for (final row in rows) {
      if (row['id'] == id) return row['name'] as String? ?? '—';
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      centerTitle: true,
      title: const Text('تسجيل المركبات'),
      actions: [
        IconButton(
          onPressed: _loading || _sharingPdf || !_editing ? null : _sharePdf,
          tooltip: 'PDF',
          icon: _sharingPdf
              ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2))
              : const AppSvgIcon(name: 'file-pdf', color: AppStyles.exportPdf, size: 23),
        ),
        const AppBackButton(),
      ],
    ),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(9, 1, 9, 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _action(_editing ? 'تعديل' : 'حفظ', _editing ? 'pencil' : 'save', AppColors.primary, _busy ? null : _save)),
                  const SizedBox(width: 0),
                  Expanded(child: _action('السجل', 'table', const Color(0xFF287C83), _busy ? null : _openHistory)),
                  const SizedBox(width: 0),
                  Expanded(child: _action('حذف', 'trash', AppColors.error, _busy || (!_editing && !_isDraft) ? null : _delete)),
                  const SizedBox(width: 0),
                  Expanded(child: _action('جديد', 'plus', const Color(0xFF9A6A20), _busy ? null : _newRecord)),
                ],
              ),
              const SizedBox(height: 0),
              Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      textDirection: TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _dateField(),
                        const Spacer(),
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _recordNavigationButton(forward: true),
                              const SizedBox(width: 0),
                              _recordCodeField(),
                              const SizedBox(width: 0),
                              _recordNavigationButton(forward: false),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _supplierAutocomplete()),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: _field(_vehicleNumber, 'رقم المركبة', fieldKey: _vehicleNumberFieldKey)),
                        const SizedBox(width: 0),
                        Expanded(flex: 3, child: _field(_driverName, 'اسم السائق', fieldKey: _driverNameFieldKey)),
                        const SizedBox(width: 0),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: _field(_statement, 'البيان')),
                        const SizedBox(width: 0),
                        Expanded(flex: 1, child: _field(_reference, 'المرجع')),
                      ],
                    ),
                  ],
                ),
              const SizedBox(height: 1),
              const Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Text('إضافة الأصناف', style: TextStyle(
                    color: AppColors.primary, fontSize: AppStyles.fontSize, fontWeight: FontWeight.w800,
                  )),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: _dropdown(
                    label: 'الصنف', value: _itemId, rows: _lookups['items'] ?? [],
                    addType: 'items',
                    columnHeaders: const ['#', 'اسم الصنف', 'الوحدة', 'الكمية', 'المباع', 'المتبقي'],
                    cellValues: (row) => [
                      (row['code'] ?? '—').toString(),
                      (row['name'] ?? '—').toString(),
                      (row['unit'] ?? '—').toString(),
                      AppNumberFormat.format(row['total_quantity']),
                      AppNumberFormat.format(row['sold_quantity']),
                      AppNumberFormat.format(row['remaining_quantity']),
                    ],
                    onChanged: (v) => setState(() => _itemId = v),
                  )),
                  const SizedBox(width: 0),
                  Expanded(flex: 2, child: _field(_quantity, 'الكمية', keyboardType: TextInputType.number, fieldKey: _quantityFieldKey)),
                  const SizedBox(width: 0),
                  Expanded(flex: 3, child: _field(_sellingPrice, _priceLabel, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [ThousandsDecimalInputFormatter()], fieldKey: _sellingPriceFieldKey)),
                  const SizedBox(width: 0),
                  AppControlSpacing.wrap(SizedBox(
                      width: 43,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _busy ? null : _addItem,
                        style: AppButtonStyles.primary(const Color(0xFF176B59)).copyWith(
                          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                          minimumSize: const WidgetStatePropertyAll(Size.zero),
                          fixedSize: const WidgetStatePropertyAll<Size?>(null),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const AppSvgIcon(name: 'plus', color: Colors.white, size: 21),
                      ),
                  )),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: AppVehicleTableStyles.outerBorder,
                  borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppVehicleTableStyles.clipRadius),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Column(
                    children: [
                      Container(
                        height: 40,
                        decoration: const BoxDecoration(
                          color: AppVehicleTableStyles.headerBackground,
                          border: Border(
                            bottom: BorderSide(color: AppVehicleTableStyles.headerBottomBorder, width: 1.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(child: _tableHeaderCell('الصنف')),
                            _tableHeaderCell('الكمية', width: 58, withDivider: true),
                            _tableHeaderCell(_priceLabel, width: 76, withDivider: true),
                            _tableHeaderCell(_amountLabel, width: 82, withDivider: true),
                            _tableHeaderCell('حذف', width: 38, withDivider: true),
                          ],
                        ),
                      ),
                      if (_vehicleItems.isEmpty)
                        SizedBox(
                          height: 42,
                          child: Center(child: Text('لم تتم إضافة أصناف', style: AppVehicleTableStyles.cellText)),
                        )
                      else
                        for (var i = 0; i < _vehicleItems.length; i++)
                          Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: i.isEven ? AppVehicleTableStyles.rowBackground : AppVehicleTableStyles.alternateRowBackground,
                              border: const Border(bottom: BorderSide(
                                color: AppVehicleTableStyles.rowDivider,
                                width: .6,
                              )),
                            ),
                            child: Row(
                              children: [
                                Expanded(child: _tableBodyCell(
                                  Text(_vehicleItems[i]['item_name'].toString(),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center, style: AppVehicleTableStyles.cellText),
                                )),
                                _tableBodyCell(
                                  Text(AppNumberFormat.format(_vehicleItems[i]['quantity']), style: AppVehicleTableStyles.cellText),
                                  width: 58,
                                ),
                                _tableBodyCell(
                                  Text(AppNumberFormat.format(_vehicleItems[i]['selling_price']), style: AppVehicleTableStyles.cellText),
                                  width: 76,
                                ),
                                _tableBodyCell(
                                  Text(
                                    AppNumberFormat.format(
                                      (_vehicleItems[i]['quantity'] as num) *
                                          (_vehicleItems[i]['selling_price'] as num),
                                    ),
                                    style: AppVehicleTableStyles.cellText,
                                  ),
                                  width: 82,
                                ),
                                SizedBox(
                                  width: 38,
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      border: Border(right: BorderSide(color: AppVehicleTableStyles.cellDivider, width: .7)),
                                    ),
                                    child: IconButton(
                                      tooltip: 'حذف الصنف',
                                      padding: EdgeInsets.zero,
                                      visualDensity: VisualDensity.compact,
                                      onPressed: _busy ? null : () => setState(() => _vehicleItems.removeAt(i)),
                                      icon: const AppSvgIcon(name: 'trash', color: AppColors.error, size: 17),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      Container(
                        height: 42,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE8F1EC),
                          border: Border(top: BorderSide(
                            color: AppVehicleTableStyles.headerBottomBorder,
                            width: 1,
                          )),
                        ),
                        child: Row(
                          children: [
                            Expanded(child: _tableBodyCell(
                              Text('الإجمالي', style: AppVehicleTableStyles.cellText.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w900,
                              )),
                            )),
                            _tableBodyCell(
                              Text(
                                AppNumberFormat.format(_vehicleItems.fold<double>(
                                  0,
                                  (sum, item) => sum + (item['quantity'] as num).toDouble(),
                                )),
                                style: AppVehicleTableStyles.cellText.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              width: 58,
                            ),
                            _tableBodyCell(
                              Text('—', style: AppVehicleTableStyles.cellText),
                              width: 76,
                            ),
                            _tableBodyCell(
                              Text(
                                AppNumberFormat.format(_vehicleItems.fold<double>(
                                  0,
                                  (sum, item) => sum +
                                      (item['quantity'] as num).toDouble() *
                                          (item['selling_price'] as num).toDouble(),
                                )),
                                style: AppVehicleTableStyles.cellText.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              width: 82,
                            ),
                            const SizedBox(width: 38),
                          ],
                        ),
                      ),
                    ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
  );

  Widget _tableHeaderCell(String label, {double? width, bool withDivider = false}) {
    final child = Center(
      child: Text(label, style: AppVehicleTableStyles.headerText, textAlign: TextAlign.center),
    );
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: withDivider
              ? const Border(right: BorderSide(color: AppVehicleTableStyles.headerCellDivider, width: .8))
              : null,
        ),
        child: child,
      ),
    );
  }

  Widget _tableBodyCell(Widget child, {double? width}) => SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: AppVehicleTableStyles.cellDivider, width: .7)),
          ),
          child: Center(child: child),
        ),
      );

  Widget _field(TextEditingController controller, String label,
          {TextInputType? keyboardType, List<TextInputFormatter>? inputFormatters,
          GlobalKey<AppTextFormFieldState>? fieldKey}) =>
      AppTextFormField(
        key: fieldKey,
        controller: controller,
        label: label,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        decoration: _compactDecoration(label),
        style: AppInputStyles.inputText.copyWith(fontSize: 18),
      );
}
