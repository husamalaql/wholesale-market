import 'dart:io';
import 'dart:ui' as ui;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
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
import '../../../core/theme/app_toast_styles.dart';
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

  /// ينشئ نسخة PDF مصورة حتى تظهر النصوص العربية واتجاهها كما في الجدول.
  Future<void> _exportPdf() async {
    if (_exporting || _visible.isEmpty) return;
    setState(() => _exporting = true);
    try {
      const pageWidth = 841.89, pageHeight = 595.28, margin = 18.0;
      const tableTop = 72.0, rowHeight = 25.0, scale = 2.0, rowsPerPage = 18;
      final width = pageWidth - margin * 2;
      final headers = _headers;
      final columnWidth = width / headers.length;
      final pageCount = (_visible.length / rowsPerPage).ceil();
      final now = DateTime.now();
      final stamp = now.year.toString() + '/' + now.month.toString().padLeft(2, '0') +
          '/' + now.day.toString().padLeft(2, '0');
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
          text: TextSpan(text: 'تاريخ الطباعة: ' + stamp, style: const TextStyle(
            color: ui.Color(0xFF68757A), fontSize: 8,
          )),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: width * .35);
        datePainter.paint(canvas, const ui.Offset(margin, 25));

        // يرسم إطار الجدول بأبعاد محسوبة وفق عرض الصفحة وهوامشها.
        canvas.drawRect(ui.Rect.fromLTWH(margin, tableTop, width, rowHeight),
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
          final values = _values(rows[index]);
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
          text: TextSpan(text: 'صفحة ' + (page + 1).toString() + ' من ' + pageCount.toString(),
            style: const TextStyle(color: ui.Color(0xFF68757A), fontSize: 8)),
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
      final stampName = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
      await Printing.sharePdf(bytes: await document.save(), filename: _pageTitle + '-' + stampName + '.pdf');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير PDF', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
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
        IconButton(onPressed: _exporting || _visible.isEmpty ? null : _exportPdf,
          tooltip: 'PDF', icon: _exporting
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppStyles.exportPdf))
            : const AppSvgIcon(name: 'file-pdf', color: AppStyles.exportPdf, size: 23)),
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
