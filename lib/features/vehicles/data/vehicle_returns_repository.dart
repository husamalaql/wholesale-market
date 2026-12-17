import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// يدير مردودات المركبات ومسوداتها ويربط كل كمية بالصنف الأصلي في المركبة.
class VehicleReturnsRepository {
  VehicleReturnsRepository({AuthDatabase? database})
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

  String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  Future<int> nextCode() async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_returns',
    );
    return rows.first['n'] as int;
  }

  Future<Map<String, List<Map<String, Object?>>>> lookups() async {
    final db = await _database.database;
    final rows = await Future.wait([
      db.rawQuery('''
        SELECT v.id, v.code, v.vehicle_number, v.date, s.name AS supplier_name,
               s.phone AS supplier_phone
        FROM vehicles v
        JOIN suppliers s ON s.id = v.supplier_id
        ORDER BY v.code DESC
      '''),
    ]);
    return {'vehicles': rows.first};
  }

  /// يعرض الأصناف الأصلية مع الكمية المباعة والمردودة والمتبقية فعلياً.
  Future<List<Map<String, Object?>>> availableItems(
    String vehicleId, {
    String? excludeReturnId,
  }) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT vi.id AS vehicle_item_id, vi.item_id, vi.code AS item_code,
             i.name AS item_name, i.unit AS item_unit,
             vi.quantity AS original_quantity,
             COALESCE((
               SELECT SUM(si.quantity - COALESCE((
                 SELECT SUM(sri.quantity)
                 FROM sales_return_items sri
                 WHERE sri.sales_item_id = si.id
               ), 0))
               FROM sales_items si
               JOIN sales s ON s.id = si.sales_id
               WHERE si.vehicle_item_id = vi.id
             ), 0) AS sold_quantity,
             COALESCE((
               SELECT SUM(ri.quantity)
               FROM vehicle_return_items ri
               JOIN vehicle_returns r ON r.id = ri.return_id
               WHERE ri.vehicle_item_id = vi.id
                 AND (? IS NULL OR r.id <> ?)
             ), 0) AS returned_quantity,
             vi.quantity
               - COALESCE((
                   SELECT SUM(si.quantity - COALESCE((
                 SELECT SUM(sri.quantity)
                 FROM sales_return_items sri
                 WHERE sri.sales_item_id = si.id
               ), 0))
                   FROM sales_items si
                   WHERE si.vehicle_item_id = vi.id
                 ), 0)
               - COALESCE((
                   SELECT SUM(ri.quantity)
                   FROM vehicle_return_items ri
                   JOIN vehicle_returns r ON r.id = ri.return_id
                   WHERE ri.vehicle_item_id = vi.id
                     AND (? IS NULL OR r.id <> ?)
                 ), 0) AS remaining_quantity
      FROM vehicle_items vi
      JOIN items i ON i.id = vi.item_id
      WHERE vi.vehicle_id = ?
      ORDER BY vi.code
    ''', [excludeReturnId, excludeReturnId, excludeReturnId, excludeReturnId, vehicleId]);
  }

  /// يحفظ المردود وتفاصيله ذرياً مع إعادة فحص الكميات داخل المعاملة.
  Future<String> save({
    String? id,
    String? draftId,
    int? code,
    required String vehicleId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    if (items.isEmpty) throw StateError('أضف كمية مردود لصنف واحد على الأقل');
    final db = await _database.database;
    final returnId = id ?? _uuid();
    await db.transaction((txn) async {
      final closed = await txn.query(
        'vehicle_closures', columns: ['id'],
        where: "vehicle_id = ? AND status = 'closed'",
        whereArgs: [vehicleId], limit: 1,
      );
      if (closed.isNotEmpty) throw StateError('لا يمكن تسجيل أو تعديل مردود لمركبة مقفلة');
      final vehicle = await txn.query(
        'vehicles', columns: ['id'], where: 'id = ?', whereArgs: [vehicleId], limit: 1,
      );
      if (vehicle.isEmpty) throw StateError('تسجيل المركبة المحدد غير موجود');

      final existing = id == null
          ? <Map<String, Object?>>[]
          : await txn.query('vehicle_returns', columns: ['time'], where: 'id = ?', whereArgs: [returnId], limit: 1);
      final draftRows = id == null && draftId != null
          ? await txn.query('vehicle_return_drafts', columns: ['time'],
              where: 'id = ?', whereArgs: [draftId], limit: 1)
          : <Map<String, Object?>>[];
      final nextCode = code ??
          ((await txn.rawQuery('SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_returns')).first['n'] as int);
      final recordTime = existing.isNotEmpty
          ? existing.first['time']
          : (draftRows.isNotEmpty ? draftRows.first['time'] : _time());
      final sourceTotals = <String, double>{};
      for (final item in items) {
        final sourceId = item['vehicle_item_id'] as String?;
        final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
        if (sourceId == null || !quantity.isFinite || quantity <= 0) {
          throw StateError('أدخل كمية مردود صحيحة');
        }
        sourceTotals.update(sourceId, (value) => value + quantity, ifAbsent: () => quantity);
      }

      for (final entry in sourceTotals.entries) {
        final rows = await txn.rawQuery('''
          SELECT vi.quantity
            - COALESCE((SELECT SUM(si.quantity - COALESCE((
                 SELECT SUM(sri.quantity)
                 FROM sales_return_items sri
                 WHERE sri.sales_item_id = si.id
               ), 0)) FROM sales_items si
                        WHERE si.vehicle_item_id = vi.id), 0)
            - COALESCE((SELECT SUM(ri.quantity) FROM vehicle_return_items ri
                        JOIN vehicle_returns r ON r.id = ri.return_id
                        WHERE ri.vehicle_item_id = vi.id
                          AND (? IS NULL OR r.id <> ?)), 0) AS remaining
          FROM vehicle_items vi
          WHERE vi.id = ? AND vi.vehicle_id = ?
        ''', [id, id, entry.key, vehicleId]);
        if (rows.isEmpty) throw StateError('الصنف المحدد لا يتبع تسجيل المركبة');
        final remaining = (rows.first['remaining'] as num).toDouble();
        if (entry.value > remaining + 0.000000001) {
          throw StateError('كمية المردود أكبر من المتبقي للصنف: $remaining');
        }
      }

      await txn.insert('vehicle_returns', {
        'id': returnId,
        'code': nextCode,
        'vehicle_id': vehicleId,
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': recordTime,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('vehicle_return_items', where: 'return_id = ?', whereArgs: [returnId]);
      for (final item in items) {
        await txn.insert('vehicle_return_items', {
          'id': _uuid(),
          'code': await _nextItemCode(txn),
          'return_id': returnId,
          'vehicle_item_id': item['vehicle_item_id'],
          'item_id': item['item_id'],
          'quantity': item['quantity'],
        });
      }
      if (draftId != null) {
        await txn.delete('vehicle_return_drafts', where: 'id = ?', whereArgs: [draftId]);
      }
    });
    return returnId;
  }

  Future<int> _nextItemCode(Transaction txn) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_return_items',
    );
    return rows.first['n'] as int;
  }

  Future<Map<String, Object?>?> byId(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT r.*, v.vehicle_number, v.code AS vehicle_code,
             v.supplier_id, s.name AS supplier_name, s.phone AS supplier_phone
      FROM vehicle_returns r
      JOIN vehicles v ON v.id = r.vehicle_id
      JOIN suppliers s ON s.id = v.supplier_id
      WHERE r.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT ri.id, ri.code, ri.vehicle_item_id, ri.item_id, ri.quantity,
             i.name AS item_name, i.unit AS item_unit,
             vi.quantity AS original_quantity
      FROM vehicle_return_items ri
      JOIN items i ON i.id = ri.item_id
      JOIN vehicle_items vi ON vi.id = ri.vehicle_item_id
      WHERE ri.return_id = ?
      ORDER BY ri.code
    ''', [id]);
    return record;
  }

  Future<List<Map<String, Object?>>> all() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT r.id, r.code, r.vehicle_id, r.reference, r.statement, r.date, r.time,
             v.vehicle_number, v.code AS vehicle_code,
             s.name AS supplier_name, s.phone AS supplier_phone,
             (SELECT GROUP_CONCAT(
                (CASE WHEN ri.quantity = CAST(ri.quantity AS INTEGER)
                  THEN CAST(CAST(ri.quantity AS INTEGER) AS TEXT)
                  ELSE CAST(ri.quantity AS TEXT) END) || ' ' || i.name, '، ')
              FROM vehicle_return_items ri
              JOIN items i ON i.id = ri.item_id
              WHERE ri.return_id = r.id) AS item_names,
             (SELECT COALESCE(SUM(ri.quantity), 0)
              FROM vehicle_return_items ri WHERE ri.return_id = r.id) AS total_quantity
      FROM vehicle_returns r
      JOIN vehicles v ON v.id = r.vehicle_id
      JOIN suppliers s ON s.id = v.supplier_id
      ORDER BY r.code DESC
    ''');
  }

  /// يحفظ مسودة مردود حتى لو لم يتم اختيار المركبة أو الأصناف بعد.
  Future<String> saveDraft({
    String? id,
    String? vehicleId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    final db = await _database.database;
    final draftId = id ?? _uuid();
    await db.transaction((txn) async {
      final old = id == null ? <Map<String, Object?>>[] : await txn.query(
        'vehicle_return_drafts', columns: ['code', 'time'], where: 'id = ?', whereArgs: [draftId], limit: 1,
      );
      final next = (await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_return_drafts',
      )).first['n'] as int;
      await txn.insert('vehicle_return_drafts', {
        'id': draftId,
        'code': old.isEmpty ? next : old.first['code'],
        'vehicle_id': vehicleId,
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': old.isEmpty ? _time() : old.first['time'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('vehicle_return_draft_items', where: 'draft_id = ?', whereArgs: [draftId]);
      for (final item in items) {
        final sourceId = item['vehicle_item_id'];
        final itemId = item['item_id'];
        if (sourceId == null || itemId == null) continue;
        await txn.insert('vehicle_return_draft_items', {
          'id': _uuid(),
          'code': await _nextDraftItemCode(txn),
          'draft_id': draftId,
          'vehicle_item_id': sourceId,
          'item_id': itemId,
          'quantity': item['quantity'],
        });
      }
    });
    return draftId;
  }

  Future<int> _nextDraftItemCode(Transaction txn) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_return_draft_items',
    );
    return rows.first['n'] as int;
  }

  Future<Map<String, Object?>?> draftById(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT d.*, v.vehicle_number, v.code AS vehicle_code,
             v.supplier_id, s.name AS supplier_name, s.phone AS supplier_phone
      FROM vehicle_return_drafts d
      LEFT JOIN vehicles v ON v.id = d.vehicle_id
      LEFT JOIN suppliers s ON s.id = v.supplier_id
      WHERE d.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT ri.id, ri.code, ri.vehicle_item_id, ri.item_id, ri.quantity,
             i.name AS item_name, i.unit AS item_unit
      FROM vehicle_return_draft_items ri
      JOIN items i ON i.id = ri.item_id
      WHERE ri.draft_id = ?
      ORDER BY ri.code
    ''', [id]);
    return record;
  }

  Future<List<Map<String, Object?>>> allDrafts() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT d.id, d.code, d.vehicle_id, d.reference, d.statement, d.date, d.time,
             v.vehicle_number, v.code AS vehicle_code,
             s.name AS supplier_name, s.phone AS supplier_phone,
             (SELECT GROUP_CONCAT(
                (CASE WHEN ri.quantity = CAST(ri.quantity AS INTEGER)
                  THEN CAST(CAST(ri.quantity AS INTEGER) AS TEXT)
                  ELSE CAST(ri.quantity AS TEXT) END) || ' ' || i.name, '، ')
              FROM vehicle_return_draft_items ri
              JOIN items i ON i.id = ri.item_id
              WHERE ri.draft_id = d.id) AS item_names,
             (SELECT COALESCE(SUM(ri.quantity), 0)
              FROM vehicle_return_draft_items ri WHERE ri.draft_id = d.id) AS total_quantity
      FROM vehicle_return_drafts d
      LEFT JOIN vehicles v ON v.id = d.vehicle_id
      LEFT JOIN suppliers s ON s.id = v.supplier_id
      ORDER BY d.code DESC
    ''');
  }

  Future<void> delete(String id) async {
    final db = await _database.database;
    final closed = await db.rawQuery("""
      SELECT vc.id FROM vehicle_returns r
      JOIN vehicle_closures vc ON vc.vehicle_id = r.vehicle_id
      WHERE r.id = ? AND vc.status = 'closed' LIMIT 1
    """, [id]);
    if (closed.isNotEmpty) throw StateError('لا يمكن حذف مردود مركبة مقفلة');
    await db.delete('vehicle_returns', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteDraft(String id) async {
    final db = await _database.database;
    await db.delete('vehicle_return_drafts', where: 'id = ?', whereArgs: [id]);
  }

  /// يحول المسودة إلى مردود محفوظ ضمن معاملة الحفظ نفسها.
  Future<String> promoteDraft(String draftId, {
    required String vehicleId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) => save(
    draftId: draftId,
    vehicleId: vehicleId,
    reference: reference,
    statement: statement,
    date: date,
    items: items,
  );
}
