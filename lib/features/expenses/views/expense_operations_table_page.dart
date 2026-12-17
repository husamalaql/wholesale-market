import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/expense_operations_repository.dart';

/// يعرض سجل المصروفات ومسوداتها بنفس أدوات البحث والفترة والتصدير المعتمدة.
class ExpenseOperationsTablePage extends StatefulWidget {
  const ExpenseOperationsTablePage({super.key, required this.type});
  final String type;

  @override
  State<ExpenseOperationsTablePage> createState() => _ExpenseOperationsTablePageState();
}

class _ExpenseOperationsTablePageState extends State<ExpenseOperationsTablePage> {
  final _repository = ExpenseOperationsRepository();
  final _filter = TextEditingController();
  List<Map<String, Object?>> _records = [];
  List<Map<String, Object?>> _drafts = [];
  List<Map<String, Object?>> _visible = [];
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  bool _showDrafts = false;
  bool _loading = true;
  bool _exporting = false;

  bool get _general => widget.type == 'general';
  String get _baseTitle => _general ? 'المصروفات العامة' : 'مصروفات المركبات';
  String get _pageTitle => '\${_showDrafts ? 'مسودات' : 'سجل'} $_baseTitle';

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

  /// يحمل السجلات والمسودات معاً حتى يكون التنقل بينهما فورياً.
  Future<void> _load() async {
    try {
      final result = await Future.wait([
        _repository.all(widget.type),
        _repository.allDrafts(widget.type),
      ]);
      if (!mounted) return;
      setState(() {
        _records = result[0];
        _drafts = result[1];
        _loading = false;
      });
      _applyFilters();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل $_baseTitle', type: ToastType.error);
    }
  }

  /// يطبق نص البحث والفترة الزمنية على السجل أو المسودات المحددة.
  void _applyFilters() {
    final query = _filter.text.trim().toLowerCase();
    final source = _showDrafts ? _drafts : _records;
    final result = source.where((row) {
      final values = [
        row['code'], row['vehicle_code'], row['vehicle_number'], row['supplier_name'],
        row['employee_name'], row['cash_box_name'], row['expense_names'],
        row['item_references'], row['item_statements'], row['reference'], row['statement'],
      ];
      final text = values.map((value) => (value ?? '').toString().toLowerCase()).join(' ');
      final date = DateTime.tryParse(row['date']?.toString() ?? '');
      final afterFrom = date != null &&
          !date.isBefore(DateTime(_from.year, _from.month, _from.day));
      final beforeTo = date != null &&
          !date.isAfter(DateTime(_to.year, _to.month, _to.day, 23, 59, 59));
      return (query.isEmpty || text.contains(query)) && afterFrom && beforeTo;
    }).toList();
    if (mounted) setState(() => _visible = result);
  }

  void _toggleSource() {
    setState(() => _showDrafts = !_showDrafts);
    _applyFilters();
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
    return '\${date.year.toString().padLeft(4, '0')}/\${date.month.toString().padLeft(2, '0')}/\${date.day.toString().padLeft(2, '0')}';
  }

