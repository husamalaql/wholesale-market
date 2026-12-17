import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/app_text_form_field.dart';
import '../data/accounts_repository.dart';
import 'account_table_page.dart';

/// يقبل أرقام العمولة مع منزلتين عشريتين كحد أقصى.
class _CommissionInputFormatter extends TextInputFormatter {
  static final _pattern = RegExp(r'^\d*\.?\d{0,2}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      _pattern.hasMatch(newValue.text) ? newValue : oldValue;
}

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
          actions: const [AppBackButton()],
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
  final _commissionValue = TextEditingController();
  final _commissionPercentage = TextEditingController();
  final _commissionValueFocus = FocusNode();
  final _commissionPercentageFocus = FocusNode();

  int? _code;
  String? _id;
  String _expenseType = 'truck';
  String _appliedCommission = 'value';
  bool _active = true;
  bool _busy = false;
  bool _loading = true;
  bool _settingValues = false;
  Map<String, Object?>? _original;
  List<Map<String, Object?>> _records = [];

  bool get _editing => _id != null;
  bool get _hasChanges {
    final old = _original;
    if (old == null) return false;
    bool changed(String key, TextEditingController controller) =>
        (old[key] ?? '').toString() != controller.text.trim();
    return changed('name', _name) ||
        changed('phone', _phone) ||
        changed('address', _address) ||
        changed('reference', _reference) ||
        changed('unit', _unit) ||
        changed('commission_value', _commissionValue) ||
        changed('commission_percentage', _commissionPercentage) ||
        (old['applied_commission'] ?? 'value') != _appliedCommission ||
        (old['expense_type'] ?? 'truck') != _expenseType ||
        (old['status'] == 'active') != _active;
  }

  int get _currentRecordIndex =>
      _records.indexWhere((row) => row['id'] == _id);

