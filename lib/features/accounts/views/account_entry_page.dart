import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/accounts_repository.dart';
import 'account_table_page.dart';

/// تعرض أنواع الحسابات والأصناف المتاحة للتهيئة.
class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});

  static const _icons = <String, String>{
    'customers': 'people',
    'suppliers': 'truck',
    'items': 'package',
    'cash_boxes': 'landmark',
    'employees': 'user',
    'revenues': 'trending-up',
    'expenses': 'wallet',
    'warehouses': 'warehouse',
  };

  static const _names = <String, String>{
    'customers': 'العملاء',
    'suppliers': 'الموردون',
    'items': 'الأصناف',
    'cash_boxes': 'الصناديق',
    'employees': 'الموظفون',
    'revenues': 'الإيرادات',
    'expenses': 'المصروفات',
    'warehouses': 'المخازن',
  };




  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('الحسابات والأصناف'),
          centerTitle: true,
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.dashboardBarIcon),
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('رجوع'),
                  SizedBox(width: 8),
                  AppSvgIcon(name: 'arrow-left', size: 20, color: AppColors.dashboardBarIcon),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                for (var index = 0; index < AccountType.all.length; index++) ...[
                  Builder(
                    builder: (context) {
                      final type = AccountType.all[index];
                      return Material(
                        color: const Color(0xFFF0F2F0),
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AccountEntryPage(type: type),
                            ),
                          ),
                          child: SizedBox(
                            height: 62,
                            width: double.infinity,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              child: Row(
                                children: [
                                  AppSvgIcon(
                                    name: _icons[type.table] ?? 'package',
                                    size: 25,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      _names[type.table] ?? type.label,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: AppStyles.fontSize,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const AppSvgIcon(
                                    name: 'chevron-left',
                                    size: 24,
                                    color: AppColors.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  if (index < AccountType.all.length - 1)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFDDE2DE),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
}

/// تدير إنشاء السجلات وتعديلها وعرض جدول بيانات النوع المحدد.
class AccountEntryPage extends StatefulWidget {
  const AccountEntryPage({super.key, required this.type, this.returnCreatedOnSave = false});
  final AccountType type;
  final bool returnCreatedOnSave;

  @override
  State<AccountEntryPage> createState() => _AccountEntryPageState();
}

class _AccountEntryPageState extends State<AccountEntryPage> {
  /// يوحد أبعاد وشكل أزرار إجراءات السجل مع تمييز كل إجراء بلونه وأيقونته.
  Widget _actionButton({
    required String label,
    required String icon,
    required Color color,
    required VoidCallback? onPressed,
  }) =>
      AppControlSpacing.wrap(SizedBox(
        height: AppButtonStyles.controlHeight,
        child: ElevatedButton.icon(
          onPressed: onPressed,
          icon: AppSvgIcon(name: icon, size: 20, color: Colors.white),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: AppStyles.fontSize, fontWeight: FontWeight.w700),
          ),
          style: AppButtonStyles.primary(color).copyWith(
            elevation: const WidgetStatePropertyAll(1),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
          ),
        ),
      ));


  final _repo = AccountsRepository();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _reference = TextEditingController();
  final _unit = TextEditingController();
  final _unit2 = TextEditingController();
  final _conversionFactor = TextEditingController(text: '1');
  final _agencyCommissionValue = TextEditingController(text: '0');
  final _sellerCommissionValue = TextEditingController(text: '0');
  String _agencyCommissionType = 'fixed';
  String _sellerCommissionType = 'fixed';

  int? _code;
  String? _id;
  String _expenseType = 'truck';
  bool _active = true;
  bool _busy = false;
  bool _loading = true;
  bool _settingValues = false;
  Map<String, Object?>? _original;
  Map<String, Object?>? _institutionCurrency;
  final List<_OpeningBalanceEditor> _openingBalances = [];
  String _openingBalancesBaseline = '[]';

  bool get _editing => _id != null;
  bool get _supportsOpeningBalances =>
      widget.type.table == 'customers' || widget.type.table == 'cash_boxes';
  List<TextEditingController> get _controllers =>
      [_name, _phone, _address, _reference, _unit, _unit2, _conversionFactor,
        _agencyCommissionValue, _sellerCommissionValue];

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_onFieldChanged);
    }
    _loadNextCode();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_onFieldChanged);
      controller.dispose();
    }
    _clearOpeningBalanceEditors();
    super.dispose();
  }

  /// يعيد بناء حالة زر التعديل عند تغيير نص أحد الحقول.
  void _onFieldChanged() {
    if (mounted && _editing && !_settingValues) setState(() {});
  }

  /// يجلب الكود التسلسلي التالي مرة واحدة عند فتح نموذج جديد.
  Future<void> _loadNextCode() async {
    final code = await _repo.nextCode(widget.type);
    final currency = _supportsOpeningBalances ? await _repo.institutionCurrency() : null;
    if (!mounted) return;
    setState(() {
      _code = code;
      _institutionCurrency = currency;
      _loading = false;
    });
    if (_supportsOpeningBalances && _openingBalances.isEmpty && currency != null) {
      _addOpeningBalance();
    }
  }

  /// يفرغ النموذج ويعيده إلى وضع إنشاء سجل جديد.
  Future<void> _newRecord() async {
    _settingValues = true;
    for (final controller in _controllers) {
      controller.clear();
    }
    _clearOpeningBalanceEditors();
    _openingBalancesBaseline = '[]';
    _settingValues = false;
    setState(() {
      _id = null;
      _original = null;
      _expenseType = 'truck';
      _agencyCommissionType = 'fixed';
      _sellerCommissionType = 'fixed';
      _conversionFactor.text = '1';
      _agencyCommissionValue.text = '0';
      _sellerCommissionValue.text = '0';
      _active = true;
      _loading = true;
    });
    await _loadNextCode();
  }

  /// يحول الأرصدة المدخلة إلى تمثيل ثابت لمقارنة التغييرات.
  String _openingBalanceSnapshot() {
    final rows = _openingBalances.map((row) => {
      'currency_name': row.currencyName,
      'currency_symbol': row.currencySymbol,
      'amount': AppNumberFormat.parse(row.amount.text) ?? 0,
      'balance_side': row.side,
    }).toList()
      ..sort((a, b) => (a['currency_name'] ?? '').toString()
          .compareTo((b['currency_name'] ?? '').toString()));
    return jsonEncode(rows);
  }

  /// يزيل مستمعي ومتحكمات الأرصدة عند إعادة تحميل السجل أو مغادرة الصفحة.
  void _clearOpeningBalanceEditors() {
    for (final row in _openingBalances) {
      row.amount.removeListener(_onFieldChanged);
      row.amount.dispose();
    }
    _openingBalances.clear();
  }

  bool get _canAddInstitutionBalance {
    final currency = _institutionCurrency;
    if (currency == null) return false;
    final name = (currency['currency_name'] ?? '').toString();
    final symbol = (currency['currency_symbol'] ?? '').toString();
    return !_openingBalances.any(
      (row) => row.currencyName == name && row.currencySymbol == symbol,
    );
  }

  /// يضيف رصيداً افتتاحياً بعملة المؤسسة دون تغيير أرصدة العملات التاريخية.
  void _addOpeningBalance() {
    final currency = _institutionCurrency;
    if (currency == null || !_canAddInstitutionBalance) return;
    final editor = _OpeningBalanceEditor(
      currencyName: (currency['currency_name'] ?? '').toString(),
      currencySymbol: (currency['currency_symbol'] ?? '').toString(),
    );
    editor.amount.addListener(_onFieldChanged);
    setState(() => _openingBalances.add(editor));
  }

  /// يقارن قيم النموذج والأرصدة بالقيم الأصلية ولا يفعّل التعديل دون تغيير فعلي.
  bool get _hasChanges {
    final old = _original;
    if (old == null) return false;
    bool changed(String key, TextEditingController controller) =>
        (old[key] ?? '').toString() != controller.text.trim();
    bool changedNumber(String key, TextEditingController controller, {double defaultValue = 0}) =>
        ((old[key] as num?)?.toDouble() ?? defaultValue) !=
        (AppNumberFormat.parse(controller.text) ?? defaultValue);
    return changed('name', _name) ||
        changed('phone', _phone) ||
        changed('address', _address) ||
        changed('reference', _reference) ||
        changed('unit', _unit) ||
        (widget.type.unit && (changed('unit2', _unit2) ||
          changedNumber('conversion_factor', _conversionFactor, defaultValue: 1) ||
          changedNumber('agency_commission_value', _agencyCommissionValue) ||
          changedNumber('seller_commission_value', _sellerCommissionValue) ||
          (old['agency_commission_type'] ?? 'fixed') != _agencyCommissionType ||
          (old['seller_commission_type'] ?? 'fixed') != _sellerCommissionType)) ||
        (old['expense_type'] ?? 'truck') != _expenseType ||
        (old['status'] == 'active') != _active ||
        (_supportsOpeningBalances &&
            _openingBalanceSnapshot() != _openingBalancesBaseline);
  }

  /// يحفظ السجل الجديد أو يعدّل السجل المحدد مع إبقاء معرفه وكوده.
  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    if (_editing && !_hasChanges) return;
    setState(() => _busy = true);
    try {
      final createdId = await _repo.save(
        type: widget.type,
        code: _code,
        id: _id,
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        reference: _reference.text,
        unit: _unit.text,
        unit2: widget.type.unit ? _unit2.text : null,
        conversionFactor: widget.type.unit ? AppNumberFormat.parse(_conversionFactor.text) : null,
        agencyCommissionType: widget.type.unit ? _agencyCommissionType : null,
        agencyCommissionValue: widget.type.unit ? AppNumberFormat.parse(_agencyCommissionValue.text) : null,
        sellerCommissionType: widget.type.unit ? _sellerCommissionType : null,
        sellerCommissionValue: widget.type.unit ? AppNumberFormat.parse(_sellerCommissionValue.text) : null,
        expenseType: widget.type.expenseType ? _expenseType : null,
        openingBalances: _supportsOpeningBalances
            ? _openingBalances.map((row) => {
                'currency_name': row.currencyName,
                'currency_symbol': row.currencySymbol,
                'amount': AppNumberFormat.parse(row.amount.text) ?? 0,
                'balance_side': row.side,
              }).toList()
            : const [],
        active: _active,
      );
      if (!mounted) return;
      AppToast.show(
        context,
        message: _editing ? 'تم تحديث البيانات بنجاح' : 'تم حفظ البيانات بنجاح',
        type: ToastType.success,
      );
      if (widget.returnCreatedOnSave && !_editing) {
        Navigator.of(context).pop(<String, Object?>{
          'id': createdId,
          'code': _code,
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'address': _address.text.trim(),
          'reference': _reference.text.trim(),
          'unit': _unit.text.trim(),
          'unit2': _unit2.text.trim(),
          'conversion_factor': AppNumberFormat.parse(_conversionFactor.text) ?? 1,
          'agency_commission_type': _agencyCommissionType,
          'agency_commission_value': AppNumberFormat.parse(_agencyCommissionValue.text) ?? 0,
          'seller_commission_type': _sellerCommissionType,
          'seller_commission_value': AppNumberFormat.parse(_sellerCommissionValue.text) ?? 0,
          'status': _active ? 'active' : 'inactive',
        });
        return;
      }
      await _newRecord();
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: error.toString().replaceFirst('Bad state: ', ''),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يفتح صفحة مستقلة لعرض السجلات ويحمّل السجل عند اختياره.
  Future<void> _showAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final selected = await Navigator.of(context).push<Map<String, Object?>>(
        MaterialPageRoute<Map<String, Object?>>(
          builder: (_) => AccountTablePage(type: widget.type),
        ),
      );
      if (!mounted || selected == null) return;
      await _loadRecord(selected);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يملأ النموذج من الصف المختار ويحتفظ بنسخة للمقارنة.
  Future<void> _loadRecord(Map<String, Object?> row) async {
    _settingValues = true;
    final balances = await _repo.openingBalances(
      widget.type,
      row['id'] as String,
    );
    _clearOpeningBalanceEditors();
    for (final balance in balances) {
      final editor = _OpeningBalanceEditor(
        currencyName: (balance['currency_name'] ?? '').toString(),
        currencySymbol: (balance['currency_symbol'] ?? '').toString(),
        side: balance['balance_side'] as String? ?? 'debit',
        amount: TextEditingController(
          text: AppNumberFormat.format(balance['amount']),
        ),
      );
      editor.amount.addListener(_onFieldChanged);
      _openingBalances.add(editor);
    }
    setState(() {
      _id = row['id'] as String;
      _code = row['code'] as int;
      _name.text = row['name'] as String? ?? '';
      _phone.text = row['phone'] as String? ?? '';
      _address.text = row['address'] as String? ?? '';
      _reference.text = row['reference'] as String? ?? '';
      _unit.text = row['unit'] as String? ?? '';
      _unit2.text = row['unit2'] as String? ?? '';
      _conversionFactor.text = AppNumberFormat.format(row['conversion_factor'] ?? 1);
      _agencyCommissionType = row['agency_commission_type'] as String? ?? 'fixed';
      _agencyCommissionValue.text = AppNumberFormat.format(row['agency_commission_value'] ?? 0);
      _sellerCommissionType = row['seller_commission_type'] as String? ?? 'fixed';
      _sellerCommissionValue.text = AppNumberFormat.format(row['seller_commission_value'] ?? 0);
      _expenseType = row['expense_type'] as String? ?? 'truck';
      _active = row['status'] == 'active';
      _original = Map<String, Object?>.from(row);
    });
    _openingBalancesBaseline = _openingBalanceSnapshot();
    _settingValues = false;
  }

  /// يطلب تأكيد الحذف بالنافذة الموحدة ثم يعرض نتيجة العملية.
  Future<void> _delete() async {
    final id = _id;
    if (id == null || _busy) return;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: 'حذف السجل',
      message: 'هل تريد حذف هذا السجل؟',
      confirmText: 'حذف',
      cancelText: 'إلغاء',
      type: MessageDialogType.danger,
    );
    if (!accepted || !mounted) return;

    setState(() => _busy = true);
    try {
      await _repo.delete(widget.type, id);
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'تم حذف السجل بنجاح',
        type: ToastType.success,
      );
      await _newRecord();
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'تعذر حذف السجل',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// ينشئ حقلاً موحداً مع دعم التحقق من صحة المدخلات.
  Widget _field(TextEditingController controller, String label,
      {TextInputType? keyboard, String? Function(String?)? validator,
      List<TextInputFormatter>? inputFormatters}) =>
      AppControlSpacing.wrap(TextFormField(
          controller: controller,
          keyboardType: keyboard,
          inputFormatters: inputFormatters,
          decoration: AppInputStyles.decoration(label: label),
          validator: validator,
        ));

  /// يعرض نوع العمولة وقيمتها مع التحقق من صحة النسبة أو المبلغ.
  Widget _commissionSection({
    required String title,
    required String type,
    required ValueChanged<String> onTypeChanged,
    required TextEditingController valueController,
  }) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFD4DED7)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
            )),
            AppControlSpacing.wrap(AppSelectionField(
              label: 'نوع العمولة',
              selectedValue: type,
              options: const [
                AppSelectionOption(value: 'fixed', label: 'قيمة ثابتة'),
                AppSelectionOption(value: 'percentage', label: 'نسبة مئوية'),
              ],
              onChanged: (value) => onTypeChanged(value ?? 'fixed'),
              decoration: AppInputStyles.decoration(label: 'نوع العمولة'),
            )),
            _field(
              valueController,
              type == 'percentage' ? 'النسبة المئوية' : 'قيمة العمولة',
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [ThousandsDecimalInputFormatter()],
              validator: (value) {
                final amount = AppNumberFormat.parse(value ?? '');
                if (amount == null || amount < 0) return 'أدخل قيمة عمولة صحيحة';
                if (type == 'percentage' && amount > 100) return 'النسبة لا تتجاوز 100%';
                return null;
              },
            ),
          ],
        ),
      );

  /// يعرض الأرصدة الافتتاحية مع اسم العملة الثابت واتجاه الرصيد.
  Widget _openingBalancesSection() => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFD4DED7)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'الأرصدة الافتتاحية',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: AppStyles.fontSize,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_canAddInstitutionBalance)
                  IconButton(
                    tooltip: 'إضافة رصيد افتتاحي',
                    onPressed: _busy ? null : _addOpeningBalance,
                    icon: const AppSvgIcon(name: 'circle-plus', size: 22, color: AppColors.primary),
                  ),
              ],
            ),
            if (_openingBalances.isEmpty)
              const Text(
                'لا توجد أرصدة افتتاحية',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            for (var index = 0; index < _openingBalances.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: InputDecorator(
                        decoration: AppInputStyles.decoration(label: 'العملة'),
                        child: Text(
                          '${_openingBalances[index].currencyName} (${_openingBalances[index].currencySymbol})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppInputStyles.inputText,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: AppControlSpacing.wrap(TextFormField(
                        controller: _openingBalances[index].amount,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [ThousandsDecimalInputFormatter()],
                        decoration: AppInputStyles.decoration(label: 'المبلغ'),
                        style: AppInputStyles.inputText,
                      )),
                    ),
                    Expanded(
                      flex: 2,
                      child: AppSelectionField(
                        label: 'النوع',
                        selectedValue: _openingBalances[index].side,
                        options: const [
                          AppSelectionOption(value: 'debit', label: 'مدين'),
                          AppSelectionOption(value: 'credit', label: 'دائن'),
                        ],
                        enabled: !_busy,
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _openingBalances[index].side = value);
                          }
                        },
                        decoration: AppInputStyles.decoration(label: 'النوع'),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      child: IconButton(
                        tooltip: 'حذف الرصيد',
                        padding: EdgeInsets.zero,
                        onPressed: _busy ? null : () {
                          final row = _openingBalances.removeAt(index);
                          row.amount.removeListener(_onFieldChanged);
                          row.amount.dispose();
                          setState(() {});
                        },
                        icon: const AppSvgIcon(name: 'close', size: 22, color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: Text(widget.type.label),
          leadingWidth: 84,
          leading: Center(
            child: Container(
              width: 68,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: .08),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: .45),
                  width: 1.2,
                ),
                borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
              ),
              child: Text(
                _code?.toString() ?? '—',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: AppStyles.fontSize,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.dashboardBarIcon),
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('رجوع'),
                  SizedBox(width: 8),
                  AppSvgIcon(name: 'arrow-left', size: 20, color: AppColors.dashboardBarIcon),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(_name, widget.type.nameLabel,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'هذا الحقل مطلوب'
                                : null),
                        if (widget.type.phone)
                          _field(_phone, 'الهاتف', keyboard: TextInputType.phone),
                        if (widget.type.address) _field(_address, 'العنوان'),
                        if (widget.type.reference) _field(_reference, 'المرجع'),
                        if (widget.type.unit) ...[
                          _field(_unit, 'الوحدة الأولى',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل الوحدة الأولى' : null),
                          _field(_unit2, 'الوحدة الثانية',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل الوحدة الثانية' : null),
                          _field(_conversionFactor,
                            'معامل التحويل (عدد الوحدات الأولى في الثانية)',
                            keyboard: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [ThousandsDecimalInputFormatter()],
                            validator: (v) {
                              final factor = AppNumberFormat.parse(v ?? '');
                              return factor == null || factor <= 0
                                  ? 'أدخل معامل تحويل أكبر من صفر' : null;
                            }),
                          _commissionSection(
                            title: 'عمولة الوكالة',
                            type: _agencyCommissionType,
                            onTypeChanged: (value) => setState(() => _agencyCommissionType = value),
                            valueController: _agencyCommissionValue,
                          ),
                          _commissionSection(
                            title: 'عمولة البائع',
                            type: _sellerCommissionType,
                            onTypeChanged: (value) => setState(() => _sellerCommissionType = value),
                            valueController: _sellerCommissionValue,
                          ),
                        ],
                        if (widget.type.expenseType)
                          AppControlSpacing.wrap(AppSelectionField(
                            label: 'نوع المصروف',
                            selectedValue: _expenseType,
                            options: const [
                              AppSelectionOption(value: 'truck', label: 'مصروف شاحنة'),
                              AppSelectionOption(value: 'general', label: 'مصروف عام'),
                            ],
                            onChanged: (value) =>
                                setState(() => _expenseType = value ?? 'truck'),
                            decoration: AppInputStyles.decoration(label: 'نوع المصروف'),
                          )),
                        if (_supportsOpeningBalances)
                          _openingBalancesSection(),
                        Container(
                          margin: const EdgeInsets.only(top: 4, bottom: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _active ? AppColors.success : AppColors.error,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Text('الحالة', style: TextStyle(fontWeight: FontWeight.w700)),
                              const Spacer(),
                              Text(
                                _active ? 'نشط' : 'متوقف',
                                style: TextStyle(
                                  color: _active ? AppColors.success : AppColors.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 0),
                              Switch(
                                value: _active,
                                activeThumbColor: AppColors.success,
                                onChanged: (v) => setState(() => _active = v),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: _actionButton(
                                label: _busy
                                    ? 'جارٍ المعالجة...'
                                    : (_editing ? 'تعديل' : 'حفظ'),
                                icon: _editing ? 'pencil' : 'save',
                                color: AppColors.primary,
                                onPressed: _busy || (_editing && !_hasChanges)
                                    ? null
                                    : _save,
                              ),
                            ),
                            const SizedBox(width: 0),
                            Expanded(
                              child: _actionButton(
                                label: 'عرض الكل',
                                icon: 'table',
                                color: const Color(0xFF287C83),
                                onPressed: _busy ? null : _showAll,
                              ),
                            ),
                          ],
                        ),
                        if (_editing) ...[
                          const SizedBox(height: 0),
                          Row(
                            children: [
                              Expanded(
                                child: _actionButton(
                                  label: 'حذف',
                                  icon: 'trash',
                                  color: AppColors.error,
                                  onPressed: _busy ? null : _delete,
                                ),
                              ),
                              const SizedBox(width: 0),
                              Expanded(
                                child: _actionButton(
                                  label: 'سجل جديد',
                                  icon: 'plus',
                                  color: const Color(0xFF9A6A20),
                                  onPressed: _busy ? null : _newRecord,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      );
}

/// يحتفظ بقيم صف رصيد افتتاحي واحد أثناء تحرير الحساب.
class _OpeningBalanceEditor {
  _OpeningBalanceEditor({
    required this.currencyName,
    required this.currencySymbol,
    this.side = 'debit',
    TextEditingController? amount,
  }) : amount = amount ?? TextEditingController();

  final String currencyName;
  final String currencySymbol;
  String side;
  final TextEditingController amount;
}
