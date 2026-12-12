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
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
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

  /// يحدد الاسم الجمعي المستخدم في عنوان التقرير وملفات التصدير.
  String get _reportTitle {
    const titles = <String, String>{
      'customers': 'سجل العملاء', 'suppliers': 'سجل الموردين',
      'items': 'سجل الأصناف', 'cash_boxes': 'سجل الصناديق',
      'employees': 'سجل الموظفين', 'revenues': 'سجل الإيرادات',
      'expenses': 'سجل المصروفات', 'warehouses': 'سجل المخازن',
      'currencies': 'سجل العملات',
    };
    return titles[widget.type.table] ?? 'سجل ${widget.type.label}';
  }

  /// ينشئ اسماً موحداً لملفي PDF وExcel حسب تاريخ المشاركة.
  String _exportFileName(DateTime date) {
    final stamp = '${date.year.toString().padLeft(4, '0')}'
        '${date.month.toString().padLeft(2, '0')}'
        '${date.day.toString().padLeft(2, '0')}';
    return '$_reportTitle-$stamp';
  }

  /// يرسم صفحات A4 بصور عالية الدقة حتى تظهر الكتابة العربية بشكل صحيح.
  Future<Uint8List> _createPdf(DateTime printDate) async {
    const pageWidth = 595.28;
    const pageHeight = 841.89;
    const margin = 24.0;
    const tableTop = 84.0;
    const footerTop = 790.0;
    const rowHeight = 29.0;
    const scale = 2.0;
    const availableWidth = pageWidth - margin * 2;
    final columnWidth = availableWidth / _columns.length;
    final rowsPerPage = ((footerTop - tableTop) / rowHeight).floor() - 1;
    final pageCount = _records.isEmpty ? 1 : (_records.length / rowsPerPage).ceil();
    final printDateText = '${printDate.year.toString().padLeft(4, '0')}/'
        '${printDate.month.toString().padLeft(2, '0')}/'
        '${printDate.day.toString().padLeft(2, '0')}';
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
          bool bold = false, TextAlign textAlign = TextAlign.center}) {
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
          textAlign: textAlign,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: width - 6);
        painter.paint(
          canvas,
          ui.Offset(x + (width - painter.width) / 2, y + (rowHeight - painter.height) / 2),
        );
      }

      // يعرض عنوان السجل يميناً وتاريخ الطباعة يساراً في سطر واحد.
      drawText(
        _reportTitle,
        margin,
        22,
        availableWidth,
        fontSize: 19,
        color: const ui.Color(0xFF176B59),
        bold: true,
        textAlign: TextAlign.right,
      );
      drawText(
        'تاريخ الطباعة: $printDateText',
        margin,
        22,
        availableWidth,
        fontSize: 9,
        color: const ui.Color(0xFF68757A),
        textAlign: TextAlign.left,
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

      final footerPaint = ui.Paint()
        ..color = const ui.Color(0xFFD8E4DD)
        ..strokeWidth = 0.8;
      canvas.drawLine(
        const ui.Offset(margin, footerTop),
        const ui.Offset(pageWidth - margin, footerTop),
        footerPaint,
      );
      drawText(
        'صفحة ${pageIndex + 1} من $pageCount',
        margin,
        footerTop + 8,
        availableWidth,
        fontSize: 9,
        color: const ui.Color(0xFF68736D),
      );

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
    if (_loading || _loadError != null || _sharing || _exportingExcel) return;
    setState(() => _sharing = true);
    try {
      final now = DateTime.now();
      final bytes = await _createPdf(now);
      await Printing.sharePdf(
        bytes: bytes,
        filename: '${_exportFileName(now)}.pdf',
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
      final now = DateTime.now();
      final fileName = _exportFileName(now);
      final directory = await getTemporaryDirectory();
      final file = File(path.join(directory.path, '$fileName.xlsx'));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: fileName,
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

  /// يحدد عرضاً ثابتاً لكل عمود ويوسع عمود الاسم لملء الشاشة عند الحاجة.
  Widget _table(double availableWidth) {
    const columnWidths = <String, double>{
      'code': 58,
      'name': 132,
      'phone': 100,
      'address': 116,
      'reference': 104,
      'unit': 76,
      'expense_type': 112,
      'symbol': 72,
      'exchange_rate': 92,
      'status': 66,
    };
    final widths = _columns
        .map((column) => columnWidths[column.$2] ?? 92)
        .toList();
    final baseWidth = widths.fold<double>(0, (sum, width) => sum + width);
    final extraWidth =
        (availableWidth - baseWidth).clamp(0.0, double.infinity).toDouble();
    final nameIndex = _columns.indexWhere((column) => column.$2 == 'name');
    if (nameIndex >= 0) widths[nameIndex] += extraWidth;
    final tableWidth = widths.fold<double>(0, (sum, width) => sum + width);

    Widget cellText(String value, double width, {bool centered = false}) =>
        SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Text(
              value,
              textDirection: TextDirection.rtl,
              textAlign: centered ? TextAlign.center : TextAlign.start,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Container(
          width: tableWidth,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFDCE5DF)),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: AppColors.primary,
                height: 40,
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    for (var i = 0; i < _columns.length; i++)
                      SizedBox(
                        width: widths[i],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          child: Text(
                            _columns[i].$1,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (final rowEntry in _records.asMap().entries)
                Material(
                  color: rowEntry.key.isOdd
                      ? const Color(0xFFF1F6F4)
                      : Colors.white,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(rowEntry.value),
                    child: Container(
                      height: 39,
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Color(0xFFE9EEEA),
                            width: 0.65,
                          ),
                        ),
                      ),
                      child: Row(
                        textDirection: TextDirection.rtl,
                        children: [
                          for (var columnIndex = 0;
                              columnIndex < _columns.length;
                              columnIndex++)
                            if (_columns[columnIndex].$2 == 'status')
                              SizedBox(
                                width: widths[columnIndex],
                                child: Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: Checkbox(
                                      value: rowEntry.value['status'] == 'active',
                                      onChanged: null,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                      checkColor: Colors.white,
                                      side: BorderSide(
                                        color: rowEntry.value['status'] == 'active'
                                            ? AppColors.success
                                            : AppColors.error,
                                        width: 1.5,
                                      ),
                                      fillColor: WidgetStatePropertyAll(
                                        rowEntry.value['status'] == 'active'
                                            ? AppColors.success
                                            : Colors.transparent,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else
                              cellText(
                                _cell(
                                  _columns[columnIndex].$2,
                                  rowEntry.value,
                                ),
                                widths[columnIndex],
                                centered: _columns[columnIndex].$2 == 'code',
                              ),
                        ],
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: false,
          backgroundColor: AppColors.pageBackground,
          surfaceTintColor: AppColors.pageBackground,
          elevation: 0,
          title: null,
          actions: [
            TextButton.icon(
              onPressed: _loading || _loadError != null || _sharing || _exportingExcel ? null : _exportExcel,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF16834A),
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              icon: _exportingExcel
                  ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                  : const AppSvgIcon(name: 'file-excel', size: 21, color: Color(0xFF16834A), useColorFilter: false),
              label: const Text('Excel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            TextButton.icon(
              onPressed: _loading || _loadError != null || _sharing || _exportingExcel ? null : _sharePdf,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFD32F2F),
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              icon: _sharing
                  ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                  : const AppSvgIcon(name: 'file-pdf', size: 21, color: Color(0xFFD32F2F), useColorFilter: false),
              label: const Text('PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            const AppBackButton(),
          ],
        ),
        body: ColoredBox(
          color: AppColors.pageBackground,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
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
                          : LayoutBuilder(
                              builder: (context, constraints) =>
                                  _table(constraints.maxWidth),
                            ),
            ),
          ),
        ),
      );
}
