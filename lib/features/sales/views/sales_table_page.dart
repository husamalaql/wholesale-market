import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/sales_repository.dart';

/// تعرض سجل المبيعات مع البحث وتصفية الفترة الزمنية.
class SalesTablePage extends StatefulWidget {
  const SalesTablePage({super.key});

  @override
  State<SalesTablePage> createState() => _SalesTablePageState();
}

class _SalesTablePageState extends State<SalesTablePage> {
  final _repository = SalesRepository();
  final _filter = TextEditingController();
  List<Map<String, Object?>> _all = [];
  List<Map<String, Object?>> _visible = [];
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _filter.addListener(_applyFilters);
    _load();
  }

  @override
  void dispose() {
    _filter.removeListener(_applyFilters);
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _repository.all();
      if (!mounted) return;
      setState(() {
        _all = rows;
        _loading = false;
      });
      _applyFilters();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل سجل المبيعات');
    }
  }

  void _applyFilters() {
    final query = _filter.text.trim().toLowerCase();
    final visible = _all.where((row) {
      final haystack = [
        row['code'],
        row['employee_name'],
        row['vehicle_code'],
        row['vehicle_number'],
        row['account_name'],
        row['reference'],
      ].map((value) => (value ?? '').toString().toLowerCase()).join(' ');
      final date = DateTime.tryParse(row['date'] as String? ?? '');
      final afterFrom = date != null &&
          !date.isBefore(DateTime(_from.year, _from.month, _from.day));
      final beforeTo = date != null &&
          !date.isAfter(DateTime(_to.year, _to.month, _to.day, 23, 59, 59));
      return (query.isEmpty || haystack.contains(query)) &&
          afterFrom &&
          beforeTo;
    }).toList();
    if (mounted) setState(() => _visible = visible);
  }

  Future<DateTime?> _pickDate(DateTime current) => showDatePicker(
        context: context,
        initialDate: current,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );

  String _dateText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return '${date.year.toString().padLeft(4, '0')}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  Widget _dateFilterField({
    required String label,
    required DateTime value,
    required VoidCallback onTap,
  }) =>
      Expanded(
        child: AppControlSpacing.wrap(
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
              child: InputDecorator(
                isEmpty: false,
                decoration: AppInputStyles.decoration(label: label),
                child: Text(
                  _dateText(value.toIso8601String()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppInputStyles.dateValueText,
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: const Text('سجل المبيعات'),
          actions: const [AppBackButton()],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                AppControlSpacing.wrap(
                  TextField(
                    controller: _filter,
                    decoration: AppInputStyles.decoration(
                      label: 'بحث برقم التسجيل أو الموظف أو الحساب أو المركبة',
                    ),
                  ),
                ),
                Row(
                  children: [
                    _dateFilterField(
                      label: 'من تاريخ',
                      value: _from,
                      onTap: () async {
                        final date = await _pickDate(_from);
                        if (date != null && mounted) {
                          setState(() => _from = date);
                          _applyFilters();
                        }
                      },
                    ),
                    _dateFilterField(
                      label: 'إلى تاريخ',
                      value: _to,
                      onTap: () async {
                        final date = await _pickDate(_to);
                        if (date != null && mounted) {
                          setState(() => _to = date);
                          _applyFilters();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _visible.isEmpty
                          ? const Center(child: Text('لا توجد سجلات مطابقة'))
                          : SingleChildScrollView(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: AppVehicleTableStyles.outerBorder,
                                    borderRadius: BorderRadius.circular(
                                      AppVehicleTableStyles.borderRadius,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppVehicleTableStyles.clipRadius,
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
                                      columns: const [
                                        DataColumn(label: Text('#')),
                                        DataColumn(label: Text('الموظف')),
                                        DataColumn(label: Text('المركبة')),
                                        DataColumn(label: Text('الحساب')),
                                        DataColumn(label: Text('النوع')),
                                        DataColumn(label: Text('الكمية')),
                                        DataColumn(label: Text('الإجمالي')),
                                        DataColumn(label: Text('العملة')),
                                        DataColumn(label: Text('التاريخ')),
                                      ],
                                      rows: _visible.asMap().entries.map((entry) {
                                        final row = entry.value;
                                        return DataRow(
                                          color: WidgetStatePropertyAll(
                                            entry.key.isEven
                                                ? AppVehicleTableStyles
                                                    .rowBackground
                                                : AppVehicleTableStyles
                                                    .alternateRowBackground,
                                          ),
                                          onSelectChanged: (_) =>
                                              Navigator.of(context).pop(
                                            row['id'] as String,
                                          ),
                                          cells: [
                                            DataCell(Text(row['code'].toString())),
                                            DataCell(Text(
                                              (row['employee_name'] ?? '—')
                                                  .toString(),
                                            )),
                                            DataCell(Text(
                                              '${row['vehicle_code']} - ${row['vehicle_number']}',
                                            )),
                                            DataCell(Text(
                                              (row['account_name'] ?? '—')
                                                  .toString(),
                                            )),
                                            DataCell(Text(
                                              row['sale_type'] == 'deferred'
                                                  ? 'أجل معلق'
                                                  : 'نقد مفتوح',
                                              style: TextStyle(
                                                color: row['sale_type'] == 'deferred'
                                                    ? AppColors.error
                                                    : AppColors.success,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            )),
                                            DataCell(Text(
                                              AppNumberFormat.format(
                                                row['total_quantity'],
                                              ),
                                            )),
                                            DataCell(Text(
                                              AppNumberFormat.format(
                                                row['total_amount'],
                                              ),
                                            )),
                                            DataCell(Text(
                                              (row['currency_name'] ?? '—')
                                                  .toString(),
                                            )),
                                            DataCell(Text(_dateText(row['date']))),
                                          ],
                                        );
                                      }).toList(),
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
      );
}
