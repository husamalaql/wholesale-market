import '../../auth/data/auth_database.dart';

/// يجمع مؤشرات اليوم وحركة المركبات المفتوحة من سجلات SQLite الفعلية.
class DashboardRepository {
  DashboardRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// يعيد المبيعات والمرتجعات والفواتير ومركبات البيع خلال اليوم.
  Future<Map<String, Object?>> loadOverview(DateTime date) async {
    final db = await _database.database;
    final dateKey = _dateKey(date);

    final results = await Future.wait([
      db.rawQuery('''
        SELECT
          COALESCE((
            SELECT SUM(total_amount) FROM sales
            WHERE substr(date, 1, 10) = ?
          ), 0) AS gross_sales,
          COALESCE((
            SELECT SUM(total_amount) FROM sales_returns
            WHERE substr(date, 1, 10) = ?
          ), 0) AS sales_returns_amount,
          COALESCE((
            SELECT COUNT(*) FROM sales
            WHERE substr(date, 1, 10) = ?
          ), 0) AS invoice_count,
          COALESCE((
            SELECT COUNT(*) FROM sales_returns
            WHERE substr(date, 1, 10) = ?
          ), 0) AS return_count,
          COALESCE((
            SELECT COUNT(DISTINCT vehicle_id) FROM sales
            WHERE substr(date, 1, 10) = ?
          ), 0) AS selling_vehicle_count,
          (SELECT currency_symbol FROM institutions LIMIT 1) AS currency_symbol
      ''', [dateKey, dateKey, dateKey, dateKey, dateKey]),
      db.rawQuery('''
        SELECT
          v.id,
          v.code,
          v.vehicle_number,
          v.date,
          s.name AS supplier_name,
          (
            SELECT COUNT(*)
            FROM vehicle_items vi
            WHERE vi.vehicle_id = v.id
          ) AS item_count,
          (
            SELECT COUNT(*)
            FROM sales sl
            WHERE sl.vehicle_id = v.id
          ) AS invoice_count
        FROM vehicles v
        JOIN suppliers s ON s.id = v.supplier_id
        WHERE NOT EXISTS (
          SELECT 1 FROM vehicle_closures vc
          WHERE vc.vehicle_id = v.id AND vc.status = 'closed'
        )
        ORDER BY v.code DESC
        LIMIT 5
      '''),
      db.rawQuery('''
        SELECT COUNT(*) AS total
        FROM vehicles v
        WHERE NOT EXISTS (
          SELECT 1 FROM vehicle_closures vc
          WHERE vc.vehicle_id = v.id AND vc.status = 'closed'
        )
      '''),
    ]);

    final stats = Map<String, Object?>.from(results[0].first);
    final grossSales = (stats['gross_sales'] as num?)?.toDouble() ?? 0;
    final returnsAmount =
        (stats['sales_returns_amount'] as num?)?.toDouble() ?? 0;
    stats['net_sales'] = grossSales - returnsAmount;

    return {
      'stats': stats,
      'vehicles': results[1],
      'open_vehicle_count': results[2].first['total'] as int,
    };
  }
}