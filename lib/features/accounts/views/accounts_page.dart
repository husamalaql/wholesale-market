import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../data/accounts_repository.dart';

/// شاشة موحدة لإضافة وعرض وتعديل وحذف البيانات الأساسية.
class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  final _repository = AccountsRepository();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _reference = TextEditingController();
  final _unit = TextEditingController();
  final _symbol = TextEditingController();
  final _rate = TextEditingController(text: '1');
  AccountType _type = AccountType.all.first;
  int? _code;
  String? _id;
  String _expenseType = 'truck';
  bool _active = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadNextCode();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _reference, _unit, _symbol, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadNextCode() async {
    final code = await _repository.nextCode(_type);
    if (!mounted || _id != null) return;
    setState(() => _code = code);
  }

  void _clearForm() {
    _id = null;
    _name.clear();
    _phone.clear();
    _address.clear();
    _reference.clear();
    _unit.clear();
    _symbol.clear();
    _rate.text = '1';
    _expenseType = 'truck';
    _active = true;
    _formKey.currentState?.reset();
    _loadNextCode();
  }

  Future<void> _changeType(AccountType? value) async {
    if (value == null) return;
    setState(() {
      _type = value;
      _clearForm();
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      await _repository.save(
        type: _type,
        code: _code,
        id: _id,
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        reference: _reference.text,
        unit: _unit.text,
        expenseType: _type.expenseType ? _expenseType : null,
        symbol: _symbol.text,
        exchangeRate: _type.currency ? (double.tryParse(_rate.text) ?? 1) : null,
        active: _active,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_id == null ? 'تم الحفظ' : 'تم تحديث البيانات')),
      );
      setState(() {
        _clearForm();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showAll() async {
    final records = await _repository.all(_type);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('جميع سجلات ${_type.label}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: records.isEmpty
                    ? const Center(child: Text('لا توجد سجلات'))
                    : ListView.separated(
                        itemCount: records.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final row = records[index];
                          return ListTile(
                            title: Text('${row['code']} - ${row['name']}'),
                            subtitle: Text(row['status'] == 'active' ? 'يعمل' : 'متوقف'),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _loadRecord(row);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _loadRecord(Map<String, Object?> row) {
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
    });
  }

  Future<void> _delete() async {
    if (_id == null) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف السجل'),
        content: const Text('هل تريد حذف هذا السجل؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (accepted != true) return;
    await _repository.delete(_type, _id!);
    if (!mounted) return;
    setState(_clearForm);
  }

  Widget _field(TextEditingController controller, String label, {TextInputType? keyboard, String? Function(String?)? validator}) =>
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
          title: const Text('الحسابات والأصناف'),
          centerTitle: true,
          leading: IconButton(
            tooltip: 'رجوع',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<AccountType>(
                    initialValue: _type,
                    decoration: AppInputStyles.decoration(label: 'نوع الإدخال'),
                    items: AccountType.all.map((type) => DropdownMenuItem(value: type, child: Text(type.label))).toList(),
                    onChanged: _changeType,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: _code?.toString() ?? '',
                    readOnly: true,
                    decoration: AppInputStyles.decoration(label: 'الكود'),
                    key: ValueKey('${_type.table}-$_code'),
                  ),
                  const SizedBox(height: 13),
                  _field(_name, _type.nameLabel, validator: (v) => v == null || v.trim().isEmpty ? 'هذا الحقل مطلوب' : null),
                  if (_type.phone) _field(_phone, 'الهاتف', keyboard: TextInputType.phone),
                  if (_type.address) _field(_address, 'العنوان'),
                  if (_type.reference) _field(_reference, 'المرجع'),
                  if (_type.unit) _field(_unit, 'وحدة الصنف', validator: (v) => v == null || v.trim().isEmpty ? 'أدخل وحدة الصنف' : null),
                  if (_type.expenseType)
                    DropdownButtonFormField<String>(
                      initialValue: _expenseType,
                      decoration: AppInputStyles.decoration(label: 'نوع المصروف'),
                      items: const [
                        DropdownMenuItem(value: 'truck', child: Text('مصروف شاحنة')),
                        DropdownMenuItem(value: 'general', child: Text('مصروف عام')),
                      ],
                      onChanged: (v) => setState(() => _expenseType = v ?? 'truck'),
                    ),
                  if (_type.currency) ...[
                    _field(_symbol, 'رمز العملة', validator: (v) => v == null || v.trim().isEmpty ? 'أدخل رمز العملة' : null),
                    _field(_rate, 'سعر الصرف', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) {
                      final rate = double.tryParse(v ?? '');
                      return rate == null || rate <= 0 ? 'أدخل سعر صرف صحيحاً' : null;
                    }),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('الحالة'),
                    subtitle: Text(_active ? 'يعمل' : 'متوقف'),
                    value: _active,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ'),
                  ),
                  const SizedBox(height: 9),
                  OutlinedButton.icon(
                    onPressed: _showAll,
                    icon: const Icon(Icons.list_alt),
                    label: const Text('عرض الكل'),
                  ),
                  if (_id != null) ...[
                    const SizedBox(height: 9),
                    OutlinedButton.icon(
                      onPressed: _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('حذف'),
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                    ),
                    TextButton(onPressed: () => setState(_clearForm), child: const Text('سجل جديد')),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
