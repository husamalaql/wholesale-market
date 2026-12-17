import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// يدير مرتجعات المبيعات ويربط كل كمية بسطر الفاتورة الأصلية.
class SalesReturnsRepository {
  SalesReturnsRepository({AuthDatabase? database})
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
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales_returns',
    );
    return rows.first['n'] as int;
  }

  /// يعرض الفواتير مع بيانات العميل أو الصندوق والبائع ونوع البيع.
  Future<List<Map<String, Object?>>> invoices() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT s.id, s.code, s.sale_type, s.account_id, s.account_name,
             s.employee_id, s.date, s.total_quantity, s.total_amount,
             e.name AS employee_name, v.vehicle_number, v.code AS vehicle_code
      FROM sales s
      JOIN employees e ON e.id = s.employee_id
      JOIN vehicles v ON v.id = s.vehicle_id
      ORDER BY s.code DESC
    ''');
  }

  /// يعرض أصناف الفاتورة وكمياتها المتبقية بعد خصم المرتجعات السابقة.
  Future<List<Map<String, Object?>>> availableItems(
    String salesId, {
    String? excludeReturnId,
  }) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT si.id AS sales_item_id, si.item_id, i.code AS item_code,
             i.name AS item_name, i.unit AS item_unit,
             si.quantity AS original_quantity, si.selling_price,
             COALESCE((
               SELECT SUM(ri.quantity)
               FROM sales_return_items ri
               JOIN sales_returns r ON r.id = ri.return_id
               WHERE ri.sales_item_id = si.id
                 AND (? IS NULL OR r.id <> ?)
             ), 0) AS returned_quantity,
             si.quantity - COALESCE((
               SELECT SUM(ri.quantity)
               FROM sales_return_items ri
               JOIN sales_returns r ON r.id = ri.return_id
               WHERE ri.sales_item_id = si.id
                 AND (? IS NULL OR r.id <> ?)
             ), 0) AS remaining_quantity
      FROM sales_items si
      JOIN items i ON i.id = si.item_id
      WHERE si.sales_id = ?
      ORDER BY si.rowid
    ''', [excludeReturnId, excludeReturnId, excludeReturnId, excludeReturnId, salesId]);
  }

  /// يحفظ رأس المرتجع وتفاصيله بعد إعادة فحص الكميات داخل معاملة واحدة.
  Future<String> save({
    String? id,
    String? draftId,
    int? code,
    required String salesId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    if (items.isEmpty) throw StateError('أضف صنفاً واحداً على الأقل');
    final db = await _database.database;
    final returnId = id ?? _uuid();
    await db.transaction((txn) async {
      final closed = await txn.rawQuery("""
        SELECT vc.id FROM sales s
        JOIN vehicle_closures vc ON vc.vehicle_id = s.vehicle_id
        WHERE s.id = ? AND vc.status = 'closed' LIMIT 1
      """, [salesId]);
      if (closed.isNotEmpty) throw StateError('لا يمكن تسجيل أو تعديل مرتجع لفاتورة مركبة مقفلة');
      final invoice = await txn.query(
        'sales', columns: ['id'], where: 'id = ?', whereArgs: [salesId], limit: 1,
      );
      if (invoice.isEmpty) throw StateError('فاتورة المبيعات المحددة غير موجودة');

      final existing = id == null
          ? <Map<String, Object?>>[]
          : await txn.query('sales_returns', columns: ['time'],
              where: 'id = ?', whereArgs: [returnId], limit: 1);
      final draftRows = id == null && draftId != null
          ? await txn.query('sales_return_drafts', columns: ['time'],
              where: 'id = ?', whereArgs: [draftId], limit: 1)
          : <Map<String, Object?>>[];
      final nextCode = code ??
          ((await txn.rawQuery(
            'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales_returns',
          )).first['n'] as int);
      final recordTime = existing.isNotEmpty
          ? existing.first['time']
          : (draftRows.isNotEmpty ? draftRows.first['time'] : _time());

      final totals = <String, double>{};
      final sourceRows = <String, Map<String, Object?>>{};
      for (final item in items) {
        final sourceId = item['sales_item_id'] as String?;
        final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
        if (sourceId == null || !quantity.isFinite || quantity <= 0) {
          throw StateError('أدخل كمية مرتجع صحيحة');
        }
        totals.update(sourceId, (value) => value + quantity, ifAbsent: () => quantity);
      }

      for (final entry in totals.entries) {
        final rows = await txn.rawQuery('''
          SELECT si.id, si.item_id, si.selling_price, si.quantity
            - COALESCE((
                SELECT SUM(ri.quantity)
                FROM sales_return_items ri
                JOIN sales_returns r ON r.id = ri.return_id
                WHERE ri.sales_item_id = si.id
                  AND (? IS NULL OR r.id <> ?)
              ), 0) AS remaining
          FROM sales_items si
          WHERE si.id = ? AND si.sales_id = ?
        ''', [id, id, entry.key, salesId]);
        if (rows.isEmpty) throw StateError('الصنف المحدد لا يتبع فاتورة المبيعات');
        final remaining = (rows.first['remaining'] as num).toDouble();
        if (entry.value > remaining + 0.000000001) {
          throw StateError('كمية المرتجع أكبر من المتبقي للصنف: $remaining');
        }
        sourceRows[entry.key] = rows.first;
      }

      final totalQuantity = items.fold<double>(
        0, (sum, item) => sum + (item['quantity'] as num).toDouble(),
      );
      final totalAmount = items.fold<double>(0, (sum, item) {
        final source = sourceRows[item['sales_item_id']]!;
        return sum + (item['quantity'] as num).toDouble() *
            (source['selling_price'] as num).toDouble();
      });

      await txn.insert('sales_returns', {
        'id': returnId,
        'code': nextCode,
        'sales_id': salesId,
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': recordTime,
        'total_quantity': totalQuantity,
        'total_amount': totalAmount,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('sales_return_items', where: 'return_id = ?', whereArgs: [returnId]);
      for (final item in items) {
        final source = sourceRows[item['sales_item_id']]!;
        final quantity = (item['quantity'] as num).toDouble();
        final price = (source['selling_price'] as num).toDouble();
        await txn.insert('sales_return_items', {
          'id': _uuid(),
          'code': await _nextItemCode(txn),
          'return_id': returnId,
          'sales_item_id': item['sales_item_id'],
          'item_id': source['item_id'],
          'quantity': quantity,
          'selling_price': price,
          'amount': quantity * price,
        });
      }
      if (draftId != null) {
        await txn.delete('sales_return_drafts', where: 'id = ?', whereArgs: [draftId]);
      }
    });
    return returnId;
  }

  Future<int> _nextItemCode(Transaction txn) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales_return_items',
    );
    return rows.first['n'] as int;
  }

  Future<Map<String, Object?>?> byId(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT r.*, s.code AS sales_code, s.sale_type, s.account_id,
             s.account_name, s.employee_id, e.name AS employee_name,
             v.vehicle_number, v.code AS vehicle_code
      FROM sales_returns r
      JOIN sales s ON s.id = r.sales_id
      JOIN employees e ON e.id = s.employee_id
      JOIN vehicles v ON v.id = s.vehicle_id
      WHERE r.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT ri.id, ri.code, ri.sales_item_id, ri.item_id, ri.quantity,
             ri.selling_price, ri.amount, i.name AS item_name, i.unit AS item_unit,
             si.quantity AS original_quantity
      FROM sales_return_items ri
      JOIN items i ON i.id = ri.item_id
      JOIN sales_items si ON si.id = ri.sales_item_id
      WHERE ri.return_id = ?
      ORDER BY ri.code
    ''', [id]);
    return record;
  }

  Future<List<Map<String, Object?>>> all() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT r.id, r.code, r.sales_id, r.reference, r.statement, r.date, r.time,
             r.total_quantity, r.total_amount,
             s.code AS sales_code, s.sale_type, s.account_name,
             e.name AS employee_name, v.vehicle_number, v.code AS vehicle_code,
             (SELECT currency_symbol FROM institutions LIMIT 1) AS currency_symbol,
             (SELECT GROUP_CONCAT(
                (CASE WHEN ri.quantity = CAST(ri.quantity AS INTEGER)
                  THEN CAST(CAST(ri.quantity AS INTEGER) AS TEXT)
                  ELSE CAST(ri.quantity AS TEXT) END) || ' ' || i.name, '، ')
              FROM sales_return_items ri JOIN items i ON i.id = ri.item_id
              WHERE ri.return_id = r.id) AS item_names
      FROM sales_returns r
      JOIN sales s ON s.id = r.sales_id
      JOIN employees e ON e.id = s.employee_id
      JOIN vehicles v ON v.id = s.vehicle_id
      ORDER BY r.code DESC
    ''');
  }

  /// يحفظ مسودة مرتجع حتى قبل اختيار الفاتورة أو إضافة الأصناف.
  Future<String> saveDraft({
    String? id,
    String? salesId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    final db = await _database.database;
    final draftId = id ?? _uuid();
    await db.transaction((txn) async {
      final old = id == null ? <Map<String, Object?>>[] : await txn.query(
        'sales_return_drafts', columns: ['code', 'time'],
        where: 'id = ?', whereArgs: [draftId], limit: 1,
      );
      final next = (await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales_return_drafts',
      )).first['n'] as int;
      await txn.insert('sales_return_drafts', {
        'id': draftId,
        'code': old.isEmpty ? next : old.first['code'],
        'sales_id': salesId,
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': old.isEmpty ? _time() : old.first['time'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('sales_return_draft_items', where: 'draft_id = ?', whereArgs: [draftId]);
      for (final item in items) {
        final sourceId = item['sales_item_id'];
        final itemId = item['item_id'];
        if (sourceId == null || itemId == null) continue;
        await txn.insert('sales_return_draft_items', {
          'id': _uuid(),
          'code': await _nextDraftItemCode(txn),
          'draft_id': draftId,
          'sales_item_id': sourceId,
          'item_id': itemId,
          'quantity': item['quantity'],
          'selling_price': item['selling_price'] ?? 0,
        });
      }
    });
    return draftId;
  }

  Future<int> _nextDraftItemCode(Transaction txn) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales_return_draft_items',
    );
    return rows.first['n'] as int;
  }

  Future<Map<String, Object?>?> draftById(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT d.*, s.code AS sales_code, s.sale_type, s.account_id,
             s.account_name, s.employee_id, e.name AS employee_name,
             v.vehicle_number, v.code AS vehicle_code
      FROM sales_return_drafts d
      LEFT JOIN sales s ON s.id = d.sales_id
      LEFT JOIN employees e ON e.id = s.employee_id
      LEFT JOIN vehicles v ON v.id = s.vehicle_id
      WHERE d.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT di.id, di.code, di.sales_item_id, di.item_id, di.quantity,
             di.selling_price,
             di.quantity * di.selling_price AS amount,
             i.name AS item_name, i.unit AS item_unit
      FROM sales_return_draft_items di
      JOIN items i ON i.id = di.item_id
      WHERE di.draft_id = ?
      ORDER BY di.code
    ''', [id]);
    return record;
  }

  Future<List<Map<String, Object?>>> allDrafts() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT d.id, d.code, d.sales_id, d.reference, d.statement, d.date, d.time,
             s.code AS sales_code, s.sale_type, s.account_name,
             e.name AS employee_name, v.vehicle_number, v.code AS vehicle_code,
             (SELECT currency_symbol FROM institutions LIMIT 1) AS currency_symbol,
             COALESCE((SELECT SUM(di.quantity) FROM sales_return_draft_items di
                       WHERE di.draft_id = d.id), 0) AS total_quantity,
             COALESCE((SELECT SUM(di.quantity * di.selling_price)
                       FROM sales_return_draft_items di WHERE di.draft_id = d.id), 0) AS total_amount,
             (SELECT GROUP_CONCAT(i.name || '-' ||
                       CASE WHEN di.quantity = CAST(di.quantity AS INTEGER)
                            THEN CAST(CAST(di.quantity AS INTEGER) AS TEXT)
                            ELSE CAST(di.quantity AS TEXT) END, '، ')
                FROM sales_return_draft_items di JOIN items i ON i.id = di.item_id
               WHERE di.draft_id = d.id) AS item_names
      FROM sales_return_drafts d
      LEFT JOIN sales s ON s.id = d.sales_id
      LEFT JOIN employees e ON e.id = s.employee_id
      LEFT JOIN vehicles v ON v.id = s.vehicle_id
      ORDER BY d.code DESC
    ''');
  }

  Future<void> delete(String id) async {
    final db = await _database.database;
    final closed = await db.rawQuery("""
      SELECT vc.id FROM sales_returns r
      JOIN sales s ON s.id = r.sales_id
      JOIN vehicle_closures vc ON vc.vehicle_id = s.vehicle_id
      WHERE r.id = ? AND vc.status = 'closed' LIMIT 1
    """, [id]);
    if (closed.isNotEmpty) throw StateError('لا يمكن حذف مرتجع لمركبة مقفلة');
    await db.delete('sales_returns', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteDraft(String id) async {
    final db = await _database.database;
    await db.delete('sales_return_drafts', where: 'id = ?', whereArgs: [id]);
  }

  /// يحول المسودة إلى مرتجع محفوظ ضمن معاملة الحفظ نفسها.
  Future<String> promoteDraft(String draftId, {
    required String salesId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) => save(
    draftId: draftId,
    salesId: salesId,
    reference: reference,
    statement: statement,
    date: date,
    items: items,
  );
}
