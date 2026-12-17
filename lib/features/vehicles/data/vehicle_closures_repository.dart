import 'dart:math';

import '../../auth/data/auth_database.dart';

/// يدير إقفال المركبات وتقارير مبيعاتها ومصروفاتها وسجل إلغاء الإقفال.
class VehicleClosuresRepository {
  VehicleClosuresRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String _time() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
  }

  Future<int> nextCode() async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_closures',
    );
    return rows.first['n'] as int;
  }

  /// يعرض المركبات مع اسم المورد وحالة الإقفال الحالية.
  Future<List<Map<String, Object?>>> vehicles() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT v.id, v.code, v.vehicle_number, v.date, v.statement, v.reference,
             s.name AS supplier_name,
             EXISTS(
               SELECT 1 FROM vehicle_closures vc
               WHERE vc.vehicle_id = v.id AND vc.status = 'closed'
             ) AS is_closed
      FROM vehicles v
      JOIN suppliers s ON s.id = v.supplier_id
      ORDER BY v.code DESC
    ''');
  }

  /// يجمع المبيعات الصافية حسب اليوم والصنف والوحدة وسعر البيع.
  Future<List<Map<String, Object?>>> salesSummary(String vehicleId) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT substr(s.date, 1, 10) AS sale_date,
             si.item_id, i.name AS item_name, i.unit AS item_unit,
             si.selling_price,
             SUM(si.quantity - COALESCE((
               SELECT SUM(sri.quantity)
               FROM sales_return_items sri
               JOIN sales_returns sr ON sr.id = sri.return_id
               WHERE sri.sales_item_id = si.id
             ), 0)) AS quantity,
             SUM(si.amount - COALESCE((
               SELECT SUM(sri.amount)
               FROM sales_return_items sri
               JOIN sales_returns sr ON sr.id = sri.return_id
               WHERE sri.sales_item_id = si.id
             ), 0)) AS amount
      FROM sales_items si
      JOIN sales s ON s.id = si.sales_id
      JOIN items i ON i.id = si.item_id
      WHERE s.vehicle_id = ?
      GROUP BY substr(s.date, 1, 10), si.item_id, i.name, i.unit, si.selling_price
      HAVING quantity > 0.000000001
      ORDER BY sale_date, i.name COLLATE NOCASE, si.selling_price
    ''', [vehicleId]);
  }

  /// يجمع المصروفات المحملة على المركبة حسب تاريخ العملية.
  Future<List<Map<String, Object?>>> expenseSummary(String vehicleId) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT substr(eo.date, 1, 10) AS expense_date,
             e.name AS expense_name,
             SUM(eoi.amount) AS total_amount
      FROM expense_operations eo
      JOIN expense_operation_items eoi ON eoi.operation_id = eo.id
      JOIN expenses e ON e.id = eoi.expense_id
      WHERE eo.expense_type = 'truck' AND eo.vehicle_id = ?
      GROUP BY substr(eo.date, 1, 10), e.id, e.name
      ORDER BY expense_date, expense_name COLLATE NOCASE
    ''', [vehicleId]);
  }

  Future<Map<String, Object?>?> byId(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT vc.*, v.code AS vehicle_code, v.vehicle_number,
             v.supplier_id, s.name AS supplier_name
      FROM vehicle_closures vc
      JOIN vehicles v ON v.id = vc.vehicle_id
      JOIN suppliers s ON s.id = v.supplier_id
      WHERE vc.id = ?
    ''', [id]);
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }

  /// ينفذ الإقفال بعد التحقق من تصفية كامل الكميات المباعة أو المرتجعة.
  Future<String> close({
    String? id,
    int? code,
    required String vehicleId,
    required DateTime date,
    String? reference,
    String? statement,
  }) async {
    final db = await _database.database;
    final closureId = id ?? _uuid();
    await db.transaction((txn) async {
      final vehicle = await txn.query(
        'vehicles', columns: ['id'], where: 'id = ?', whereArgs: [vehicleId], limit: 1,
      );
      if (vehicle.isEmpty) throw StateError('تسجيل المركبة غير موجود');
      final existing = await txn.query(
        'vehicle_closures', columns: ['id'],
        where: "vehicle_id = ? AND status = 'closed' AND id <> ?",
        whereArgs: [vehicleId, closureId], limit: 1,
      );
      if (existing.isNotEmpty) throw StateError('المركبة مقفلة بالفعل');

      final items = await txn.rawQuery('''
        SELECT vi.id, vi.quantity,
          vi.quantity
          - COALESCE((
            SELECT SUM(si.quantity - COALESCE((
              SELECT SUM(sri.quantity) FROM sales_return_items sri
              WHERE sri.sales_item_id = si.id
            ), 0))
            FROM sales_items si
            JOIN sales s ON s.id = si.sales_id
            WHERE si.vehicle_item_id = vi.id
          ), 0)
          - COALESCE((
            SELECT SUM(vri.quantity)
            FROM vehicle_return_items vri
            WHERE vri.vehicle_item_id = vi.id
          ), 0) AS remaining
        FROM vehicle_items vi
        WHERE vi.vehicle_id = ?
      ''', [vehicleId]);
      if (items.isEmpty) throw StateError('لا يمكن إقفال مركبة دون أصناف');
      final pending = items.where((row) =>
        (row['remaining'] as num).toDouble() > 0.000000001
      ).toList();
      if (pending.isNotEmpty) {
        final remaining = pending.fold<double>(
          0, (sum, row) => sum + (row['remaining'] as num).toDouble(),
        );
        throw StateError(
          'لا يمكن الإقفال؛ توجد كميات غير مسواة مقدارها $remaining',
        );
      }

      final next = code ?? ((await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_closures',
      )).first['n'] as int);
      await txn.insert('vehicle_closures', {
        'id': closureId,
        'code': next,
        'vehicle_id': vehicleId,
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': _time(),
        'status': 'closed',
        'cancelled_at': null,
      });
    });
    return closureId;
  }

  /// يلغي الإقفال دون حذف أثره من سجل الإقفالات.
  Future<void> cancel(String id) async {
    final db = await _database.database;
    final count = await db.update(
      'vehicle_closures',
      {'status': 'cancelled', 'cancelled_at': DateTime.now().toIso8601String()},
      where: "id = ? AND status = 'closed'",
      whereArgs: [id],
    );
    if (count == 0) throw StateError('الإقفال غير نشط أو غير موجود');
  }

  Future<List<Map<String, Object?>>> all() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT vc.id, vc.code, vc.vehicle_id, vc.reference, vc.statement,
             vc.date, vc.time, vc.status, vc.cancelled_at,
             v.vehicle_number, s.name AS supplier_name
      FROM vehicle_closures vc
      JOIN vehicles v ON v.id = vc.vehicle_id
      JOIN suppliers s ON s.id = v.supplier_id
      ORDER BY vc.code DESC
    ''');
  }

  String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
