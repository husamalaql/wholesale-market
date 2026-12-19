// ignore_for_file: prefer_interpolation_to_compose_strings, curly_braces_in_flow_control_structures

import 'dart:convert';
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
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/views/account_entry_page.dart';
import '../../vehicles/views/vehicle_entry_page.dart';
import '../data/expense_operations_repository.dart';
import 'expense_operations_table_page.dart';

/// تسجل مصروفات المركبة أو المصروفات العامة وتدير سجلاتها ومسوداتها.
class ExpenseOperationsPage extends StatefulWidget {
  const ExpenseOperationsPage({super.key, required this.type});
  final String type;
  @override
  State<ExpenseOperationsPage> createState() => _ExpenseOperationsPageState();
}

class _ExpenseOperationsPageState extends State<ExpenseOperationsPage> {
  final _repo = ExpenseOperationsRepository();
  final _amount = TextEditingController();
  final _lineStatement = TextEditingController(), _lineReference = TextEditingController();
  Map<String,List<Map<String,Object?>>> _lookups = {};
  List<Map<String,Object?>> _items = [], _records = [];
  String? _vehicleId, _employeeId, _cashBoxId, _expenseId, _recordId, _draftId;
  int? _code;
  String? _baseline;
  DateTime _date = DateTime.now();
  bool _loading = true, _busy = false, _sharing = false;
  bool get _general => widget.type == 'general';
  bool get _editing => _recordId != null;
  bool get _isDraft => _draftId != null;
  String get _title => _general ? 'المصروفات العامة' : 'مصروفات المركبات';
  String get _supplierName => _find('vehicles',_vehicleId)?['supplier_name']?.toString() ?? '';
  bool get _hasData => _vehicleId != null || _employeeId != null || _cashBoxId != null ||
    _amount.text.trim().isNotEmpty || _lineStatement.text.trim().isNotEmpty ||
    _lineReference.text.trim().isNotEmpty || _items.isNotEmpty;

  @override void initState(){super.initState();_loadInitial();}
  @override void dispose(){_amount.dispose();_lineStatement.dispose();_lineReference.dispose();super.dispose();}

  Future<void> _loadInitial() async {
    try {
      final v=await Future.wait([_repo.lookups(widget.type),_repo.nextCode(widget.type),_repo.all(widget.type)]);
      if(!mounted)return;
      setState((){_lookups=v[0] as Map<String,List<Map<String,Object?>>>;_code=v[1] as int;_records=v[2] as List<Map<String,Object?>>;_loading=false;});
    } catch (_) {if(mounted){setState(()=>_loading=false);AppToast.show(context,message:'تعذر تحميل بيانات المصروفات',type:ToastType.error);}}
  }

  Map<String,Object?>? _find(String key,String? id){
    for(final r in _lookups[key]??const <Map<String,Object?>>[]){if(r['id']==id)return r;}
    return null;
  }
  String _display(String key,String? id){
    final r=_find(key,id);if(r==null)return '';
    if(key=='vehicles')return '#${r['code']} - ${r['vehicle_number']} - ${r['supplier_name']}';
    return (r['name']??'').toString();
  }
  InputDecoration _dec(String label)=>AppInputStyles.decoration(label:label).copyWith(
    constraints:const BoxConstraints(minHeight:56,maxHeight:56));
  /// ينشئ حقلاً نصياً بهوامش موحدة يطبقها المكون المشترك مرة واحدة.
  Widget _field(TextEditingController c,String label,{TextInputType? keyboardType})=>
    AppTextFormField(controller:c,label:label,keyboardType:keyboardType,
      decoration:_dec(label),style:AppInputStyles.inputText.copyWith(fontSize:18));
  /// يضيف سجلاً من نافذة الاختيار ثم يحدّث القوائم قبل إرجاع معرفه.
  Future<String?> _addLookupRecord(String table, BuildContext dialogContext) async {
    if (table == 'vehicles') {
      final created = await Navigator.of(dialogContext).push<Map<String, Object?>>(
        MaterialPageRoute<Map<String, Object?>>(
          builder: (_) => const VehicleEntryPage(returnCreatedOnSave: true),
        ),
      );
      if (created == null || !mounted) return null;
      final lookups = await _repo.lookups(widget.type);
      if (!mounted) return null;
      setState(() => _lookups = lookups);
      return created['id'] as String?;
    }

    final type = AccountType.all.firstWhere((item) => item.table == table);
    final created = await Navigator.of(dialogContext).push<Map<String, Object?>>(
      MaterialPageRoute<Map<String, Object?>>(
        builder: (_) => AccountEntryPage(type: type, returnCreatedOnSave: true),
      ),
    );
    if (created == null || !mounted) return null;
    final lookups = await _repo.lookups(widget.type);
    if (!mounted) return null;
    setState(() => _lookups = lookups);
    return created['id'] as String?;
  }

