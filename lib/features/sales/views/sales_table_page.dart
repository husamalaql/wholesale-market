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

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/sales_repository.dart';

/// يعرض سجل المبيعات أو مسوداتها مع البحث وتصفية الفترة الزمنية.
class SalesTablePage extends StatefulWidget {
  const SalesTablePage({super.key});

  @override
  State<SalesTablePage> createState() => _SalesTablePageState();
}

class _SalesTablePageState extends State<SalesTablePage> {
  final _repository = SalesRepository();
  final _filter = TextEditingController();
  List<Map<String, Object?>> _all = [];
  List<Map<String, Object?>> _drafts = [];
  List<Map<String, Object?>> _visible = [];
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  bool _showDrafts = false;
  bool _loading = true;
  bool _exporting = false;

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

  /// يحمل السجلات المحفوظة والمسودات بصورة مستقلة.
  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _repository.all(),
        _repository.allDrafts(),
      ]);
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
      AppToast.show(context, message: 'تعذر تحميل سجل المبيعات');
    }
  }

  /// يطبق البحث والفترة الزمنية على المصدر المحدد حالياً.
  void _applyFilters() {
    final query = _filter.text.trim().toLowerCase();
    final source = _showDrafts ? _drafts : _all;
    final visible = source.where((row) {
      final haystack = [
        row['code'],
        row['employee_name'],
        row['vehicle_code'],
        row['vehicle_number'],
        row['supplier_name'],
        row['account_name'],
        row['item_names'],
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
    return '${date.year.toString().padLeft(4, '0')}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  /// يعرض يوم البيع مستقلاً عن التاريخ.
  String _weekdayText(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return const ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'][date.weekday - 1];
  }

  /// يعرض الوقت المخزن مستقلاً عن التاريخ بصيغة الساعة والدقيقة.
  String _timeText(Object? value) {
    final text = value?.toString() ?? '';
    final parts = text.split(':');
    if (parts.length < 2) return '—';
    return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
  }

  /// يصدر السجلات الظاهرة حالياً إلى ملف Excel مع احترام البحث والفترة المحددة.
  Future<void> _exportExcel() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    final title = _showDrafts ? 'مسودات تسجيل المبيعات' : 'سجل المبيعات';
    try {
      final workbook = xl.Excel.createExcel();
      final sheet = workbook[title];
      const headers = [
        '#', 'اسم البائع', 'رقم تسجيل المركبة', 'المورد',
        'الحساب (العميل أو الصندوق)', 'الأصناف', 'الكمية', 'الإجمالي',
        'العملة', 'النوع', 'اليوم', 'التاريخ', 'الوقت',
      ];
      sheet.appendRow(headers.map((value) => xl.TextCellValue(value)).toList());
      for (final row in _visible) {
        final deferred = row['sale_type'] == 'deferred';
        final values = [
          row['code'],
          row['employee_name'],
          row['vehicle_code'] == null
              ? '—'
              : '${row['vehicle_code']} - ${row['vehicle_number'] ?? ''}',
          row['supplier_name'],
          row['account_name'],
          row['item_names'],
          AppNumberFormat.format(row['total_quantity']),
          AppNumberFormat.format(row['total_amount']),
          row['currency_symbol'],
          deferred ? 'آجل' : 'نقد',
          _weekdayText(row['date']),
          _dateText(row['date']),
          _timeText(row['time']),
        ];
        sheet.appendRow(values.map((value) =>
            xl.TextCellValue((value ?? '—').toString())).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String()
          .substring(0, 10).replaceAll('-', '');
      final file = File(path.join(dir.path, '$title-$stamp.xlsx'));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: '$title-$stamp');
    } catch (_) {
      if (mounted) {
        AppToast.show(context,
            message: 'تعذر تصدير ملف Excel', type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// يرسم تقرير المبيعات على صفحات A4 أفقية مع دعم اتجاه النص العربي.
  Future<Uint8List> _createPdf() async {
    const pageWidth = 841.89;
    const pageHeight = 595.28;
    const margin = 18.0;
    const tableTop = 72.0;
    const footerTop = 565.0;
    const rowHeight = 25.0;
    const scale = 2.0;
    const availableWidth = pageWidth - margin * 2;
    const columnCount = 13;
    const columnWidth = availableWidth / columnCount;
    const rowsPerPage = 18;
    final pageCount = (_visible.length / rowsPerPage).ceil();
    final now = DateTime.now();
    final stamp = '${now.year.toString().padLeft(4, '0')}/'
        '${now.month.toString().padLeft(2, '0')}/'
        '${now.day.toString().padLeft(2, '0')}';
    final title = _showDrafts ? 'مسودات تسجيل المبيعات' : 'سجل المبيعات';
    const headers = [
      '#', 'اسم البائع', 'رقم تسجيل المركبة', 'المورد',
      'الحساب', 'الأصناف', 'الكمية', 'الإجمالي',
      'العملة', 'النوع', 'اليوم', 'التاريخ', 'الوقت',
    ];
    final document = pw.Document();

    for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
      final pageRows = _visible.skip(pageIndex * rowsPerPage)
          .take(rowsPerPage).toList();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );

      void drawText(String value, double x, double y, double width,
          {double fontSize = 5.8,
          ui.Color color = const ui.Color(0xFF263238),
          bool bold = false}) {
        final painter = TextPainter(
          text: TextSpan(
            text: value,
            style: TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: width - 4);
        painter.paint(canvas, ui.Offset(
          x + (width - painter.width) / 2,
          y + (rowHeight - painter.height) / 2,
        ));
      }

      final titlePainter = TextPainter(
        text: TextSpan(
          text: title,
          style: const TextStyle(
            color: ui.Color(0xFF145C43),
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: availableWidth * .65);
      titlePainter.paint(
        canvas,
        ui.Offset(pageWidth - margin - titlePainter.width, 20),
      );
      final datePainter = TextPainter(
        text: TextSpan(
          text: 'تاريخ الطباعة: $stamp',
          style: const TextStyle(
            color: ui.Color(0xFF68757A),
            fontSize: 8,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: availableWidth * .35);
      datePainter.paint(canvas, const ui.Offset(margin, 25));

      canvas.drawRect(
        const ui.Rect.fromLTWH(margin, tableTop, availableWidth, rowHeight),
        ui.Paint()..color = const ui.Color(0xFF145C43),
      );
      for (var i = 0; i < headers.length; i++) {
        final x = pageWidth - margin - (i + 1) * columnWidth;
        drawText(headers[i], x, tableTop, columnWidth,
            color: const ui.Color(0xFFFFFFFF), bold: true, fontSize: 5.4);
      }

      for (var rowIndex = 0; rowIndex < pageRows.length; rowIndex++) {
        final row = pageRows[rowIndex];
        final y = tableTop + rowHeight * (rowIndex + 1);
        canvas.drawRect(
          ui.Rect.fromLTWH(margin, y, availableWidth, rowHeight),
          ui.Paint()
            ..color = rowIndex.isOdd
                ? const ui.Color(0xFFF1F6F4)
                : const ui.Color(0xFFFFFFFF),
        );
        final deferred = row['sale_type'] == 'deferred';
        final values = [
          row['code'],
          row['employee_name'],
          row['vehicle_code'] == null
              ? '—'
              : '${row['vehicle_code']} - ${row['vehicle_number'] ?? ''}',
          row['supplier_name'],
          row['account_name'],
          row['item_names'],
          AppNumberFormat.format(row['total_quantity']),
          AppNumberFormat.format(row['total_amount']),
          row['currency_symbol'],
          deferred ? 'آجل' : 'نقد',
          _weekdayText(row['date']),
          _dateText(row['date']),
          _timeText(row['time']),
        ];
        for (var i = 0; i < values.length; i++) {
          final x = pageWidth - margin - (i + 1) * columnWidth;
          drawText((values[i] ?? '—').toString(), x, y, columnWidth);
        }
      }

      final bottom = tableTop + rowHeight * (pageRows.length + 1);
      final line = ui.Paint()
        ..color = const ui.Color(0xFFDCE5DF)
        ..strokeWidth = .6
        ..style = ui.PaintingStyle.stroke;
      canvas.drawRect(
        ui.Rect.fromLTWH(margin, tableTop, availableWidth, bottom - tableTop),
        line,
      );
      for (var i = 1; i < columnCount; i++) {
        final x = pageWidth - margin - i * columnWidth;
        canvas.drawLine(ui.Offset(x, tableTop), ui.Offset(x, bottom), line);
      }
      final footer = TextPainter(
        text: TextSpan(
          text: 'صفحة ${pageIndex + 1} من $pageCount',
          style: const TextStyle(
            color: ui.Color(0xFF68757A),
            fontSize: 8,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: availableWidth);
      footer.paint(canvas, const ui.Offset(margin, footerTop - 10));

      final picture = recorder.endRecording();
      final image = await picture.toImage(
        (pageWidth * scale).round(),
        (pageHeight * scale).round(),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء صورة صفحة PDF');
      document.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(
          pw.MemoryImage(data.buffer.asUint8List()),
          fit: pw.BoxFit.contain,
        ),
      ));
    }
    return document.save();
  }

  /// يشارك ملف PDF للسجلات الظاهرة مع الاحتفاظ بفلاتر الصفحة الحالية.
  Future<void> _exportPdf() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    final title = _showDrafts ? 'مسودات تسجيل المبيعات' : 'سجل المبيعات';
    try {
      final bytes = await _createPdf();
      final now = DateTime.now();
      final stamp = '${now.year.toString().padLeft(4, '0')}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}';
      await Printing.sharePdf(
        bytes: bytes,
        filename: '$title-$stamp.pdf',
      );
    } catch (_) {
      if (mounted) {
        AppToast.show(context,
            message: 'تعذر تصدير ملف PDF', type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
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
          title: Text(_showDrafts ? 'مسودات تسجيل المبيعات' : 'سجل المبيعات'),
          actions: [
            IconButton(
              onPressed: _exporting || _visible.isEmpty ? null : _exportExcel,
              tooltip: 'Excel',
              splashRadius: 21,
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppStyles.exportExcel,
                      ),
                    )
                  : const AppSvgIcon(
                      name: 'file-excel',
                      color: AppStyles.exportExcel,
                      size: 23,
                    ),
            ),
            IconButton(
              onPressed: _exporting || _visible.isEmpty ? null : _exportPdf,
              tooltip: 'PDF',
              splashRadius: 21,
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppStyles.exportPdf,
                      ),
                    )
                  : const AppSvgIcon(
                      name: 'file-pdf',
                      color: AppStyles.exportPdf,
                      size: 23,
                    ),
            ),
            const AppBackButton(),
          ],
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
                      label: 'بحث برقم التسجيل أو البائع أو المورد أو الحساب أو الصنف',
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
                    Expanded(
                      child: AppControlSpacing.wrap(
                        ElevatedButton(
                          onPressed: _loading ? null : _toggleSource,
                          style: AppButtonStyles.primary(
                            AppColors.primary,
                            pressedColor: AppColors.primaryPressed,
                          ).copyWith(
                            minimumSize: const WidgetStatePropertyAll(
                              Size(0, AppButtonStyles.controlHeight),
                            ),
                          ),
                          child: Text(
                            _showDrafts ? 'السجلات' : 'المسودات',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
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
                                        DataColumn(label: Text('اسم البائع')),
                                        DataColumn(label: Text('رقم تسجيل المركبة')),
                                        DataColumn(label: Text('المورد')),
                                        DataColumn(label: Text('الحساب (العميل أو الصندوق)')),
                                        DataColumn(label: Text('الأصناف')),
                                        DataColumn(label: Text('الكمية')),
                                        DataColumn(label: Text('الإجمالي')),
                                        DataColumn(label: Text('العملة')),
                                        DataColumn(label: Text('النوع')),
                                        DataColumn(label: Text('اليوم')),
                                        DataColumn(label: Text('التاريخ')),
                                        DataColumn(label: Text('الوقت')),
                                      ],
                                      rows: _visible.asMap().entries.map((entry) {
                                        final row = entry.value;
                                        final deferred = row['sale_type'] == 'deferred';
                                        return DataRow(
                                          color: WidgetStatePropertyAll(
                                            entry.key.isEven
                                                ? AppVehicleTableStyles.rowBackground
                                                : AppVehicleTableStyles.alternateRowBackground,
                                          ),
                                          onSelectChanged: (_) =>
                                              Navigator.of(context).pop({
                                            'id': row['id'],
                                            'is_draft': _showDrafts,
                                          }),
                                          cells: [
                                            DataCell(Text(row['code'].toString())),
                                            DataCell(Text((row['employee_name'] ?? '—').toString())),
                                            DataCell(Text(
                                              row['vehicle_code'] == null
                                                  ? '—'
                                                  : '${row['vehicle_code']} - ${row['vehicle_number'] ?? ''}',
                                            )),
                                            DataCell(Text((row['supplier_name'] ?? '—').toString())),
                                            DataCell(Text((row['account_name'] ?? '—').toString())),
                                            DataCell(Text((row['item_names'] ?? '—').toString())),
                                            DataCell(Text(AppNumberFormat.format(row['total_quantity']))),
                                            DataCell(Text(AppNumberFormat.format(row['total_amount']))),
                                            DataCell(Text((row['currency_symbol'] ?? '—').toString())),
                                            DataCell(Text(
                                              deferred ? 'آجل' : 'نقد',
                                              style: TextStyle(
                                                color: deferred ? AppColors.error : AppColors.success,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            )),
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
              ],
            ),
          ),
        ),
      );
}
