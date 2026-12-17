import 'package:flutter/material.dart';
import 'package:hijri_date/hijri.dart';

import '../../../core/theme/app_styles.dart';
import '../../../core/utils/app_number_format.dart';
import '../data/dashboard_repository.dart';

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

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1B7654), Color(0xFF104A37)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24145C43),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'اليوم • $weekday',
                  style: const TextStyle(
                    color: Color(0xFFD7EEE2),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  gregorian,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  _hijriDate(now),
                  style: const TextStyle(
                    color: Color(0xFFE2F3E9),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, {String? subtitle}) => Padding(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppStyles.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppStyles.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );

  Widget _vehicleListCard(
    List<Map<String, Object?>> vehicles,
    int total,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration,
      child: Column(
        children: [
          Row(
            children: [
              _iconBadge(
                Icons.local_shipping_rounded,
                const Color(0xFFE5F2EB),
                AppStyles.primary,
              ),
              const SizedBox(width: 10),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: total == 0
                      ? const Color(0xFFE8F5EC)
                      : const Color(0xFFFFF2DE),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$total',
                  style: TextStyle(
                    color: total == 0
                        ? AppStyles.success
                        : const Color(0xFF9A5A0A),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vehicles.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 17),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F8F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                children: [
                  Icon(Icons.check_circle_rounded,
                      color: AppStyles.success, size: 27),
                  SizedBox(height: 6),
                  Text(
                    'لا توجد مركبات مفتوحة حالياً',
                    style: TextStyle(
                      color: AppStyles.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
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
                padding: const EdgeInsets.only(top: 9),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'يعرض أحدث ${vehicles.length} من أصل $total مركبة',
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
    final number = vehicle['vehicle_number']?.toString() ?? '';
    final supplier = vehicle['supplier_name']?.toString() ?? 'بدون مورد';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF0F5F2),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.fire_truck_outlined,
              color: AppStyles.primary,
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مركبة #$code • $number',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppStyles.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  supplier,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppStyles.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.circle,
            color: Color(0xFFE0A13B),
            size: 9,
          ),
        ],
      ),
    );
  }

  Widget _iconBadge(IconData icon, Color background, Color foreground) =>
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: foreground, size: 23),
      );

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

  Widget _metricCard({
    required String title,
    required String value,
    required String unit,
    required IconData icon,
    required Color accent,
    required Color tint,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconBadge(icon, tint, accent),
              const Spacer(),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppStyles.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              style: const TextStyle(
                color: AppStyles.textPrimary,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (unit.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              unit,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metrics(Map<String, Object?> stats) {
    final currency = (stats['currency_symbol'] ?? '').toString();
    final values = [
      (
        title: 'صافي مبيعات اليوم',
        value: AppNumberFormat.format(stats['net_sales'] ?? 0),
        unit: currency,
        icon: Icons.payments_rounded,
        accent: const Color(0xFF16764F),
        tint: const Color(0xFFE5F4EB),
      ),
      (
        title: 'فواتير المبيعات',
        value: AppNumberFormat.format(stats['invoice_count'] ?? 0),
        unit: 'فاتورة اليوم',
        icon: Icons.receipt_long_rounded,
        accent: const Color(0xFF2369A8),
        tint: const Color(0xFFE8F1FA),
      ),
      (
        title: 'مركبات تم البيع منها',
        value: AppNumberFormat.format(stats['selling_vehicle_count'] ?? 0),
        unit: 'مركبة اليوم',
        icon: Icons.local_shipping_rounded,
        accent: const Color(0xFF9B6417),
        tint: const Color(0xFFFFF3DF),
      ),
      (
        title: 'صافي الكميات المباعة',
        value: AppNumberFormat.format(stats['net_quantity'] ?? 0),
        unit: 'وحدة اليوم',
        icon: Icons.inventory_2_rounded,
        accent: const Color(0xFF7252A1),
        tint: const Color(0xFFF0EBF8),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620 ? 4 : 2;
        const gap = 10.0;
        final width =
            (constraints.maxWidth - (gap * (columns - 1))) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final metric in values)
              SizedBox(
                width: width,
                child: _metricCard(
                  title: metric.title,
                  value: metric.value,
                  unit: metric.unit,
                  icon: metric.icon,
                  accent: metric.accent,
                  tint: metric.tint,
                ),
              ),
          ],
        );
      },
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
              _sectionTitle(
                'حركة المركبات',
                subtitle: 'متابعة المركبات التي لم يتم إقفالها بعد',
              ),
              _vehicleListCard(vehicles, openCount),
              _sectionTitle(
                'ملخص اليوم',
                subtitle: 'إحصائيات المبيعات المسجلة خلال اليوم',
              ),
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
