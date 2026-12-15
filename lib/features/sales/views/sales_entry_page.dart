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
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/sales_repository.dart';
import 'sales_table_page.dart';

/// تعرض نموذج تسجيل المبيعات وتربط تفاصيل البيع بأصناف المركبة المحددة.
class SalesEntryPage extends StatefulWidget {
  const SalesEntryPage({super.key});

  @override
  State<SalesEntryPage> createState() => _SalesEntryPageState();
}

class _SalesEntryPageState extends State<SalesEntryPage> {
  final _repository = SalesRepository();
  final _accountSearch = TextEditingController();
  final _reference = TextEditingController();
  final _statement = TextEditingController();
  final _quantity = TextEditingController();
  final _sellingPrice = TextEditingController();

  Map<String, List<Map<String, Object?>>> _lookups = {};
  List<Map<String, Object?>> _availableItems = [];
  List<Map<String, Object?>> _salesItems = [];
  List<Map<String, Object?>> _records = [];

  String? _employeeId;
  String? _vehicleId;
  String? _currencyId;
  String? _accountId;
  String? _vehicleItemId;
  String? _recordId;
  String? _baselineSnapshot;
  int? _code;
  DateTime _date = DateTime.now();
  String _saleType = 'deferred';
  bool _loading = true;
  bool _busy = false;
  bool _sharingPdf = false;

