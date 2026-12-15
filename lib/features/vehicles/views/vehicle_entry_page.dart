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
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/vehicles_repository.dart';
import 'vehicle_table_page.dart';

/// تعرض نموذج تسجيل المركبة وأصنافها، وتدعم الحفظ والتعديل والحذف.
class VehicleEntryPage extends StatefulWidget {
  const VehicleEntryPage({super.key});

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

  Map<String, List<Map<String, Object?>>> _lookups = {};
  List<Map<String, Object?>> _vehicleItems = [];
  // يحتفظ بالسجلات مرتبة حسب رقم التسجيل لتسهيل التنقل بينها.
  List<Map<String, Object?>> _records = [];
  String? _supplierId;
  String? _currencyId;
  String? _warehouseId;
  String? _itemId;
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
        _repository.lastSelections(),
        _repository.all(),
      ]);
      if (!mounted) return;
      final lookups = results[0] as Map<String, List<Map<String, Object?>>>;
      final saved = results[2] as Map<String, Object?>;
      setState(() {
        _lookups = lookups;
        _code = results[1] as int;
        _currencyId = _validSelection(lookups['currencies']!, saved['vehicle_last_currency_id'] as String?);
        _warehouseId = _validSelection(lookups['warehouses']!, saved['vehicle_last_warehouse_id'] as String?);
        _records = results[3] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات التسجيل', type: ToastType.error);
    }
  }

  String? _validSelection(List<Map<String, Object?>> values, String? preferred) {
    if (preferred != null && values.any((row) => row['id'] == preferred)) return preferred;
    return values.isEmpty ? null : values.first['id'] as String;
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
        _repository.nextCode(), _repository.lastSelections(), _repository.all(),
      ]);
      if (!mounted) return;
      final saved = values[1] as Map<String, Object?>;
      setState(() {
        _code = values[0] as int;
        _currencyId = _validSelection(_lookups['currencies']!, saved['vehicle_last_currency_id'] as String?);
        _warehouseId = _validSelection(_lookups['warehouses']!, saved['vehicle_last_warehouse_id'] as String?);
        _records = values[2] as List<Map<String, Object?>>;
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
    'currency': _currencyId,
    'warehouse': _warehouseId,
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
    currencyId: _currencyId,
    warehouseId: _warehouseId,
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
          AppToast.show(context, message: 'تم تحديث المسودة', type: ToastType.success);
        } catch (_) {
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
          AppToast.show(context, message: 'تم حفظ المسودة', type: ToastType.success);
        } catch (_) {
          AppToast.show(context, message: 'تعذر حفظ المسودة', type: ToastType.error);
          return false;
        }
      }
    }
    return true;
  }

  void _addItem() {
    if (_itemId == null || _quantity.text.trim().isEmpty || _sellingPrice.text.trim().isEmpty) {
      AppToast.show(context, message: 'حدد الصنف والكمية وسعر البيع', type: ToastType.error);
      return;
    }
    final quantity = double.tryParse(_quantity.text.trim());
    final price = AppNumberFormat.parse(_sellingPrice.text);
    if (quantity == null || quantity <= 0 || price == null || price < 0) {
      AppToast.show(context, message: 'أدخل كمية وسعر بيع صحيحين', type: ToastType.error);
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
      AppToast.show(context, message: 'أدخل رقم المركبة', type: ToastType.error);
      return;
    }
    if (_driverName.text.trim().isEmpty) {
      AppToast.show(context, message: 'أدخل اسم السائق', type: ToastType.error);
      return;
    }
    if (_currencyId == null) {
      AppToast.show(context, message: 'اختر العملة', type: ToastType.error);
      return;
    }
    if (_warehouseId == null) {
      AppToast.show(context, message: 'اختر المخزن', type: ToastType.error);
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
          currencyId: _currencyId!,
          warehouseId: _warehouseId!,
          items: _vehicleItems,
        );
        if (!mounted) return;
        _draftId = null;
        final rows = await _repository.all();
        if (rows.isNotEmpty) await _loadRecord(rows.first['id'] as String);
        AppToast.show(context, message: 'تم حفظ تسجيل المركبة بنجاح', type: ToastType.success);
        return;
      }
      await _repository.save(
        id: _recordId,
        code: _code,
        supplierId: _supplierId!,
        vehicleNumber: _vehicleNumber.text,
        driverName: _driverName.text,
        reference: _reference.text,
        statement: _statement.text,
        date: _date,
        currencyId: _currencyId!,
        warehouseId: _warehouseId!,
        items: _vehicleItems,
      );
      if (!mounted) return;
      AppToast.show(context,
        message: _editing ? 'تم تعديل تسجيل المركبة بنجاح' : 'تم حفظ تسجيل المركبة بنجاح',
        type: ToastType.success);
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
        _currencyId = record['currency_id'] as String?;
        _warehouseId = record['warehouse_id'] as String?;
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
        _currencyId = record['currency_id'] as String;
        _warehouseId = record['warehouse_id'] as String;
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
    final index = _currentRecordIndex;
    return _editing && index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => _editing && _currentRecordIndex > 0;

  // ينتقل بين التسجيلات المحفوظة بحسب تسلسل رقم التسجيل.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]['id'] as String);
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
        width: 76,
        child: InputDecorator(
          isFocused: false,
          decoration: _compactDecoration('').copyWith(
            labelText: null,
            floatingLabelBehavior: FloatingLabelBehavior.never,
          ),
          child: Center(
            child: Text(_code?.toString() ?? '—', style: AppInputStyles.inputText.copyWith(fontSize: 18)),
          ),
        ),
      ));

  /// يعرض زري التنقل خارج مربع رقم التسجيل وبأيقونة زاوية معكوسة.
  Widget _recordNavigationButton({required bool forward}) {
    final enabled = forward ? _canMoveNext : _canMovePrevious;
    return AppControlSpacing.wrap(SizedBox(
      width: 56,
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
            fixedSize: const WidgetStatePropertyAll(Size(56, 56)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          child: Transform.flip(
            flipX: !forward,
            child: const AppSvgIcon(name: 'angle', size: 19, color: AppColors.primary),
          ),
        ),
      ),
    ));
  }

  Widget _supplierAutocomplete() => Padding(
    padding: const EdgeInsets.all(AppControlSpacing.margin),
    child: SizedBox(
    child: Autocomplete<String>(
      key: ValueKey(_supplierId),
      initialValue: TextEditingValue(text: _supplierDisplay(_supplierId)),
      displayStringForOption: _supplierDisplay,
      optionsBuilder: (value) {
        final query = value.text.trim().toLowerCase();
        if (query.isEmpty) return const Iterable<String>.empty();
        return (_lookups['suppliers'] ?? const <Map<String, Object?>>[])
            .where((row) {
              final name = (row['name'] ?? '').toString().toLowerCase();
              final phone = (row['phone'] ?? '').toString().toLowerCase();
              return name.contains(query) || phone.contains(query);
            })
            .map((row) => row['id'] as String);
      },
      onSelected: (id) => setState(() => _supplierId = id),
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: _compactDecoration('المورد'),
          style: AppInputStyles.inputText.copyWith(fontSize: 18),
          onChanged: (_) {
            if (_supplierId != null) _supplierId = null;
          },
        );
      },
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topRight,
        child: Material(
          color: Colors.white,
          elevation: 8,
          borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: options.map((id) => ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                hoverColor: AppColors.primary.withValues(alpha: .08),
                title: Text(_supplierDisplay(id), style: const TextStyle(
                  color: Color(0xFF202824), fontSize: 18, fontWeight: FontWeight.w600,
                )),
                onTap: () => onSelected(id),
              )).toList(),
            ),
          ),
        ),
      ),
    ),
    ),
  );

  Widget _dropdown({
    required String label,
    required String? value,
    required List<Map<String, Object?>> rows,
    required ValueChanged<String?> onChanged,
    bool currency = false,
  }) => Padding(
        padding: const EdgeInsets.all(AppControlSpacing.margin),
        child: SizedBox(
        child: DropdownButtonFormField<String>(
          initialValue: rows.any((row) => row['id'] == value) ? value : null,
          isExpanded: true,
          icon: const SizedBox.shrink(),
          iconSize: 0,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
          elevation: 8,
          menuMaxHeight: 260,
          decoration: _compactDecoration(label),
          style: const TextStyle(color: Color(0xFF202824), fontSize: 18, fontWeight: FontWeight.w700),
          items: rows.map((row) => DropdownMenuItem<String>(
            value: row['id'] as String,
            child: _SuffixOverflowText(
              text: currency ? '${row['name']} - ${row['symbol'] ?? ''}' : row['name'] as String,
              style: const TextStyle(color: Color(0xFF202824), fontSize: 18, fontWeight: FontWeight.w700),
            ),
          )).toList(),
          selectedItemBuilder: (context) => rows.map((row) => Align(
                alignment: Alignment.centerRight,
                child: _SuffixOverflowText(
                  text: currency ? (row['symbol'] ?? '').toString() : (row['name'] ?? '').toString(),
                  style: const TextStyle(color: Color(0xFF202824), fontSize: 18, fontWeight: FontWeight.w700),
                ),
              )).toList(),
          onChanged: onChanged,
        ),
        ),
      );

  Widget _dateField() {
    final dateText =
        '${_date.year.toString().padLeft(4, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.all(AppControlSpacing.margin),
      child: IntrinsicWidth(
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
      draw('المخزن: ${_selectedName('warehouses', _warehouseId)}');
      draw('العملة: ${_selectedName('currencies', _currencyId)}');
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
              : const AppSvgIcon(name: 'file-pdf', color: Color(0xFFD32F2F), size: 23, useColorFilter: false),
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
                        Expanded(flex: 41, child: _supplierAutocomplete()),
                        const SizedBox(width: 0),
                        Expanded(flex: 9, child: _dropdown(
                          label: 'العملة', value: _currencyId,
                          rows: _lookups['currencies'] ?? [], currency: true,
                          onChanged: (v) => setState(() => _currencyId = v),
                        )),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: _field(_vehicleNumber, 'رقم المركبة')),
                        const SizedBox(width: 0),
                        Expanded(flex: 3, child: _field(_driverName, 'اسم السائق')),
                        const SizedBox(width: 0),
                        Expanded(flex: 2, child: _field(_reference, 'المرجع')),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 23, child: _field(_statement, 'البيان')),
                        const SizedBox(width: 0),
                        Expanded(flex: 12, child: _dropdown(
                          label: 'المخزن', value: _warehouseId,
                          rows: _lookups['warehouses'] ?? [],
                          onChanged: (v) => setState(() => _warehouseId = v),
                        )),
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
                    color: AppColors.primary, fontSize: 15, fontWeight: FontWeight.w800,
                  )),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: _dropdown(
                    label: 'الصنف', value: _itemId, rows: _lookups['items'] ?? [],
                    onChanged: (v) => setState(() => _itemId = v),
                  )),
                  const SizedBox(width: 0),
                  Expanded(flex: 2, child: _field(_quantity, 'الكمية', keyboardType: TextInputType.number)),
                  const SizedBox(width: 0),
                  Expanded(flex: 3, child: _field(_sellingPrice, 'سعر البيع', keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [ThousandsDecimalInputFormatter()])),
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
                            _tableHeaderCell('سعر البيع', width: 76, withDivider: true),
                            _tableHeaderCell('المبلغ', width: 82, withDivider: true),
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
          {TextInputType? keyboardType, List<TextInputFormatter>? inputFormatters}) =>
      Padding(
        padding: const EdgeInsets.all(AppControlSpacing.margin),
        child: SizedBox(
          child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          decoration: _compactDecoration(label),
          style: AppInputStyles.inputText.copyWith(fontSize: 18),
          ),
        ),
      );
}


/// يعرض أطول جزء ممكن من نهاية النص عندما لا تتسع له مساحة القائمة المنسدلة.
class _SuffixOverflowText extends StatelessWidget {
  const _SuffixOverflowText({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final characters = text.runes.toList();

          bool fits(String value) {
            final painter = TextPainter(
              text: TextSpan(text: value, style: style),
              textDirection: TextDirection.rtl,
              maxLines: 1,
            )..layout(maxWidth: constraints.maxWidth);
            return !painter.didExceedMaxLines;
          }

          var visibleText = text;
          if (!fits(text)) {
            visibleText = '';
            for (var end = characters.length - 1; end > 0; end--) {
              final candidate = '${String.fromCharCodes(characters.take(end))}…';
              if (fits(candidate)) {
                visibleText = candidate;
                break;
              }
            }
            if (visibleText.isEmpty && characters.isNotEmpty) {
              visibleText = fits('…') ? '…' : String.fromCharCode(characters.first);
            }
          }

          return Text(
            visibleText,
            style: style,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
          );
        },
      );
}
