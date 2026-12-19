// ignore_for_file: curly_braces_in_flow_control_structures

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/theme/app_vehicle_table_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_text_form_field.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/vehicle_closures_repository.dart';
import 'vehicle_closure_table_page.dart';

/// تعرض ملخص المبيعات والمصروفات وتنفذ إقفال المركبة أو إلغاءه.
class VehicleClosurePage extends StatefulWidget {
  const VehicleClosurePage({super.key});

  @override
  State<VehicleClosurePage> createState() => _VehicleClosurePageState();
}

class _VehicleClosurePageState extends State<VehicleClosurePage> {
  final _repository = VehicleClosuresRepository();
  final _reference = TextEditingController();
  final _statement = TextEditingController();
  List<Map<String, Object?>> _vehicles = [];
  List<Map<String, Object?>> _records = [];
  List<Map<String, Object?>> _sales = [];
  List<Map<String, Object?>> _expenses = [];
  String? _vehicleId;
  String? _closureId;
  String? _supplierName;
  int? _code;
  DateTime _date = DateTime.now();
  int _tab = 0;
  bool _loading = true;
  bool _busy = false;
  bool _sharing = false;
  bool _closed = false;

  @override
  void initState() { super.initState(); _loadInitial(); }

  @override
  void dispose() {
    _reference.dispose();
    _statement.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final values = await Future.wait([
        _repository.vehicles(), _repository.nextCode(), _repository.all(),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicles = values[0] as List<Map<String, Object?>>;
        _code = values[1] as int;
        _records = values[2] as List<Map<String, Object?>>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AppToast.show(context, message: 'تعذر تحميل بيانات الإقفال', type: ToastType.error);
      }
    }
  }

  Map<String, Object?>? get _vehicle {
    for (final row in _vehicles) { if (row['id'] == _vehicleId) return row; }
    return null;
  }

  Future<void> _selectVehicle(String? id) async {
    if (id == null) return;
    try {
      final values = await Future.wait([
        _repository.salesSummary(id), _repository.expenseSummary(id), _repository.nextCode(),
      ]);
      final vehicle = _vehicles.firstWhere((row) => row['id'] == id);
      final active = _records.where((row) => row['vehicle_id'] == id && row['status'] == 'closed');
      if (!mounted) return;
      setState(() {
        _vehicleId = id;
        _supplierName = vehicle['supplier_name']?.toString();
        _sales = values[0] as List<Map<String, Object?>>;
        _expenses = values[1] as List<Map<String, Object?>>;
        _closed = active.isNotEmpty;
        _closureId = active.isEmpty ? null : active.first['id'] as String;
        _code = active.isEmpty ? values[2] as int : active.first['code'] as int;
        if (active.isNotEmpty) {
          _code = active.first['code'] as int;
          _date = DateTime.tryParse(active.first['date']?.toString() ?? '') ?? DateTime.now();
          _reference.text = active.first['reference']?.toString() ?? '';
          _statement.text = active.first['statement']?.toString() ?? '';
        } else {
          _date = DateTime.now();
          _reference.clear();
          _statement.clear();
        }
      });
    } catch (_) {
      if (mounted) AppToast.show(context, message: 'تعذر تحميل ملخص المركبة', type: ToastType.error);
    }
  }

  InputDecoration _decoration(String label) => AppInputStyles.decoration(label: label).copyWith(
    constraints: const BoxConstraints(minHeight: 56, maxHeight: 56),
  );

  Widget _field(TextEditingController controller, String label) =>
    AppControlSpacing.wrap(AppTextFormField(
      controller: controller, label: label,
      decoration: _decoration(label),
      style: AppInputStyles.inputText.copyWith(fontSize: 18),
    ));

  Widget _vehicleField() => AppControlSpacing.wrap(AppSelectionField(
    label: 'تسجيل المركبة', selectedValue: _vehicleId,
    selectedText: _vehicle == null ? null :
      '#${_vehicle!['code']} - ${_vehicle!['supplier_name']}',
    options: _vehicles.map((row) => AppSelectionOption(
      value: row['id'].toString(),
      label: '#${row['code']} - ${row['supplier_name']}',
      cells: ['${row['code']}', '${row['vehicle_number']}', '${row['supplier_name']}'],
    )).toList(),
    columnHeaders: const ['رقم التسجيل', 'رقم المركبة', 'المورد'],
    onChanged: _busy || _closed ? (_) {} : _selectVehicle,
    decoration: _decoration('تسجيل المركبة'),
    textStyle: AppInputStyles.inputText.copyWith(fontSize: 18),
  ));