  bool get _editing => _recordId != null;
  bool get _hasChanges =>
      _baselineSnapshot != null && _snapshot() != _baselineSnapshot;
  double get _totalQuantity => _salesItems.fold<double>(
        0,
        (sum, item) => sum + (item['quantity'] as num).toDouble(),
      );
  double get _totalAmount => _salesItems.fold<double>(
        0,
        (sum, item) =>
            sum +
            (item['quantity'] as num).toDouble() *
                (item['selling_price'] as num).toDouble(),
      );

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _accountSearch.dispose();
    _reference.dispose();
    _statement.dispose();
    _quantity.dispose();
    _sellingPrice.dispose();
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
        _code = results[1] as int;
        _records = results[2] as List<Map<String, Object?>>;
        _employeeId = _firstId(lookups['employees'] ?? []);
        _currencyId = _firstId(lookups['currencies'] ?? []);
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات تسجيل المبيعات');
    }
  }

  String? _firstId(List<Map<String, Object?>> rows) =>
      rows.isEmpty ? null : rows.first['id'] as String;

  String _snapshot() => jsonEncode({
        'employee': _employeeId,
        'vehicle': _vehicleId,
        'currency': _currencyId,
        'saleType': _saleType,
        'accountId': _accountId,
        'accountName': _accountSearch.text,
        'reference': _reference.text,
        'statement': _statement.text,
        'date': _date.toIso8601String(),
        'items': _salesItems
            .map((item) => {
                  'vehicle_item_id': item['vehicle_item_id'],
                  'quantity': item['quantity'],
                  'selling_price': item['selling_price'],
                })
            .toList(),
      });

  void _captureBaseline() => _baselineSnapshot = _snapshot();

  Future<void> _loadVehicleItems(String vehicleId, {String? excludeSaleId}) async {
    final rows = await _repository.availableItems(
      vehicleId,
      excludeSaleId: excludeSaleId,
    );
    if (!mounted) return;
    setState(() {
      _availableItems = rows;
      _vehicleItemId = null;
      _quantity.clear();
      _sellingPrice.clear();
    });
  }

  Future<void> _changeVehicle(String? id) async {
    if (id == null || id == _vehicleId) return;
    setState(() {
      _vehicleId = id;
      _salesItems = [];
      _vehicleItemId = null;
      _quantity.clear();
      _sellingPrice.clear();
      final vehicle = _vehicleById(id);
      if (vehicle != null && _hasCurrency(vehicle['currency_id'] as String?)) {
        _currencyId = vehicle['currency_id'] as String;
      }
    });
    await _loadVehicleItems(id);
  }

  Map<String, Object?>? _vehicleById(String? id) {
    for (final row in _lookups['vehicles'] ?? const <Map<String, Object?>>[]) {
      if (row['id'] == id) return row;
    }
    return null;
  }

  bool _hasCurrency(String? id) =>
      (_lookups['currencies'] ?? []).any((row) => row['id'] == id);

  void _changeSaleType(String value) {
    if (_saleType == value) return;
    setState(() {
      _saleType = value;
      _accountId = null;
      _accountSearch.clear();
    });
  }

  List<Map<String, Object?>> get _accountRows =>
      _lookups[_saleType == 'deferred' ? 'customers' : 'cash_boxes'] ??
      const <Map<String, Object?>>[];

  double _quantityAlreadyAdded(String vehicleItemId) {
    return _salesItems
        .where((item) => item['vehicle_item_id'] == vehicleItemId)
        .fold<double>(
          0,
          (sum, item) => sum + (item['quantity'] as num).toDouble(),
        );
  }

  Map<String, Object?>? get _selectedVehicleItem {
    for (final row in _availableItems) {
      if (row['vehicle_item_id'] == _vehicleItemId) return row;
    }
    return null;
  }

  double get _availableForSelected {
    final row = _selectedVehicleItem;
    if (row == null) return 0;
    return (row['remaining_quantity'] as num).toDouble() -
        _quantityAlreadyAdded(_vehicleItemId!);
  }

  double? get _quantityInput => AppNumberFormat.parse(_quantity.text);

  double get _remainingAfterInput {
    final entered = _quantityInput ?? 0;
    return _availableForSelected - entered;
  }

  void _addItem() {
    final source = _selectedVehicleItem;
    final quantity = _quantityInput;
    final price = AppNumberFormat.parse(_sellingPrice.text);
    if (source == null || quantity == null || price == null) {
      AppToast.show(context, message: 'حدد الصنف والكمية وسعر البيع');
      return;
    }
    if (quantity <= 0 || price < 0) {
      AppToast.show(context, message: 'أدخل كمية وسعر بيع صحيحين');
      return;
    }
    if (quantity > _availableForSelected) {
      AppToast.show(context, message: 'الكمية أكبر من المتبقي');
      return;
    }

    final sourceId = source['vehicle_item_id'] as String;
    setState(() {
      _salesItems.add({
        'vehicle_item_id': sourceId,
        'item_id': source['item_id'],
        'item_name': source['item_name'],
        'item_unit': source['item_unit'],
        'quantity': quantity,
        'selling_price': price,
      });
      _vehicleItemId = null;
      _quantity.clear();
      _sellingPrice.clear();
    });
  }

  void _removeItem(int index) {
    setState(() => _salesItems.removeAt(index));
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: 'تجاهل التغييرات',
      message: 'توجد بيانات غير محفوظة. هل تريد تجاهلها؟',
      confirmText: 'تجاهل',
      cancelText: 'إلغاء',
    );
    return accepted && mounted;
  }

  Future<void> _newRecord() async {
    if (_busy) return;
    if (!await _confirmDiscard() || !mounted) return;
    await _resetRecord();
  }

  Future<void> _resetRecord() async {
    setState(() {
      _recordId = null;
      _baselineSnapshot = null;
      _salesItems = [];
      _availableItems = [];
      _vehicleId = null;
      _vehicleItemId = null;
      _accountId = null;
      _accountSearch.clear();
      _reference.clear();
      _statement.clear();
      _quantity.clear();
      _sellingPrice.clear();
      _date = DateTime.now();
      _saleType = 'deferred';
      _loading = true;
    });
    try {
      final results = await Future.wait([
        _repository.nextCode(),
        _repository.all(),
      ]);
      if (!mounted) return;
      setState(() {
        _code = results[0] as int;
        _records = results[1] as List<Map<String, Object?>>;
        _employeeId = _firstId(_lookups['employees'] ?? []);
        _currencyId = _firstId(_lookups['currencies'] ?? []);
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_busy || (_editing && !_hasChanges)) return;
    if (_employeeId == null) {
      AppToast.show(context, message: 'اختر الموظف');
      return;
    }
    if (_vehicleId == null) {
      AppToast.show(context, message: 'اختر رقم تسجيل المركبة');
      return;
    }
    if (_currencyId == null) {
      AppToast.show(context, message: 'اختر العملة');
      return;
    }
    if (_accountSearch.text.trim().isEmpty) {
      AppToast.show(context, message: 'أدخل اسم الحساب');
      return;
    }
    if (_salesItems.isEmpty) {
      AppToast.show(context, message: 'أضف صنفاً واحداً على الأقل');
      return;
    }

    final confirmed = await AppMessageDialog.show(
      context: context,
      title: _editing ? 'تأكيد تعديل المبيعات' : 'تأكيد حفظ المبيعات',
      message: _editing
          ? 'هل تريد حفظ التعديلات على تسجيل المبيعات؟'
          : 'هل تريد حفظ تسجيل المبيعات؟',
      confirmText: 'حفظ',
      cancelText: 'إلغاء',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final wasEditing = _editing;
      final id = await _repository.save(
        id: _recordId,
        code: _code,
        employeeId: _employeeId!,
        vehicleId: _vehicleId!,
        currencyId: _currencyId!,
        saleType: _saleType,
        accountId: _accountId,
        accountName: _accountSearch.text,
        reference: _reference.text,
        statement: _statement.text,
        date: _date,
        items: _salesItems,
      );
      if (!mounted) return;
      await _loadRecord(id);
      if (!mounted) return;
      AppToast.show(
        context,
        message: wasEditing ? 'تم تحديث تسجيل المبيعات' : 'تم حفظ تسجيل المبيعات',
      );
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: error.toString().replaceFirst('Bad state: ', ''),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHistory() async {
    if (_busy) return;
    if (!await _confirmDiscard() || !mounted) return;
    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const SalesTablePage(),
      ),
    );
    if (!mounted || selected == null) return;
    await _loadRecord(selected);
  }

  Future<void> _loadRecord(String id) async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _repository.byId(id),
        _repository.all(),
      ]);
      final record = results[0] as Map<String, Object?>?;
      if (!mounted || record == null) return;
      final vehicleId = record['vehicle_id'] as String;
      final available = await _repository.availableItems(
        vehicleId,
        excludeSaleId: id,
      );
      if (!mounted) return;
      setState(() {
        _recordId = id;
        _code = record['code'] as int;
        _employeeId = record['employee_id'] as String;
        _vehicleId = vehicleId;
        _currencyId = record['currency_id'] as String;
        _saleType = record['sale_type'] as String;
        _accountId = record['account_id'] as String?;
        _accountSearch.text = record['account_name'] as String? ?? '';
        _reference.text = record['reference'] as String? ?? '';
        _statement.text = record['statement'] as String? ?? '';
        _date = DateTime.tryParse(record['date'] as String? ?? '') ?? DateTime.now();
        _availableItems = available;
        _salesItems = List<Map<String, Object?>>.from(record['items'] as List);
        _records = results[1] as List<Map<String, Object?>>;
        _vehicleItemId = null;
        _quantity.clear();
        _sellingPrice.clear();
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل تسجيل المبيعات');
      }
    }
  }

  int get _currentRecordIndex =>
      _records.indexWhere((row) => row['id'] == _recordId);

  bool get _canMovePrevious {
    final index = _currentRecordIndex;
    return _editing && index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => _editing && _currentRecordIndex > 0;

  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    if (!await _confirmDiscard() || !mounted) return;
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]['id'] as String);
  }

  Future<void> _delete() async {
    final id = _recordId;
    if (id == null || _busy) return;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: 'حذف تسجيل المبيعات',
      message: 'هل تريد حذف تسجيل المبيعات وأصنافه؟',
      confirmText: 'حذف',
      cancelText: 'إلغاء',
      type: MessageDialogType.danger,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repository.delete(id);
      if (!mounted) return;
      AppToast.show(context, message: 'تم حذف تسجيل المبيعات');
      await _resetRecord();
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر حذف تسجيل المبيعات');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _compactDecoration(String label) =>
      AppInputStyles.decoration(label: label).copyWith(
        constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
        labelStyle: const TextStyle(
          color: Color(0xFF8A9690),
          fontSize: 18,
          fontWeight: FontWeight.w400,
        ),
        hintStyle: const TextStyle(color: Color(0xFFB8C2BC), fontSize: 18),
      );

  Widget _recordCodeField() => AppControlSpacing.wrap(
        SizedBox(
          width: 76,
          child: InputDecorator(
            decoration: _compactDecoration('').copyWith(
              labelText: null,
              floatingLabelBehavior: FloatingLabelBehavior.never,
            ),
            child: Center(
              child: Text(
                _code?.toString() ?? '—',
                style: AppInputStyles.inputText.copyWith(fontSize: 18),
              ),
            ),
          ),
        ),
      );

  Widget _recordNavigationButton({required bool forward}) {
    final enabled = forward ? _canMoveNext : _canMovePrevious;
    return AppControlSpacing.wrap(
      SizedBox(
        width: 56,
        height: 56,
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
            child: const AppSvgIcon(
              name: 'angle',
              size: 19,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateField() {
    final dateText =
        '${_date.year.toString().padLeft(4, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.all(AppControlSpacing.margin),
      child: IntrinsicWidth(
        child: InkWell(
        borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
        onTap: () async {
          final selected = await showDatePicker(
            context: context,
            initialDate: _date,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (selected != null && mounted) setState(() => _date = selected);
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
    );
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required List<Map<String, Object?>> rows,
    required ValueChanged<String?> onChanged,
    String Function(Map<String, Object?>)? displayText,
    String Function(Map<String, Object?>)? selectedText,
  }) =>
      Padding(
        padding: const EdgeInsets.all(AppControlSpacing.margin),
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
          style: const TextStyle(
            color: Color(0xFF202824),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          items: rows.map((row) {
            final text = displayText?.call(row) ?? (row['name'] ?? '').toString();
            return DropdownMenuItem<String>(
              value: row['id'] as String,
              child: _SuffixOverflowText(
                text: text,
                style: const TextStyle(
                  color: Color(0xFF202824),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }).toList(),
          selectedItemBuilder: (context) => rows.map((row) {
            final text = selectedText?.call(row) ??
                displayText?.call(row) ??
                (row['name'] ?? '').toString();
            return Align(
              alignment: Alignment.centerRight,
              child: _SuffixOverflowText(
                text: text,
                style: const TextStyle(
                  color: Color(0xFF202824),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      );

  Widget _accountAutocomplete() {
    final names = _accountRows
        .map((row) => (row['name'] ?? '').toString())
        .where((name) => name.isNotEmpty)
        .toList();
    return Padding(
      padding: const EdgeInsets.all(AppControlSpacing.margin),
      child: Autocomplete<String>(
        key: ValueKey(_saleType),
        initialValue: TextEditingValue(text: _accountSearch.text),
        optionsBuilder: (value) {
          final query = value.text.trim().toLowerCase();
          if (query.isEmpty) return const Iterable<String>.empty();
          return names.where((name) => name.toLowerCase().contains(query));
        },
        onSelected: (name) {
          final selected = _accountRows.firstWhere(
            (row) => row['name'] == name,
          );
          setState(() {
            _accountSearch.text = name;
            _accountId = selected['id'] as String;
          });
        },
        fieldViewBuilder: (context, controller, focusNode, onSubmitted) =>
            TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: _compactDecoration('اسم الحساب'),
          style: AppInputStyles.inputText.copyWith(fontSize: 18),
          onChanged: (value) {
            _accountSearch.text = value;
            _accountId = null;
          },
        ),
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
                children: options.map((name) => ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  title: Text(
                    name,
                    style: const TextStyle(
                      color: Color(0xFF202824),
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => onSelected(name),
                )).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _saleTypeOption({
    required String value,
    required String label,
    required Color color,
  }) {
    final selected = _saleType == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _busy ? null : () => _changeSaleType(value),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Checkbox(
              value: selected,
              activeColor: color,
              visualDensity: VisualDensity.compact,
              onChanged: _busy
                  ? null
                  : (_) => _changeSaleType(value),
            ),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _remainingField() {
    final value = _vehicleItemId == null
        ? '—'
        : AppNumberFormat.format(_remainingAfterInput);
    return Padding(
      padding: const EdgeInsets.all(AppControlSpacing.margin),
      child: InputDecorator(
        decoration: _compactDecoration('المتبقي'),
        child: Center(
          child: Text(
            value,
            style: AppInputStyles.inputText.copyWith(
              fontSize: 18,
              color: _remainingAfterInput < 0
                  ? AppColors.error
                  : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.all(AppControlSpacing.margin),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          decoration: _compactDecoration(label),
          style: AppInputStyles.inputText.copyWith(fontSize: 18),
          onChanged: onChanged,
        ),
      );

  Widget _action(
    String label,
    String icon,
    Color color,
    VoidCallback? action,
  ) =>
      AppControlSpacing.wrap(
        SizedBox(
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
        ),
      );

  Widget _tableHeaderCell(String label, {double? width, bool withDivider = false}) {
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: withDivider
              ? const Border(
                  right: BorderSide(
                    color: AppVehicleTableStyles.headerCellDivider,
                    width: .8,
                  ),
                )
              : null,
        ),
        child: Center(
          child: Text(
            label,
            style: AppVehicleTableStyles.headerText,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _tableBodyCell(Widget child, {double? width}) => SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(
              right: BorderSide(
                color: AppVehicleTableStyles.cellDivider,
                width: .7,
              ),
            ),
          ),
          child: Center(child: child),
        ),
      );

  Widget _itemsTable() {
    final totalStyle = AppVehicleTableStyles.cellText.copyWith(
      fontWeight: FontWeight.w900,
      color: AppColors.primary,
    );
    return Container(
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
                height: AppVehicleTableStyles.headerHeight,
                decoration: const BoxDecoration(
                  color: AppVehicleTableStyles.headerBackground,
                  border: Border(
                    bottom: BorderSide(
                      color: AppVehicleTableStyles.headerBottomBorder,
                      width: 1.4,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(child: _tableHeaderCell('الصنف')),
                    _tableHeaderCell('الكمية', width: 58, withDivider: true),
                    _tableHeaderCell('البيع', width: 76, withDivider: true),
                    _tableHeaderCell('المبلغ', width: 82, withDivider: true),
                    _tableHeaderCell('حذف', width: 38, withDivider: true),
                  ],
                ),
              ),
              if (_salesItems.isEmpty)
                SizedBox(
                  height: AppVehicleTableStyles.rowHeight,
                  child: Center(
                    child: Text(
                      'لم تتم إضافة أصناف',
                      style: AppVehicleTableStyles.cellText,
                    ),
                  ),
                )
              else
                for (var i = 0; i < _salesItems.length; i++)
                  Container(
                    height: AppVehicleTableStyles.rowHeight,
                    decoration: BoxDecoration(
                      color: i.isEven
                          ? AppVehicleTableStyles.rowBackground
                          : AppVehicleTableStyles.alternateRowBackground,
                      border: const Border(
                        bottom: BorderSide(
                          color: AppVehicleTableStyles.rowDivider,
                          width: .6,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _tableBodyCell(
                            Text(
                              _salesItems[i]['item_name'].toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppVehicleTableStyles.cellText,
                            ),
                          ),
                        ),
                        _tableBodyCell(
                          Text(
                            AppNumberFormat.format(_salesItems[i]['quantity']),
                            style: AppVehicleTableStyles.cellText,
                          ),
                          width: 58,
                        ),
                        _tableBodyCell(
                          Text(
                            AppNumberFormat.format(_salesItems[i]['selling_price']),
                            style: AppVehicleTableStyles.cellText,
                          ),
                          width: 76,
                        ),
                        _tableBodyCell(
                          Text(
                            AppNumberFormat.format(
                              ( _salesItems[i]['quantity'] as num) *
                                  (_salesItems[i]['selling_price'] as num),
                            ),
                            style: AppVehicleTableStyles.cellText,
                          ),
                          width: 82,
                        ),
                        SizedBox(
                          width: 38,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              border: Border(
                                right: BorderSide(
                                  color: AppVehicleTableStyles.cellDivider,
                                  width: .7,
                                ),
                              ),
                            ),
                            child: IconButton(
                              tooltip: 'حذف الصنف',
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              onPressed: _busy ? null : () => _removeItem(i),
                              icon: const AppSvgIcon(
                                name: 'trash',
                                color: AppColors.error,
                                size: 17,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              Container(
                height: AppVehicleTableStyles.rowHeight,
                decoration: const BoxDecoration(
                  color: Color(0xFFE8F1EC),
                  border: Border(
                    top: BorderSide(
                      color: AppVehicleTableStyles.headerBottomBorder,
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _tableBodyCell(
                        Text('الإجمالي', style: totalStyle),
                      ),
                    ),
                    _tableBodyCell(
                      Text(
                        AppNumberFormat.format(_totalQuantity),
                        style: totalStyle,
                      ),
                      width: 58,
                    ),
                    _tableBodyCell(
                      Text('—', style: totalStyle),
                      width: 76,
                    ),
                    _tableBodyCell(
                      Text(
                        AppNumberFormat.format(_totalAmount),
                        style: totalStyle,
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
    );
  }

  Future<void> _sharePdf() async {
    if (!_editing || _sharingPdf || _loading) return;
    setState(() => _sharingPdf = true);
    try {
      const pageWidth = 595.28;
      const scale = 2.0;
      final double pageHeight = _salesItems.length > 11
          ? 390.0 + _salesItems.length * 38.0
          : 842.0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );

      var y = 34.0;
      void drawText(String value, {double fontSize = 12, bool bold = false}) {
        final painter = TextPainter(
          text: TextSpan(
            text: value,
            style: TextStyle(
              color: const ui.Color(0xFF263238),
              fontSize: fontSize,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: pageWidth - 48);
        painter.paint(canvas, ui.Offset(pageWidth - 24 - painter.width, y));
        y += painter.height + 10;
      }

      drawText('تسجيل المبيعات رقم ${_code ?? ''}', fontSize: 19, bold: true);
      drawText('التاريخ: ${_date.year}/${_date.month}/${_date.day}');
      drawText('الموظف: ${_nameFor('employees', _employeeId)}');
      drawText('رقم تسجيل المركبة: ${_vehicleCodeText()}');
      drawText('العملة: ${_nameFor('currencies', _currencyId)}');
      drawText('نوع البيع: ${_saleType == 'deferred' ? 'أجل معلق' : 'نقد مفتوح'}');
      drawText('الحساب: ${_accountSearch.text}');
      drawText('المرجع: ${_reference.text}');
      drawText('البيان: ${_statement.text}');
      y += 5;

      final tableTop = y;
      const rowHeight = 29.0;
      final columnWidths = [pageWidth - 48 - 90 - 90 - 90, 90.0, 90.0, 90.0];
      final headers = ['الصنف', 'الكمية', 'البيع', 'المبلغ'];
      var x = pageWidth - 24.0;
      for (var i = 0; i < headers.length; i++) {
        final width = columnWidths[i];
        x -= width;
        canvas.drawRect(
          ui.Rect.fromLTWH(x, tableTop, width, rowHeight),
          ui.Paint()..color = const ui.Color(0xFFE6EEE9),
        );
        final painter = TextPainter(
          text: TextSpan(
            text: headers[i],
            style: const TextStyle(
              color: ui.Color(0xFF202824),
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
        )..layout(maxWidth: width - 4);
        painter.paint(
          canvas,
          ui.Offset(x + (width - painter.width) / 2,
              tableTop + (rowHeight - painter.height) / 2),
        );
      }

      for (var i = 0; i < _salesItems.length; i++) {
        final item = _salesItems[i];
        final top = tableTop + rowHeight * (i + 1);
        final values = [
          item['item_name'].toString(),
          AppNumberFormat.format(item['quantity']),
          AppNumberFormat.format(item['selling_price']),
          AppNumberFormat.format(
            (item['quantity'] as num) * (item['selling_price'] as num),
          ),
        ];
        x = pageWidth - 24.0;
        for (var column = 0; column < values.length; column++) {
          final width = columnWidths[column];
          x -= width;
          canvas.drawRect(
            ui.Rect.fromLTWH(x, top, width, rowHeight),
            ui.Paint()
              ..color = i.isEven
                  ? const ui.Color(0xFFFFFFFF)
                  : const ui.Color(0xFFF1F6F4),
          );
          final painter = TextPainter(
            text: TextSpan(
              text: values[column],
              style: const TextStyle(
                color: ui.Color(0xFF263238),
                fontSize: 9,
              ),
            ),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: width - 4);
          painter.paint(
            canvas,
            ui.Offset(x + (width - painter.width) / 2,
                top + (rowHeight - painter.height) / 2),
          );
        }
      }

      final totalTop = tableTop + rowHeight * (_salesItems.length + 1);
      final totalValues = [
        'الإجمالي',
        AppNumberFormat.format(_totalQuantity),
        '—',
        AppNumberFormat.format(_totalAmount),
      ];
      x = pageWidth - 24.0;
      for (var column = 0; column < totalValues.length; column++) {
        final width = columnWidths[column];
        x -= width;
        canvas.drawRect(
          ui.Rect.fromLTWH(x, totalTop, width, rowHeight),
          ui.Paint()..color = const ui.Color(0xFFE8F1EC),
        );
        final painter = TextPainter(
          text: TextSpan(
            text: totalValues[column],
            style: const TextStyle(
              color: ui.Color(0xFF145C43),
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
        )..layout(maxWidth: width - 4);
        painter.paint(
          canvas,
          ui.Offset(x + (width - painter.width) / 2,
              totalTop + (rowHeight - painter.height) / 2),
        );
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(
        (pageWidth * scale).round(),
        (pageHeight * scale).round(),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء ملف PDF');
      final document = pw.Document();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(pageWidth, pageHeight),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(
            pw.MemoryImage(data.buffer.asUint8List()),
            fit: pw.BoxFit.contain,
          ),
        ),
      );
      await Printing.sharePdf(
        bytes: await document.save(),
        filename: 'تسجيل-المبيعات-${_code ?? ''}.pdf',
      );
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف PDF');
    } finally {
      if (mounted) setState(() => _sharingPdf = false);
    }
  }

  String _nameFor(String key, String? id) {
    for (final row in _lookups[key] ?? const <Map<String, Object?>>[]) {
      if (row['id'] == id) return (row['name'] ?? '—').toString();
    }
    return '—';
  }

  String _vehicleCodeText() {
    final vehicle = _vehicleById(_vehicleId);
    return vehicle == null ? '—' : vehicle['code'].toString();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: const Text('تسجيل المبيعات'),
          actions: [
            IconButton(
              onPressed: _loading || _sharingPdf || !_editing ? null : _sharePdf,
              tooltip: 'PDF',
              icon: _sharingPdf
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const AppSvgIcon(
                      name: 'file-pdf',
                      color: Color(0xFFD32F2F),
                      size: 23,
                      useColorFilter: false,
                    ),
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
                        Expanded(
                          child: _action(
                            _editing ? 'تعديل' : 'حفظ',
                            _editing ? 'pencil' : 'save',
                            AppColors.primary,
                            _busy ? null : _save,
                          ),
                        ),
                        Expanded(
                          child: _action(
                            'السجل',
                            'table',
                            const Color(0xFF287C83),
                            _busy ? null : _openHistory,
                          ),
                        ),
                        Expanded(
                          child: _action(
                            'حذف',
                            'trash',
                            AppColors.error,
                            _busy || !_editing ? null : _delete,
                          ),
                        ),
                        Expanded(
                          child: _action(
                            'جديد',
                            'plus',
                            const Color(0xFF9A6A20),
                            _busy ? null : _newRecord,
                          ),
                        ),
                      ],
                    ),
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
                              _recordCodeField(),
                              _recordNavigationButton(forward: false),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: _dropdown(
                            label: 'اسم المبيعات',
                            value: _employeeId,
                            rows: _lookups['employees'] ?? [],
                            onChanged: (value) =>
                                setState(() => _employeeId = value),
                          ),
                        ),
                        Expanded(
                          flex: 4,
                          child: _dropdown(
                            label: 'رقم تسجيل المركبة',
                            value: _vehicleId,
                            rows: _lookups['vehicles'] ?? [],
                            displayText: (row) =>
                                '#${row['code']} - ${row['vehicle_number']}',
                            selectedText: (row) => row['code'].toString(),
                            onChanged: _changeVehicle,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: _dropdown(
                            label: 'العملة',
                            value: _currencyId,
                            rows: _lookups['currencies'] ?? [],
                            displayText: (row) =>
                                '${row['name']} - ${row['symbol']}',
                            selectedText: (row) => (row['symbol'] ?? '').toString(),
                            onChanged: (value) =>
                                setState(() => _currencyId = value),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: _field(_reference, 'المرجع'),
                        ),
                        Expanded(
                          flex: 5,
                          child: _field(_statement, 'البيان'),
                        ),
                      ],
                    ),
                    Container(
                      margin: const EdgeInsets.all(AppControlSpacing.margin),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFFB8C6BE)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          _saleTypeOption(
                            value: 'deferred',
                            label: 'أجل معلق',
                            color: AppColors.error,
                          ),
                          _saleTypeOption(
                            value: 'cash',
                            label: 'نقد مفتوح',
                            color: AppColors.success,
                          ),
                        ],
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: _accountAutocomplete()),
                        Expanded(
                          flex: 2,
                          child: Padding(
                            padding: const EdgeInsets.all(AppControlSpacing.margin),
                            child: InputDecorator(
                              decoration: _compactDecoration('الإجمالي'),
                              child: Align(
                                alignment: Alignment.center,
                                child: Text(
                                  AppNumberFormat.format(_totalAmount),
                                  style: AppInputStyles.inputText.copyWith(
                                    fontSize: 18,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'إضافة الأصناف',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 4,
                          child: _dropdown(
                            label: 'الصنف',
                            value: _vehicleItemId,
                            rows: _availableItems
                                .where((row) =>
                                    (row['remaining_quantity'] as num) > 0)
                                .toList(),
                            displayText: (row) =>
                                '${row['item_name']} - ${AppNumberFormat.format((row['remaining_quantity'] as num).toDouble() - _quantityAlreadyAdded(row['vehicle_item_id'] as String))}',
                            selectedText: (row) => row['item_name'].toString(),
                            onChanged: (value) => setState(() {
                              _vehicleItemId = value;
                              _quantity.clear();
                              _sellingPrice.clear();
                            }),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: _field(
                            _quantity,
                            'الكمية',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [ThousandsDecimalInputFormatter()],
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: _remainingField(),
                        ),
                        Expanded(
                          flex: 2,
                          child: _field(
                            _sellingPrice,
                            'البيع',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [ThousandsDecimalInputFormatter()],
                          ),
                        ),
                        AppControlSpacing.wrap(
                          SizedBox(
                            width: 43,
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _busy ? null : _addItem,
                              style: AppButtonStyles.primary(
                                const Color(0xFF176B59),
                              ).copyWith(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.zero,
                                ),
                                minimumSize: const WidgetStatePropertyAll(
                                  Size.zero,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const AppSvgIcon(
                                name: 'plus',
                                color: Colors.white,
                                size: 21,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _itemsTable(),
                  ],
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
            return !painter.didExceedMaxLines &&
                painter.width <= constraints.maxWidth;
          }

          var start = 0;
          var end = characters.length;
          while (start < end) {
            final middle = (start + end) ~/ 2;
            final candidate = String.fromCharCodes(characters.skip(middle));
            if (fits(candidate)) {
              end = middle;
            } else {
              start = middle + 1;
            }
          }
          final visible = String.fromCharCodes(characters.skip(start));
          return Text(
            visible,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            textAlign: TextAlign.right,
            style: style,
          );
        },
      );
}