  /// يعرض اسم يوم العملية منفصلاً عن تاريخها.
  String _weekdayText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return const ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'][date.weekday - 1];
  }

  String _timeText(Object? value) {
    final parts = (value ?? '').toString().split(':');
    if (parts.length < 2) return '—';
    return '\${parts[0].padLeft(2, '0')}:\${parts[1].padLeft(2, '0')}';
  }

  String _statement(Map<String, Object?> row) =>
      (row['item_statements'] ?? row['statement'] ?? '—').toString();

  String _reference(Map<String, Object?> row) =>
      (row['item_references'] ?? row['reference'] ?? '—').toString();

  List<String> get _headers => _general
      ? ['#', 'الصندوق', 'حسابات المصروف', 'المبلغ', 'المرجع', 'البيان', 'اليوم', 'التاريخ', 'الوقت']
      : ['#', 'رقم المركبة', 'المورد', 'البائع', 'حسابات المصروف', 'المبلغ', 'المرجع', 'البيان', 'اليوم', 'التاريخ', 'الوقت'];

  List<Object?> _rowValues(Map<String, Object?> row) => _general
      ? [
          row['code'], row['cash_box_name'], row['expense_names'], AppNumberFormat.format(row['total_amount']),
          _reference(row), _statement(row), _weekdayText(row['date']), _dateText(row['date']), _timeText(row['time']),
        ]
      : [
          row['code'],
          row['vehicle_code'] == null ? row['vehicle_number'] : '\${row['vehicle_code']} - \${row['vehicle_number'] ?? ''}',
          row['supplier_name'], row['employee_name'], row['expense_names'],
          AppNumberFormat.format(row['total_amount']), _reference(row), _statement(row),
          _weekdayText(row['date']), _dateText(row['date']), _timeText(row['time']),
        ];

  /// يصدر العناصر المعروضة فقط مع احترام البحث والفترة ومصدر البيانات.
  Future<void> _exportExcel() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final workbook = xl.Excel.createExcel();
      final sheet = workbook[_pageTitle];
      sheet.appendRow(_headers.map((value) => xl.TextCellValue(value)).toList());
      for (final row in _visible) {
        sheet.appendRow(_rowValues(row).map((value) =>
            xl.TextCellValue((value ?? '—').toString())).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
      final file = File(path.join(dir.path, '$_pageTitle-$stamp.xlsx'));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: '$_pageTitle-$stamp');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف Excel', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// يرسم تقرير المصروفات على صفحات A4 أفقية لعرض العربية بوضوح.
  Future<Uint8List> _createPdf() async {
    const pageWidth = 841.89;
    const pageHeight = 595.28;
    const margin = 18.0;
    const tableTop = 72.0;
    const rowHeight = 25.0;
    const scale = 2.0;
    const rowsPerPage = 18;
    final headers = _headers;
    final width = pageWidth - margin * 2;
    final columnWidth = width / headers.length;
    final pageCount = (_visible.length / rowsPerPage).ceil();
    final now = DateTime.now();
    final stamp = '\${now.year}/\${now.month.toString().padLeft(2, '0')}/\${now.day.toString().padLeft(2, '0')}';
    final document = pw.Document();

    for (var page = 0; page < pageCount; page++) {
      final rows = _visible.skip(page * rowsPerPage).take(rowsPerPage).toList();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF));

      void drawText(String value, double x, double y, double cellWidth,
          {double fontSize = 6.2, bool bold = false, ui.Color color = const ui.Color(0xFF263238)}) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: TextStyle(
            color: color, fontSize: fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          )),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: cellWidth - 4);
        painter.paint(canvas, ui.Offset(x + (cellWidth - painter.width) / 2,
            y + (rowHeight - painter.height) / 2));
      }

      final titlePainter = TextPainter(
        text: TextSpan(text: _pageTitle, style: const TextStyle(
          color: ui.Color(0xFF145C43), fontSize: 17, fontWeight: FontWeight.bold,
        )),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: width * .65);
      titlePainter.paint(canvas, ui.Offset(pageWidth - margin - titlePainter.width, 20));
      final datePainter = TextPainter(
        text: TextSpan(text: 'تاريخ الطباعة: $stamp', style: const TextStyle(
          color: ui.Color(0xFF68757A), fontSize: 8,
        )),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: width * .35);
      datePainter.paint(canvas, const ui.Offset(margin, 25));

      canvas.drawRect(const ui.Rect.fromLTWH(margin, tableTop, width, rowHeight),
          ui.Paint()..color = const ui.Color(0xFF145C43));
      for (var i = 0; i < headers.length; i++) {
        drawText(headers[i], pageWidth - margin - (i + 1) * columnWidth, tableTop,
            columnWidth, color: const ui.Color(0xFFFFFFFF), bold: true, fontSize: 5.8);
      }

      for (var index = 0; index < rows.length; index++) {
        final y = tableTop + rowHeight * (index + 1);
        canvas.drawRect(ui.Rect.fromLTWH(margin, y, width, rowHeight),
            ui.Paint()..color = index.isOdd
                ? const ui.Color(0xFFF1F6F4) : const ui.Color(0xFFFFFFFF));
        final values = _rowValues(rows[index]);
        for (var i = 0; i < values.length; i++) {
          drawText((values[i] ?? '—').toString(),
              pageWidth - margin - (i + 1) * columnWidth, y, columnWidth);
        }
      }

      final bottom = tableTop + rowHeight * (rows.length + 1);
      final border = ui.Paint()
        ..color = const ui.Color(0xFFDCE5DF)
        ..strokeWidth = .6
        ..style = ui.PaintingStyle.stroke;
      canvas.drawRect(ui.Rect.fromLTWH(margin, tableTop, width, bottom - tableTop), border);
      for (var i = 1; i < headers.length; i++) {
        final x = pageWidth - margin - i * columnWidth;
        canvas.drawLine(ui.Offset(x, tableTop), ui.Offset(x, bottom), border);
      }
      final footer = TextPainter(
        text: TextSpan(text: 'صفحة \${page + 1} من $pageCount', style: const TextStyle(
          color: ui.Color(0xFF68757A), fontSize: 8,
        )),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: width);
      footer.paint(canvas, const ui.Offset(margin, 555));

      final picture = recorder.endRecording();
      final image = await picture.toImage((pageWidth * scale).round(), (pageHeight * scale).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء صورة صفحة PDF');
      document.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(data.buffer.asUint8List()), fit: pw.BoxFit.contain),
      ));
    }
    return document.save();
  }

  /// يشارك ملف PDF للسجل أو المسودات حسب الفلاتر الحالية.
  Future<void> _exportPdf() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _createPdf();
      final stamp = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
      await Printing.sharePdf(bytes: bytes, filename: '$_pageTitle-$stamp.pdf');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف PDF', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// يعرض حقل اختيار تاريخ بإطار موحد مع بقية صفحات السجلات.
  Widget _dateFilterField({
    required String label,
    required DateTime value,
    required VoidCallback onTap,
  }) => Expanded(
    child: AppControlSpacing.wrap(
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
          child: InputDecorator(
            isEmpty: false,
            decoration: AppInputStyles.decoration(label: label),
            child: Text(_dateText(value.toIso8601String()),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: AppInputStyles.dateValueText),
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
      title: Text(_pageTitle),
      actions: [
        IconButton(
          onPressed: _exporting || _visible.isEmpty ? null : _exportExcel,
          tooltip: 'Excel',
          splashRadius: 21,
          icon: _exporting
              ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppStyles.exportExcel))
              : const AppSvgIcon(name: 'file-excel', color: AppStyles.exportExcel, size: 23),
        ),
        IconButton(
          onPressed: _exporting || _visible.isEmpty ? null : _exportPdf,
          tooltip: 'PDF',
          splashRadius: 21,
          icon: _exporting
              ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppStyles.exportPdf))
              : const AppSvgIcon(name: 'file-pdf', color: AppStyles.exportPdf, size: 23),
        ),
        const AppBackButton(),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(children: [
          AppControlSpacing.wrap(TextField(
            controller: _filter,
            decoration: AppInputStyles.decoration(
              label: 'بحث برقم العملية أو المركبة أو المورد أو البائع أو الصندوق أو حساب المصروف أو البيان أو المرجع',
            ),
          )),
          Row(children: [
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
            Expanded(
              child: AppControlSpacing.wrap(ElevatedButton(
                onPressed: _loading ? null : _toggleSource,
                style: AppButtonStyles.primary(AppColors.primary,
                  pressedColor: AppColors.primaryPressed).copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(0, AppButtonStyles.controlHeight)),
                ),
                child: Text(_showDrafts ? 'السجلات' : 'المسودات',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              )),
            ),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _visible.isEmpty
                    ? Center(child: Text(_showDrafts ? 'لا توجد مسودات مطابقة' : 'لا توجد سجلات مطابقة'))
                    : SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: AppVehicleTableStyles.outerBorder,
                              borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(AppVehicleTableStyles.clipRadius),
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
                                dividerThickness: .6,
                                border: AppVehicleTableStyles.dataTableBorder,
                                columns: _headers.map((header) => DataColumn(label: Text(header))).toList(),
                                rows: _visible.asMap().entries.map((entry) {
                                  final row = entry.value;
                                  return DataRow(
                                    color: WidgetStatePropertyAll(entry.key.isEven
                                        ? AppVehicleTableStyles.rowBackground
                                        : AppVehicleTableStyles.alternateRowBackground),
                                    onSelectChanged: (_) => Navigator.of(context).pop({
                                      ...row,
                                      'is_draft': _showDrafts,
                                    }),
                                    cells: _rowValues(row).map((value) =>
                                        DataCell(Text((value ?? '—').toString()))).toList(),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ),
                      ),
          ),
        ]),
      ),
    ),
  );
}
