import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/accounts_repository.dart';

/// تعرض جميع سجلات نوع الحساب في صفحة مستقلة وتتيح اختيار سجل أو مشاركته PDF.
class AccountTablePage extends StatefulWidget {
  const AccountTablePage({super.key, required this.type});

  final AccountType type;

  @override
  State<AccountTablePage> createState() => _AccountTablePageState();
}

class _AccountTablePageState extends State<AccountTablePage> {
  final _repository = AccountsRepository();
  List<Map<String, Object?>> _records = [];
  bool _loading = true;
  bool _sharing = false;
  bool _exportingExcel = false;
  String? _loadError;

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

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  /// يحمّل السجلات مرتبة بالكود ويعرض أي خطأ في قاعدة البيانات بدلاً من إخفائه.
  Future<void> _loadRecords() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final records = await _repository.all(widget.type);
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Bad state: ', '');
      setState(() {
        _loadError = message;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppMessageDialog.show(
          context: context,
          title: 'تعذر تحميل البيانات',
          message: message,
          confirmText: 'حسناً',
          type: MessageDialogType.danger,
        );
      });
    }
  }

  String _cell(String key, Map<String, Object?> row) {
    final value = row[key];
    if (key == 'status') return value == 'active' ? 'نشط' : 'متوقف';
    if (key == 'expense_type') {
      return value == 'truck' ? 'مصروف شاحنة' : 'مصروف عام';
    }
    if (value == null || value.toString().isEmpty) return '—';
    return value.toString();
  }

  /// يرسم صفحات A4 بصور عالية الدقة حتى تظهر الكتابة العربية بشكل صحيح.
  Future<Uint8List> _createPdf() async {
    const pageWidth = 595.28;
    const pageHeight = 841.89;
    const margin = 24.0;
    const tableTop = 82.0;
    const rowHeight = 29.0;
    const scale = 2.0;
    const availableWidth = pageWidth - margin * 2;
    final columnWidth = availableWidth / _columns.length;
    final rowsPerPage = ((pageHeight - tableTop - margin) / rowHeight).floor() - 1;
    final pageCount = _records.isEmpty ? 1 : (_records.length / rowsPerPage).ceil();
    final document = pw.Document();

    for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
      final first = pageIndex * rowsPerPage;
      final last = (first + rowsPerPage).clamp(0, _records.length).toInt();
      final pageRows = _records.sublist(first, last);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );

      void drawText(String value, double x, double y, double width,
          {double fontSize = 10, ui.Color color = const ui.Color(0xFF263238),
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
        )..layout(maxWidth: width - 6);
        painter.paint(
          canvas,
          ui.Offset(x + (width - painter.width) / 2, y + (rowHeight - painter.height) / 2),
        );
      }

      drawText(
        'جميع سجلات ${widget.type.label}',
        margin,
        24,
        availableWidth,
        fontSize: 18,
        color: const ui.Color(0xFF176B59),
        bold: true,
      );
      drawText(
        'صفحة ${pageIndex + 1} من $pageCount',
        margin,
        49,
        availableWidth,
        fontSize: 9,
        color: const ui.Color(0xFF68757A),
      );

      canvas.drawRect(
        const ui.Rect.fromLTWH(margin, tableTop, availableWidth, rowHeight),
        ui.Paint()..color = const ui.Color(0xFF176B59),
      );
      for (var columnIndex = 0; columnIndex < _columns.length; columnIndex++) {
        final x = pageWidth - margin - (columnIndex + 1) * columnWidth;
        drawText(_columns[columnIndex].$1, x, tableTop, columnWidth,
            fontSize: 9, color: const ui.Color(0xFFFFFFFF), bold: true);
      }

      for (var rowIndex = 0; rowIndex < pageRows.length; rowIndex++) {
        final y = tableTop + rowHeight * (rowIndex + 1);
        canvas.drawRect(
          ui.Rect.fromLTWH(margin, y, availableWidth, rowHeight),
          ui.Paint()
            ..color = rowIndex.isOdd
                ? const ui.Color(0xFFF1F6F4)
                : const ui.Color(0xFFFFFFFF),
        );
        final record = pageRows[rowIndex];
        for (var columnIndex = 0; columnIndex < _columns.length; columnIndex++) {
          final key = _columns[columnIndex].$2;
          final x = pageWidth - margin - (columnIndex + 1) * columnWidth;
          drawText(
            _cell(key, record),
            x,
            y,
            columnWidth,
            fontSize: 8.5,
            color: key == 'status'
                ? (record['status'] == 'active'
                    ? const ui.Color(0xFF218653)
                    : const ui.Color(0xFFC74747))
                : const ui.Color(0xFF263238),
            bold: key == 'status',
          );
        }
      }

      final tableBottom = tableTop + rowHeight * (pageRows.length + 1);
      final linePaint = ui.Paint()
        ..color = const ui.Color(0xFFE0E8E3)
        ..strokeWidth = 0.7
        ..style = ui.PaintingStyle.stroke;
      canvas.drawRect(
        ui.Rect.fromLTWH(margin, tableTop, availableWidth, tableBottom - tableTop),
        linePaint,
      );
      for (var columnIndex = 1; columnIndex < _columns.length; columnIndex++) {
        final x = pageWidth - margin - columnIndex * columnWidth;
        canvas.drawLine(ui.Offset(x, tableTop), ui.Offset(x, tableBottom), linePaint);
      }
      for (var rowIndex = 1; rowIndex <= pageRows.length; rowIndex++) {
        final y = tableTop + rowHeight * rowIndex;
        canvas.drawLine(ui.Offset(margin, y), ui.Offset(pageWidth - margin, y), linePaint);
      }
      if (_records.isEmpty) {
        drawText('لا توجد سجلات', margin, tableTop + rowHeight, availableWidth,
            fontSize: 12, color: const ui.Color(0xFF68757A));
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(
        (pageWidth * scale).round(),
        (pageHeight * scale).round(),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء صورة صفحة PDF');
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(
            pw.MemoryImage(data.buffer.asUint8List()),
            fit: pw.BoxFit.contain,
          ),
        ),
      );
    }
    return document.save();
  }

  /// ينشئ ملف A4 كاملاً ثم يفتحه في واجهة المشاركة بالنظام.
  Future<void> _sharePdf() async {
    if (_loading || _loadError != null || _sharing) return;
    setState(() => _sharing = true);
    try {
      final bytes = await _createPdf();
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'جدول-${widget.type.label}.pdf',
      );
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'تعذرت مشاركة ملف PDF',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }


  /// ينشئ ملف Excel يحتوي عناوين الجدول وجميع السجلات المعروضة ثم يشاركه.
  Future<void> _exportExcel() async {
    if (_loading || _loadError != null || _sharing || _exportingExcel) return;
    setState(() => _exportingExcel = true);
    try {
      final workbook = xl.Excel.createExcel();
      final sheet = workbook['Sheet1'];
      sheet.appendRow(
        _columns.map((column) => xl.TextCellValue(column.$1)).toList(),
      );
      for (final record in _records) {
        sheet.appendRow(
          _columns
              .map((column) => xl.TextCellValue(_cell(column.$2, record)))
              .toList(),
        );
      }

      final bytes = workbook.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final directory = await getTemporaryDirectory();
      final file = File(
        path.join(
          directory.path,
          'جدول-${widget.type.label}-${DateTime.now().millisecondsSinceEpoch}.xlsx',
        ),
      );
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'جدول ${widget.type.label}',
      );
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'تعذر تصدير ملف Excel',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _exportingExcel = false);
    }
  }

  Widget _table() => LayoutBuilder(
        builder: (context, constraints) => Container(
          color: Colors.white,
          width: double.infinity,
          height: double.infinity,
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: DataTable(
                  showCheckboxColumn: false,
                  headingRowHeight: 54,
                  dataRowMinHeight: 58,
                  dataRowMaxHeight: 72,
                  horizontalMargin: 0,
                  columnSpacing: 20,
                  dividerThickness: 0.7,
                  headingRowColor: const WidgetStatePropertyAll(AppColors.primary),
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
                  border: const TableBorder(
                    horizontalInside: BorderSide(color: Color(0xFFE9EEEA), width: 0.7),
                    verticalInside: BorderSide(color: Color(0xFFE9EEEA), width: 0.7),
                  ),
                  columns: _columns.map((column) => DataColumn(label: Text(column.$1))).toList(),
                  rows: _records.asMap().entries.map((entry) {
                    final index = entry.key;
                    final record = entry.value;
                    return DataRow(
                      color: WidgetStatePropertyAll(
                        index.isOdd ? const Color(0xFFF1F6F4) : Colors.white,
                      ),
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
                        if (selected == true) Navigator.of(context).pop(record);
                      },
                    );
                  }).toList(),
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
          backgroundColor: AppColors.pageBackground,
          surfaceTintColor: AppColors.pageBackground,
          elevation: 0,
          title: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              border: Border.all(
                color: AppColors.primary.withValues(alpha: .45),
                width: 1.1,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'جميع سجلات ${widget.type.label}',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          actions: [
            Container(
              margin: const EdgeInsetsDirectional.only(end: 6),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: .45),
                  width: 1.1,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const AppBackButton(),
            ),
            Container(
              margin: const EdgeInsetsDirectional.only(start: 4, end: 6),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: .45),
                  width: 1.1,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: _loading ||
                            _loadError != null ||
                            _sharing ||
                            _exportingExcel
                        ? null
                        : _exportExcel,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: _exportingExcel
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.grid_on_rounded, size: 18),
                    label: const Text(
                      'Excel',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 25,
                    color: AppColors.primary.withValues(alpha: .25),
                  ),
                  TextButton.icon(
                    onPressed: _loading ||
                            _loadError != null ||
                            _sharing ||
                            _exportingExcel
                        ? null
                        : _sharePdf,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: _sharing
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text(
                      'PDF',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: ColoredBox(
          color: AppColors.pageBackground,
          child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 36),
                            const SizedBox(height: 10),
                            Text(_loadError!, textAlign: TextAlign.center),
                            const SizedBox(height: 14),
                            ElevatedButton(onPressed: _loadRecords, child: const Text('إعادة المحاولة')),
                          ],
                        ),
                      ),
                    )
                  : _records.isEmpty
                      ? const Center(child: Text('لا توجد سجلات'))
                      : _table(),
          ),
        ),
      );
}
