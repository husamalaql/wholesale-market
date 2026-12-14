import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/vehicles_repository.dart';
import 'vehicle_table_page.dart';

/// تعرض نموذج تسجيل المركبة وأصنافها، وتدعم الحفظ والتعديل والحذف.
class VehicleEntryPage extends StatefulWidget {
  const VehicleEntryPage({super.key});

  @override
  State<VehicleEntryPage> createState() => _VehicleEntryPageState();
}

class _VehicleEntryPageState extends State<VehicleEntryPage> {
  final _repository = VehiclesRepository();
  final _formKey = GlobalKey<FormState>();
  final _vehicleNumber = TextEditingController();
  // يحتفظ بنص المورد المعروض أثناء البحث والاختيار.
  final _supplierSearch = TextEditingController();
  final _driverName = TextEditingController();
  final _reference = TextEditingController();
  final _statement = TextEditingController();
  final _quantity = TextEditingController();
  final _sellingPrice = TextEditingController();

  Map<String, List<Map<String, Object?>>> _lookups = {};
  List<Map<String, Object?>> _vehicleItems = [];
  // يحتفظ بالسجلات مرتبة حسب رقم التسجيل لتسهيل التنقل بينها.
  List<Map<String, Object?>> _records = [];
  String? _supplierId;
  String? _currencyId;
  String? _warehouseId;
  String? _itemId;
  String? _recordId;
  int? _code;
  DateTime _date = DateTime.now();
  bool _loading = true;
  bool _busy = false;
  bool _sharingPdf = false;

  // مقاسات موحدة لعناصر نموذج تسجيل المركبة والمسافات بينها.
  static const double _horizontalPadding = 6;
  static const double _verticalPadding = 12;
  static const double _controlFontSize = 16;
  static const double _horizontalGap = 0.6;
  static const double _verticalGap = 1.2;