  Widget _select(String key,String label,String? value,ValueChanged<String?> changed,
      {List<String>? headers,List<String> Function(Map<String,Object?>)? cells,
       String? addType}) {
    final source = _lookups[key] ?? const <Map<String,Object?>>[];
    final rows = key == 'vehicles'
        ? source.where((row) => row['is_closed'] != 1 || row['id'] == value).toList()
        : source;
    return AppControlSpacing.wrap(AppSelectionField(
      label:label,selectedValue:value,selectedText:value==null?null:_display(key,value),
      options:rows.map((r)=>AppSelectionOption(
        value:r['id'].toString(),label:_display(key,r['id'] as String),
        cells:cells?.call(r)??[(r['name']??'').toString()])).toList(),
      columnHeaders:headers,
      onAdd:addType == null ? null : (dialogContext) => _addLookupRecord(addType, dialogContext),
      onChanged:changed,decoration:_dec(label),
      textStyle:AppInputStyles.inputText.copyWith(fontSize:18)));
  }
  /// يعرض التاريخ بعرض المحتوى وبنفس أبعاد حقول صفحات التسجيل.
  Widget _dateField()=>AppControlSpacing.wrap(IntrinsicWidth(child:InkWell(
    borderRadius:BorderRadius.circular(AppInputStyles.borderRadius),
    onTap:_busy?null:()async{final d=await showDatePicker(context:context,initialDate:_date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null&&mounted)setState(()=>_date=d);},
    child:InputDecorator(decoration:_dec('').copyWith(
      labelText:null,floatingLabelBehavior:FloatingLabelBehavior.never),
      child:Text(
        [_date.year,_date.month.toString().padLeft(2,'0'),_date.day.toString().padLeft(2,'0')].join('/'),
        textDirection:TextDirection.ltr,style:AppInputStyles.inputText.copyWith(fontSize:18))))));
  /// يبرز رقم العملية بين علامتي # بنفس تنسيق صفحات التسجيل.
  Widget _codeField()=>AppControlSpacing.wrap(SizedBox(width:100,child:InputDecorator(
    decoration:_dec('').copyWith(labelText:null,floatingLabelBehavior:FloatingLabelBehavior.never),
    child:Row(mainAxisAlignment:MainAxisAlignment.center,mainAxisSize:MainAxisSize.min,children:[
      const Text('#',style:TextStyle(color:AppColors.primary,fontSize:18,fontWeight:FontWeight.w300)),
      const SizedBox(width:3),
      Text(_code?.toString()??'—',style:AppInputStyles.inputText.copyWith(fontSize:18)),
      const SizedBox(width:3),
      const Text('#',style:TextStyle(color:AppColors.primary,fontSize:18,fontWeight:FontWeight.w300)),
    ]))));
  Widget _action(String label,String icon,Color color,VoidCallback? fn)=>AppControlSpacing.wrap(
    SizedBox(height:56,child:ElevatedButton.icon(onPressed:fn,style:AppButtonStyles.primary(color),
      icon:AppSvgIcon(name:icon,color:Colors.white,size:18),
      label:Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w700)))));

  void _addItem(){
    if(_expenseId==null){AppToast.show(context,message:'اختر حساب المصروف',type:ToastType.error);return;}
    final amount=AppNumberFormat.parse(_amount.text);
    if(amount==null||!amount.isFinite||amount<=0){AppToast.show(context,message:'أدخل مبلغاً صحيحاً',type:ToastType.error);return;}
    final e=_find('expenses',_expenseId);
    setState((){_items.add({'expense_id':_expenseId,'expense_name':e?['name']??'','amount':amount,
      'statement':_lineStatement.text.trim(),'reference':_lineReference.text.trim()});
      _expenseId=null;_amount.clear();_lineStatement.clear();_lineReference.clear();});
  }

  String _snapshot() => jsonEncode({
    'vehicle': _vehicleId, 'employee': _employeeId, 'cashBox': _cashBoxId,
    'date': _date.toIso8601String(),
    'items': _items.map((row) => [row['expense_id'], row['amount'], row['statement'], row['reference']]).toList(),
  });

  bool get _hasChanges => _baseline != null && _snapshot() != _baseline;

  Future<void> _saveDraft({String? id}) async {
    await _repo.saveDraft(id:id,type:widget.type,employeeId:_employeeId,
      vehicleId:_vehicleId,cashBoxId:_cashBoxId,date:_date,items:_items);
    _baseline = _snapshot();
  }

  Future<bool> _resolvePending() async {
    if (_isDraft && _hasChanges) {
      final yes = await AppMessageDialog.show(context:context,title:'تحديث المسودة',
        message:'هل تريد حفظ التغييرات على المسودة الحالية؟',
        confirmText:'تحديث',cancelText:'متابعة دون تحديث',type:MessageDialogType.information);
      if (!mounted) return false;
      if (yes) {
        try { await _saveDraft(id:_draftId); }
        catch(e) { if(mounted)AppToast.show(context,message:e.toString(),type:ToastType.error); return false; }
      }
      return true;
    }
    if (_editing && _hasChanges) {
      final yes = await AppMessageDialog.show(context:context,title:'حفظ التعديلات',
        message:'هل تريد حفظ التعديلات على العملية قبل الانتقال؟',
        confirmText:'حفظ',cancelText:'متابعة دون حفظ',type:MessageDialogType.information);
      if (!mounted) return false;
      if (yes) {
        try {
          await _repo.save(id:_recordId,type:widget.type,employeeId:_employeeId,
            vehicleId:_vehicleId,cashBoxId:_cashBoxId,date:_date,items:_items);
          _baseline = _snapshot();
        } catch(e) {
          if(mounted)AppToast.show(context,message:e.toString().replaceFirst('Bad state: ',''),type:ToastType.error);
          return false;
        }
      }
      return true;
    }
    if (!_hasData || _editing || _isDraft) return true;
    final yes=await AppMessageDialog.show(context:context,title:'حفظ كمسودة',
      message:'هل تريد حفظ البيانات الحالية كمسودة قبل الانتقال؟',
      confirmText:'حفظ مسودة',cancelText:'تجاهل',type:MessageDialogType.information);
    if(!mounted)return false;
    if(yes){try{await _saveDraft();if(!mounted)return false;AppToast.show(context,message:'تم حفظ المسودة',type:ToastType.success);}
      catch(e){AppToast.show(context,message:e.toString(),type:ToastType.error);return false;}}
    return true;
  }

  Future<void> _reset() async{
    setState((){_recordId=null;_draftId=null;_vehicleId=null;_employeeId=null;_cashBoxId=null;
      _expenseId=null;_items=[];_amount.clear();_lineStatement.clear();_lineReference.clear();
      _date=DateTime.now();_baseline=null;_loading=true;});
    try{final v=await Future.wait([_repo.nextCode(widget.type),_repo.all(widget.type)]);
      if(mounted)setState(() { _code=v[0] as int; _records=v[1] as List<Map<String,Object?>>; _loading=false; });
    }catch(_){if(mounted)setState(()=>_loading=false);}
  }

  Future<void> _save() async{
    if(_busy)return;
    if(_general&&_cashBoxId==null){AppToast.show(context,message:'اختر الصندوق',type:ToastType.error);return;}
    if(!_general&&(_vehicleId==null||_employeeId==null)){AppToast.show(context,message:'اختر المركبة والبائع',type:ToastType.error);return;}
    if(_items.isEmpty){AppToast.show(context,message:'أضف مصروفاً واحداً على الأقل',type:ToastType.error);return;}
    final yes=await AppMessageDialog.show(context:context,title:'حفظ $_title',
      message:_isDraft?'هل تريد تحويل المسودة إلى عملية محفوظة؟':'هل تريد حفظ العملية؟',
      confirmText:'حفظ',cancelText:'إلغاء',type:MessageDialogType.information);
    if(!yes||!mounted)return;
    setState(()=>_busy=true);
    try{
      final id=await _repo.save(id:_recordId,draftId:_draftId,type:widget.type,
        employeeId:_employeeId,vehicleId:_vehicleId,cashBoxId:_cashBoxId,
        date:_date,items:_items);
      if(mounted){AppToast.show(context,message:'تم حفظ العملية',type:ToastType.success);await _loadRecord(id,false);}
    }catch(e){if(mounted)AppToast.show(context,message:e.toString().replaceFirst('Bad state: ',''),type:ToastType.error);}
    finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _loadRecord(String id,bool draft) async{
    setState(()=>_loading=true);
    try{
      final r=draft?await _repo.draftById(id,widget.type):await _repo.byId(id,widget.type);
      final all=await _repo.all(widget.type);
      if(!mounted||r==null)return;
      setState((){_recordId=draft?null:id;_draftId=draft?id:null;_code=r['code'] as int;
        _vehicleId=r['vehicle_id'] as String?;_employeeId=r['employee_id'] as String?;
        _cashBoxId=r['cash_box_id'] as String?;
        _date=DateTime.tryParse(r['date']?.toString()??'')??DateTime.now();
        _items=(r['items'] as List).map((item) {
          final row=Map<String,Object?>.from(item as Map);
          row['statement'] ??= r['statement'];
          row['reference'] ??= r['reference'];
          return row;
        }).toList();
        _lineStatement.clear();_lineReference.clear();_amount.clear();
        _records=all;_loading=false;});
      _baseline = _snapshot();
    }catch(_){if(mounted){setState(()=>_loading=false);AppToast.show(context,message:'تعذر تحميل العملية',type:ToastType.error);}}
  }

  int get _recordIndex => _records.indexWhere((row) => row['id'] == _recordId);

  Future<void> _navigate({required bool forward}) async {
    if (_busy || _isDraft || !await _resolvePending() || !mounted) return;
    final index = _recordIndex;
    if (forward) {
      if (!_editing || index == 0) await _reset();
      else if (index > 0) await _loadRecord(_records[index - 1]['id'] as String, false);
      return;
    }
    if (!_editing) {
      if (_records.isNotEmpty) await _loadRecord(_records.first['id'] as String, false);
      return;
    }
    if (index >= 0 && index < _records.length - 1) await _loadRecord(_records[index + 1]['id'] as String, false);
  }

  /// يوحد شكل أزرار التنقل مع بقية صفحات التسجيل.
  Widget _navigationButton({required bool forward}) {
    final index = _recordIndex;
    final enabled = !_isDraft && (forward
      ? (!_editing || index >= 0)
      : (!_editing ? _records.isNotEmpty : index >= 0 && index < _records.length - 1));
    return AppControlSpacing.wrap(SizedBox(
      width: 48,
      height: 56,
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
    ));
  }

  Future<void> _history() async{
    if(_busy||!await _resolvePending()||!mounted)return;
    final r=await Navigator.of(context).push<Map<String,Object?>>(
      MaterialPageRoute(builder:(_)=>ExpenseOperationsTablePage(type:widget.type)));
    if(mounted&&r!=null)await _loadRecord(r['id'] as String,r['is_draft']==true);
  }
  Future<void> _delete() async{
    if(_busy||(!_editing&&!_isDraft))return;
    final yes=await AppMessageDialog.show(context:context,title:'حذف العملية',
      message:'هل تريد حذف العملية المحددة؟',confirmText:'حذف',cancelText:'إلغاء',type:MessageDialogType.danger);
    if(!yes||!mounted)return;
    setState(()=>_busy=true);
    try{if(_isDraft)await _repo.deleteDraft(_draftId!,widget.type);else await _repo.delete(_recordId!,widget.type);
      if(mounted){AppToast.show(context,message:'تم الحذف',type:ToastType.success);await _reset();}}
    catch(e){if(mounted)AppToast.show(context,message:e.toString().replaceFirst('Bad state: ',''),type:ToastType.error);}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _new() async{if(_busy||!await _resolvePending()||!mounted)return;await _reset();}

  Future<void> _pdf() async{
    if(_sharing||_code==null)return;setState(()=>_sharing=true);
    try{
      const w=595.28,h=841.89,scale=2.0;
      final rec=ui.PictureRecorder();final canvas=ui.Canvas(rec)..scale(scale);
      canvas.drawRect(const ui.Rect.fromLTWH(0,0,w,h),ui.Paint()..color=const ui.Color(0xFFFFFFFF));
      var y=30.0;
      void draw(String s,{double size=12,bool bold=false}){
        final p=TextPainter(text:TextSpan(text:s,style:TextStyle(color:const ui.Color(0xFF263238),fontSize:size,fontWeight:bold?FontWeight.bold:FontWeight.normal)),
          textDirection:TextDirection.rtl)..layout(maxWidth:w-56);
        p.paint(canvas,ui.Offset(w-28-p.width,y));y+=p.height+9;
      }
      draw(_title+' رقم '+(_code?.toString()??''),size:19,bold:true);
      draw('التاريخ: '+_date.toIso8601String().substring(0,10));
      if(_general)draw('الصندوق: '+_display('cash_boxes',_cashBoxId));
      else{draw('المركبة: '+_display('vehicles',_vehicleId));draw('المورد: '+_supplierName);draw('البائع: '+_display('employees',_employeeId));}
      y+=5;draw('تفاصيل المصروفات',size:15,bold:true);
      for(final r in _items){
        draw((r['expense_name']??'').toString()+' | '+AppNumberFormat.format(r['amount']));
        if((r['statement']??'').toString().isNotEmpty)draw('البيان: '+r['statement'].toString());
        if((r['reference']??'').toString().isNotEmpty)draw('المرجع: '+r['reference'].toString());
      }
      draw('الإجمالي: '+AppNumberFormat.format(_items.fold<double>(0,(s,r)=>s+(r['amount'] as num).toDouble())),size:14,bold:true);
      final pic=rec.endRecording();final image=await pic.toImage((w*scale).round(),(h*scale).round());
      final data=await image.toByteData(format:ui.ImageByteFormat.png);image.dispose();pic.dispose();
      if(data==null)throw StateError('PDF');
      final doc=pw.Document();doc.addPage(pw.Page(pageFormat:PdfPageFormat.a4,margin:pw.EdgeInsets.zero,
        build:(_)=>pw.Image(pw.MemoryImage(data.buffer.asUint8List()),fit:pw.BoxFit.contain)));
      await Printing.sharePdf(bytes:await doc.save(),filename:_title+'-'+_code.toString()+'.pdf');
    }catch(_){if(mounted)AppToast.show(context,message:'تعذر تصدير PDF',type:ToastType.error);}
    finally{if(mounted)setState(()=>_sharing=false);}
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(automaticallyImplyLeading:false,title:Text(_title),actions:[
      IconButton(onPressed:_loading||_sharing?null:_pdf,tooltip:'PDF',
        icon:_sharing?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):
          const AppSvgIcon(name:'file-pdf',color:AppStyles.exportPdf,size:23)),
      const AppBackButton(),
    ]),
    body:_loading?const Center(child:CircularProgressIndicator()):
      SingleChildScrollView(padding:const EdgeInsets.fromLTRB(9,1,9,3),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[
            Expanded(child:_action('حفظ','save',AppColors.primary,_busy?null:_save)),
            Expanded(child:_action('السجل','table',const Color(0xFF287C83),_busy?null:_history)),
            Expanded(child:_action('حذف','trash',AppColors.error,_busy||(!_editing&&!_isDraft)?null:_delete)),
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
          if(!_general)...[
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Expanded(flex:1,child:_select('employees','البائع',_employeeId,(v)=>setState(()=>_employeeId=v),addType:'employees')),
              Expanded(flex:1,child:_select('vehicles','تسجيل المركبة',_vehicleId,(v)=>setState(()=>_vehicleId=v),
                headers:const ['رقم التسجيل','المركبة','المورد'],
                cells:(r)=>[r['code'].toString(),r['vehicle_number'].toString(),r['supplier_name'].toString()],addType:'vehicles')),
            ]),
          ]else _select('cash_boxes','الصندوق',_cashBoxId,(v)=>setState(()=>_cashBoxId=v),addType:'cash_boxes'),
          const Align(alignment:Alignment.centerRight,child:Text('إضافة المصروفات',
            style:TextStyle(color:AppColors.primary,fontSize:AppStyles.fontSize,fontWeight:FontWeight.w800))),
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Expanded(flex:3,child:_select('expenses','حساب المصروف',_expenseId,
              (v)=>setState(()=>_expenseId=v),addType:'expenses')),
            Expanded(flex:2,child:_field(_amount,'المبلغ',keyboardType:const TextInputType.numberWithOptions(decimal:true))),
          ]),
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Expanded(flex:3,child:_field(_lineStatement,'البيان')),
            Expanded(flex:2,child:_field(_lineReference,'المرجع')),
            AppControlSpacing.wrap(SizedBox(width:43,height:56,child:ElevatedButton(onPressed:_busy?null:_addItem,
              style:AppButtonStyles.primary(AppColors.primary).copyWith(
                padding:const WidgetStatePropertyAll(EdgeInsets.zero),
                minimumSize:const WidgetStatePropertyAll(Size.zero),
                tapTargetSize:MaterialTapTargetSize.shrinkWrap,
                visualDensity:VisualDensity.compact,
              ),child:const AppSvgIcon(name:'plus',color:Colors.white,size:20)))),
          ]),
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
                child: SizedBox(
                  width: 690,
                  child: Column(children: [
                    Container(
                      height: AppVehicleTableStyles.headerHeight,
                      color: AppVehicleTableStyles.headerBackground,
                      child: Row(children: [
                        Expanded(flex:3,child: Center(child: Text('حساب المصروف', style: AppVehicleTableStyles.headerText))),
                        SizedBox(width:105,child: Center(child: Text('المبلغ', style: AppVehicleTableStyles.headerText))),
                        Expanded(flex:2,child: Center(child: Text('البيان', style: AppVehicleTableStyles.headerText))),
                        Expanded(flex:2,child: Center(child: Text('المرجع', style: AppVehicleTableStyles.headerText))),
                        SizedBox(width:42,child: Center(child: Text('حذف', style: AppVehicleTableStyles.headerText))),
                      ]),
                    ),
                    if (_items.isEmpty)
                      const SizedBox(height:42,width:690,child:Center(child:Text('لم تتم إضافة مصروفات'))),
                    for (var i=0;i<_items.length;i++)
                      Container(
                        height:AppVehicleTableStyles.rowHeight,
                        color:i.isEven?AppVehicleTableStyles.rowBackground:AppVehicleTableStyles.alternateRowBackground,
                        child:Row(children:[
                          Expanded(flex:3,child:Padding(
                            padding:const EdgeInsets.symmetric(horizontal:6),
                            child:Text('${_items[i]['expense_name']??''}',maxLines:1,overflow:TextOverflow.ellipsis,
                              textAlign:TextAlign.center,style:AppVehicleTableStyles.cellText))),
                          SizedBox(width:105,child:Text(AppNumberFormat.format(_items[i]['amount']),
                            textAlign:TextAlign.center,style:AppVehicleTableStyles.cellText)),
                          Expanded(flex:2,child:Padding(
                            padding:const EdgeInsets.symmetric(horizontal:5),
                            child:Text('${_items[i]['statement']??''}',maxLines:1,overflow:TextOverflow.ellipsis,
                              textAlign:TextAlign.center,style:AppVehicleTableStyles.cellText))),
                          Expanded(flex:2,child:Padding(
                            padding:const EdgeInsets.symmetric(horizontal:5),
                            child:Text('${_items[i]['reference']??''}',maxLines:1,overflow:TextOverflow.ellipsis,
                              textAlign:TextAlign.center,style:AppVehicleTableStyles.cellText))),
                          SizedBox(width:42,child:IconButton(onPressed:_busy?null:()=>setState(()=>_items.removeAt(i)),
                            padding:EdgeInsets.zero,icon:const AppSvgIcon(name:'trash',color:AppColors.error,size:18))),
                        ]),
                      ),
                    Container(
                      height:AppVehicleTableStyles.rowHeight,
                      color:const Color(0xFFE8F1EC),
                      child:Row(children:[
                        const Expanded(flex:3,child:Text('الإجمالي',textAlign:TextAlign.center,
                          style:TextStyle(color:AppColors.primary,fontWeight:FontWeight.w900))),
                        SizedBox(width:105,child:Text(AppNumberFormat.format(
                          _items.fold<double>(0,(sum,row)=>sum+(row['amount'] as num).toDouble())),
                          textAlign:TextAlign.center,style:const TextStyle(color:AppColors.primary,fontWeight:FontWeight.w900))),
                        const Expanded(flex:4,child:SizedBox()),
                        const SizedBox(width:42),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
  );
}
