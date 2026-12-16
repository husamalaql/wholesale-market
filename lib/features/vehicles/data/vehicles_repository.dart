import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../../features/auth/data/auth_database.dart';

/// يدير تسجيل المركبات وأصنافها والبيانات المرتبطة بها داخل قاعدة SQLite.
class VehiclesRepository {
  VehiclesRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  Future<int> nextCode() async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS next_code FROM vehicles',
    );
    return rows.first['next_code'] as int;
  }

  Future<Map<String, List<Map<String, Object?>>>> lookups() async {
    final db = await _database.database;
    final results = await Future.wait([
      db.query('suppliers', where: "status = 'active'", orderBy: 'name COLLATE NOCASE'),
      db.rawQuery('''
        SELECT i.id, i.code, i.name, i.unit,
               COALESCE(SUM(vi.quantity), 0) AS total_quantity,
               COALESCE(SUM(COALESCE(sold.sold_quantity, 0)), 0) AS sold_quantity,
               COALESCE(SUM(vi.quantity), 0) -
                 COALESCE(SUM(COALESCE(sold.sold_quantity, 0)), 0) AS remaining_quantity
        FROM items i
        LEFT JOIN vehicle_items vi ON vi.item_id = i.id
        LEFT JOIN (
          SELECT vehicle_item_id, SUM(quantity) AS sold_quantity
          FROM sales_items
          GROUP BY vehicle_item_id
        ) sold ON sold.vehicle_item_id = vi.id
        WHERE i.status = 'active'
        GROUP BY i.id, i.code, i.name, i.unit
        ORDER BY i.name COLLATE NOCASE
      '''),
      db.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1),
      db.query('warehouses', where: "status = 'active'", orderBy: 'name COLLATE NOCASE'),
    ]);
    return {
      'suppliers': results[0],
      'items': results[1],
      'currency': results[2],
      'warehouses': results[3],
    };
  }

  Future<Map<String, Object?>> lastSelections() async {
    final db = await _database.database;
    final rows = await db.query(
      'app_settings',
      where: 'setting_key = ?',
      whereArgs: ['vehicle_last_warehouse_id'],
    );
    return {for (final row in rows) row['setting_key'] as String: row['setting_value']};
  }

  Future<void> save({
    String? id,
    int? code,
    required String supplierId,
    required String vehicleNumber,
    required String driverName,
    String? reference,
    String? statement,
    required DateTime date,
    required String warehouseId,
    required List<Map<String, Object?>> items,
  }) async {
    if (items.isEmpty) throw StateError('أضف صنفاً واحداً على الأقل');
    final db = await _database.database;
    await db.transaction((txn) async {
      final nextCode = code ??
          ((await txn.rawQuery(
            'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicles',
          )).first['n'] as int);
      final vehicleId = id ?? _uuid();
      final institutionRows = await txn.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1);
      if (institutionRows.isEmpty) throw StateError('بيانات العملة غير مسجلة');
      final existingCurrency = id == null
          ? <Map<String, Object?>>[]
          : await txn.query('vehicles',
              columns: ['currency_name', 'currency_symbol'],
              where: 'id = ?', whereArgs: [vehicleId], limit: 1);
      final institutionCurrency = existingCurrency.isNotEmpty
          ? existingCurrency.first
          : institutionRows.first;
      final values = <String, Object?>{
        'id': vehicleId,
        'code': nextCode,
        'supplier_id': supplierId,
        'vehicle_number': vehicleNumber.trim(),
        'driver_name': driverName.trim(),
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'currency_name': institutionCurrency['currency_name'],
        'currency_symbol': institutionCurrency['currency_symbol'],
        'warehouse_id': warehouseId,
      };
      if (id == null) {
        await txn.insert('vehicles', values, conflictAlgorithm: ConflictAlgorithm.abort);
      } else {
        await txn.update('vehicles', values..remove('id'),
            where: 'id = ?', whereArgs: [vehicleId]);
      }

      final existingRows = id == null
          ? <Map<String, Object?>>[]
          : await txn.query(
              'vehicle_items',
              columns: ['id'],
              where: 'vehicle_id = ?',
              whereArgs: [vehicleId],
            );
      final existingIds = existingRows.map((row) => row['id'] as String).toSet();
      final retainedIds = <String>{};

      for (final item in items) {
        final itemId = item['id'] as String?;
        if (itemId != null && existingIds.contains(itemId)) {
          final soldRows = await txn.rawQuery(
            'SELECT COALESCE(SUM(quantity), 0) AS sold FROM sales_items WHERE vehicle_item_id = ?',
            [itemId],
          );
          final soldQuantity = (soldRows.first['sold'] as num).toDouble();
          final oldItemRows = await txn.query(
            'vehicle_items',
            columns: ['item_id'],
            where: 'id = ?',
            whereArgs: [itemId],
            limit: 1,
          );
          if (soldQuantity > 0 &&
              oldItemRows.first['item_id'] != item['item_id']) {
            throw StateError('لا يمكن تغيير الصنف بعد تسجيل مبيعات عليه');
          }
          final newQuantity = (item['quantity'] as num).toDouble();
          if (newQuantity < soldQuantity) {
            throw StateError('لا يمكن تقليل كمية الصنف عن الكمية المباعة');
          }
          await txn.update(
            'vehicle_items',
            {
              'item_id': item['item_id'],
              'quantity': item['quantity'],
              'selling_price': item['selling_price'],
            },
            where: 'id = ?',
            whereArgs: [itemId],
          );
          retainedIds.add(itemId);
        } else {
          await txn.insert('vehicle_items', {
            'id': _uuid(),
            'code': await _nextItemCode(txn),
            'vehicle_id': vehicleId,
            'item_id': item['item_id'],
            'quantity': item['quantity'],
            'selling_price': item['selling_price'],
          });
        }
      }

      for (final oldId in existingIds.difference(retainedIds)) {
        final soldRows = await txn.rawQuery(
          'SELECT COALESCE(SUM(quantity), 0) AS sold FROM sales_items WHERE vehicle_item_id = ?',
          [oldId],
        );
        final soldQuantity = (soldRows.first['sold'] as num).toDouble();
        if (soldQuantity > 0) {
          throw StateError('لا يمكن حذف صنف مرتبط بتسجيل مبيعات');
        }
        await txn.delete('vehicle_items', where: 'id = ?', whereArgs: [oldId]);
      }

      await txn.insert('app_settings', {
        'setting_key': 'vehicle_last_warehouse_id',
        'setting_value': warehouseId,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<int> _nextItemCode(Transaction txn) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_items',
    );
    return rows.first['n'] as int;
  }

  Future<void> delete(String id) async {
    final db = await _database.database;
    final sales = await db.query(
      'sales',
      columns: ['id'],
      where: 'vehicle_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (sales.isNotEmpty) {
      throw StateError('لا يمكن حذف تسجيل مركبة مرتبط بتسجيلات مبيعات');
    }
    await db.delete('vehicles', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, Object?>?> byId(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT v.*, s.name AS supplier_name, s.phone AS supplier_phone,
             w.name AS warehouse_name
      FROM vehicles v
      JOIN suppliers s ON s.id = v.supplier_id
      JOIN warehouses w ON w.id = v.warehouse_id
      WHERE v.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await txnItems(db, id);
    return record;
  }

  Future<List<Map<String, Object?>>> txnItems(Database db, String vehicleId) async {
    return db.rawQuery('''
      SELECT vi.id, vi.code, vi.item_id, vi.quantity, vi.selling_price,
             i.name AS item_name, i.unit AS item_unit
      FROM vehicle_items vi
      JOIN items i ON i.id = vi.item_id
      WHERE vi.vehicle_id = ?
      ORDER BY vi.code
    ''', [vehicleId]);
  }

  Future<List<Map<String, Object?>>> all() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT v.id, v.code, v.vehicle_number, v.driver_name, v.reference,
             v.statement, v.date, s.name AS supplier_name, s.phone AS supplier_phone,
             v.currency_name, v.currency_symbol,
             w.name AS warehouse_name,
             (SELECT GROUP_CONCAT(
                       (CASE
                         WHEN vi.quantity = CAST(vi.quantity AS INTEGER)
                         THEN CAST(CAST(vi.quantity AS INTEGER) AS TEXT)
                         ELSE CAST(vi.quantity AS TEXT)
                       END) || i.name,
                       '، '
                     )
                FROM vehicle_items vi JOIN items i ON i.id = vi.item_id
               WHERE vi.vehicle_id = v.id) AS item_names
      FROM vehicles v
      JOIN suppliers s ON s.id = v.supplier_id
      JOIN warehouses w ON w.id = v.warehouse_id
      ORDER BY v.code DESC
    ''');
  }


  /// يحفظ المسودة أو يحدّثها مع أصنافها ضمن معاملة ذرية واحدة.
  Future<String> saveDraft({
    String? id,
    String? supplierId,
    required String vehicleNumber,
    required String driverName,
    String? reference,
    String? statement,
    required DateTime date,
    String? warehouseId,
    required List<Map<String, Object?>> items,
  }) async {
    final db = await _database.database;
    final draftId = id ?? _uuid();
    await db.transaction((txn) async {
      final existing = id == null ? <Map<String, Object?>>[] : await txn.query(
        'vehicle_drafts', columns: ['code'], where: 'id = ?', whereArgs: [draftId],
      );
      final codeRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_drafts',
      );
      final institutionRows = await txn.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1);
      final existingCurrency = id == null
          ? <Map<String, Object?>>[]
          : await txn.query('vehicle_drafts',
              columns: ['currency_name', 'currency_symbol'],
              where: 'id = ?', whereArgs: [draftId], limit: 1);
      final institutionCurrency = existingCurrency.isNotEmpty
          ? existingCurrency.first
          : (institutionRows.isEmpty ? <String, Object?>{} : institutionRows.first);
      await txn.insert('vehicle_drafts', {
        'id': draftId,
        'code': existing.isEmpty ? codeRows.first['n'] : existing.first['code'],
        'supplier_id': supplierId,
        'vehicle_number': vehicleNumber.trim(),
        'driver_name': driverName.trim(),
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'currency_name': institutionCurrency['currency_name'],
        'currency_symbol': institutionCurrency['currency_symbol'],
        'warehouse_id': warehouseId,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('vehicle_draft_items', where: 'draft_id = ?', whereArgs: [draftId]);
      for (final item in items) {
        await txn.insert('vehicle_draft_items', {
          'id': _uuid(),
          'code': await _nextDraftItemCode(txn),
          'draft_id': draftId,
          'item_id': item['item_id'],
          'quantity': item['quantity'],
          'selling_price': item['selling_price'],
        });
      }
    });
    return draftId;
  }

  Future<int> _nextDraftItemCode(Transaction txn) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicle_draft_items',
    );
    return rows.first['n'] as int;
  }

  /// يجلب مسودة واحدة مع أصنافها والبيانات الوصفية للحقول.
  Future<Map<String, Object?>?> draftById(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT d.*, s.name AS supplier_name, s.phone AS supplier_phone,
             d.currency_name, d.currency_symbol,
             w.name AS warehouse_name
      FROM vehicle_drafts d
      LEFT JOIN suppliers s ON s.id = d.supplier_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      WHERE d.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT vi.id, vi.code, vi.item_id, vi.quantity, vi.selling_price,
             i.name AS item_name, i.unit AS item_unit
      FROM vehicle_draft_items vi
      JOIN items i ON i.id = vi.item_id
      WHERE vi.draft_id = ?
      ORDER BY vi.code
    ''', [id]);
    return record;
  }

  /// يعرض المسودات بأعمدة متوافقة مع جدول سجل المركبات.
  Future<List<Map<String, Object?>>> allDrafts() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT d.id, d.code, d.vehicle_number, d.driver_name, d.reference,
             d.statement, d.date, s.name AS supplier_name, s.phone AS supplier_phone,
             d.currency_name, d.currency_symbol,
             w.name AS warehouse_name,
             (SELECT GROUP_CONCAT(
                       (CASE
                         WHEN vi.quantity = CAST(vi.quantity AS INTEGER)
                         THEN CAST(CAST(vi.quantity AS INTEGER) AS TEXT)
                         ELSE CAST(vi.quantity AS TEXT)
                       END) || ' ' || i.name, '، '
                     )
                FROM vehicle_draft_items vi JOIN items i ON i.id = vi.item_id
               WHERE vi.draft_id = d.id) AS item_names
      FROM vehicle_drafts d
      LEFT JOIN suppliers s ON s.id = d.supplier_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      ORDER BY d.code DESC
    ''');
  }

  Future<void> deleteDraft(String id) async {
    final db = await _database.database;
    await db.delete('vehicle_drafts', where: 'id = ?', whereArgs: [id]);
  }

  /// يحوّل المسودة إلى فاتورة ويحذفها ضمن المعاملة نفسها بعد نجاح الإدراج.
  Future<void> promoteDraft(String draftId, {
    required String supplierId,
    required String vehicleNumber,
    required String driverName,
    String? reference,
    String? statement,
    required DateTime date,
    required String warehouseId,
    required List<Map<String, Object?>> items,
  }) async {
    if (items.isEmpty) throw StateError('أضف صنفاً واحداً على الأقل');
    final db = await _database.database;
    await db.transaction((txn) async {
      final codeRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM vehicles',
      );
      final vehicleId = _uuid();
      final institutionRows = await txn.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1);
      if (institutionRows.isEmpty) throw StateError('بيانات العملة غير مسجلة');
      final draftRows = await txn.query(
        'vehicle_drafts',
        columns: ['currency_name', 'currency_symbol'],
        where: 'id = ?', whereArgs: [draftId], limit: 1,
      );
      final draftCurrency = draftRows.isEmpty ? <String, Object?>{} : draftRows.first;
      final institutionCurrency = draftCurrency['currency_name'] == null
          ? institutionRows.first
          : draftCurrency;
      await txn.insert('vehicles', {
        'id': vehicleId,
        'code': codeRows.first['n'],
        'supplier_id': supplierId,
        'vehicle_number': vehicleNumber.trim(),
        'driver_name': driverName.trim(),
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'currency_name': institutionCurrency['currency_name'],
        'currency_symbol': institutionCurrency['currency_symbol'],
        'warehouse_id': warehouseId,
      });
      for (final item in items) {
        await txn.insert('vehicle_items', {
          'id': _uuid(),
          'code': await _nextItemCode(txn),
          'vehicle_id': vehicleId,
          'item_id': item['item_id'],
          'quantity': item['quantity'],
          'selling_price': item['selling_price'],
        });
      }
      await txn.delete('vehicle_drafts', where: 'id = ?', whereArgs: [draftId]);
      await txn.insert('app_settings', {
        'setting_key': 'vehicle_last_warehouse_id',
        'setting_value': warehouseId,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
