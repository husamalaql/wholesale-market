import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../data/accounts_repository.dart';

/// تعرض أنواع الحسابات والأصناف المتاحة للتهيئة.
class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});

  static const _icons = <String, String>{
    'customers': 'people',
    'suppliers': 'truck',
    'currencies': 'coins',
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
    'currencies': 'العملات',
    'items': 'الأصناف',
    'cash_boxes': 'الصناديق',
    'employees': 'الموظفون',
    'revenues': 'الإيرادات',
    'expenses': 'المصروفات',
    'warehouses': 'المخازن',
  };

  static const _colors = <String, Color>{
    'customers': Color(0xFF176B59),
    'suppliers': Color(0xFF286A91),
    'currencies': Color(0xFF7456A6),
    'items': Color(0xFFB16A22),
    'cash_boxes': Color(0xFF3D6872),
    'employees': Color(0xFF526D9B),
    'revenues': Color(0xFF268052),
    'expenses': Color(0xFFB34E45),
    'warehouses': Color(0xFF64733B),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('الحسابات والأصناف'),
          centerTitle: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('رجوع'),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: AccountType.all.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final type = AccountType.all[index];
              return SizedBox(
                height: 64,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _colors[type.table] ?? AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 1,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AccountEntryPage(type: type),
                    ),
                  ),
                  child: Row(
                    children: [
                      AppSvgIcon(name: _icons[type.table] ?? 'package', size: 27, color: Colors.white),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _names[type.table] ?? type.label,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const AppSvgIcon(name: 'chevron-left', size: 25, color: Colors.white),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
}

/// تدير إنشاء السجلات وتعديلها وعرض جدول بيانات النوع المحدد.
class AccountEntryPage extends StatefulWidget {
  const AccountEntryPage({super.key, required this.type});
  final AccountType type;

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
      SizedBox(
        height: 50,
        child: ElevatedButton.icon(
          onPressed: onPressed,
          icon: AppSvgIcon(name: icon, size: 20, color: Colors.white),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            disabledBackgroundColor: color.withValues(alpha: .35),
            disabledForegroundColor: Colors.white70,
            elevation: 1,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );


  final _repo = AccountsRepository();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _reference = TextEditingController();
  final _unit = TextEditingController();
  final _symbol = TextEditingController();
  final _rate = TextEditingController(text: '1');

  int? _code;
  String? _id;
  String _expenseType = 'truck';
  bool _active = true;
  bool _busy = false;
  bool _loading = true;
  bool _settingValues = false;
  Map<String, Object?>? _original;

  bool get _editing => _id != null;
  List<TextEditingController> get _controllers =>
      [_name, _phone, _address, _reference, _unit, _symbol, _rate];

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

  /// يجلب الكود التسلسلي التالي مرة واحدة عند فتح نموذج جديد.
  Future<void> _loadNextCode() async {
    final code = await _repo.nextCode(widget.type);
    if (!mounted) return;
    setState(() {
      _code = code;
      _loading = false;
    });
  }

  /// يفرغ النموذج ويعيده إلى وضع إنشاء سجل جديد.
  Future<void> _newRecord() async {
    _settingValues = true;
    for (final controller in _controllers) {
      controller.clear();
    }
    _rate.text = '1';
    _settingValues = false;
    setState(() {
      _id = null;
      _original = null;
      _expenseType = 'truck';
      _active = true;
      _loading = true;
    });
    await _loadNextCode();
  }

  double _number(Object? value) =>
      double.tryParse((value ?? '1').toString()) ?? 1;

  /// يقارن قيم النموذج بالقيم الأصلية ولا يفعّل التعديل دون تغيير فعلي.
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
        changed('symbol', _symbol) ||
        _number(old['exchange_rate']) != _number(_rate.text) ||
        (old['expense_type'] ?? 'truck') != _expenseType ||
        (old['status'] == 'active') != _active;
  }

  /// يحفظ السجل الجديد أو يعدّل السجل المحدد مع إبقاء معرفه وكوده.
  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    if (_editing && !_hasChanges) return;
    setState(() => _busy = true);
    try {
      await _repo.save(
        type: widget.type,
        code: _code,
        id: _id,
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        reference: _reference.text,
        unit: _unit.text,
        expenseType: widget.type.expenseType ? _expenseType : null,
        symbol: _symbol.text,
        exchangeRate: widget.type.currency ? _number(_rate.text) : null,
        active: _active,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_editing ? 'تم تحديث البيانات' : 'تم الحفظ')),
      );
      await _newRecord();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<(String, String)> get _columns {
    final result = <(String, String)>[
      ('الكود', 'code'),
      ('الاسم', 'name'),
    ];
    if (widget.type.phone) result.add(('الهاتف', 'phone'));
    if (widget.type.address) result.add(('العنوان', 'address'));
    if (widget.type.reference) result.add(('المرجع', 'reference'));
    if (widget.type.unit) result.add(('الوحدة', 'unit'));
    if (widget.type.expenseType) result.add(('نوع المصروف', 'expense_type'));
    if (widget.type.currency) {
      result
        ..add(('الرمز', 'symbol'))
        ..add(('سعر الصرف', 'exchange_rate'));
    }
    result.add(('الحالة', 'status'));
    return result;
  }

  String _cell(String key, Map<String, Object?> row) {
    final value = row[key];
    if (key == 'status') return value == 'active' ? 'نشط' : 'متوقف';
    if (key == 'expense_type') {
      return value == 'truck' ? 'مصروف شاحنة' : 'مصروف عام';
    }
    return value?.toString() ?? '—';
  }

  /// يعرض السجلات في جدول، ويحمّل السجل المختار في نموذج الإدخال.
  Future<void> _showAll() async {
    setState(() => _busy = true);
    try {
      final records = await _repo.all(widget.type);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheetContext) => SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .82,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'جميع سجلات ${widget.type.label}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: records.isEmpty
                    ? const Center(child: Text('لا توجد سجلات'))
                    : Container(
                        margin: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE1E8E3)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x0D000000),
                              blurRadius: 12,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              showCheckboxColumn: false,
                              headingRowHeight: 54,
                              dataRowMinHeight: 58,
                              dataRowMaxHeight: 72,
                              horizontalMargin: 16,
                              columnSpacing: 24,
                              dividerThickness: 0.7,
                              headingRowColor: const WidgetStatePropertyAll(
                                AppColors.primary,
                              ),
                              headingTextStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                              dataTextStyle: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                              dataRowColor: WidgetStateProperty.resolveWith((states) {
                                if (states.contains(WidgetState.selected)) {
                                  return AppColors.primary.withValues(alpha: .07);
                                }
                                return Colors.white;
                              }),
                              border: const TableBorder(
                                horizontalInside: BorderSide(
                                  color: Color(0xFFE9EEEA),
                                  width: 0.7,
                                ),
                              ),
                              columns: _columns
                                  .map((column) => DataColumn(
                                        label: Text(column.$1),
                                      ))
                                  .toList(),
                              rows: records.map((record) => DataRow(
                                cells: _columns.map((column) {
                                  if (column.$2 == 'status') {
                                    final active = record['status'] == 'active';
                                    return DataCell(
                                      Center(
                                        child: Checkbox(
                                          value: active,
                                          onChanged: null,
                                          checkColor: Colors.white,
                                          side: BorderSide(
                                            color: active ? AppColors.success : AppColors.error,
                                            width: 1.8,
                                          ),
                                          fillColor: WidgetStatePropertyAll(
                                            active ? AppColors.success : Colors.transparent,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                  return DataCell(
                                    Text(
                                      _cell(column.$2, record),
                                      textDirection: TextDirection.rtl,
                                      textAlign: TextAlign.start,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onSelectChanged: (selected) {
                                  if (selected != true) return;
                                  Navigator.pop(sheetContext);
                                  _loadRecord(record);
                                },
                              )).toList(),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يملأ النموذج من الصف المختار ويحتفظ بنسخة للمقارنة.
  void _loadRecord(Map<String, Object?> row) {
    _settingValues = true;
    setState(() {
      _id = row['id'] as String;
      _code = row['code'] as int;
      _name.text = row['name'] as String? ?? '';
      _phone.text = row['phone'] as String? ?? '';
      _address.text = row['address'] as String? ?? '';
      _reference.text = row['reference'] as String? ?? '';
      _unit.text = row['unit'] as String? ?? '';
      _expenseType = row['expense_type'] as String? ?? 'truck';
      _symbol.text = row['symbol'] as String? ?? '';
      _rate.text = (row['exchange_rate'] ?? 1).toString();
      _active = row['status'] == 'active';
      _original = Map<String, Object?>.from(row);
    });
    _settingValues = false;
  }

  /// يحذف السجل بعد تأكيد المستخدم.
  Future<void> _delete() async {
    final id = _id;
    if (id == null || _busy) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف السجل'),
        content: const Text('هل تريد حذف هذا السجل؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
        ],
      ),
    );
    if (accepted != true) return;
    await _repo.delete(widget.type, id);
    if (mounted) await _newRecord();
  }

  /// ينشئ حقلاً موحداً مع دعم التحقق من صحة المدخلات.
  Widget _field(TextEditingController controller, String label,
      {TextInputType? keyboard, String? Function(String?)? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboard,
          decoration: AppInputStyles.decoration(label: label),
          validator: validator,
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
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _code?.toString() ?? '—',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('رجوع'),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded),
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
                        if (widget.type.unit)
                          _field(_unit, 'وحدة الصنف',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل وحدة الصنف'
                                  : null),
                        if (widget.type.expenseType)
                          DropdownButtonFormField<String>(
                            initialValue: _expenseType,
                            decoration: AppInputStyles.decoration(label: 'نوع المصروف'),
                            items: const [
                              DropdownMenuItem(value: 'truck', child: Text('مصروف شاحنة')),
                              DropdownMenuItem(value: 'general', child: Text('مصروف عام')),
                            ],
                            onChanged: (v) => setState(() => _expenseType = v ?? 'truck'),
                          ),
                        if (widget.type.currency) ...[
                          _field(_symbol, 'رمز العملة',
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'أدخل رمز العملة'
                                  : null),
                          _field(_rate, 'سعر الصرف',
                              keyboard: const TextInputType.numberWithOptions(decimal: true),
                              validator: (v) {
                                final rate = double.tryParse(v ?? '');
                                return rate == null || rate <= 0
                                    ? 'أدخل سعر صرف صحيحاً'
                                    : null;
                              }),
                        ],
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
                              const SizedBox(width: 10),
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
                            const SizedBox(width: 10),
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
                          const SizedBox(height: 10),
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
                              const SizedBox(width: 10),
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
