import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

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
      ]);
      if (!mounted) return;
      final lookups = results[0] as Map<String, List<Map<String, Object?>>>;
      final saved = results[2] as Map<String, Object?>;
      setState(() {
        _lookups = lookups;
        _code = results[1] as int;
        _currencyId = _validSelection(lookups['currencies']!, saved['vehicle_last_currency_id'] as String?);
        _warehouseId = _validSelection(lookups['warehouses']!, saved['vehicle_last_warehouse_id'] as String?);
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
      final values = await Future.wait([_repository.nextCode(), _repository.lastSelections()]);
      if (!mounted) return;
      final saved = values[1] as Map<String, Object?>;
      setState(() {
        _code = values[0] as int;
        _currencyId = _validSelection(_lookups['currencies']!, saved['vehicle_last_currency_id'] as String?);
        _warehouseId = _validSelection(_lookups['warehouses']!, saved['vehicle_last_warehouse_id'] as String?);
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
      final record = await _repository.byId(id);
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
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل تسجيل المركبة', type: ToastType.error);
      }
    }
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

  Widget _supplierAutocomplete() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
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
          decoration: AppInputStyles.decoration(label: 'المورد'),
          style: AppInputStyles.inputText,
          onChanged: (_) {
            if (_supplierId != null) _supplierId = null;
          },
          validator: (_) => _supplierId == null ? 'اختر المورد' : null,
        );
      },
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topRight,
        child: Material(
          elevation: 5,
          borderRadius: BorderRadius.circular(9),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: options.map((id) => ListTile(
                dense: true,
                title: Text(_supplierDisplay(id), style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => onSelected(id),
              )).toList(),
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
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: rows.any((row) => row['id'] == value) ? value : null,
          decoration: AppInputStyles.decoration(label: label),
          items: rows.map((row) => DropdownMenuItem<String>(
            value: row['id'] as String,
            child: Text(
              currency ? '${row['name']} - ${row['symbol'] ?? ''}' : row['name'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          )).toList(),
          selectedItemBuilder: currency
              ? (context) => rows.map((row) => Align(
                    alignment: Alignment.centerRight,
                    child: Text((row['symbol'] ?? '').toString()),
                  )).toList()
              : null,
          onChanged: onChanged,
          validator: (selected) => selected == null ? 'اختر $label' : null,
        ),
      );

  Widget _dateField() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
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
        decoration: AppInputStyles.decoration(label: 'التاريخ'),
        child: Align(
          alignment: Alignment.centerRight,
          child: Text('${_date.year.toString().padLeft(4, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.day.toString().padLeft(2, '0')}',
            style: AppInputStyles.inputText),
        ),
      ),
    ),
  );

  Widget _panel(String title, Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFF9AA79F), width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primary)),
            const SizedBox(height: 14),
            child,
          ],
        ),
      );

  Widget _action(String label, String icon, Color color, VoidCallback? action) =>
      SizedBox(
        height: 46,
        child: ElevatedButton.icon(
          onPressed: action,
          icon: AppSvgIcon(name: icon, color: Colors.white, size: 19),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            disabledBackgroundColor: color.withValues(alpha: .35),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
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
      leadingWidth: 76,
      leading: Center(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: .08),
          border: Border.all(color: AppColors.primary.withValues(alpha: .4)),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(_code?.toString() ?? '—', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
      )),
      actions: [
        IconButton(onPressed: _loading || _sharingPdf ? null : _sharePdf,
          tooltip: 'PDF', icon: _sharingPdf
              ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2))
              : const AppSvgIcon(name: 'file-pdf', color: Color(0xFFD32F2F), size: 23, useColorFilter: false)),
        const AppBackButton(),
      ],
    ),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              SizedBox(width: (MediaQuery.sizeOf(context).width - 32) / 2 - 4,
                child: _action(_editing ? 'تعديل' : 'حفظ', _editing ? 'pencil' : 'save', AppColors.primary, _busy ? null : _save)),
              SizedBox(width: (MediaQuery.sizeOf(context).width - 32) / 2 - 4,
                child: _action('السجل', 'table', const Color(0xFF287C83), _busy ? null : _openHistory)),
              if (_editing) ...[
                SizedBox(width: (MediaQuery.sizeOf(context).width - 32) / 2 - 4,
                  child: _action('حذف', 'trash', AppColors.error, _busy ? null : _delete)),
                SizedBox(width: (MediaQuery.sizeOf(context).width - 32) / 2 - 4,
                  child: _action('تسجيل جديد', 'plus', const Color(0xFF9A6A20), _busy ? null : _newRecord)),
              ],
            ]),
            const SizedBox(height: 14),
            Form(key: _formKey, child: _panel('بيانات المركبة', Column(children: [
              _supplierAutocomplete(),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _field(_vehicleNumber, 'رقم المركبة', required: true)),
                const SizedBox(width: 7),
                Expanded(child: _field(_driverName, 'اسم السائق', required: true)),
                const SizedBox(width: 7),
                Expanded(child: _field(_reference, 'المرجع')),
              ]),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _dateField()),
                const SizedBox(width: 7),
                Expanded(child: _dropdown(label: 'العملة', value: _currencyId, rows: _lookups['currencies'] ?? [], currency: true, onChanged: (v) => setState(() => _currencyId = v))),
                const SizedBox(width: 7),
                Expanded(child: _dropdown(label: 'المخزن', value: _warehouseId, rows: _lookups['warehouses'] ?? [], onChanged: (v) => setState(() => _warehouseId = v))),
              ]),
              _field(_statement, 'البيان'),
            ]))),
            _panel('إضافة الأصناف', Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 4, child: _dropdown(label: 'الصنف', value: _itemId, rows: _lookups['items'] ?? [], onChanged: (v) => setState(() => _itemId = v))),
                const SizedBox(width: 7),
                Expanded(flex: 2, child: _field(_quantity, 'الكمية', keyboardType: TextInputType.number)),
                const SizedBox(width: 7),
                Expanded(flex: 3, child: _field(_sellingPrice, 'سعر البيع', keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                const SizedBox(width: 7),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SizedBox(
                    width: 48,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _addItem,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF176B59),
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const AppSvgIcon(name: 'plus', color: Colors.white, size: 22),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              if (_vehicleItems.isEmpty)
                const Padding(padding: EdgeInsets.all(12), child: Text('لم تتم إضافة أصناف', textAlign: TextAlign.center))
              else
                Container(
                  decoration: BoxDecoration(border: Border.all(color: const Color(0xFF87968E), width: 1.2), borderRadius: BorderRadius.circular(8)),
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    Container(height: 38, decoration: const BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.vertical(top: Radius.circular(11))),
                      child: const Row(children: [
                        Expanded(child: Center(child: Text('الصنف', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
                        SizedBox(width: 66, child: Center(child: Text('الكمية', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
                        SizedBox(width: 90, child: Center(child: Text('سعر البيع', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
                        SizedBox(width: 38),
                      ])),
                    for (var i = 0; i < _vehicleItems.length; i++)
                      Container(height: 42, color: i.isEven ? Colors.white : const Color(0xFFF1F6F4),
                        child: Row(children: [
                          Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(_vehicleItems[i]['item_name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis))),
                          SizedBox(width: 66, child: Center(child: Text(_vehicleItems[i]['quantity'].toString()))),
                          SizedBox(width: 90, child: Center(child: Text(_vehicleItems[i]['selling_price'].toString()))),
                          SizedBox(width: 38, child: IconButton(
                            padding: EdgeInsets.zero,
                            onPressed: () => setState(() => _vehicleItems.removeAt(i)),
                            icon: const Icon(Icons.close_rounded, color: AppColors.error, size: 19),
                          )),
                        ]),
                      ),
                  ]),
                ),
            ])),
          ]),
        ),
  );

  Widget _field(TextEditingController controller, String label,
          {TextInputType? keyboardType, bool required = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: AppInputStyles.decoration(label: label),
          style: AppInputStyles.inputText,
          validator: required
              ? (value) => value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null
              : null,
        ),
      );
}
