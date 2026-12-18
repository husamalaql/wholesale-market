import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../data/financial_reports_repository.dart';

/// يحدد التقرير المطلوب ويستخدم واجهة موحدة للفلاتر والنتائج والتصدير.
class FinancialReportPage extends StatefulWidget {
  const FinancialReportPage({super.key, required this.reportType});

  final String reportType;

  @override
  State<FinancialReportPage> createState() => _FinancialReportPageState();
}

class _FinancialReportPageState extends State<FinancialReportPage> {
  final _repository = FinancialReportsRepository();
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();
  String _group = 'customers';
  String? _accountId;
  String? _vehicleId;
  List<Map<String, Object?>> _accounts = [];
  List<Map<String, Object?>> _vehicles = [];
  List<Map<String, Object?>> _rows = [];
  String _currencySymbol = '';
  bool _loading = true;
  bool _exporting = false;
  String? _error;

  static const _titles = <String, String>{
    'group': 'تقارير مجموعة حسابات',
    'account': 'تقرير حساب',
    'vehicles': 'تقارير المركبات',
    'trial': 'ميزان المراجعة',
    'income': 'مركز الدخل',
  };

  String get _title => _titles[widget.reportType] ?? 'التقارير';

  List<(String, String)> get _columns {
    switch (widget.reportType) {
      case 'group':
      case 'trial':
        return const [
          ('الكود', 'code'), ('المجموعة', 'group_name'), ('الحساب', 'account_name'),
          ('افتتاحي مدين', 'opening_debit'), ('افتتاحي دائن', 'opening_credit'),
          ('حركة مدينة', 'period_debit'), ('حركة دائنة', 'period_credit'),
          ('ختامي مدين', 'closing_debit'), ('ختامي دائن', 'closing_credit'),
        ];
      case 'account':
        return const [
          ('التاريخ', 'date'), ('الرقم', 'code'), ('البيان', 'description'),
          ('مدين', 'debit'), ('دائن', 'credit'), ('الرصيد', 'balance'),
          ('طبيعة الرصيد', 'balance_side'),
        ];
      case 'vehicles':
        return const [
          ('الكود', 'code'), ('رقم المركبة', 'vehicle_number'), ('المورد', 'supplier_name'),
          ('التاريخ', 'date'), ('الكمية الواردة', 'original_quantity'),
          ('صافي المباع', 'sold_quantity'), ('مرتجع المورد', 'returned_quantity'), ('المتبقي', 'remaining_quantity'),
          ('صافي المبيعات', 'net_sales'), ('مصروف المركبة', 'truck_expenses'),
          ('صافي المستحق', 'net_due'), ('الحالة', 'closure_status'),
        ];
      default:
        return const [('التصنيف', 'kind'), ('الحساب', 'account_name'), ('المبلغ', 'amount')];
    }
  }

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final data = await _repository.lookups();
      if (!mounted) return;
      setState(() {
        _vehicles = (data['vehicles'] as List).cast<Map<String, Object?>>();
        _currencySymbol = (data['currency'] as Map)['currency_symbol']?.toString() ?? '';
      });
      await _loadAccounts();
      await _loadReport();
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _loadAccounts() async {
    if (widget.reportType != 'group' && widget.reportType != 'account') return;
    final rows = await _repository.accounts(_group);
    if (!mounted) return;
    setState(() {
      _accounts = rows;
      if (!_accounts.any((row) => row['id'] == _accountId)) _accountId = null;
    });
  }

