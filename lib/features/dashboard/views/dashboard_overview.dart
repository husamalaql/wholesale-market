import 'package:flutter/material.dart';
import 'package:hijri_date/hijri.dart';

import '../../../core/theme/app_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../data/dashboard_repository.dart';
import '../../vehicles/views/vehicle_entry_page.dart';

/// يراقب العودة إلى لوحة التحكم لتحديث المؤشرات بعد إغلاق صفحات العمليات.
final RouteObserver<PageRoute<dynamic>> dashboardRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

/// يعرض التاريخ ومؤشرات المبيعات والمركبات المفتوحة في الصفحة الرئيسية.
class DashboardOverview extends StatefulWidget {
  const DashboardOverview({super.key});

  @override
  State<DashboardOverview> createState() => _DashboardOverviewState();
}

class _DashboardOverviewState extends State<DashboardOverview>
    with WidgetsBindingObserver, RouteAware {
  final DashboardRepository _repository = DashboardRepository();
  Map<String, Object?>? _overview;
  bool _loading = true;
  String? _error;
  PageRoute<dynamic>? _subscribedRoute;

  static const List<String> _weekdays = [
    'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس',
    'الجمعة', 'السبت', 'الأحد',
  ];

  static const List<String> _gregorianMonths = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        dashboardRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      dashboardRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPopNext() => _load();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    dashboardRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// يعيد تحميل الأرقام عند فتح الصفحة أو الرجوع إلى التطبيق.
  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await _repository.loadOverview(DateTime.now());
      if (!mounted) return;
      setState(() {
        _overview = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _hijriDate(DateTime date) {
    try {
      HijriDate.setLocal('ar');
      return HijriDate.fromDate(date).fullDate();
    } catch (_) {
      return 'تعذر تحويل التاريخ الهجري';
    }
  }

  Widget _dateCard(DateTime now) {
    final weekday = _weekdays[now.weekday - 1];
    final gregorian =
        '${now.day} ${_gregorianMonths[now.month - 1]} ${now.year}';
    final hijri = _hijriDate(now);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E9E4)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  gregorian,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppStyles.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  hijri,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppStyles.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 46,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            color: const Color(0xFFE5EBE7),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  weekday,
                  style: const TextStyle(
                    color: AppStyles.primary,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 20),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 22,
              decoration: BoxDecoration(
                color: AppStyles.primary,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppStyles.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      );

  /// يفتح تسجيل المركبة المحددة مباشرة من قائمة الحركة.
  Future<void> _openVehicle(Map<String, Object?> vehicle) async {
    final id = vehicle['id']?.toString();
    if (id == null || id.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => VehicleEntryPage(initialVehicleId: id),
      ),
    );
  }

  Widget _vehicleListCard(
    List<Map<String, Object?>> vehicles,
    int total,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 7),
      decoration: _cardDecoration,
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'المركبات غير المقفلة',
                  style: TextStyle(
                    color: AppStyles.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '$total مركبة',
                style: TextStyle(
                  color: total == 0 ? AppStyles.success : AppStyles.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFFE8EDE9)),
          if (vehicles.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 22),
              child: Text(
                'لا توجد مركبات مفتوحة حالياً',
                style: TextStyle(
                  color: AppStyles.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            )
          else ...[
            for (var index = 0; index < vehicles.length; index++) ...[
              if (index > 0)
                const Divider(height: 1, color: Color(0xFFE8EDE9)),
              _vehicleRow(vehicles[index]),
            ],
            if (total > vehicles.length)
              Padding(
                padding: const EdgeInsets.only(top: 7, bottom: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'أحدث ${vehicles.length} من أصل $total',
                    style: const TextStyle(
                      color: AppStyles.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _vehicleRow(Map<String, Object?> vehicle) {
    final code = vehicle['code']?.toString() ?? '';
    final number = vehicle['vehicle_number']?.toString().trim() ?? '';
    final supplier = vehicle['supplier_name']?.toString() ?? 'بدون مورد';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openVehicle(vehicle),
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      number.isEmpty ? 'مركبة رقم $code' : number,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppStyles.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      supplier,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppStyles.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'تسجيل #$code',
                    style: const TextStyle(
                      color: AppStyles.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: Color(0xFF84928A),
                    size: 20,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6ECE8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080D3828),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      );

  /// يعرض المبيعات كقيمة رئيسية وبقية مؤشرات اليوم في صف واحد واضح.
  Widget _metrics(Map<String, Object?> stats) {
    final currency = (stats['currency_symbol'] ?? '').toString();
    final secondary = [
      (
        title: 'فواتير المبيعات',
        value: AppNumberFormat.format(stats['invoice_count'] ?? 0),
        unit: 'فاتورة',
      ),
      (
        title: 'مركبات البيع',
        value: AppNumberFormat.format(stats['selling_vehicle_count'] ?? 0),
        unit: 'مركبة',
      ),
      (
        title: 'صافي الكميات',
        value: AppNumberFormat.format(stats['net_quantity'] ?? 0),
        unit: 'وحدة',
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'صافي المبيعات',
            style: TextStyle(
              color: AppStyles.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    AppNumberFormat.format(stats['net_sales'] ?? 0),
                    style: const TextStyle(
                      color: AppStyles.primary,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
              if (currency.isNotEmpty) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    currency,
                    style: const TextStyle(
                      color: AppStyles.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFE8EDE9)),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < secondary.length; index++) ...[
                if (index > 0)
                  const SizedBox(
                    height: 43,
                    child: VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: Color(0xFFE8EDE9),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: index == 0 ? 0 : 10,
                      end: index == secondary.length - 1 ? 0 : 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          secondary[index].title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppStyles.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            secondary[index].value,
                            style: const TextStyle(
                              color: AppStyles.textPrimary,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          secondary[index].unit,
                          style: const TextStyle(
                            color: AppStyles.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _content() {
    final now = DateTime.now();
    if (_loading && _overview == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppStyles.primary),
      );
    }
    if (_error != null && _overview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  color: AppStyles.error, size: 36),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppStyles.textSecondary),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _load,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    final stats = Map<String, Object?>.from(
      (_overview?['stats'] as Map?) ?? const {},
    );
    final vehicles = ((_overview?['vehicles'] as List?) ?? const [])
        .map((row) => Map<String, Object?>.from(row as Map))
        .toList();
    final openCount = (_overview?['open_vehicle_count'] as num?)?.toInt() ?? 0;

    return RefreshIndicator(
      onRefresh: _load,
      color: AppStyles.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _dateCard(now),
              _sectionTitle('حركة المركبات'),
              _vehicleListCard(vehicles, openCount),
              _sectionTitle('ملخص اليوم'),
              _metrics(stats),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'تعذر تحديث بعض البيانات: $_error',
                    style: const TextStyle(
                      color: AppStyles.error,
                      fontSize: 12,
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
  Widget build(BuildContext context) => SafeArea(
        child: ColoredBox(
          color: const Color(0xFFF6F8F6),
          child: _content(),
        ),
      );
}
