import 'dart:io';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart' as xl;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/voucher_operations_repository.dart';

/// يعرض سجل سندات القبض أو القيود ومسوداتها مع البحث والفترة والتصدير.
class VoucherOperationsTablePage extends StatefulWidget {
  const VoucherOperationsTablePage({super.key, required this.type});
  final String type;
  @override
  State<VoucherOperationsTablePage> createState() => _VoucherOperationsTablePageState();
}

class _VoucherOperationsTablePageState extends State<VoucherOperationsTablePage> {
  final _repo = VoucherOperationsRepository();
  final _filter = TextEditingController();
  List<Map<String, Object?>> _records = [], _drafts = [], _visible = [];
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  bool _showDrafts = false, _loading = true, _exporting = false;

  bool get _receipt => widget.type == 'receipt';
  String get _title => _receipt ? 'المقبوضات' : 'القيود';
  String get _pageTitle => (_showDrafts ? 'مسودات ' : 'سجل ') + _title;

  @override
  void initState() { super.initState(); _filter.addListener(_applyFilters); _load(); }
  @override
  void dispose() { _filter.removeListener(_applyFilters); _filter.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final result = await Future.wait([_repo.all(widget.type), _repo.allDrafts(widget.type)]);
      if (!mounted) return;
      setState(() { _records = result[0]; _drafts = result[1]; _loading = false; });
      _applyFilters();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل $_pageTitle', type: ToastType.error);
    }
  }

  void _applyFilters() {
    final query = _filter.text.trim().toLowerCase();
    final source = _showDrafts ? _drafts : _records;
    final result = source.where((row) {
      final values = [row['code'], row['cash_box_name'], row['account_names'],
        row['statements'], row['references_text'], row['total_amount'],
        row['total_debit'], row['total_credit']];
      final text = values.map((v) => (v ?? '').toString().toLowerCase()).join(' ');
      final date = DateTime.tryParse(row['date']?.toString() ?? '');
      final after = date != null && !date.isBefore(DateTime(_from.year, _from.month, _from.day));
      final before = date != null && !date.isAfter(DateTime(_to.year, _to.month, _to.day, 23, 59, 59));
      return (query.isEmpty || text.contains(query)) && after && before;
    }).toList();
    if (mounted) setState(() => _visible = result);
  }

  Future<DateTime?> _pickDate(DateTime value) => showDatePicker(context: context,
    initialDate: value, firstDate: DateTime(2000), lastDate: DateTime(2100));

  String _dateText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return date.year.toString() + '/' + date.month.toString().padLeft(2, '0') + '/' + date.day.toString().padLeft(2, '0');
  }

  String _weekday(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return const ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'][date.weekday - 1];
  }

  String _time(Object? value) {
    final parts = (value ?? '').toString().split(':');
    return parts.length < 2 ? '—' : parts[0].padLeft(2, '0') + ':' + parts[1].padLeft(2, '0');
  }

  List<String> get _headers => _receipt
      ? ['#', 'الصندوق', 'الحسابات', 'المبلغ', 'البيان', 'المرجع', 'اليوم', 'التاريخ', 'الوقت']
      : ['#', 'الحسابات', 'المدين', 'الدائن', 'البيان', 'المرجع', 'اليوم', 'التاريخ', 'الوقت'];

  List<Object?> _values(Map<String, Object?> row) => _receipt
      ? [row['code'], row['cash_box_name'], row['account_names'],
          AppNumberFormat.format(row['total_amount']), row['statements'], row['references_text'],
          _weekday(row['date']), _dateText(row['date']), _time(row['time'])]
      : [row['code'], row['account_names'], AppNumberFormat.format(row['total_debit']),
          AppNumberFormat.format(row['total_credit']), row['statements'], row['references_text'],
          _weekday(row['date']), _dateText(row['date']), _time(row['time'])];

  Future<void> _exportExcel() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final book = xl.Excel.createExcel();
      final sheet = book[_pageTitle];
      sheet.appendRow(_headers.map((v) => xl.TextCellValue(v)).toList());
      for (final row in _visible) {
        sheet.appendRow(_values(row).map((v) => xl.TextCellValue((v ?? '—').toString())).toList());
      }
      final bytes = book.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
      final file = File(path.join(dir.path, _pageTitle + '-' + stamp + '.xlsx'));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: _pageTitle);
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير Excel', type: ToastType.error);
    } finally { if (mounted) setState(() => _exporting = false); }
  }

  Widget _dateFilter(String label, DateTime value, ValueChanged<DateTime> changed) => Expanded(
    child: AppControlSpacing.wrap(Material(color: Colors.transparent, child: InkWell(
      onTap: () async { final d = await _pickDate(value); if (d != null && mounted) { changed(d); _applyFilters(); } },
      child: InputDecorator(decoration: AppInputStyles.decoration(label: label),
        child: Text(_dateText(value.toIso8601String()), style: AppInputStyles.dateValueText)),
    ))));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(automaticallyImplyLeading: false, centerTitle: true, title: Text(_pageTitle),
      actions: [
        IconButton(onPressed: _exporting || _visible.isEmpty ? null : _exportExcel,
          tooltip: 'Excel', icon: _exporting
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const AppSvgIcon(name: 'file-excel', color: AppStyles.exportExcel, size: 23)),
        const AppBackButton(),
      ]),
    body: SafeArea(child: Padding(padding: const EdgeInsets.all(8), child: Column(children: [
      AppControlSpacing.wrap(TextField(controller: _filter,
        decoration: AppInputStyles.decoration(label: 'بحث برقم السند أو الصندوق أو الحساب أو البيان أو المرجع'))),
      Row(children: [
        _dateFilter('من تاريخ', _from, (d) => setState(() => _from = d)),
        _dateFilter('إلى تاريخ', _to, (d) => setState(() => _to = d)),
        Expanded(child: AppControlSpacing.wrap(ElevatedButton(
          onPressed: _loading ? null : () { setState(() => _showDrafts = !_showDrafts); _applyFilters(); },
          style: AppButtonStyles.primary(AppColors.primary),
          child: Text(_showDrafts ? 'السجلات' : 'المسودات')))),
      ]),
      const SizedBox(height: 8),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : _visible.isEmpty ? Center(child: Text(_showDrafts ? 'لا توجد مسودات' : 'لا توجد سجلات'))
        : SingleChildScrollView(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: Container(
            decoration: BoxDecoration(color: Colors.white, border: AppVehicleTableStyles.outerBorder,
              borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius)),
            child: ClipRRect(borderRadius: BorderRadius.circular(AppVehicleTableStyles.clipRadius),
              child: DataTable(
                showCheckboxColumn: false,
                headingRowHeight: AppVehicleTableStyles.headerHeight,
                dataRowMinHeight: AppVehicleTableStyles.rowHeight,
                dataRowMaxHeight: AppVehicleTableStyles.rowHeight,
                horizontalMargin: AppVehicleTableStyles.horizontalMargin,
                columnSpacing: AppVehicleTableStyles.columnSpacing,
                headingTextStyle: AppVehicleTableStyles.headerText,
                dataTextStyle: AppVehicleTableStyles.cellText,
                headingRowColor: const WidgetStatePropertyAll(AppVehicleTableStyles.headerBackground),
                dividerThickness: .6, border: AppVehicleTableStyles.dataTableBorder,
                columns: _headers.map((h) => DataColumn(label: Text(h))).toList(),
                rows: _visible.asMap().entries.map((entry) => DataRow(
                  color: WidgetStatePropertyAll(entry.key.isEven
                    ? AppVehicleTableStyles.rowBackground : AppVehicleTableStyles.alternateRowBackground),
                  onSelectChanged: (_) => Navigator.of(context).pop({
                    'id': entry.value['id'], 'is_draft': _showDrafts,
                  }),
                  cells: _values(entry.value).map((v) => DataCell(Text((v ?? '—').toString()))).toList(),
                )).toList(),
              ),
            ),
          ),
        )),
      ),
    ]))),
  );
}
