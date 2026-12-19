import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_dialog_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_segmented_toggle_styles.dart';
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
import '../../vehicles/views/vehicle_entry_page.dart';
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
  final _quantityFocusNode = FocusNode();
  final _quantityFieldKey = GlobalKey<AppTextFormFieldState>();
  final _sellingPriceFieldKey = GlobalKey<AppTextFormFieldState>();

  Map<String, List<Map<String, Object?>>> _lookups = {};
  List<Map<String, Object?>> _availableItems = [];
  List<Map<String, Object?>> _salesItems = [];
  List<Map<String, Object?>> _records = [];

  String? _employeeId;
  String? _vehicleId;
  String? _accountId;
  String? _vehicleItemId;
  String? _recordCurrencyName;
  String? _recordCurrencySymbol;
  String? _recordId;
  String? _draftId;
  String? _baselineSnapshot;
  int? _code;
  DateTime _date = DateTime.now();
  String _saleType = 'deferred';
  bool _loading = true;
  bool _busy = false;
  bool _sharingPdf = false;

  bool get _editing => _recordId != null;
  bool get _isDraft => _draftId != null;
  bool get _hasChanges =>
      _baselineSnapshot != null && _snapshot() != _baselineSnapshot;
  bool get _hasNewData => !_editing && !_isDraft && _hasChanges;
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
    _quantityFocusNode.dispose();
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
        _employeeId = _firstId(lookups['employees'] ?? []);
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

  /// يحفظ بيانات نموذج البيع الحالية كمسودة مستقلة عن المبيعات المعتمدة.
  Future<String> _saveCurrentAsDraft({String? id}) => _repository.saveDraft(
        id: id,
        employeeId: _employeeId,
        vehicleId: _vehicleId,
        saleType: _saleType,
        accountId: _accountId,
        accountName: _accountSearch.text,
        reference: _reference.text,
        statement: _statement.text,
        date: _date,
        items: _salesItems,
      );

  /// يعالج البيانات غير المحفوظة قبل الانتقال أو بدء تسجيل جديد.
  Future<bool> _resolvePendingData() async {
    if (_editing && _hasChanges) {
      final discard = await AppMessageDialog.show(
        context: context,
        title: 'تجاهل التغييرات',
        message: 'توجد تعديلات غير محفوظة. هل تريد تجاهلها؟',
        confirmText: 'تجاهل',
        cancelText: 'إلغاء',
      );
      return discard && mounted;
    }
    if (_isDraft && _hasChanges) {
      final update = await AppMessageDialog.show(
        context: context,
        title: 'تعديل المسودة',
        message: 'هل تريد تعديل المسودة الحالية؟',
        confirmText: 'نعم',
        cancelText: 'لا',
      );
      if (!mounted) return false;
      if (update) {
        try {
          await _saveCurrentAsDraft(id: _draftId);
          if (!mounted) return false;
          AppToast.show(context, message: 'تم تحديث المسودة');
        } catch (_) {
          if (!mounted) return false;
          AppToast.show(context, message: 'تعذر تحديث المسودة');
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
      );
      if (!mounted) return false;
      if (saveDraft) {
        try {
          await _saveCurrentAsDraft();
          if (!mounted) return false;
          AppToast.show(context, message: 'تم حفظ المسودة');
        } catch (_) {
          if (!mounted) return false;
          AppToast.show(context, message: 'تعذر حفظ المسودة');
          return false;
        }
      }
    }
    return true;
  }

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
    });
    try {
      await _loadVehicleItems(id);
    } catch (error, stackTrace) {
      debugPrint('فشل تحميل أصناف المركبة: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        AppToast.show(context, message: 'تعذر تحميل أصناف المركبة');
      }
    }
  }

  Map<String, Object?>? _vehicleById(String? id) {
    for (final row in _lookups['vehicles'] ?? const <Map<String, Object?>>[]) {
      if (row['id'] == id) return row;
    }
    return null;
  }

  void _changeSaleType(String value) {
    if (_saleType == value) return;
    setState(() {
      _saleType = value;
      _accountId = null;
      _accountSearch.clear();
    });
  }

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
    if (source == null) {
      AppToast.show(context, message: 'اختر الصنف');
      return;
    }
    if (quantity == null || quantity <= 0) {
      _quantityFieldKey.currentState?.showInvalid('أدخل كمية صحيحة');
      return;
    }
    if (price == null || price < 0) {
      _sellingPriceFieldKey.currentState?.showInvalid('أدخل سعر بيع صحيحاً');
      return;
    }
    if (quantity > _availableForSelected) {
      _quantityFieldKey.currentState?.showInvalid('الكمية أكبر من المتبقي');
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

  Future<void> _newRecord() async {
    if (_busy) return;
    if (!await _resolvePendingData() || !mounted) return;
    await _resetRecord();
  }

  Future<void> _resetRecord() async {
    setState(() {
      _recordId = null;
      _draftId = null;
      _recordCurrencyName = _lookups['currency']?.isEmpty == true ? null : _lookups['currency']?.first['currency_name']?.toString();
      _recordCurrencySymbol = _lookups['currency']?.isEmpty == true ? null : _lookups['currency']?.first['currency_symbol']?.toString();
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
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  // يجهز فاتورة جديدة بعد نجاح الحفظ مع إبقاء الموظف والمركبة المختارين.
  Future<void> _resetAfterSave({
    required String employeeId,
    required String vehicleId,
  }) async {
    setState(() {
      _recordId = null;
      _draftId = null;
      _baselineSnapshot = null;
      _salesItems = [];
      _availableItems = [];
      _employeeId = employeeId;
      _vehicleId = vehicleId;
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
        _repository.availableItems(vehicleId),
      ]);
      if (!mounted) return;
      setState(() {
        _code = results[0] as int;
        _records = results[1] as List<Map<String, Object?>>;
        _availableItems = results[2] as List<Map<String, Object?>>;
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_editing && !_hasChanges) {
      AppToast.show(context, message: 'لا توجد تغييرات لحفظها', type: ToastType.info);
      return;
    }
    if (_employeeId == null) {
      AppToast.show(context, message: 'اختر الموظف');
      return;
    }
    if (_vehicleId == null) {
      AppToast.show(context, message: 'اختر رقم تسجيل المركبة');
      return;
    }
    if (_accountId == null || _accountSearch.text.trim().isEmpty) {
      AppToast.show(context, message: 'اختر الحساب من نافذة البحث');
      return;
    }
    if (_salesItems.isEmpty) {
      AppToast.show(context, message: 'أضف صنفاً واحداً على الأقل');
      return;
    }

    final confirmed = await AppMessageDialog.show(
      context: context,
      title: _isDraft
          ? 'تأكيد حفظ المسودة'
          : (_editing ? 'تأكيد تعديل المبيعات' : 'تأكيد حفظ المبيعات'),
      message: _isDraft
          ? 'هل تريد تحويل المسودة إلى تسجيل مبيعات محفوظ؟'
          : (_editing
              ? 'هل تريد حفظ التعديلات على تسجيل المبيعات؟'
              : 'هل تريد حفظ تسجيل المبيعات؟'),
      confirmText: 'حفظ',
      cancelText: 'إلغاء',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final wasEditing = _editing;
      final draftId = _draftId;
      await _repository.save(
        id: _recordId,
        draftId: draftId,
        code: draftId == null ? _code : null,
        employeeId: _employeeId!,
        vehicleId: _vehicleId!,
        saleType: _saleType,
        accountId: _accountId,
        accountName: _accountSearch.text,
        reference: _reference.text,
        statement: _statement.text,
        date: _date,
        items: _salesItems,
      );
      if (!mounted) return;
      _draftId = null;
      await _resetAfterSave(employeeId: _employeeId!, vehicleId: _vehicleId!);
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
    if (!await _resolvePendingData() || !mounted) return;
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute<Map<String, Object?>>(
        builder: (_) => const SalesTablePage(),
      ),
    );
    if (!mounted || selected == null) return;
    final id = selected['id'] as String;
    if (selected['is_draft'] == true) {
      await _loadDraft(id);
    } else {
      await _loadRecord(id);
    }
  }

  /// يعيد تحميل المسودة المختارة مع الكميات المتاحة من المركبة المرتبطة بها.
  Future<void> _loadDraft(String id) async {
    setState(() => _loading = true);
    try {
      final record = await _repository.draftById(id);
      if (!mounted || record == null) return;
      final vehicleId = record['vehicle_id'] as String?;
      final available = vehicleId == null
          ? <Map<String, Object?>>[]
          : await _repository.availableItems(vehicleId);
      if (!mounted) return;
      setState(() {
        _recordId = null;
        _draftId = id;
        _code = record['code'] as int;
        _employeeId = record['employee_id'] as String?;
        _vehicleId = vehicleId;
        _saleType = record['sale_type'] as String? ?? 'deferred';
        _accountId = record['account_id'] as String?;
        _accountSearch.text = record['account_name'] as String? ?? '';
        _reference.text = record['reference'] as String? ?? '';
        _statement.text = record['statement'] as String? ?? '';
        _date = DateTime.tryParse(record['date'] as String? ?? '') ?? DateTime.now();
        _availableItems = available;
        _salesItems = List<Map<String, Object?>>.from(record['items'] as List);
        _vehicleItemId = null;
        _quantity.clear();
        _sellingPrice.clear();
        _loading = false;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل المسودة');
      }
    }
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
        _draftId = null;
        _code = record['code'] as int;
        _employeeId = record['employee_id'] as String;
        _vehicleId = vehicleId;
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
    if (!_editing) return !_isDraft && _records.isNotEmpty;
    final index = _currentRecordIndex;
    return index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => !_isDraft && (!_editing || _currentRecordIndex >= 0);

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
    final draftId = _draftId;
    if ((id == null && draftId == null) || _busy) return;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: draftId != null ? 'حذف المسودة' : 'حذف تسجيل المبيعات',
      message: draftId != null ? 'هل تريد حذف هذه المسودة؟' : 'هل تريد حذف تسجيل المبيعات وأصنافه؟',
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
      AppToast.show(context, message: draftId != null ? 'تم حذف المسودة' : 'تم حذف تسجيل المبيعات');
      await _resetRecord();
    } catch (_) {
      if (mounted) AppToast.show(context, message: draftId != null ? 'تعذر حذف المسودة' : 'تعذر حذف تسجيل المبيعات');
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

  /// يعرض رقم الفاتورة بعرض أدنى 90 بكسلاً، ويتمدد وفق عرض الرقم.
  Widget _recordCodeField() => AppControlSpacing.wrap(
        IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 100),
            child: InputDecorator(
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
                  Text(
                    _code?.toString() ?? '—',
                    style: AppInputStyles.inputText.copyWith(fontSize: 18),
                  ),
                  const SizedBox(width: 3),
                  const Text('#', style: TextStyle(color: AppColors.primary, fontSize: 18, fontWeight: FontWeight.w300)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _recordNavigationButton({required bool forward}) {
    final enabled = forward ? _canMoveNext : _canMovePrevious;
    return AppControlSpacing.wrap(
      SizedBox(
        width: 48,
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
            fixedSize: const WidgetStatePropertyAll(Size(48, 56)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          child: Transform.flip(
            flipX: forward,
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
    return AppControlSpacing.wrap(
      IntrinsicWidth(
        child: InkWell(
        borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
        onTap: () async {
          final selected = await showDatePicker(
            context: context,
            initialDate: _date,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            switchToInputEntryModeIcon: const Icon(Icons.edit_outlined, size: 20),
            switchToCalendarEntryModeIcon: const Icon(Icons.calendar_today_outlined, size: 20),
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

  /// يعرض حقلاً للقراءة يفتح نافذة البحث والاختيار.
  Widget _selectionField({
    required String label,
    required String value,
    required VoidCallback onTap,
    bool showSearchIcon = true,
  }) => AppControlSpacing.wrap(
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
            onTap: _busy ? null : onTap,
            child: InputDecorator(
              decoration: _compactDecoration(label).copyWith(
                suffixIcon: showSearchIcon
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: AppSvgIcon(name: 'search', size: 20),
                      )
                    : null,
              ),
              child: Text(
                value.isEmpty
                    ? 'اختر ${label.startsWith('رقم ') ? label.substring(4) : label}'
                    : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppInputStyles.inputText.copyWith(
                  fontSize: 18,
                  color: value.isEmpty
                      ? AppStyles.inputHint
                      : AppInputStyles.inputText.color,
                ),
              ),
            ),
          ),
        ),
      );

  /// يحول التاريخ المخزن إلى تنسيق عرض موحد داخل جداول الاختيار.
  String _dateText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return '${date.year.toString().padLeft(4, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')}';
  }

  /// يعرض نافذة بحث موحدة تتكيف مع عدد النتائج وتعيد الصف الذي اختاره المستخدم.
  Future<Map<String, Object?>?> _showSearchTableDialog({
    required List<Map<String, Object?>> rows,
    required List<(String, String)> columns,
    required List<String> searchKeys,
    required String Function(Map<String, Object?> row, String key) cellText,
    Future<Map<String, Object?>?> Function(BuildContext context)? onAdd,
  }) async {
    final search = TextEditingController();
    try {
      return await showDialog<Map<String, Object?>>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final media = MediaQuery.of(dialogContext);
          final maxDialogHeight = media.size.height * AppDialogStyles.selectionMaxHeightFactor;
          // يترك مساحة ثابتة لصف البحث والفاصل قبل الجدول ضمن الحد الأقصى للنافذة.
          final maxTableHeight = maxDialogHeight - 71;
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final query = search.text.trim().toLowerCase();
              final filtered = rows.where((row) {
                final content = searchKeys
                    .map((key) => (row[key] ?? '').toString().toLowerCase())
                    .join(' ');
                return query.isEmpty || content.contains(query);
              }).toList();
              final tableContentHeight = filtered.isEmpty
                  ? 72.0
                  : AppVehicleTableStyles.headerHeight +
                      AppVehicleTableStyles.rowHeight * filtered.length;
              final tableHeight = tableContentHeight < maxTableHeight
                  ? tableContentHeight
                  : maxTableHeight;
              return Dialog(
                backgroundColor: Colors.transparent,
                elevation: 0,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: AppDialogStyles.selectionHorizontalInset,
                  vertical: AppDialogStyles.selectionVerticalInset,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: maxDialogHeight,
                    ),
                    child: Directionality(
                      textDirection: TextDirection.rtl,
                      child: Container(
                        decoration: AppDialogStyles.selectionPanelDecoration,
                        padding: AppDialogStyles.selectionPanelPadding,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: search,
                                  onChanged: (_) => setDialogState(() {}),
                                  decoration: _compactDecoration('بحث').copyWith(
                                    prefixIcon: const Padding(
                                      padding: EdgeInsets.all(14),
                                      child: AppSvgIcon(name: 'search', size: 20),
                                    ),
                                  ),
                                  style: AppInputStyles.inputText,
                                ),
                              ),
                              const SizedBox(width: 5),
                              if (onAdd != null) ...[
                                ElevatedButton(
                                  onPressed: () async {
                                    final created = await onAdd(dialogContext);
                                    if (created != null && dialogContext.mounted) {
                                      Navigator.of(dialogContext).pop(created);
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF16834A),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size(0, AppDialogStyles.selectionCloseHeight),
                                    maximumSize: const Size(double.infinity, AppDialogStyles.selectionCloseHeight),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: const Text('إضافة'),
                                ),
                                const SizedBox(width: 5),
                              ],
                              ElevatedButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppDialogStyles.selectionCloseBackground,
                                  foregroundColor: AppDialogStyles.selectionCloseForeground,
                                  elevation: 0,
                                  minimumSize: const Size(0, AppDialogStyles.selectionCloseHeight),
                                  maximumSize: const Size(double.infinity, AppDialogStyles.selectionCloseHeight),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: const Text('إغلاق'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Container(
                            width: double.infinity,
                            height: tableHeight,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(
                                color: AppDialogStyles.selectionTableBorder,
                                width: AppDialogStyles.selectionTableBorderWidth,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppDialogStyles.selectionTableRadius,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppVehicleTableStyles.clipRadius,
                              ),
                              child: filtered.isEmpty
                                  ? const Center(
                                      child: Text('لا توجد نتائج'),
                                    )
                                  : LayoutBuilder(
                                      builder: (context, constraints) =>
                                          SingleChildScrollView(
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              minWidth: constraints.maxWidth,
                                            ),
                                            child: DataTable(
                                              showCheckboxColumn: false,
                                              headingRowHeight:
                                                  AppVehicleTableStyles.headerHeight,
                                              dataRowMinHeight:
                                                  AppVehicleTableStyles.rowHeight,
                                              dataRowMaxHeight:
                                                  AppVehicleTableStyles.rowHeight,
                                              horizontalMargin:
                                                  AppVehicleTableStyles.horizontalMargin,
                                              columnSpacing:
                                                  AppVehicleTableStyles.columnSpacing,
                                              headingTextStyle:
                                                  AppVehicleTableStyles.headerText,
                                              dataTextStyle:
                                                  AppVehicleTableStyles.cellText,
                                              headingRowColor:
                                                  const WidgetStatePropertyAll(
                                                AppVehicleTableStyles.headerBackground,
                                              ),
                                              dividerThickness: .6,
                                              border:
                                                  AppVehicleTableStyles.dataTableBorder,
                                              columns: columns.map((column) =>
                                                DataColumn(
                                                  label: Text(
                                                    column.$2 == 'code'
                                                        ? '#'
                                                        : column.$1,
                                                  ),
                                                ),
                                              ).toList(),
                                              rows: filtered.asMap().entries.map((entry) {
                                                final row = entry.value;
                                                return DataRow(
                                                  color: WidgetStatePropertyAll(
                                                    entry.key.isEven
                                                        ? AppVehicleTableStyles.rowBackground
                                                        : AppVehicleTableStyles.alternateRowBackground,
                                                  ),
                                                  onSelectChanged: (_) =>
                                                      Navigator.of(dialogContext).pop(row),
                                                  cells: columns.map((column) => DataCell(
                                                    Text(
                                                      cellText(row, column.$2),
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  )).toList(),
                                                );
                                              }).toList(),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      search.dispose();
    }
  }

  /// يفتح جدول المركبات ويحمّل الأصناف بعد اختيار صف منه.
  Future<void> _openVehicleDialog() async {
    final rows = _lookups['vehicles'] ?? const <Map<String, Object?>>[];
    final selected = await _showSearchTableDialog(
      rows: rows,
      columns: const [
        ('رقم التسجيل (#)', 'code'),
        ('المورد', 'supplier_name'),
        ('الأصناف', 'item_names'),
        ('البيان', 'statement'),
        ('رقم المركبة', 'vehicle_number'),
        ('اسم السائق', 'driver_name'),
        ('التاريخ', 'date'),
      ],
      searchKeys: [
        'code', 'supplier_name', 'item_names', 'statement',
        'vehicle_number', 'driver_name', 'date',
      ],
      cellText: (row, key) => key == 'date'
          ? _dateText(row[key])
          : (row[key] ?? '—').toString(),
      onAdd: (dialogContext) async {
        final created = await Navigator.of(dialogContext).push<Map<String, Object?>>(
          MaterialPageRoute<Map<String, Object?>>(
            builder: (_) => const VehicleEntryPage(returnCreatedOnSave: true),
          ),
        );
        if (created == null || !mounted) return null;
        final lookups = await _repository.lookups();
        if (!mounted) return null;
        setState(() => _lookups = lookups);
        return created;
      },
    );
    if (selected != null && mounted) {
      await _changeVehicle(selected['id'] as String);
    }
  }

  /// يفتح جدول العملاء أو الصناديق ويعرض الرصيد السابق بعملة المؤسسة.
  Future<void> _openAccountDialog() async {
    try {
      final rows = await _repository.accountsWithBalances(
        saleType: _saleType,
        currencyName: _recordCurrencyName ?? '',
        currencySymbol: _recordCurrencySymbol ?? '',
        date: _date,
        code: _code ?? 0,
        excludeSaleId: _recordId,
      );
      if (!mounted) return;
      final currencyRows = _lookups['currency'] ?? const <Map<String, Object?>>[];
      final symbol = _recordCurrencySymbol ?? (currencyRows.isEmpty
          ? ''
          : (currencyRows.first['currency_symbol'] ?? '').toString());
      final selected = await _showSearchTableDialog(
        rows: rows,
        columns: const [
          ('#', 'code'),
          ('الاسم', 'name'),
          ('الهاتف', 'phone'),
          ('الرصيد السابق', 'previous_balance'),
        ],
        searchKeys: ['code', 'name', 'phone'],
        cellText: (row, key) {
          if (key != 'previous_balance') return (row[key] ?? '—').toString();
          final amount = AppNumberFormat.format(row[key]);
          final side = row['previous_balance_side'];
          final label = side == 'debit'
              ? 'مدين'
              : side == 'credit'
                  ? 'دائن'
                  : '';
          return '$amount ${symbol.isEmpty ? '' : symbol} $label'.trim();
        },
        onAdd: (dialogContext) async {
          final table = _saleType == 'deferred' ? 'customers' : 'cash_boxes';
          final type = AccountType.all.firstWhere((item) => item.table == table);
          final created = await Navigator.of(dialogContext).push<Map<String, Object?>>(
            MaterialPageRoute<Map<String, Object?>>(
              builder: (_) => AccountEntryPage(
                type: type,
                returnCreatedOnSave: true,
              ),
            ),
          );
          if (created == null || !mounted) return null;
          return created;
        },
      );
      if (selected != null && mounted) {
        setState(() {
          _accountId = selected['id'] as String;
          _accountSearch.text = selected['name'] as String? ?? '';
        });
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(context, message: 'تعذر تحميل الحسابات');
      }
    }
  }

  /// يعرض اسم الحساب المختار داخل حقل يفتح نافذة اختيار الحساب.
  Widget _accountField() => _selectionField(
        label: _saleType == 'deferred' ? 'اسم العميل' : 'اسم الصندوق',
        value: _accountSearch.text,
        onTap: _openAccountDialog,
        showSearchIcon: false,
      );

  /// يبدل نوع البيع ويعكس لونه حسب الحالة: الأحمر للآجل والأخضر للنقد.
  Widget _saleTypeButton() {
    final deferred = _saleType == 'deferred';
    return AppControlSpacing.wrap(
      AppSegmentedToggleStyles.build(
        label: deferred ? 'أجل' : 'نقد',
        color: deferred ? AppColors.error : AppColors.success,
        selected: deferred,
        enabled: !_busy,
        onTap: () => _changeSaleType(deferred ? 'cash' : 'deferred'),
      ),
    );
  }

  /// يفتح نموذج السجل الأساسي ويعيد تحميل القوائم بعد حفظ سجل جديد.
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

  /// يحول بيانات القائمة إلى خيارات ويعرضها في نافذة الاختيار المشتركة.
  Widget _dropdown({
    required String label,
    required String? value,
    required List<Map<String, Object?>> rows,
    required ValueChanged<String?> onChanged,
    String valueKey = 'id',
    String Function(Map<String, Object?>)? displayText,
    String Function(Map<String, Object?>)? selectedText,
    List<String>? columnHeaders,
    List<String> Function(Map<String, Object?> row)? cellValues,
    String? addType,
  }) => AppControlSpacing.wrap(
        AppSelectionField(
          label: label,
          selectedValue: value,
          options: rows.map((row) => AppSelectionOption(
            value: row[valueKey] as String,
            label: displayText?.call(row) ?? (row['name'] ?? '').toString(),
            cells: cellValues?.call(row) ?? [(row['name'] ?? '—').toString()],
          )).toList(),
          columnHeaders: columnHeaders,
          onAdd: addType == null ? null : (_) => _addLookupRecord(addType),
          selectedText: rows.where((row) => row[valueKey] == value).isEmpty
              ? null
              : selectedText?.call(rows.firstWhere((row) => row[valueKey] == value)),
          onChanged: onChanged,
          decoration: _compactDecoration(label),
          textStyle: const TextStyle(
            color: Color(0xFF202824), fontSize: 18, fontWeight: FontWeight.w700,
          ),
        ),
      );

  /// يعرض المتبقي كسطر ملاحظة أثناء تركيز المستخدم على حقل الكمية.
  Widget _remainingHint() {
    if (_vehicleItemId == null && _quantity.text.isEmpty && _sellingPrice.text.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          'المتبقي بعد الكمية: ${AppNumberFormat.format(_remainingAfterInput)}',
          style: TextStyle(
            color: _remainingAfterInput < 0 ? AppColors.error : AppColors.textSecondary,
            fontSize: AppStyles.fontSize,
            fontWeight: FontWeight.w600,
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
    FocusNode? focusNode,
    GlobalKey<AppTextFormFieldState>? fieldKey,
  }) =>
      AppTextFormField(
        key: fieldKey,
        controller: controller,
        label: label,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        focusNode: focusNode,
        decoration: _compactDecoration(label),
        style: AppInputStyles.inputText.copyWith(fontSize: 18),
        onChanged: onChanged,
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
                    _tableHeaderCell(_salePriceLabel, width: 76, withDivider: true),
                    _tableHeaderCell(_amountHeader, width: 82, withDivider: true),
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
      drawText('البائع: ${_nameFor('employees', _employeeId)}');
      drawText('رقم تسجيل المركبة: ${_vehicleCodeText()}');
      drawText('العملة: $_currencyText');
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

  String get _salePriceLabel => 'البيع';

  String get _amountHeader => 'المبلغ';

  String get _currencyText {
    final name = _recordCurrencyName ?? '';
    final symbol = _recordCurrencySymbol ?? '';
    return '$name ($symbol)';
  }

  String _nameFor(String key, String? id) {
    for (final row in _lookups[key] ?? const <Map<String, Object?>>[]) {
      if (row['id'] == id) return (row['name'] ?? '—').toString();
    }
    return '—';
  }

  /// يعرض رقم التسجيل واسم المورد في حقل اختيار المركبة.
  String _vehicleCodeText() {
    final vehicle = _vehicleById(_vehicleId);
    return vehicle == null
        ? '—'
        : '#${vehicle['code']} - ${vehicle['supplier_name'] ?? '—'}';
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
                      color: AppStyles.exportPdf,
                      size: 23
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
                            _busy || (!_editing && !_isDraft) ? null : _delete,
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
                            label: 'اسم البائع',
                            value: _employeeId,
                            addType: 'employees',
                            rows: _lookups['employees'] ?? [],
                            columnHeaders: const ['#', 'اسم البائع', 'رقم الهاتف'],
                            cellValues: (row) => [
                              (row['code'] ?? '—').toString(),
                              (row['name'] ?? '—').toString(),
                              (row['phone'] ?? '—').toString(),
                            ],
                            onChanged: (value) =>
                                setState(() => _employeeId = value),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: _selectionField(
                            label: 'رقم تسجيل المركبة',
                            value: _vehicleId == null ? '' : _vehicleCodeText(),
                            onTap: _openVehicleDialog,
                            showSearchIcon: false,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: _field(_statement, 'البيان'),
                        ),
                        Expanded(
                          flex: 1,
                          child: _field(_reference, 'المرجع'),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _saleTypeButton()),
                        Expanded(flex: 5, child: _accountField()),
                      ],
                    ),
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'إضافة الأصناف',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: AppStyles.fontSize,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 4,
                          child: SizedBox(
                            child: _dropdown(
                              label: 'الصنف',
                              value: _vehicleItemId,
                              valueKey: 'vehicle_item_id',
                              rows: _availableItems
                                  .where((row) =>
                                      (row['remaining_quantity'] as num) > 0)
                                  .toList(),
                              displayText: (row) =>
                                  '${row['item_name']} - ${AppNumberFormat.format((row['remaining_quantity'] as num).toDouble() - _quantityAlreadyAdded(row['vehicle_item_id'] as String))}',
                              selectedText: (row) =>
                                  row['item_name'].toString(),
                              columnHeaders: const ['#', 'اسم الصنف', 'الوحدة', 'الكمية', 'المباع', 'المتبقي'],
                              cellValues: (row) {
                                final original = (row['original_quantity'] as num).toDouble();
                                return [
                                  (row['item_code'] ?? '—').toString(),
                                  (row['item_name'] ?? '—').toString(),
                                  (row['item_unit'] ?? '—').toString(),
                                  AppNumberFormat.format(original),
                                  AppNumberFormat.format(row['sold_quantity']),
                                  AppNumberFormat.format(row['remaining_quantity']),
                                ];
                              },
                              onChanged: (value) => setState(() {
                                _vehicleItemId = value;
                                _quantity.clear();
                                _sellingPrice.clear();
                              }),
                            ),
                          ),
                        ),
                        const SizedBox(width: 0),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            child: _field(
                              _quantity,
                              'الكمية',
                              fieldKey: _quantityFieldKey,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [
                                ThousandsDecimalInputFormatter(),
                              ],
                              onChanged: (_) => setState(() {}),
                              focusNode: _quantityFocusNode,
                            ),
                          ),
                        ),
                        const SizedBox(width: 0),
                        Expanded(
                          flex: 3,
                          child: SizedBox(
                            child: _field(
                              _sellingPrice,
                              _salePriceLabel,
                              fieldKey: _sellingPriceFieldKey,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [
                                ThousandsDecimalInputFormatter(),
                              ],
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ),
                        const SizedBox(width: 0),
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
                                fixedSize:
                                    const WidgetStatePropertyAll<Size?>(null),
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
                    _remainingHint(),
                    _itemsTable(),
                  ],
                ),
              ),
      );
}