  String _dateText(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    if (d == null) return '—';
    return '${d.year.toString().padLeft(4,'0')}/${d.month.toString().padLeft(2,'0')}/${d.day.toString().padLeft(2,'0')}';
  }

  /// يعرض التاريخ بعرض المحتوى وبنفس أبعاد حقول صفحات التسجيل.
  Widget _dateField() => AppControlSpacing.wrap(IntrinsicWidth(
    child: InkWell(
      borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
      onTap: _busy ? null : () async {
        final selected = await showDatePicker(context: context, initialDate: _date,
          firstDate: DateTime(2000), lastDate: DateTime(2100));
        if (selected != null && mounted) setState(() => _date = selected);
      },
      child: InputDecorator(
        decoration: _decoration('').copyWith(
          labelText: null,
          floatingLabelBehavior: FloatingLabelBehavior.never,
        ),
        child: Text(_dateText(_date.toIso8601String()), textDirection: TextDirection.ltr,
          style: AppInputStyles.inputText.copyWith(fontSize: 18)),
      ),
    ),
  ));

  /// يبرز رقم العملية بين علامتي # بنفس تنسيق صفحات التسجيل.
  Widget _codeField() => AppControlSpacing.wrap(SizedBox(width: 100,
    child: InputDecorator(decoration: _decoration('').copyWith(
      labelText: null,
      floatingLabelBehavior: FloatingLabelBehavior.never,
    ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('#', style: TextStyle(color: AppColors.primary, fontSize: 18, fontWeight: FontWeight.w300)),
          const SizedBox(width: 3),
          Text(_code?.toString() ?? '—', style: AppInputStyles.inputText.copyWith(fontSize: 18)),
          const SizedBox(width: 3),
          const Text('#', style: TextStyle(color: AppColors.primary, fontSize: 18, fontWeight: FontWeight.w300)),
        ],
      )),
  ));

  Widget _action(String label, String icon, Color color, VoidCallback? onTap) =>
    AppControlSpacing.wrap(SizedBox(height: 56,
      child: ElevatedButton.icon(onPressed: onTap,
        style: AppButtonStyles.primary(color),
        icon: AppSvgIcon(name: icon, color: Colors.white, size: 18),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
    ));

  Future<void> _closeVehicle() async {
    if (_busy || _vehicleId == null) {
      AppToast.show(context, message: 'اختر تسجيل المركبة', type: ToastType.error);
      return;
    }
    final accepted = await AppMessageDialog.show(
      context: context, title: 'تأكيد إقفال المركبة',
      message: 'سيمنع الإقفال تعديل المركبة ومبيعاتها ومرتجعاتها ومصروفاتها حتى إلغاء الإقفال. هل تريد المتابعة؟',
      confirmText: 'إقفال', cancelText: 'إلغاء', type: MessageDialogType.information,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      final id = await _repository.close(
        code: _code, vehicleId: _vehicleId!, date: _date,
        reference: _reference.text, statement: _statement.text,
      );
      final records = await _repository.all();
      final vehicles = await _repository.vehicles();
      if (!mounted) return;
      setState(() {
        _closureId = id; _closed = true; _records = records; _vehicles = vehicles;
      });
      AppToast.show(context, message: 'تم إقفال المركبة', type: ToastType.success);
    } catch (e) {
      if (mounted) AppToast.show(context,
        message: e.toString().replaceFirst('Bad state: ', ''), type: ToastType.error);
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _cancelClosure() async {
    if (_busy || _closureId == null) {
      AppToast.show(context, message: 'اختر مركبة مقفلة أو عملية من السجل', type: ToastType.error);
      return;
    }
    final accepted = await AppMessageDialog.show(
      context: context, title: 'إلغاء إقفال المركبة',
      message: 'هل تريد إلغاء الإقفال والسماح بتعديل عمليات المركبة؟',
      confirmText: 'إلغاء الإقفال', cancelText: 'رجوع', type: MessageDialogType.danger,
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repository.cancel(_closureId!);
      final records = await _repository.all();
      final vehicles = await _repository.vehicles();
      if (!mounted) return;
      final nextCode = await _repository.nextCode();
      if (!mounted) return;
      setState(() { _records = records; _vehicles = vehicles; _closed = false; _closureId = null; _code = nextCode; });
      AppToast.show(context, message: 'تم إلغاء الإقفال', type: ToastType.success);
    } catch (e) {
      if (mounted) AppToast.show(context,
        message: e.toString().replaceFirst('Bad state: ', ''), type: ToastType.error);
    } finally { if (mounted) setState(() => _busy = false); }
  }

  int get _recordIndex => _records.indexWhere((row) => row['id'] == _closureId);

  Future<void> _navigate({required bool forward}) async {
    if (_busy) return;
    final index = _recordIndex;
    if (forward) {
      if (_closureId == null || index == 0) await _new();
      else if (index > 0) await _loadClosure(_records[index - 1]['id'] as String);
      return;
    }
    if (_closureId == null) {
      if (_records.isNotEmpty) await _loadClosure(_records.first['id'] as String);
      return;
    }
    if (index >= 0 && index < _records.length - 1) await _loadClosure(_records[index + 1]['id'] as String);
  }

  Future<void> _loadClosure(String id) async {
    final record = await _repository.byId(id);
    if (record == null || !mounted) return;
    await _selectVehicle(record['vehicle_id'] as String);
    if (!mounted) return;
    setState(() {
      _closureId = id;
      _code = record['code'] as int;
      _date = DateTime.tryParse(record['date']?.toString() ?? '') ?? DateTime.now();
      _reference.text = record['reference']?.toString() ?? '';
      _statement.text = record['statement']?.toString() ?? '';
      _closed = record['status'] == 'closed';
    });
  }

  Widget _navigationButton({required bool forward}) {
    final index = _recordIndex;
    final enabled = forward
        ? _closureId == null || index >= 0
        : (_closureId == null ? _records.isNotEmpty : index >= 0 && index < _records.length - 1);
    return AppControlSpacing.wrap(SizedBox(
      width: 48,
      height: 56,
      child: Tooltip(
        message: forward ? 'التسجيل التالي' : 'التسجيل السابق',
        child: OutlinedButton(
          onPressed: enabled && !_busy ? () => _navigate(forward: forward) : null,
          style: AppButtonStyles.outlined(
            foregroundColor: AppColors.primary,
            backgroundColor: const Color(0xFFF1F4F2),
          ).copyWith(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            minimumSize: const WidgetStatePropertyAll(Size.zero),
            fixedSize: const WidgetStatePropertyAll(Size(48, 56)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          child: Transform.flip(
            flipX: forward,
            child: const AppSvgIcon(name: 'angle', size: 19, color: AppColors.primary),
          ),
        ),
      ),
    ));
  }

  Future<void> _history() async {
    if (_busy) return;
    final selected = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => const VehicleClosureTablePage()),
    );
    if (!mounted || selected == null) return;
    await _loadClosure(selected['id'] as String);
  }

  Future<void> _new() async {
    if (_busy) return;
    final next = await _repository.nextCode();
    if (!mounted) return;
    setState(() {
      _code = next; _vehicleId = null; _closureId = null; _supplierName = null;
      _reference.clear(); _statement.clear(); _sales = []; _expenses = [];
      _date = DateTime.now(); _closed = false;
    });
  }

  String _weekday(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    if (d == null) return '';
    return const ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'][d.weekday-1];
  }

  /// يعرض جداول الإقفال باستخدام أبعاد وألوان الجداول الموحدة.
  Widget _table(List<String> headers, List<List<String>> rows, List<double> widths) =>
    Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: AppVehicleTableStyles.outerBorder,
        borderRadius: BorderRadius.circular(AppVehicleTableStyles.borderRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppVehicleTableStyles.clipRadius),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [for (var i = 0; i < headers.length; i++)
              Container(
                width: widths[i], height: AppVehicleTableStyles.headerHeight,
                decoration: const BoxDecoration(
                  color: AppVehicleTableStyles.headerBackground,
                  border: Border(bottom: BorderSide(color: AppVehicleTableStyles.headerBottomBorder)),
                ),
                alignment: Alignment.center,
                child: Text(headers[i], textAlign: TextAlign.center, style: AppVehicleTableStyles.headerText),
              ),
            ]),
            if (rows.isEmpty)
              SizedBox(width: widths.fold<double>(0, (a, b) => a + b), height: 42,
                child: const Center(child: Text('لا توجد بيانات'))),
            for (var r = 0; r < rows.length; r++)
              Row(children: [for (var i = 0; i < headers.length; i++)
                Container(
                  width: widths[i], height: AppVehicleTableStyles.rowHeight,
                  decoration: BoxDecoration(
                    color: r.isEven ? AppVehicleTableStyles.rowBackground : AppVehicleTableStyles.alternateRowBackground,
                    border: const Border(bottom: BorderSide(color: AppVehicleTableStyles.rowDivider, width: .6)),
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(rows[r][i], maxLines: 1, overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center, style: AppVehicleTableStyles.cellText),
                ),
              ]),
          ]),
        ),
      ),
    );

  Future<void> _pdf() async {
    if (_sharing || _vehicleId == null) return;
    setState(() => _sharing = true);
    try {
      const w=595.28,h=841.89,scale=2.0;
      final recorder=ui.PictureRecorder();
      final canvas=ui.Canvas(recorder)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0,0,w,h),ui.Paint()..color=const ui.Color(0xFFFFFFFF));
      var y=32.0;
      void draw(String text,{double size=11,bool bold=false}) {
        final p=TextPainter(text:TextSpan(text:text,style:TextStyle(
          color:const ui.Color(0xFF263238),fontSize:size,fontWeight:bold?FontWeight.bold:FontWeight.normal)),
          textDirection:TextDirection.rtl)..layout(maxWidth:w-56);
        p.paint(canvas,ui.Offset(w-28-p.width,y)); y+=p.height+8;
      }
      draw('إقفال المركبة رقم ${_code ?? ''}',size:19,bold:true);
      draw('رقم المركبة: ${_vehicle?['vehicle_number'] ?? ''} - المورد: ${_supplierName ?? ''}');
      draw('التاريخ: ${_dateText(_date.toIso8601String())} - المرجع: ${_reference.text}');
      draw('البيان: ${_statement.text}');
      y+=6; draw('المبيعات',size:15,bold:true);
      for(final r in _sales) draw('${_weekday(r['sale_date'])} | ${_dateText(r['sale_date'])} | ${r['item_name']} | ${r['item_unit']} | ${AppNumberFormat.format(r['quantity'])} | ${AppNumberFormat.format(r['selling_price'])} | ${AppNumberFormat.format(r['amount'])}');
      draw('الإجمالي: كمية ${AppNumberFormat.format(_sales.fold<double>(0, (sum, row) => sum + (row['quantity'] as num).toDouble()))} - مبلغ ${AppNumberFormat.format(_sales.fold<double>(0, (sum, row) => sum + (row['amount'] as num).toDouble()))}',bold:true);
      y+=6; draw('المصروفات',size:15,bold:true);
      for(final r in _expenses) draw('${_weekday(r['expense_date'])} | ${_dateText(r['expense_date'])} | ${r['expense_name']} | ${AppNumberFormat.format(r['total_amount'])}');
      draw('إجمالي المصروفات: ${AppNumberFormat.format(_expenses.fold<double>(0, (sum, row) => sum + (row['total_amount'] as num).toDouble()))}',bold:true);
      final picture=recorder.endRecording();
      final image=await picture.toImage((w*scale).round(),(h*scale).round());
      final data=await image.toByteData(format:ui.ImageByteFormat.png);
      image.dispose(); picture.dispose();
      if(data==null) throw StateError('PDF');
      final doc=pw.Document();
      doc.addPage(pw.Page(pageFormat:PdfPageFormat.a4,margin:pw.EdgeInsets.zero,
        build:(_)=>pw.Image(pw.MemoryImage(data.buffer.asUint8List()),fit:pw.BoxFit.contain)));
      await Printing.sharePdf(bytes:await doc.save(),filename:'اقفال-المركبة-${_code ?? ''}.pdf');
    } catch (_) {
      if(mounted) AppToast.show(context,message:'تعذر تصدير PDF',type:ToastType.error);
    } finally { if(mounted) setState(()=>_sharing=false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(automaticallyImplyLeading:false,title:const Text('إقفال المركبة'),
      actions:[
        IconButton(onPressed:_loading||_sharing||_vehicleId==null?null:_pdf,tooltip:'PDF',
          icon:_sharing?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):
            const AppSvgIcon(name:'file-pdf',color:AppStyles.exportPdf,size:23)),
        const AppBackButton(),
      ]),
    body:_loading?const Center(child:CircularProgressIndicator()):
      SingleChildScrollView(padding:const EdgeInsets.fromLTRB(9,1,9,3),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[
            Expanded(child:_action('إقفال','lock',AppColors.primary,_busy||_closed||_closureId!=null?null:_closeVehicle)),
            Expanded(child:_action('السجل','table',const Color(0xFF287C83),_busy?null:_history)),
            Expanded(child:_action('إلغاء إقفال','unlock',AppColors.error,_busy||!_closed?null:_cancelClosure)),
            Expanded(child:_action('جديد','plus',const Color(0xFF9A6A20),_busy?null:_new)),
          ]),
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
                    _navigationButton(forward: true),
                    _codeField(),
                    _navigationButton(forward: false),
                  ],
                ),
              ),
            ],
          ),
          _vehicleField(),
          Row(children:[Expanded(flex:3,child:_field(_statement,'البيان')),
            Expanded(flex:1,child:_field(_reference,'المرجع'))]),
          if(_closed) const Padding(padding:EdgeInsets.all(4),
            child:Text('المركبة مقفلة',textAlign:TextAlign.center,
              style:TextStyle(color:AppColors.success,fontWeight:FontWeight.w800))),
          Row(children:[
            Expanded(child:TextButton(onPressed:()=>setState(()=>_tab=0),
              style:TextButton.styleFrom(backgroundColor:_tab==0?AppColors.primary:const Color(0xFFE9EFEB),
                foregroundColor:_tab==0?Colors.white:AppColors.textPrimary),child:const Text('المبيعات'))),
            const SizedBox(width:5),
            Expanded(child:TextButton(onPressed:()=>setState(()=>_tab=1),
              style:TextButton.styleFrom(backgroundColor:_tab==1?AppColors.primary:const Color(0xFFE9EFEB),
                foregroundColor:_tab==1?Colors.white:AppColors.textPrimary),child:const Text('المصروفات'))),
          ]),
          if (_tab == 0) _table(
            const ['اليوم', 'التاريخ', 'الصنف', 'الوحدة', 'الكمية', 'البيع', 'الإجمالي'],
            [
              ..._sales.map((r) => [
                _weekday(r['sale_date']), _dateText(r['sale_date']),
                '${r['item_name']}', '${r['item_unit']}',
                AppNumberFormat.format(r['quantity']),
                AppNumberFormat.format(r['selling_price']),
                AppNumberFormat.format(r['amount']),
              ]),
              [
                'الإجمالي', '—', '—', '—',
                AppNumberFormat.format(_sales.fold<double>(0, (sum, row) => sum + (row['quantity'] as num).toDouble())),
                '—',
                AppNumberFormat.format(_sales.fold<double>(0, (sum, row) => sum + (row['amount'] as num).toDouble())),
              ],
            ],
            const [82, 95, 110, 58, 72, 78, 88],
          )
          else _table(
            const ['اليوم', 'التاريخ', 'الحساب', 'المبلغ'],
            [
              ..._expenses.map((r) => [
                _weekday(r['expense_date']), _dateText(r['expense_date']),
                (r['expense_name'] ?? '—').toString(),
                AppNumberFormat.format(r['total_amount']),
              ]),
              [
                'الإجمالي', '—', '—',
                AppNumberFormat.format(_expenses.fold<double>(0, (sum, row) => sum + (row['total_amount'] as num).toDouble())),
              ],
            ],
            const [82, 95, 145, 95],
          ),
        ]),
      ),
  );
}