  Future<void> _loadReport() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      List<Map<String, Object?>> rows;
      switch (widget.reportType) {
        case 'group':
          rows = await _repository.groupBalances(type: _group, from: _from, to: _to);
          break;
        case 'account':
          rows = _accountId == null ? [] : await _repository.accountStatement(
            type: _group, accountId: _accountId!, from: _from, to: _to);
          break;
        case 'vehicles':
          rows = await _repository.vehicleReport(from: _from, to: _to, vehicleId: _vehicleId);
          rows = rows.map((row) => {
            ...row,
            'net_due': ((row['net_sales'] as num?)?.toDouble() ?? 0) -
                ((row['truck_expenses'] as num?)?.toDouble() ?? 0),
            'remaining_quantity': ((row['original_quantity'] as num?)?.toDouble() ?? 0) -
                ((row['sold_quantity'] as num?)?.toDouble() ?? 0) -
                ((row['returned_quantity'] as num?)?.toDouble() ?? 0),
          }).toList();
          break;
        case 'trial':
          rows = await _repository.trialBalance(from: _from, to: _to);
          break;
        case 'income':
          rows = await _repository.incomeCenter(from: _from, to: _to);
          break;
        default:
          rows = [];
      }
      if (!mounted) return;
      setState(() { _rows = rows; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  String _dateText(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate(bool start) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _from : _to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected == null || !mounted) return;
    setState(() { if (start) { _from = selected; } else { _to = selected; } });
  }

  Widget _dateButton(String label, DateTime date, bool start) =>
      Expanded(child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppStyles.inputBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppStyles.controlRadius)),
        ),
        onPressed: () => _pickDate(start),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          Text(_dateText(date), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ]),
      ));

  Widget _groupField() => DropdownButtonFormField<String>(
    value: _group,
    isExpanded: true,
    decoration: AppInputStyles.decoration(label: 'مجموعة الحسابات'),
    items: FinancialReportsRepository.accountGroups.map((entry) =>
      DropdownMenuItem(value: entry.$1, child: Text(entry.$2, overflow: TextOverflow.ellipsis))).toList(),
    onChanged: (value) async {
      if (value == null) return;
      setState(() { _group = value; _accountId = null; });
      await _loadAccounts();
      await _loadReport();
    },
  );

  Widget _accountField() => DropdownButtonFormField<String>(
    value: _accountId,
    isExpanded: true,
    decoration: AppInputStyles.decoration(label: 'الحساب'),
    hint: const Text('اختر الحساب'),
    items: _accounts.map((row) => DropdownMenuItem(
      value: row['id'].toString(),
      child: Text('${row['code']} - ${row['name']}', overflow: TextOverflow.ellipsis),
    )).toList(),
    onChanged: (value) { setState(() => _accountId = value); _loadReport(); },
  );

  Widget _vehicleField() => DropdownButtonFormField<String>(
    value: _vehicleId,
    isExpanded: true,
    decoration: AppInputStyles.decoration(label: 'المركبة'),
    hint: const Text('كل المركبات'),
    items: _vehicles.map((row) => DropdownMenuItem(
      value: row['id'].toString(),
      child: Text('#${row['code']} - ${row['vehicle_number']} - ${row['supplier_name']}',
        overflow: TextOverflow.ellipsis),
    )).toList(),
    onChanged: (value) { setState(() => _vehicleId = value); _loadReport(); },
  );

  Widget _filters() => Container(
    margin: const EdgeInsets.all(6),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppStyles.controlRadius),
      border: Border.all(color: const Color(0xFFDCE5DF)),
    ),
    child: Column(children: [
      Row(children: [
        _dateButton('من تاريخ', _from, true),
        const SizedBox(width: 6),
        _dateButton('إلى تاريخ', _to, false),
      ]),
      if (widget.reportType == 'group' || widget.reportType == 'account') ...[
        const SizedBox(height: 8), _groupField(),
        if (widget.reportType == 'account') ...[
          const SizedBox(height: 8), _accountField(),
        ],
      ],
      if (widget.reportType == 'vehicles') ...[
        const SizedBox(height: 8), _vehicleField(),
      ],
      _scopeNote(),
      const SizedBox(height: 8),
      SizedBox(width: double.infinity, child: ElevatedButton.icon(
        onPressed: _loading ? null : _loadReport,
        icon: const AppSvgIcon(name: 'search', color: Colors.white),
        label: const Text('عرض التقرير'),
      )),
    ]),
  );

  String _cell(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null || value.toString().isEmpty) return '—';
    if (key == 'date') {
      final date = DateTime.tryParse(value.toString());
      return date == null ? value.toString() : _dateText(date);
    }
    if (value is num && key != 'code') return AppNumberFormat.format(value);
    return value.toString();
  }

  double _sum(String key) => _rows.fold<double>(
    0, (sum, row) => sum + ((row[key] as num?)?.toDouble() ?? 0),
  );

  /// يوضح حدود البيانات المحاسبية المتاحة لكل تقرير حتى لا تُفهم النتائج على أنها تسويات مكتملة.
  Widget _scopeNote() {
    String? message;
    if (widget.reportType == 'trial') {
      message = 'يعرض الميزان الحركات المالية المسجلة. التسويات والعمولات غير الممثلة في النظام لن تظهر ضمنه.';
    } else if (widget.reportType == 'income') {
      message = 'الإيرادات من قيود حسابات الإيرادات، والمصروفات من العمليات العامة والقيود. مبيعات الموردين ليست إيراداً للوكالة، وقد يتكرر المصروف إذا سجل في المصدرين.';
    } else if (widget.reportType == 'vehicles') {
      message = 'صافي المستحق = صافي المبيعات ناقص مصروف المركبة؛ ولا يشمل السلف أو العمولات غير المسجلة كتسويات.';
    } else if ((widget.reportType == 'group' || widget.reportType == 'account') && _group == 'suppliers') {
      message = 'رصيد المورد مبني على مبيعات مركباته ومردوداتها ومصروفاتها والقيود؛ ولا يشمل السلف أو الدفعات غير المسجلة.';
    }
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Text(message, textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
    );
  }

  Widget _summary() {
    if (_rows.isEmpty) return const SizedBox.shrink();
    if (widget.reportType == 'income') {
      final income = _rows.where((r) => r['kind'] == 'إيراد').fold<double>(0,
        (s, r) => s + ((r['amount'] as num?)?.toDouble() ?? 0));
      final expenses = _rows.where((r) => r['kind'] != 'إيراد').fold<double>(0,
        (s, r) => s + ((r['amount'] as num?)?.toDouble() ?? 0));
      return _summaryCards([('الإيرادات', income), ('المصروفات', expenses), ('صافي الدخل', income - expenses)]);
    }
    if (widget.reportType == 'vehicles') {
      return _summaryCards([('صافي المبيعات', _sum('net_sales')),
        ('مصروف المركبات', _sum('truck_expenses')), ('صافي المستحق', _sum('net_due'))]);
    }
    if (widget.reportType == 'group' || widget.reportType == 'trial') {
      final debit = _sum('closing_debit');
      final credit = _sum('closing_credit');
      return _summaryCards([('إجمالي المدين', debit),
        ('إجمالي الدائن', credit), ('الفرق', (debit - credit).abs())]);
    }
    if (widget.reportType == 'account') {
      final balance = _rows.isEmpty ? 0.0 : (_rows.last['balance'] as num?)?.toDouble() ?? 0.0;
      return _summaryCards([('إجمالي المدين', _sum('debit')),
        ('إجمالي الدائن', _sum('credit')), ('الرصيد الختامي', balance)]);
    }
    return const SizedBox.shrink();
  }

  Widget _summaryCards(List<(String, double)> values) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: Wrap(spacing: 6, runSpacing: 6, children: values.map((entry) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: const Color(0xFFE8F2EC),
          borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(entry.$1, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          Text('${AppNumberFormat.format(entry.$2)} $_currencySymbol',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primary)),
        ]),
      )).toList()),
  );

  Widget _dataTable() {
    if (_rows.isEmpty) return const Center(child: Text('لا توجد بيانات للفترة المحددة'));
    return LayoutBuilder(builder: (context, constraints) {
      final widths = _columns.map((c) => c.$2 == 'description' ? 180.0 :
        c.$2 == 'account_name' || c.$2 == 'supplier_name' ? 140.0 : 105.0).toList();
      final totalWidth = widths.fold<double>(0, (a, b) => a + b);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: totalWidth,
          child: Column(children: [
            Container(
              height: 42,
              color: AppColors.primary,
              child: Row(children: [
                for (var i = 0; i < _columns.length; i++)
                  SizedBox(width: widths[i], child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Center(child: Text(_columns[i].$1, textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800))),
                  )),
              ]),
            ),
            for (var r = 0; r < _rows.length; r++)
              Container(
                height: 42,
                color: r.isEven ? Colors.white : const Color(0xFFF1F6F4),
                child: Row(children: [
                  for (var i = 0; i < _columns.length; i++)
                    SizedBox(width: widths[i], child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Center(child: Text(_cell(_rows[r], _columns[i].$2),
                        maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: AppColors.textPrimary))),
                    )),
                ]),
              ),
          ]),
        ),
      );
    });
  }

  Future<void> _exportExcel() async {
    if (_rows.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final workbook = xl.Excel.createExcel();
      final sheet = workbook['التقرير'];
      sheet.appendRow(_columns.map((c) => xl.TextCellValue(c.$1)).toList());
      for (final row in _rows) {
        sheet.appendRow(_columns.map((c) => xl.TextCellValue(_cell(row, c.$2))).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final fileName = '${_title}-${_dateText(DateTime.now()).replaceAll('/', '')}.xlsx';
      final directory = await getTemporaryDirectory();
      final file = File(path.join(directory.path, fileName));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: _title);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تصدير Excel')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<Uint8List> _createPdf() async {
    const pageWidth = 595.28, pageHeight = 841.89, scale = 2.0;
    const left = 22.0, top = 80.0, rowHeight = 28.0;
    final rowsPerPage = 24;
    final pageCount = _rows.isEmpty ? 1 : (_rows.length / rowsPerPage).ceil();
    final doc = pw.Document();
    for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      void draw(String value, double x, double y, double width, {double size = 9, bool bold = false}) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: TextStyle(
            color: const ui.Color(0xFF263238), fontSize: size,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          textDirection: TextDirection.rtl, textAlign: TextAlign.center,
          maxLines: 1, ellipsis: '…',
        )..layout(maxWidth: width - 4);
        painter.paint(canvas, ui.Offset(x + (width - painter.width) / 2, y));
      }
      draw(_title, left, 24, pageWidth - left * 2, size: 18, bold: true);
      draw('الفترة: ${_dateText(_from)} - ${_dateText(_to)}', left, 51, pageWidth - left * 2, size: 10);
      final colWidth = (pageWidth - left * 2) / _columns.length;
      final headerY = top;
      canvas.drawRect(ui.Rect.fromLTWH(left, headerY, pageWidth - left * 2, rowHeight),
        ui.Paint()..color = const ui.Color(0xFFE4EEE8));
      for (var c = 0; c < _columns.length; c++) {
        draw(_columns[c].$1, pageWidth - left - (c + 1) * colWidth, headerY + 8, colWidth, size: 8, bold: true);
      }
      final start = pageIndex * rowsPerPage;
      final end = (start + rowsPerPage).clamp(0, _rows.length).toInt();
      for (var r = start; r < end; r++) {
        final y = top + rowHeight * (r - start + 1);
        if (r.isEven) canvas.drawRect(ui.Rect.fromLTWH(left, y, pageWidth - left * 2, rowHeight),
          ui.Paint()..color = const ui.Color(0xFFF4F7F5));
        for (var c = 0; c < _columns.length; c++) {
          draw(_cell(_rows[r], _columns[c].$2), pageWidth - left - (c + 1) * colWidth, y + 8, colWidth, size: 7.5);
        }
      }
      final image = await recorder.endRecording().toImage((pageWidth * scale).round(), (pageHeight * scale).round());
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (png == null) throw StateError('تعذر تجهيز صفحات PDF');
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero,
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(png.buffer.asUint8List()), fit: pw.BoxFit.contain))));
    }
    return doc.save();
  }

  Future<void> _exportPdf() async {
    if (_rows.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _createPdf();
      await Printing.sharePdf(bytes: bytes,
        filename: '${_title}-${_dateText(DateTime.now()).replaceAll('/', '')}.pdf');
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تصدير PDF')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(_title),
      actions: [
        IconButton(tooltip: 'PDF', onPressed: _loading || _rows.isEmpty || _exporting ? null : _exportPdf,
          icon: const AppSvgIcon(name: 'file-pdf')),
        IconButton(tooltip: 'Excel', onPressed: _loading || _rows.isEmpty || _exporting ? null : _exportExcel,
          icon: const AppSvgIcon(name: 'file-excel')),
        const AppBackButton(),
      ],
    ),
    body: Column(children: [
      _filters(),
      _summary(),
      Expanded(child: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('تعذر تحميل التقرير: $_error', textAlign: TextAlign.center)))
          : Container(
              margin: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Colors.white,
                borderRadius: BorderRadius.circular(AppStyles.controlRadius),
                border: Border.all(color: const Color(0xFFDCE5DF))),
              child: ClipRRect(borderRadius: BorderRadius.circular(AppStyles.controlRadius),
                child: SingleChildScrollView(child: _dataTable())),
            )),
    ]),
  );
}