  bool get _editing => _recordId != null;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    for (final controller in [
      _vehicleNumber, _supplierSearch, _driverName, _reference, _statement,
      _quantity, _sellingPrice,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final results = await Future.wait([
        _repository.lookups(),
        _repository.nextCode(),
        _repository.lastSelections(),
        _repository.all(),
      ]);
      if (!mounted) return;
      final lookups = results[0] as Map<String, List<Map<String, Object?>>>;
      final saved = results[2] as Map<String, Object?>;
      setState(() {
        _lookups = lookups;
        _code = results[1] as int;
        _currencyId = _validSelection(lookups['currencies']!, saved['vehicle_last_currency_id'] as String?);
        _warehouseId = _validSelection(lookups['warehouses']!, saved['vehicle_last_warehouse_id'] as String?);
        _records = results[3] as List<Map<String, Object?>>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'تعذر تحميل بيانات التسجيل', type: ToastType.error);
    }
  }

  String? _validSelection(List<Map<String, Object?>> values, String? preferred) {
    if (preferred != null && values.any((row) => row['id'] == preferred)) return preferred;
    return values.isEmpty ? null : values.first['id'] as String;
  }

  Future<void> _newRecord() async {
    setState(() {
      _recordId = null;
      _vehicleItems = [];
      _supplierId = null;
      _itemId = null;
      _date = DateTime.now();
      _vehicleNumber.clear();
      _driverName.clear();
      _reference.clear();
      _statement.clear();
      _quantity.clear();
      _sellingPrice.clear();
      _loading = true;
    });
    try {
      final values = await Future.wait([_repository.nextCode(), _repository.lastSelections(), _repository.all()]);
      if (!mounted) return;
      final saved = values[1] as Map<String, Object?>;
      setState(() {
        _code = values[0] as int;
        _currencyId = _validSelection(_lookups['currencies']!, saved['vehicle_last_currency_id'] as String?);
        _warehouseId = _validSelection(_lookups['warehouses']!, saved['vehicle_last_warehouse_id'] as String?);
        _records = values[2] as List<Map<String, Object?>>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _addItem() {
    if (_itemId == null || _quantity.text.trim().isEmpty || _sellingPrice.text.trim().isEmpty) {
      AppToast.show(context, message: 'حدد الصنف والكمية وسعر البيع', type: ToastType.error);
      return;
    }
    final quantity = double.tryParse(_quantity.text.trim());
    final price = double.tryParse(_sellingPrice.text.trim());
    if (quantity == null || quantity <= 0 || price == null || price < 0) {
      AppToast.show(context, message: 'أدخل كمية وسعر بيع صحيحين', type: ToastType.error);
      return;
    }
    final item = _lookups['items']!.firstWhere((row) => row['id'] == _itemId);
    setState(() {
      _vehicleItems.add({
        'item_id': _itemId,
        'item_name': item['name'],
        'item_unit': item['unit'],
        'quantity': quantity,
        'selling_price': price,
      });
      _itemId = null;
      _quantity.clear();
      _sellingPrice.clear();
    });
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    if (_vehicleItems.isEmpty) {
      AppToast.show(context, message: 'أضف صنفاً واحداً على الأقل', type: ToastType.error);
      return;
    }
    setState(() => _busy = true);
    try {
      await _repository.save(
        id: _recordId,
        code: _code,
        supplierId: _supplierId!,
        vehicleNumber: _vehicleNumber.text,
        driverName: _driverName.text,
        reference: _reference.text,
        statement: _statement.text,
        date: _date,
        currencyId: _currencyId!,
        warehouseId: _warehouseId!,
        items: _vehicleItems,
      );
      if (!mounted) return;
      AppToast.show(context,
          message: _editing ? 'تم تعديل تسجيل المركبة بنجاح' : 'تم حفظ تسجيل المركبة بنجاح',
          type: ToastType.success);
      await _newRecord();
    } catch (error) {
      if (!mounted) return;
      AppToast.show(context,
          message: error.toString().replaceFirst('Bad state: ', ''),
          type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHistory() async {
    if (_busy) return;
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => const VehicleTablePage()),
    );
    if (!mounted || selected == null) return;
    await _loadRecord(selected['id'] as String);
  }

  Future<void> _loadRecord(String id) async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([_repository.byId(id), _repository.all()]);
      final record = results[0] as Map<String, Object?>?;
      if (!mounted || record == null) return;
      setState(() {
        _recordId = record['id'] as String;
        _code = record['code'] as int;
        _supplierId = record['supplier_id'] as String;
        _supplierSearch.text = _supplierDisplay(_supplierId);
        _vehicleNumber.text = record['vehicle_number'] as String? ?? '';
        _driverName.text = record['driver_name'] as String? ?? '';
        _reference.text = record['reference'] as String? ?? '';
        _statement.text = record['statement'] as String? ?? '';
        _currencyId = record['currency_id'] as String;
        _warehouseId = record['warehouse_id'] as String;
        _date = DateTime.tryParse(record['date'] as String? ?? '') ?? DateTime.now();
        _vehicleItems = List<Map<String, Object?>>.from(record['items'] as List);
        _records = results[1] as List<Map<String, Object?>>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل تسجيل المركبة', type: ToastType.error);
      }
    }
  }

  int get _currentRecordIndex => _records.indexWhere((row) => row['id'] == _recordId);

  bool get _canMovePrevious {
    final index = _currentRecordIndex;
    return _editing && index >= 0 && index < _records.length - 1;
  }

  bool get _canMoveNext => _editing && _currentRecordIndex > 0;

  // ينتقل بين التسجيلات المحفوظة بحسب تسلسل رقم التسجيل.
  Future<void> _navigateRecord({required bool forward}) async {
    if (_busy || !_editing) return;
    final index = _currentRecordIndex;
    final targetIndex = index + (forward ? -1 : 1);
    if (index < 0 || targetIndex < 0 || targetIndex >= _records.length) return;
    await _loadRecord(_records[targetIndex]['id'] as String);
  }

  Future<void> _delete() async {
    final id = _recordId;
    if (id == null || _busy) return;
    final accepted = await AppMessageDialog.show(
      context: context,
      title: 'حذف تسجيل المركبة',
      message: 'هل تريد حذف تسجيل المركبة وأصنافها؟',
      confirmText: 'حذف',
      cancelText: 'إلغاء',
      type: MessageDialogType.danger,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repository.delete(id);
      if (!mounted) return;
      AppToast.show(context, message: 'تم حذف التسجيل بنجاح', type: ToastType.success);
      await _newRecord();
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر حذف تسجيل المركبة', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // يعرض اسم المورد وهاتفه ويبحث في الحقلين معاً قبل اعتماد معرّف المورد.
  String _supplierDisplay(String? id) {
    final rows = _lookups['suppliers'] ?? const <Map<String, Object?>>[];
    for (final row in rows) {
      if (row['id'] == id) {
        final phone = (row['phone'] ?? '').toString().trim();
        return phone.isEmpty ? row['name'].toString() : '${row['name']} - $phone';
      }
    }
    return '';
  }

  InputDecoration _compactDecoration(String label) =>
      AppInputStyles.decoration(label: label).copyWith(
        isDense: true,
        constraints: const BoxConstraints.tightFor(height: AppInputStyles.fieldHeight),
        contentPadding: const EdgeInsets.symmetric(horizontal: _horizontalPadding, vertical: _verticalPadding),
        labelStyle: const TextStyle(color: Color(0xFF8A9690), fontSize: _controlFontSize, fontWeight: FontWeight.w400),
        hintStyle: const TextStyle(color: Color(0xFFB8C2BC), fontSize: _controlFontSize),
      );

  Widget _recordCodeField() => SizedBox(
        width: 76,
        height: AppInputStyles.fieldHeight,
        child: InputDecorator(
          isFocused: false,
          decoration: _compactDecoration('').copyWith(
            labelText: null,
            floatingLabelBehavior: FloatingLabelBehavior.never,
          ),
          child: Center(
            child: Text(_code?.toString() ?? '—', style: AppInputStyles.inputText.copyWith(fontSize: _controlFontSize)),
          ),
        ),
      );

  /// يعرض زري التنقل خارج مربع رقم التسجيل وبأيقونة زاوية معكوسة.
  Widget _recordNavigationButton({required bool forward}) {
    final enabled = forward ? _canMoveNext : _canMovePrevious;
    return SizedBox(
      width: 36,
      height: AppInputStyles.fieldHeight,
      child: Tooltip(
        message: forward ? 'التسجيل التالي' : 'التسجيل السابق',
        child: OutlinedButton(
          onPressed: enabled && !_busy
              ? () => _navigateRecord(forward: forward)
              : null,
          style: AppButtonStyles.outlined(
            foregroundColor: AppColors.primary,
            backgroundColor: const Color(0xFFF1F4F2),
          ).copyWith(
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: _horizontalPadding, vertical: _verticalPadding)),
            minimumSize: const WidgetStatePropertyAll(Size(0, AppInputStyles.fieldHeight)),
            fixedSize: const WidgetStatePropertyAll(Size.fromHeight(AppInputStyles.fieldHeight)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Transform.flip(
            flipX: !forward,
            child: const AppSvgIcon(name: 'angle', size: 19, color: AppColors.primary),
          ),
        ),
      ),
    );
  }

  Widget _supplierAutocomplete() => Padding(
    padding: const EdgeInsets.only(bottom: _verticalGap),
    child: SizedBox(
    height: AppInputStyles.fieldHeight,
    child: Autocomplete<String>(
      key: ValueKey(_supplierId),
      initialValue: TextEditingValue(text: _supplierDisplay(_supplierId)),
      displayStringForOption: _supplierDisplay,
      optionsBuilder: (value) {
        final query = value.text.trim().toLowerCase();
        if (query.isEmpty) return const Iterable<String>.empty();
        return (_lookups['suppliers'] ?? const <Map<String, Object?>>[])
            .where((row) {
              final name = (row['name'] ?? '').toString().toLowerCase();
              final phone = (row['phone'] ?? '').toString().toLowerCase();
              return name.contains(query) || phone.contains(query);
            })
            .map((row) => row['id'] as String);
      },
      onSelected: (id) => setState(() => _supplierId = id),
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: _compactDecoration('المورد'),
          style: AppInputStyles.inputText.copyWith(fontSize: _controlFontSize),
          onChanged: (_) {
            if (_supplierId != null) _supplierId = null;
          },
          validator: (_) => _supplierId == null ? 'اختر المورد' : null,
        );
      },
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topRight,
        child: Material(
          color: Colors.white,
          elevation: 8,
          borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: options.map((id) => ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                hoverColor: AppColors.primary.withValues(alpha: .08),
                title: Text(_supplierDisplay(id), style: const TextStyle(
                  color: Color(0xFF202824), fontSize: _controlFontSize, fontWeight: FontWeight.w600,
                )),
                onTap: () => onSelected(id),
              )).toList(),
            ),
          ),
        ),
      ),
    ),
    ),
  );

  Widget _dropdown({
    required String label,
    required String? value,
    required List<Map<String, Object?>> rows,
    required ValueChanged<String?> onChanged,
    bool currency = false,
  }) => Padding(
        padding: const EdgeInsets.only(bottom: _verticalGap),
        child: SizedBox(
        height: AppInputStyles.fieldHeight,
        child: DropdownButtonFormField<String>(
          initialValue: rows.any((row) => row['id'] == value) ? value : null,
          isExpanded: true,
          icon: const SizedBox.shrink(),
          iconSize: 0,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
          elevation: 8,
          menuMaxHeight: 260,
          decoration: _compactDecoration(label),
          style: const TextStyle(color: Color(0xFF202824), fontSize: _controlFontSize, fontWeight: FontWeight.w700),
          items: rows.map((row) => DropdownMenuItem<String>(
            value: row['id'] as String,
            child: Text(
              currency ? '${row['name']} - ${row['symbol'] ?? ''}' : row['name'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.rtl,
            ),
          )).toList(),
          selectedItemBuilder: currency
              ? (context) => rows.map((row) => Align(
                    alignment: Alignment.centerRight,
                    child: Text((row['symbol'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  )).toList()
              : null,
          onChanged: onChanged,
          validator: (selected) => selected == null ? 'اختر $label' : null,
        ),
        ),
      );

  Widget _dateField() {
    final dateText =
        '${_date.year.toString().padLeft(4, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: _verticalGap),
      child: IntrinsicWidth(
        child: SizedBox(
          height: AppInputStyles.fieldHeight,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
            onTap: () async {
              final selected = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (selected != null) setState(() => _date = selected);
            },
            child: InputDecorator(
              decoration: _compactDecoration('').copyWith(
                labelText: null,
                floatingLabelBehavior: FloatingLabelBehavior.never,
              ),
              child: Text(
                dateText,
                textDirection: TextDirection.ltr,
                style: AppInputStyles.inputText.copyWith(
                  fontSize: _controlFontSize,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(String label, String icon, Color color, VoidCallback? action) =>
      SizedBox(
        height: AppInputStyles.fieldHeight,
        child: ElevatedButton.icon(
          onPressed: action,
          icon: AppSvgIcon(name: icon, color: Colors.white, size: 18),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: _controlFontSize, fontWeight: FontWeight.w700),
          ),
          style: AppButtonStyles.primary(color).copyWith(
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: _horizontalPadding, vertical: _verticalPadding)),
            minimumSize: const WidgetStatePropertyAll(Size(0, AppInputStyles.fieldHeight)),
            fixedSize: const WidgetStatePropertyAll(Size.fromHeight(AppInputStyles.fieldHeight)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );

  Future<void> _sharePdf() async {
    if (_loading || _sharingPdf || _code == null) return;
    setState(() => _sharingPdf = true);
    try {
      const width = 595.28;
      const height = 841.89;
      const scale = 2.0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, width, height),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      var y = 38.0;
      void draw(String text, {double fontSize = 13, bool bold = false}) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: TextStyle(
            color: const ui.Color(0xFF263238), fontSize: fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: width - 64);
        painter.paint(canvas, ui.Offset(width - 32 - painter.width, y));
        y += painter.height + 13;
      }
      draw('تسجيل المركبة رقم $_code', fontSize: 20, bold: true);
      draw('تاريخ التسجيل: ${_date.toString().split(' ').first}');
      draw('المورد: ${_selectedName('suppliers', _supplierId)}');
      draw('رقم المركبة: ${_vehicleNumber.text}');
      draw('اسم السائق: ${_driverName.text}');
      draw('المرجع: ${_reference.text}');
      draw('البيان: ${_statement.text}');
      draw('المخزن: ${_selectedName('warehouses', _warehouseId)}');
      draw('العملة: ${_selectedName('currencies', _currencyId)}');
      y += 8;
      draw('الأصناف', fontSize: 16, bold: true);
      for (var i = 0; i < _vehicleItems.length; i++) {
        final item = _vehicleItems[i];
        draw('${i + 1}. ${item['item_name']} — الكمية: ${item['quantity']} — سعر البيع: ${item['selling_price']}');
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage((width * scale).round(), (height * scale).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر إنشاء ملف PDF');
      final document = pw.Document();
      document.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(data.buffer.asUint8List()), fit: pw.BoxFit.contain),
      ));
      await Printing.sharePdf(bytes: await document.save(), filename: 'تسجيل-المركبة-$_code.pdf');
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تصدير ملف PDF', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _sharingPdf = false);
    }
  }

  String _selectedName(String key, String? id) {
    final rows = _lookups[key] ?? const <Map<String, Object?>>[];
    for (final row in rows) {
      if (row['id'] == id) return row['name'] as String? ?? '—';
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      centerTitle: true,
      title: const Text('تسجيل المركبات'),
      actions: [
        IconButton(
          onPressed: _loading || _sharingPdf ? null : _sharePdf,
          tooltip: 'PDF',
          icon: _sharingPdf
              ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2))
              : const AppSvgIcon(name: 'file-pdf', color: Color(0xFFD32F2F), size: 23, useColorFilter: false),
        ),
        const AppBackButton(),
      ],
    ),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(_horizontalGap, _verticalGap, _horizontalGap, _verticalGap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _action(_editing ? 'تعديل' : 'حفظ', _editing ? 'pencil' : 'save', AppColors.primary, _busy ? null : _save)),
                  const SizedBox(width: _horizontalGap),
                  Expanded(child: _action('السجل', 'table', const Color(0xFF287C83), _busy ? null : _openHistory)),
                  const SizedBox(width: _horizontalGap),
                  Expanded(child: _action('حذف', 'trash', AppColors.error, _busy || !_editing ? null : _delete)),
                  const SizedBox(width: _horizontalGap),
                  Expanded(child: _action('جديد', 'plus', const Color(0xFF9A6A20), _busy ? null : _newRecord)),
                ],
              ),
              const SizedBox(height: _verticalGap),
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      textDirection: TextDirection.ltr,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _dateField(),
                        const Spacer(),
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _recordNavigationButton(forward: true),
                              const SizedBox(width: _horizontalGap),
                              _recordCodeField(),
                              const SizedBox(width: _horizontalGap),
                              _recordNavigationButton(forward: false),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: _supplierAutocomplete()),
                        const SizedBox(width: _horizontalGap),
                        Expanded(flex: 1, child: _dropdown(
                          label: 'العملة', value: _currencyId,
                          rows: _lookups['currencies'] ?? [], currency: true,
                          onChanged: (v) => setState(() => _currencyId = v),
                        )),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _field(_vehicleNumber, 'رقم المركبة', required: true)),
                        const SizedBox(width: _horizontalGap),
                        Expanded(flex: 3, child: _field(_driverName, 'اسم السائق', required: true)),
                        const SizedBox(width: _horizontalGap),
                        Expanded(flex: 2, child: _field(_reference, 'المرجع')),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: _field(_statement, 'البيان')),
                        const SizedBox(width: _horizontalGap),
                        Expanded(flex: 2, child: _dropdown(
                          label: 'المخزن', value: _warehouseId,
                          rows: _lookups['warehouses'] ?? [],
                          onChanged: (v) => setState(() => _warehouseId = v),
                        )),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: _verticalGap),
              const Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.only(bottom: _verticalGap),
                  child: Text('إضافة الأصناف', style: TextStyle(
                    color: AppColors.primary, fontSize: 14, fontWeight: FontWeight.w800,
                  )),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: _dropdown(
                    label: 'الصنف', value: _itemId, rows: _lookups['items'] ?? [],
                    onChanged: (v) => setState(() => _itemId = v),
                  )),
                  const SizedBox(width: _horizontalGap),
                  Expanded(flex: 2, child: _field(_quantity, 'الكمية', keyboardType: TextInputType.number)),
                  const SizedBox(width: _horizontalGap),
                  Expanded(flex: 3, child: _field(_sellingPrice, 'سعر البيع', keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                  const SizedBox(width: _horizontalGap),
                  SizedBox(
                      width: 43,
                      height: AppInputStyles.fieldHeight,
                      child: ElevatedButton(
                        onPressed: _busy ? null : _addItem,
                        style: AppButtonStyles.primary(const Color(0xFF176B59)).copyWith(
                          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: _horizontalPadding, vertical: _verticalPadding)),
                          minimumSize: const WidgetStatePropertyAll(Size(0, AppInputStyles.fieldHeight)),
                          fixedSize: const WidgetStatePropertyAll(Size.fromHeight(AppInputStyles.fieldHeight)),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const AppSvgIcon(name: 'plus', color: Colors.white, size: 21),
                      ),
                  ),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFF64766C), width: 1.8),
                  borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
                ),
                clipBehavior: Clip.antiAlias,
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Column(
                    children: [
                      Container(
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE6EEE9),
                          border: Border(
                            bottom: BorderSide(color: Color(0xFF82958A), width: 1.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(child: _tableHeaderCell('الصنف')),
                            _tableHeaderCell('الكمية', width: 66, withDivider: true),
                            _tableHeaderCell('سعر البيع', width: 90, withDivider: true),
                            _tableHeaderCell('حذف', width: 38, withDivider: true),
                          ],
                        ),
                      ),
                      if (_vehicleItems.isEmpty)
                        const SizedBox(
                          height: 42,
                          child: Center(child: Text('لم تتم إضافة أصناف', style: _itemTableTextStyle)),
                        )
                      else
                        for (var i = 0; i < _vehicleItems.length; i++)
                          Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: i.isEven ? Colors.white : const Color(0xFFF1F6F4),
                              border: Border(bottom: BorderSide(
                                color: const Color(0xFFDCE5DF),
                                width: i == _vehicleItems.length - 1 ? 0 : .6,
                              )),
                            ),
                            child: Row(
                              children: [
                                Expanded(child: _tableBodyCell(
                                  Text(_vehicleItems[i]['item_name'].toString(),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center, style: _itemTableTextStyle),
                                )),
                                _tableBodyCell(
                                  Text(_vehicleItems[i]['quantity'].toString(), style: _itemTableTextStyle),
                                  width: 66,
                                ),
                                _tableBodyCell(
                                  Text(_vehicleItems[i]['selling_price'].toString(), style: _itemTableTextStyle),
                                  width: 90,
                                ),
                                SizedBox(
                                  width: 38,
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      border: Border(right: BorderSide(color: Color(0xFFE1E7E3), width: .7)),
                                    ),
                                    child: IconButton(
                                    tooltip: 'حذف الصنف',
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    onPressed: _busy ? null : () => setState(() => _vehicleItems.removeAt(i)),
                                    icon: const AppSvgIcon(name: 'trash', color: AppColors.error, size: 17),
                                  ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
  );

  Widget _tableHeaderCell(String label, {double? width, bool withDivider = false}) {
    final child = Center(
      child: Text(label, style: _itemTableHeaderStyle, textAlign: TextAlign.center),
    );
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: withDivider
              ? const Border(right: BorderSide(color: Color(0xFFCBD7D0), width: .8))
              : null,
        ),
        child: child,
      ),
    );
  }

  Widget _tableBodyCell(Widget child, {double? width}) => SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: Color(0xFFE1E7E3), width: .7)),
          ),
          child: Center(child: child),
        ),
      );

  static const TextStyle _itemTableHeaderStyle = TextStyle(
    color: Color(0xFF202824), fontSize: 13, fontWeight: FontWeight.w800,
  );

  static const TextStyle _itemTableTextStyle = TextStyle(
    color: Color(0xFF202824), fontSize: 13, fontWeight: FontWeight.w600,
  );

  Widget _field(TextEditingController controller, String label,
          {TextInputType? keyboardType, bool required = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: _verticalGap),
        child: SizedBox(
          height: AppInputStyles.fieldHeight,
          child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: _compactDecoration(label),
          style: AppInputStyles.inputText.copyWith(fontSize: _controlFontSize),
          validator: required
              ? (value) => value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null
              : null,
          ),
        ),
      );
}
