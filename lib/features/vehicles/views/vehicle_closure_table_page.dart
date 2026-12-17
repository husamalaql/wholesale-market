import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../data/vehicle_closures_repository.dart';

/// يعرض سجل الإقفالات بما فيها العمليات التي أُلغي إقفالها.
class VehicleClosureTablePage extends StatefulWidget {
  const VehicleClosureTablePage({super.key});

  @override
  State<VehicleClosureTablePage> createState() => _VehicleClosureTablePageState();
}

class _VehicleClosureTablePageState extends State<VehicleClosureTablePage> {
  final _repository = VehicleClosuresRepository();
  List<Map<String, Object?>> _rows = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final rows = await _repository.all();
      if (mounted) setState(() { _rows = rows; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _date(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    if (d == null) return '—';
    return '${d.year}/${d.month.toString().padLeft(2,'0')}/${d.day.toString().padLeft(2,'0')}';
  }

  /// يعرض اسم يوم الأسبوع منفصلاً عن التاريخ.
  String _weekday(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    if (d == null) return '—';
    return const ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'][d.weekday - 1];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(automaticallyImplyLeading: false,
      title: const Text('سجل إقفال المركبات'), actions: const [AppBackButton()]),
    body: _loading ? const Center(child: CircularProgressIndicator()) :
      _rows.isEmpty ? const Center(child: Text('لا توجد عمليات إقفال')) :
      ListView.separated(
        padding: const EdgeInsets.all(6), itemCount: _rows.length,
        separatorBuilder: (_, __) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final row = _rows[index];
          final active = row['status'] == 'closed';
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
              onTap: () => Navigator.of(context).pop(row),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  SizedBox(width: 52, child: Text('#${row['code']}', textAlign: TextAlign.center)),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('مركبة ${row['vehicle_number'] ?? '—'}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${row['supplier_name'] ?? '—'}',
                      style: const TextStyle(color: AppColors.textSecondary)),
                    Text('${_weekday(row['date'])} • ${_date(row['date'])}',
                      style: const TextStyle(color: AppColors.textSecondary)),
                  ])),
                  Text(active ? 'مقفلة' : 'ملغى',
                    style: TextStyle(color: active ? AppColors.success : AppColors.error,
                      fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          );
        },
      ),
  );
}
