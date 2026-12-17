import 'dart:io';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/expense_operations_repository.dart';

/// يعرض سجل المصروفات ومسوداتها ويتيح اختيار عملية أو مسودة.
class ExpenseOperationsTablePage extends StatefulWidget {
  const ExpenseOperationsTablePage({super.key,required this.type});
  final String type;
  @override
  State<ExpenseOperationsTablePage> createState()=>_ExpenseOperationsTablePageState();
}
class _ExpenseOperationsTablePageState extends State<ExpenseOperationsTablePage>{
  final _repo=ExpenseOperationsRepository();
  final _search=TextEditingController();
  List<Map<String,Object?>> _records=[],_drafts=[],_visible=[];
  bool _draftMode=false,_loading=true,_exporting=false;
  bool get _general=>widget.type=='general';
  String get _title=>_general?'المصروفات العامة':'مصروفات المركبات';
  @override void initState(){super.initState();_search.addListener(_filter);_load();}
  @override void dispose(){_search.removeListener(_filter);_search.dispose();super.dispose();}
  Future<void> _load() async{
    try{
      final values=await Future.wait([_repo.all(widget.type),_repo.allDrafts(widget.type)]);
      if(!mounted)return;
      setState(() { _records=values[0]; _drafts=values[1]; _loading=false; });
      _filter();
    }catch(_){if(mounted){setState(()=>_loading=false);AppToast.show(context,message:'تعذر تحميل $_title',type:ToastType.error);}}
  }
  void _filter(){
    final q=_search.text.trim().toLowerCase();
    final source=_draftMode?_drafts:_records;
    final rows=source.where((r)=>[r['code'],r['vehicle_number'],r['supplier_name'],
      r['employee_name'],r['cash_box_name'],r['reference'],r['statement'],r['item_references'],r['item_statements'],r['expense_names']]
      .join(' ').toLowerCase().contains(q)).toList();
    if(mounted)setState(()=>_visible=rows);
  }
  String _date(Object? value){
    final d=DateTime.tryParse(value?.toString()??'');if(d==null)return '—';
    return '${d.year}/${d.month.toString().padLeft(2,'0')}/${d.day.toString().padLeft(2,'0')}';
  }
  /// يحول تاريخ العملية إلى اسم يوم الأسبوع بصورة مستقلة عن التاريخ.
  String _weekday(Object? value){
    final d=DateTime.tryParse(value?.toString()??'');if(d==null)return '—';
    return const ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'][d.weekday-1];
  }
  Future<void> _excel() async{
    if(_exporting||_visible.isEmpty)return;
    setState(()=>_exporting=true);
    try{
      final book=xl.Excel.createExcel(),sheet=book['المصروفات'];
      final headers=_general?['العملية','الصندوق','المصروفات','المبلغ','اليوم','التاريخ','المرجع','البيان']:
        ['العملية','المركبة','المورد','البائع','المصروفات','المبلغ','اليوم','التاريخ','المرجع','البيان'];
      sheet.appendRow(headers.map((v)=>xl.TextCellValue(v)).toList());
      for(final r in _visible){
        final vals=_general?[r['code'],r['cash_box_name'],r['expense_names'],r['total_amount'],_weekday(r['date']),_date(r['date']),r['item_references']??r['reference'],r['item_statements']??r['statement']]:
          [r['code'],r['vehicle_number'],r['supplier_name'],r['employee_name'],r['expense_names'],r['total_amount'],_weekday(r['date']),_date(r['date']),r['item_references']??r['reference'],r['item_statements']??r['statement']];
        sheet.appendRow(vals.map((v)=>xl.TextCellValue((v??'—').toString())).toList());
      }
      final bytes=book.encode();if(bytes==null)throw StateError('Excel');
      final dir=await getTemporaryDirectory();
      final name='$_title-${_draftMode?'مسودات':'سجل'}';
      final file=File(path.join(dir.path,'$name.xlsx'));
      await file.writeAsBytes(bytes,flush:true);
      await Share.shareXFiles([XFile(file.path)],text:name);
    }catch(_){if(mounted)AppToast.show(context,message:'تعذر تصدير Excel',type:ToastType.error);}
    finally{if(mounted)setState(()=>_exporting=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(automaticallyImplyLeading:false,title:Text('سجل $_title'),actions:[
      IconButton(onPressed:_loading||_exporting?null:_excel,tooltip:'Excel',
        icon:_exporting?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):
          const AppSvgIcon(name:'file-excel',color:AppStyles.exportExcel,size:23)),
      const AppBackButton(),
    ]),
    body:_loading?const Center(child:CircularProgressIndicator()):Column(children:[
      Padding(padding:const EdgeInsets.all(6),child:TextField(controller:_search,
        decoration:AppInputStyles.decoration(label:'بحث').copyWith(prefixIcon:const Icon(Icons.search)))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:6),child:Row(children:[
        Expanded(child:TextButton(onPressed:(){setState(()=>_draftMode=false);_filter();},
          style:TextButton.styleFrom(backgroundColor:!_draftMode?AppColors.primary:const Color(0xFFE9EFEB),
            foregroundColor:!_draftMode?Colors.white:AppColors.textPrimary),child:const Text('السجل'))),
        const SizedBox(width:5),
        Expanded(child:TextButton(onPressed:(){setState(()=>_draftMode=true);_filter();},
          style:TextButton.styleFrom(backgroundColor:_draftMode?AppColors.primary:const Color(0xFFE9EFEB),
            foregroundColor:_draftMode?Colors.white:AppColors.textPrimary),child:const Text('المسودات'))),
      ])),
      Expanded(child:_visible.isEmpty?const Center(child:Text('لا توجد سجلات')):
        ListView.separated(padding:const EdgeInsets.all(6),itemCount:_visible.length,
          separatorBuilder:(_,__)=>const SizedBox(height:4),
          itemBuilder:(context,index){
            final r=_visible[index];
            final title=_general?'الصندوق: ${r['cash_box_name']??'—'}':
              'المركبة: ${r['vehicle_number']??'—'} • المورد: ${r['supplier_name']??'—'}';
            return Material(color:Colors.white,borderRadius:BorderRadius.circular(AppInputStyles.borderRadius),
              child:InkWell(onTap:()=>Navigator.of(context).pop({...r,'is_draft':_draftMode}),
                borderRadius:BorderRadius.circular(AppInputStyles.borderRadius),
                child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
                  SizedBox(width:52,child:Text('#${r['code']}',textAlign:TextAlign.center)),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(title,style:const TextStyle(fontWeight:FontWeight.w700)),
                    Text('${r['expense_names']??'—'}',
                      style:const TextStyle(color:Colors.black54)),
                    if ((r['item_statements']??r['statement']??'').toString().isNotEmpty)
                      Text('البيان: ${r['item_statements']??r['statement']}',
                        maxLines:1,overflow:TextOverflow.ellipsis,
                        style:const TextStyle(color:Colors.black54)),
                    if ((r['item_references']??r['reference']??'').toString().isNotEmpty)
                      Text('المرجع: ${r['item_references']??r['reference']}',
                        maxLines:1,overflow:TextOverflow.ellipsis,
                        style:const TextStyle(color:Colors.black54)),
                    Text('${_weekday(r['date'])} • ${_date(r['date'])}',
                      style:const TextStyle(color:Colors.black54)),
                  ])),
                  Text(AppNumberFormat.format(r['total_amount']??0),
                    style:const TextStyle(color:AppColors.primary,fontWeight:FontWeight.w800)),
                ]))),
            );
          })),
    ]),
  );
}