  bool get _canMovePrevious {
    final index = _currentRecordIndex;
    return _editing && index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => _editing && _currentRecordIndex > 0;
  List<TextEditingController> get _controllers =>
      [_name, _phone, _address, _reference, _unit, _commissionValue, _commissionPercentage];

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_onFieldChanged);
    }
    _commissionValueFocus.addListener(_clearZeroCommissionValue);
    _commissionPercentageFocus.addListener(_clearZeroCommissionPercentage);
    _loadNextCode();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_onFieldChanged);
      controller.dispose();
    }
    _commissionValueFocus
      ..removeListener(_clearZeroCommissionValue)
      ..dispose();
    _commissionPercentageFocus
      ..removeListener(_clearZeroCommissionPercentage)
      ..dispose();
    super.dispose();
  }

  /// يعيد بناء حالة زر التعديل عند تغيير نص أحد الحقول.
  void _onFieldChanged() {
    if (mounted && _editing && !_settingValues) setState(() {});
  }

  /// يزيل الصفر الافتراضي عند تركيز حقل العمولة لبدء إدخال قيمة جديدة.
  void _clearZeroCommissionValue() {
    if (_commissionValueFocus.hasFocus &&
        _commissionValue.text.trim() == '0') {
      _commissionValue.clear();
    }
  }

  /// يزيل الصفر الافتراضي عند تركيز حقل نسبة العمولة.
  void _clearZeroCommissionPercentage() {
    if (_commissionPercentageFocus.hasFocus &&
        _commissionPercentage.text.trim() == '0') {
      _commissionPercentage.clear();
    }
  }

  /// يعرض الأرقام دون منازل عشرية زائدة مع الاحتفاظ بالكسور الفعلية.
  String _formatCommissionNumber(Object? value) {
    final number = double.tryParse((value ?? 0).toString()) ?? 0;
    if (number == 0) return '0';
    return number
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  /// يجلب رقم السجل التالي وقائمة السجلات لاستخدام أزرار التنقل.
  Future<void> _loadNextCode() async {
    final results = await Future.wait([
      _repo.nextCode(widget.type),
      _repo.all(widget.type),
    ]);
    if (!mounted) return;
    setState(() {
      _code = results[0] as int;
      _records = (results[1] as List<Map<String, Object?>>).reversed.toList();
      _loading = false;
    });
  }

  /// يفرغ النموذج ويعيده إلى وضع إنشاء سجل جديد.
  Future<void> _newRecord() async {
    _settingValues = true;
    for (final controller in _controllers) {
      controller.clear();
    }
    _settingValues = false;
    setState(() {
      _id = null;
      _original = null;
      _expenseType = 'truck';
      _appliedCommission = 'value';
      _active = true;
      _loading = true;
    });
    await _loadNextCode();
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
        commissionValue: double.tryParse(_commissionValue.text.trim()) ?? 0,
        commissionPercentage: double.tryParse(_commissionPercentage.text.trim()) ?? 0,
        appliedCommission: _appliedCommission,
        expenseType: widget.type.expenseType ? _expenseType : null,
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
          'commission_value': double.tryParse(_commissionValue.text.trim()) ?? 0,
          'commission_percentage': double.tryParse(_commissionPercentage.text.trim()) ?? 0,
          'applied_commission': _appliedCommission,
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

  /// يملأ النموذج من السجل المختار ويحدّث ترتيب السجلات المتاحة للتنقل.
  Future<void> _loadRecord(Map<String, Object?> row) async {
    _settingValues = true;
    final records = await _repo.all(widget.type);
    if (!mounted) return;
    setState(() {
      _records = records.reversed.toList();
      _id = row['id'] as String;
      _code = row['code'] as int;
      _name.text = row['name'] as String? ?? '';
      _phone.text = row['phone'] as String? ?? '';
      _address.text = row['address'] as String? ?? '';
      _reference.text = row['reference'] as String? ?? '';
      _unit.text = row['unit'] as String? ?? '';
      _commissionValue.text = _formatCommissionNumber(row['commission_value']);
      _commissionPercentage.text = _formatCommissionNumber(row['commission_percentage']);
      _appliedCommission = row['applied_commission'] as String? ?? 'value';
      _expenseType = row['expense_type'] as String? ?? 'truck';
      _active = row['status'] == 'active';
      _original = Map<String, Object?>.from(row);
    });
    _settingValues = false;
  }

  /// ينتقل بين السجلات مع طلب تأكيد تجاهل التعديلات غير المحفوظة.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    if (_hasChanges) {
      final discard = await AppMessageDialog.show(
        context: context,
        title: 'تجاهل التغييرات',
        message: 'توجد تعديلات غير محفوظة. هل تريد تجاهلها؟',
        confirmText: 'تجاهل',
        cancelText: 'إلغاء',
      );
      if (!discard || !mounted) return;
    }
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]);
  }

  /// يعرض رقم السجل داخل مربع موحد بعرض مناسب للأرقام.
  Widget _recordCodeField() => AppControlSpacing.wrap(
        IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 90),
            child: InputDecorator(
              decoration: AppInputStyles.decoration(label: '').copyWith(
                labelText: null,
                floatingLabelBehavior: FloatingLabelBehavior.never,
                constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
              ),
              child: Center(
                child: Text(
                  _code?.toString() ?? '—',
                  style: AppInputStyles.inputText.copyWith(fontSize: 18),
                ),
              ),
            ),
          ),
        ),
      );

  /// يعرض زري الانتقال السابق والتالي بنفس نمط صفحة تسجيل المبيعات.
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
      List<TextInputFormatter>? inputFormatters, FocusNode? focusNode,
      InputDecoration? decoration}) =>
      AppTextFormField(
        controller: controller,
        label: label,
        keyboardType: keyboard,
        inputFormatters: inputFormatters,
        focusNode: focusNode,
        decoration: decoration ?? AppInputStyles.decoration(label: label),
        validator: validator,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: Text(widget.type.label),

          actions: const [AppBackButton()],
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
                        Align(
                          alignment: Alignment.centerRight,
                          child: Directionality(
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
                        ),
                        _field(_name, widget.type.nameLabel,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'هذا الحقل مطلوب'
                                : null),
                        if (widget.type.phone)
                          _field(_phone, 'الهاتف', keyboard: TextInputType.phone),
                        if (widget.type.address) _field(_address, 'العنوان'),
                        if (widget.type.reference) _field(_reference, 'المرجع'),
                        if (widget.type.unit)
                          _field(_unit, 'وحدة الصنف',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل وحدة الصنف'
                                  : null),
                        if (widget.type.commission)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _field(
                                  _commissionValue,
                                  'العمولة قيمة',
                                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                                  focusNode: _commissionValueFocus,
                                  inputFormatters: [_CommissionInputFormatter()],
                                ),
                              ),
                              Expanded(
                                child: _field(
                                  _commissionPercentage,
                                  'العمولة نسبة',
                                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                                  focusNode: _commissionPercentageFocus,
                                  inputFormatters: [_CommissionInputFormatter()],
                                  decoration: AppInputStyles.decoration(label: 'العمولة نسبة').copyWith(
                                    suffixText: '%',
                                  ),
                                ),
                              ),
                              Expanded(
                                child: AppControlSpacing.wrap(AppSelectionField(
                                  label: 'العمولة المطبقة',
                                  selectedValue: _appliedCommission,
                                  options: const [
                                    AppSelectionOption(value: 'value', label: 'قيمة'),
                                    AppSelectionOption(value: 'percentage', label: 'نسبة'),
                                  ],
                                  onChanged: (value) => setState(() => _appliedCommission = value ?? 'value'),
                                  decoration: AppInputStyles.decoration(label: 'العمولة المطبقة'),
                                )),
                              ),
                            ],
                          ),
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
);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      _pattern.hasMatch(newValue.text) ? newValue : oldValue;
}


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
          actions: const [AppBackButton()],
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
  final _commissionValue = TextEditingController();
  final _commissionPercentage = TextEditingController();

  int? _code;
  String? _id;
  String _expenseType = 'truck';
  String _appliedCommission = 'value';
  bool _active = true;
  bool _busy = false;
  bool _loading = true;
  bool _settingValues = false;
  Map<String, Object?>? _original;
  List<Map<String, Object?>> _records = [];

  bool get _editing => _id != null;
  bool get _hasChanges {
    final old = _original;
    if (old == null) return false;
    bool changed(String key, TextEditingController controller) =>
        (old[key] ?? '').toString() != controller.text.trim();
    return changed('name', _name) ||
        changed('phone', _phone) ||
        changed('address', _address) ||
        changed('reference', _reference) ||
        changed('unit', _unit) ||
        changed('commission_value', _commissionValue) ||
        changed('commission_percentage', _commissionPercentage) ||
        (old['applied_commission'] ?? 'value') != _appliedCommission ||
        (old['expense_type'] ?? 'truck') != _expenseType ||
        (old['status'] == 'active') != _active;
  }

  int get _currentRecordIndex =>
      _records.indexWhere((row) => row['id'] == _id);

  bool get _canMovePrevious {
    final index = _currentRecordIndex;
    return _editing && index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => _editing && _currentRecordIndex > 0;
  List<TextEditingController> get _controllers =>
      [_name, _phone, _address, _reference, _unit, _commissionValue, _commissionPercentage];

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
    super.dispose();
  }

  /// يعيد بناء حالة زر التعديل عند تغيير نص أحد الحقول.
  void _onFieldChanged() {
    if (mounted && _editing && !_settingValues) setState(() {});
  }

  /// يجلب رقم السجل التالي وقائمة السجلات لاستخدام أزرار التنقل.
  Future<void> _loadNextCode() async {
    final results = await Future.wait([
      _repo.nextCode(widget.type),
      _repo.all(widget.type),
    ]);
    if (!mounted) return;
    setState(() {
      _code = results[0] as int;
      _records = (results[1] as List<Map<String, Object?>>).reversed.toList();
      _loading = false;
    });
  }

  /// يفرغ النموذج ويعيده إلى وضع إنشاء سجل جديد.
  Future<void> _newRecord() async {
    _settingValues = true;
    for (final controller in _controllers) {
      controller.clear();
    }
    _settingValues = false;
    setState(() {
      _id = null;
      _original = null;
      _expenseType = 'truck';
      _appliedCommission = 'value';
      _active = true;
      _loading = true;
    });
    await _loadNextCode();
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
        commissionValue: double.tryParse(_commissionValue.text.trim()) ?? 0,
        commissionPercentage: double.tryParse(_commissionPercentage.text.trim()) ?? 0,
        appliedCommission: _appliedCommission,
        expenseType: widget.type.expenseType ? _expenseType : null,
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
          'commission_value': double.tryParse(_commissionValue.text.trim()) ?? 0,
          'commission_percentage': double.tryParse(_commissionPercentage.text.trim()) ?? 0,
          'applied_commission': _appliedCommission,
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

  /// يملأ النموذج من السجل المختار ويحدّث ترتيب السجلات المتاحة للتنقل.
  Future<void> _loadRecord(Map<String, Object?> row) async {
    _settingValues = true;
    final records = await _repo.all(widget.type);
    if (!mounted) return;
    setState(() {
      _records = records.reversed.toList();
      _id = row['id'] as String;
      _code = row['code'] as int;
      _name.text = row['name'] as String? ?? '';
      _phone.text = row['phone'] as String? ?? '';
      _address.text = row['address'] as String? ?? '';
      _reference.text = row['reference'] as String? ?? '';
      _unit.text = row['unit'] as String? ?? '';
      _commissionValue.text = (row['commission_value'] ?? 0).toString();
      _commissionPercentage.text = (row['commission_percentage'] ?? 0).toString();
      _appliedCommission = row['applied_commission'] as String? ?? 'value';
      _expenseType = row['expense_type'] as String? ?? 'truck';
      _active = row['status'] == 'active';
      _original = Map<String, Object?>.from(row);
    });
    _settingValues = false;
  }

  /// ينتقل بين السجلات مع طلب تأكيد تجاهل التعديلات غير المحفوظة.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    if (_hasChanges) {
      final discard = await AppMessageDialog.show(
        context: context,
        title: 'تجاهل التغييرات',
        message: 'توجد تعديلات غير محفوظة. هل تريد تجاهلها؟',
        confirmText: 'تجاهل',
        cancelText: 'إلغاء',
      );
      if (!discard || !mounted) return;
    }
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]);
  }

  /// يعرض رقم السجل داخل مربع موحد بعرض مناسب للأرقام.
  Widget _recordCodeField() => AppControlSpacing.wrap(
        IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 90),
            child: InputDecorator(
              decoration: AppInputStyles.decoration(label: '').copyWith(
                labelText: null,
                floatingLabelBehavior: FloatingLabelBehavior.never,
                constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
              ),
              child: Center(
                child: Text(
                  _code?.toString() ?? '—',
                  style: AppInputStyles.inputText.copyWith(fontSize: 18),
                ),
              ),
            ),
          ),
        ),
      );

  /// يعرض زري الانتقال السابق والتالي بنفس نمط صفحة تسجيل المبيعات.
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
      AppTextFormField(
        controller: controller,
        label: label,
        keyboardType: keyboard,
        inputFormatters: inputFormatters,
        decoration: AppInputStyles.decoration(label: label),
        validator: validator,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: Text(widget.type.label),

          actions: const [AppBackButton()],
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
                        Align(
                          alignment: Alignment.centerRight,
                          child: Directionality(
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
                        ),
                        _field(_name, widget.type.nameLabel,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'هذا الحقل مطلوب'
                                : null),
                        if (widget.type.phone)
                          _field(_phone, 'الهاتف', keyboard: TextInputType.phone),
                        if (widget.type.address) _field(_address, 'العنوان'),
                        if (widget.type.reference) _field(_reference, 'المرجع'),
                        if (widget.type.unit)
                          _field(_unit, 'وحدة الصنف',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل وحدة الصنف'
                                  : null),
                        if (widget.type.commission)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _field(_commissionValue, 'العمولة قيمة', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                              Expanded(child: _field(_commissionPercentage, 'العمولة نسبة', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                              Expanded(
                                child: AppControlSpacing.wrap(AppSelectionField(
                                  label: 'العمولة المطبقة',
                                  selectedValue: _appliedCommission,
                                  options: const [
                                    AppSelectionOption(value: 'value', label: 'قيمة'),
                                    AppSelectionOption(value: 'percentage', label: 'نسبة'),
                                  ],
                                  onChanged: (value) => setState(() => _appliedCommission = value ?? 'value'),
                                  decoration: AppInputStyles.decoration(label: 'العمولة المطبقة'),
                                )),
                              ),
                            ],
                          ),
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
), '');
  }

  /// يجلب رقم السجل التالي وقائمة السجلات لاستخدام أزرار التنقل.
  Future<void> _loadNextCode() async {
    final results = await Future.wait([
      _repo.nextCode(widget.type),
      _repo.all(widget.type),
    ]);
    if (!mounted) return;
    setState(() {
      _code = results[0] as int;
      _records = (results[1] as List<Map<String, Object?>>).reversed.toList();
      _loading = false;
    });
  }

  /// يفرغ النموذج ويعيده إلى وضع إنشاء سجل جديد.
  Future<void> _newRecord() async {
    _settingValues = true;
    for (final controller in _controllers) {
      controller.clear();
    }
    _settingValues = false;
    setState(() {
      _id = null;
      _original = null;
      _expenseType = 'truck';
      _appliedCommission = 'value';
      _active = true;
      _loading = true;
    });
    await _loadNextCode();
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
        commissionValue: double.tryParse(_commissionValue.text.trim()) ?? 0,
        commissionPercentage: double.tryParse(_commissionPercentage.text.trim()) ?? 0,
        appliedCommission: _appliedCommission,
        expenseType: widget.type.expenseType ? _expenseType : null,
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
          'commission_value': double.tryParse(_commissionValue.text.trim()) ?? 0,
          'commission_percentage': double.tryParse(_commissionPercentage.text.trim()) ?? 0,
          'applied_commission': _appliedCommission,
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

  /// يملأ النموذج من السجل المختار ويحدّث ترتيب السجلات المتاحة للتنقل.
  Future<void> _loadRecord(Map<String, Object?> row) async {
    _settingValues = true;
    final records = await _repo.all(widget.type);
    if (!mounted) return;
    setState(() {
      _records = records.reversed.toList();
      _id = row['id'] as String;
      _code = row['code'] as int;
      _name.text = row['name'] as String? ?? '';
      _phone.text = row['phone'] as String? ?? '';
      _address.text = row['address'] as String? ?? '';
      _reference.text = row['reference'] as String? ?? '';
      _unit.text = row['unit'] as String? ?? '';
      _commissionValue.text = (row['commission_value'] ?? 0).toString();
      _commissionPercentage.text = (row['commission_percentage'] ?? 0).toString();
      _appliedCommission = row['applied_commission'] as String? ?? 'value';
      _expenseType = row['expense_type'] as String? ?? 'truck';
      _active = row['status'] == 'active';
      _original = Map<String, Object?>.from(row);
    });
    _settingValues = false;
  }

  /// ينتقل بين السجلات مع طلب تأكيد تجاهل التعديلات غير المحفوظة.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    if (_hasChanges) {
      final discard = await AppMessageDialog.show(
        context: context,
        title: 'تجاهل التغييرات',
        message: 'توجد تعديلات غير محفوظة. هل تريد تجاهلها؟',
        confirmText: 'تجاهل',
        cancelText: 'إلغاء',
      );
      if (!discard || !mounted) return;
    }
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]);
  }

  /// يعرض رقم السجل داخل مربع موحد بعرض مناسب للأرقام.
  Widget _recordCodeField() => AppControlSpacing.wrap(
        IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 90),
            child: InputDecorator(
              decoration: AppInputStyles.decoration(label: '').copyWith(
                labelText: null,
                floatingLabelBehavior: FloatingLabelBehavior.never,
                constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
              ),
              child: Center(
                child: Text(
                  _code?.toString() ?? '—',
                  style: AppInputStyles.inputText.copyWith(fontSize: 18),
                ),
              ),
            ),
          ),
        ),
      );

  /// يعرض زري الانتقال السابق والتالي بنفس نمط صفحة تسجيل المبيعات.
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
      AppTextFormField(
        controller: controller,
        label: label,
        keyboardType: keyboard,
        inputFormatters: inputFormatters,
        decoration: AppInputStyles.decoration(label: label),
        validator: validator,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: Text(widget.type.label),

          actions: const [AppBackButton()],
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
                        Align(
                          alignment: Alignment.centerRight,
                          child: Directionality(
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
                        ),
                        _field(_name, widget.type.nameLabel,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'هذا الحقل مطلوب'
                                : null),
                        if (widget.type.phone)
                          _field(_phone, 'الهاتف', keyboard: TextInputType.phone),
                        if (widget.type.address) _field(_address, 'العنوان'),
                        if (widget.type.reference) _field(_reference, 'المرجع'),
                        if (widget.type.unit)
                          _field(_unit, 'وحدة الصنف',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل وحدة الصنف'
                                  : null),
                        if (widget.type.commission)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _field(_commissionValue, 'العمولة قيمة', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                              Expanded(child: _field(_commissionPercentage, 'العمولة نسبة', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                              Expanded(
                                child: AppControlSpacing.wrap(AppSelectionField(
                                  label: 'العمولة المطبقة',
                                  selectedValue: _appliedCommission,
                                  options: const [
                                    AppSelectionOption(value: 'value', label: 'قيمة'),
                                    AppSelectionOption(value: 'percentage', label: 'نسبة'),
                                  ],
                                  onChanged: (value) => setState(() => _appliedCommission = value ?? 'value'),
                                  decoration: AppInputStyles.decoration(label: 'العمولة المطبقة'),
                                )),
                              ),
                            ],
                          ),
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
);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      _pattern.hasMatch(newValue.text) ? newValue : oldValue;
}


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
          actions: const [AppBackButton()],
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
  final _commissionValue = TextEditingController();
  final _commissionPercentage = TextEditingController();

  int? _code;
  String? _id;
  String _expenseType = 'truck';
  String _appliedCommission = 'value';
  bool _active = true;
  bool _busy = false;
  bool _loading = true;
  bool _settingValues = false;
  Map<String, Object?>? _original;
  List<Map<String, Object?>> _records = [];

  bool get _editing => _id != null;
  bool get _hasChanges {
    final old = _original;
    if (old == null) return false;
    bool changed(String key, TextEditingController controller) =>
        (old[key] ?? '').toString() != controller.text.trim();
    return changed('name', _name) ||
        changed('phone', _phone) ||
        changed('address', _address) ||
        changed('reference', _reference) ||
        changed('unit', _unit) ||
        changed('commission_value', _commissionValue) ||
        changed('commission_percentage', _commissionPercentage) ||
        (old['applied_commission'] ?? 'value') != _appliedCommission ||
        (old['expense_type'] ?? 'truck') != _expenseType ||
        (old['status'] == 'active') != _active;
  }

  int get _currentRecordIndex =>
      _records.indexWhere((row) => row['id'] == _id);

  bool get _canMovePrevious {
    final index = _currentRecordIndex;
    return _editing && index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => _editing && _currentRecordIndex > 0;
  List<TextEditingController> get _controllers =>
      [_name, _phone, _address, _reference, _unit, _commissionValue, _commissionPercentage];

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
    super.dispose();
  }

  /// يعيد بناء حالة زر التعديل عند تغيير نص أحد الحقول.
  void _onFieldChanged() {
    if (mounted && _editing && !_settingValues) setState(() {});
  }

  /// يجلب رقم السجل التالي وقائمة السجلات لاستخدام أزرار التنقل.
  Future<void> _loadNextCode() async {
    final results = await Future.wait([
      _repo.nextCode(widget.type),
      _repo.all(widget.type),
    ]);
    if (!mounted) return;
    setState(() {
      _code = results[0] as int;
      _records = (results[1] as List<Map<String, Object?>>).reversed.toList();
      _loading = false;
    });
  }

  /// يفرغ النموذج ويعيده إلى وضع إنشاء سجل جديد.
  Future<void> _newRecord() async {
    _settingValues = true;
    for (final controller in _controllers) {
      controller.clear();
    }
    _settingValues = false;
    setState(() {
      _id = null;
      _original = null;
      _expenseType = 'truck';
      _appliedCommission = 'value';
      _active = true;
      _loading = true;
    });
    await _loadNextCode();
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
        commissionValue: double.tryParse(_commissionValue.text.trim()) ?? 0,
        commissionPercentage: double.tryParse(_commissionPercentage.text.trim()) ?? 0,
        appliedCommission: _appliedCommission,
        expenseType: widget.type.expenseType ? _expenseType : null,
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
          'commission_value': double.tryParse(_commissionValue.text.trim()) ?? 0,
          'commission_percentage': double.tryParse(_commissionPercentage.text.trim()) ?? 0,
          'applied_commission': _appliedCommission,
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

  /// يملأ النموذج من السجل المختار ويحدّث ترتيب السجلات المتاحة للتنقل.
  Future<void> _loadRecord(Map<String, Object?> row) async {
    _settingValues = true;
    final records = await _repo.all(widget.type);
    if (!mounted) return;
    setState(() {
      _records = records.reversed.toList();
      _id = row['id'] as String;
      _code = row['code'] as int;
      _name.text = row['name'] as String? ?? '';
      _phone.text = row['phone'] as String? ?? '';
      _address.text = row['address'] as String? ?? '';
      _reference.text = row['reference'] as String? ?? '';
      _unit.text = row['unit'] as String? ?? '';
      _commissionValue.text = (row['commission_value'] ?? 0).toString();
      _commissionPercentage.text = (row['commission_percentage'] ?? 0).toString();
      _appliedCommission = row['applied_commission'] as String? ?? 'value';
      _expenseType = row['expense_type'] as String? ?? 'truck';
      _active = row['status'] == 'active';
      _original = Map<String, Object?>.from(row);
    });
    _settingValues = false;
  }

  /// ينتقل بين السجلات مع طلب تأكيد تجاهل التعديلات غير المحفوظة.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    if (_hasChanges) {
      final discard = await AppMessageDialog.show(
        context: context,
        title: 'تجاهل التغييرات',
        message: 'توجد تعديلات غير محفوظة. هل تريد تجاهلها؟',
        confirmText: 'تجاهل',
        cancelText: 'إلغاء',
      );
      if (!discard || !mounted) return;
    }
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]);
  }

  /// يعرض رقم السجل داخل مربع موحد بعرض مناسب للأرقام.
  Widget _recordCodeField() => AppControlSpacing.wrap(
        IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 90),
            child: InputDecorator(
              decoration: AppInputStyles.decoration(label: '').copyWith(
                labelText: null,
                floatingLabelBehavior: FloatingLabelBehavior.never,
                constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
              ),
              child: Center(
                child: Text(
                  _code?.toString() ?? '—',
                  style: AppInputStyles.inputText.copyWith(fontSize: 18),
                ),
              ),
            ),
          ),
        ),
      );

  /// يعرض زري الانتقال السابق والتالي بنفس نمط صفحة تسجيل المبيعات.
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
      AppTextFormField(
        controller: controller,
        label: label,
        keyboardType: keyboard,
        inputFormatters: inputFormatters,
        decoration: AppInputStyles.decoration(label: label),
        validator: validator,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: Text(widget.type.label),

          actions: const [AppBackButton()],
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
                        Align(
                          alignment: Alignment.centerRight,
                          child: Directionality(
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
                        ),
                        _field(_name, widget.type.nameLabel,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'هذا الحقل مطلوب'
                                : null),
                        if (widget.type.phone)
                          _field(_phone, 'الهاتف', keyboard: TextInputType.phone),
                        if (widget.type.address) _field(_address, 'العنوان'),
                        if (widget.type.reference) _field(_reference, 'المرجع'),
                        if (widget.type.unit)
                          _field(_unit, 'وحدة الصنف',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل وحدة الصنف'
                                  : null),
                        if (widget.type.commission)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _field(_commissionValue, 'العمولة قيمة', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                              Expanded(child: _field(_commissionPercentage, 'العمولة نسبة', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                              Expanded(
                                child: AppControlSpacing.wrap(AppSelectionField(
                                  label: 'العمولة المطبقة',
                                  selectedValue: _appliedCommission,
                                  options: const [
                                    AppSelectionOption(value: 'value', label: 'قيمة'),
                                    AppSelectionOption(value: 'percentage', label: 'نسبة'),
                                  ],
                                  onChanged: (value) => setState(() => _appliedCommission = value ?? 'value'),
                                  decoration: AppInputStyles.decoration(label: 'العمولة المطبقة'),
                                )),
                              ),
                            ],
                          ),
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
