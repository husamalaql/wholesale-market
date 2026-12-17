import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/sales_returns_repository.dart';

/// تعرض سجل مرتجع المبيعات ومسوداتها مع البحث والتصفية والتصدير.
class SalesReturnTablePage extends StatefulWidget {
  const SalesReturnTablePage({super.key});

  @override
  State<SalesReturnTablePage> createState() => _SalesReturnTablePageState();
}

class _SalesReturnTablePageState extends State<SalesReturnTablePage> {
  final _repository = SalesReturnsRepository();
  final _filter = TextEditingController();
  List<Map<String, Object?>> _all = [];
  List<Map<String, Object?>> _drafts = [];
  List<Map<String, Object?>> _visible = [];
  bool _showDrafts = false;
  bool _loading = true;
  bool _exporting = false;
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();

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
      final results = await Future.wait([_repository.all(), _repository.allDrafts()]);
      if (!mounted) return;
      setState(() {
        _all = results[0];
        _drafts = results[1];
        _loading = false;
      });
      _applyFilters();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل سجل مرتجع المبيعات', type: ToastType.error);
    }
  }

  void _applyFilters() {
    final query = _filter.text.trim().toLowerCase();
    final source = _showDrafts ? _drafts : _all;
    final result = source.where((row) {
      final text = [
        row['sales_code'], row['employee_name'], row['account_name'], row['vehicle_number'],
        row['reference'], row['statement'], row['item_names'], row['sale_type'], 
      ].map((value) => (value ?? '').toString().toLowerCase()).join(' ');
      final date = DateTime.tryParse(row['date']?.toString() ?? '');
      final from = date != null && !date.isBefore(DateTime(_from.year, _from.month, _from.day));
      final to = date != null && !date.isAfter(DateTime(_to.year, _to.month, _to.day, 23, 59, 59));
      return (query.isEmpty || text.contains(query)) && from && to;
    }).toList();
    if (mounted) setState(() => _visible = result);
  }

  Future<DateTime?> _pickDate(DateTime current) => showDatePicker(
    context: context, initialDate: current,
    firstDate: DateTime(2000), lastDate: DateTime(2100),
  );

  String _dateText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return '${date.year.toString().padLeft(4, '0')}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  /// يعرض يوم العملية في عمود مستقل عن التاريخ.
  String _weekdayText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return const ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'][date.weekday - 1];
  }

  String _timeText(Object? value) {
    final parts = (value ?? '').toString().split(':');
    return parts.length < 2 ? '—' : '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
  }

  Future<void> _exportExcel() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final workbook = xl.Excel.createExcel();
      final sheet = workbook[_showDrafts ? 'مسودات مرتجع المبيعات' : 'سجل مرتجع المبيعات'];
      const headers = ['رقم المرتجع', 'رقم الفاتورة', 'البائع', 'العميل / الصندوق', 'نوع البيع', 'المرجع', 'البيان', 'الأصناف', 'الكمية', 'الإجمالي', 'اليوم', 'التاريخ', 'الوقت'];
      sheet.appendRow(headers.map((value) => xl.TextCellValue(value)).toList());
      for (final row in _visible) {
        final values = [
          row['code'], row['sales_code'], row['employee_name'], row['account_name'],
          row['sale_type'] == 'deferred' ? 'آجل' : 'نقد', row['reference'], row['statement'], row['item_names'],
          row['total_quantity'], row['total_amount'], _weekdayText(row['date']), _dateText(row['date']), _timeText(row['time']),
        ];
        sheet.appendRow(values.map((value) => xl.TextCellValue((value ?? '—').toString())).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
      final name = _showDrafts ? 'مسودات-مرتجع-المبيعات' : 'سجل-مرتجع-المبيعات';
      final file = File(path.join(dir.path, '$name-$stamp.xlsx'));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: name);
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف Excel', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<Uint8List> _createPdf() async {
    const pageWidth = 841.89;
    const pageHeight = 595.28;
    const margin = 18.0;
    const tableTop = 72.0;
    const rowHeight = 25.0;
    const scale = 2.0;
    const headers = ['#', 'رقم الفاتورة', 'البائع', 'العميل / الصندوق', 'نوع البيع', 'المرجع', 'البيان', 'الأصناف', 'الكمية', 'الإجمالي', 'اليوم', 'التاريخ', 'الوقت'];
    const width = pageWidth - margin * 2;
    final columnWidth = width / headers.length;
    const rowsPerPage = 18;
    final pageCount = (_visible.length / rowsPerPage).ceil();
    final document = pw.Document();
    final title = _showDrafts ? 'مسودات مرتجع المبيعات' : 'سجل مرتجع المبيعات';
    final now = DateTime.now();
    final stamp = '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';

    for (var page = 0; page < pageCount; page++) {
      final rows = _visible.skip(page * rowsPerPage).take(rowsPerPage).toList();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF));

      void drawText(String value, double x, double y, double cellWidth, {
        double fontSize = 7, bool bold = false, ui.Color color = const ui.Color(0xFF263238),
      }) {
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
        text: TextSpan(text: title, style: const TextStyle(
          color: ui.Color(0xFF145C43), fontSize: 17, fontWeight: FontWeight.bold,
        )),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: width * .6);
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
        final x = pageWidth - margin - (i + 1) * columnWidth;
        drawText(headers[i], x, tableTop, columnWidth,
            color: const ui.Color(0xFFFFFFFF), bold: true, fontSize: 6.5);
      }
      for (var index = 0; index < rows.length; index++) {
        final row = rows[index];
        final y = tableTop + rowHeight * (index + 1);
        canvas.drawRect(ui.Rect.fromLTWH(margin, y, width, rowHeight),
            ui.Paint()..color = index.isOdd
                ? const ui.Color(0xFFF1F6F4) : const ui.Color(0xFFFFFFFF));
        final values = [
          row['code'], row['sales_code'], row['employee_name'], row['account_name'],
          row['sale_type'] == 'deferred' ? 'آجل' : 'نقد', row['reference'], row['statement'],
          row['item_names'], row['total_quantity'], row['total_amount'],
          _weekdayText(row['date']), _dateText(row['date']), _timeText(row['time']),
        ];
        for (var i = 0; i < values.length; i++) {
          drawText((values[i] ?? '—').toString(), pageWidth - margin - (i + 1) * columnWidth,
              y, columnWidth);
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
        text: TextSpan(text: 'صفحة ${page + 1} من $pageCount', style: const TextStyle(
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
      if (data == null) throw StateError('تعذر إنشاء صفحة PDF');
      document.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(data.buffer.asUint8List()), fit: pw.BoxFit.contain),
      ));
    }
    return document.save();
  }

  Future<void> _exportPdf() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _createPdf();
      final stamp = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
      final name = _showDrafts ? 'مسودات-مردود-المركبات' : 'سجل-مرتجع-المبيعات';
      await Printing.sharePdf(bytes: bytes, filename: '$name-$stamp.pdf');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف PDF', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _dateField(String label, DateTime value, VoidCallback onTap) =>
      Expanded(child: AppControlSpacing.wrap(Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
          child: InputDecorator(
            decoration: AppInputStyles.decoration(label: label),
            child: Text(_dateText(value.toIso8601String()), style: AppInputStyles.dateValueText),
          ),
        ),
      )));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(_showDrafts ? 'مسودات مرتجع المبيعات' : 'سجل مرتجع المبيعات'),
      centerTitle: true,
      actions: [
        IconButton(
          onPressed: _exporting || _visible.isEmpty ? null : _exportExcel,
          tooltip: 'Excel',
          splashRadius: 21,
          icon: _exporting
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppStyles.exportExcel))
              : const AppSvgIcon(name: 'file-excel', color: AppStyles.exportExcel, size: 23),
        ),
        IconButton(
          onPressed: _exporting || _visible.isEmpty ? null : _exportPdf,
          tooltip: 'PDF',
          splashRadius: 21,
          icon: _exporting
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppStyles.exportPdf))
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
            decoration: AppInputStyles.decoration(label: 'بحث برقم المرتجع أو الفاتورة أو البائع أو العميل أو الصندوق أو الأصناف'),
          )),
          Row(children: [
            _dateField('من تاريخ', _from, () async {
              final date = await _pickDate(_from);
              if (date != null && mounted) setState(() => _from = date);
              _applyFilters();
            }),
            _dateField('إلى تاريخ', _to, () async {
              final date = await _pickDate(_to);
              if (date != null && mounted) setState(() => _to = date);
              _applyFilters();
            }),
            Expanded(child: AppControlSpacing.wrap(ElevatedButton(
              onPressed: _loading ? null : () {
                setState(() => _showDrafts = !_showDrafts);
                _applyFilters();
              },
              style: AppButtonStyles.primary(AppColors.primary).copyWith(
                minimumSize: const WidgetStatePropertyAll(Size(0, AppButtonStyles.controlHeight)),
              ),
              child: Text(_showDrafts ? 'السجلات' : 'المسودات',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ))),
          ]),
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
                              borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius),
                              border: AppVehicleTableStyles.outerBorder,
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
                                columns: const [
                                  DataColumn(label: Text('#')),
                                  DataColumn(label: Text('رقم الفاتورة')),
                                  DataColumn(label: Text('البائع')),
                                  DataColumn(label: Text('العميل / الصندوق')),
                                  DataColumn(label: Text('النوع')),
                                  DataColumn(label: Text('المرجع')),
                                  DataColumn(label: Text('البيان')),
                                  DataColumn(label: Text('الأصناف')),
                                  DataColumn(label: Text('الكمية')),
                                  DataColumn(label: Text('الإجمالي')),
                                  DataColumn(label: Text('اليوم')),
                                  DataColumn(label: Text('التاريخ')),
                                  DataColumn(label: Text('الوقت')),
                                ],
                                rows: _visible.asMap().entries.map((entry) {
                                  final row = entry.value;
                                  return DataRow(
                                    color: WidgetStatePropertyAll(entry.key.isEven
                                        ? AppVehicleTableStyles.rowBackground
                                        : AppVehicleTableStyles.alternateRowBackground),
                                    onSelectChanged: (_) => Navigator.of(context).pop({
                                      'id': row['id'], 'is_draft': _showDrafts,
                                    }),
                                    cells: [
                                      DataCell(Text(row['code'].toString())),
                                      DataCell(Text((row['sales_code'] ?? '—').toString())),
                                      DataCell(Text((row['employee_name'] ?? '—').toString())),
                                      DataCell(Text((row['account_name'] ?? '—').toString())),
                                      DataCell(Text(row['sale_type'] == 'deferred' ? 'آجل' : 'نقد')),
                                      DataCell(Text((row['reference'] ?? '—').toString())),
                                      DataCell(Text((row['statement'] ?? '—').toString())),
                                      DataCell(Text((row['item_names'] ?? '—').toString())),
                                      DataCell(Text((row['total_quantity'] ?? '—').toString())),
                                      DataCell(Text((row['total_amount'] ?? '—').toString())),
                                      DataCell(Text(_weekdayText(row['date']))),
                                      DataCell(Text(_dateText(row['date']))),
                                      DataCell(Text(_timeText(row['time']))),
                                    ],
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
