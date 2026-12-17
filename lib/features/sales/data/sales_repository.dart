import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// ينفذ عمليات تسجيل المبيعات ويحسب الكميات المتاحة من أصناف المركبات.
class SalesRepository {
  SalesRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  Future<Map<String, List<Map<String, Object?>>>> lookups() async {
    final db = await _database.database;
    final results = await Future.wait([
      db.query('employees', where: "status = 'active'", orderBy: 'name COLLATE NOCASE'),
      db.query('customers', where: "status = 'active'", orderBy: 'name COLLATE NOCASE'),
      db.query('cash_boxes', where: "status = 'active'", orderBy: 'name COLLATE NOCASE'),
      db.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1),
      db.rawQuery('''
        SELECT v.id, v.code, v.vehicle_number, v.driver_name, v.date,
               v.statement,
               sp.name AS supplier_name,
               (SELECT GROUP_CONCAT(
                         CASE WHEN vi.quantity = CAST(vi.quantity AS INTEGER)
                              THEN CAST(CAST(vi.quantity AS INTEGER) AS TEXT)
                              ELSE CAST(vi.quantity AS TEXT) END || i.name,
                         '، ')
                  FROM vehicle_items vi
                  JOIN items i ON i.id = vi.item_id
                 WHERE vi.vehicle_id = v.id) AS item_names
        FROM vehicles v
        JOIN suppliers sp ON sp.id = v.supplier_id
        ORDER BY v.code DESC
      '''),
    ]);
    return {
      'employees': results[0],
      'customers': results[1],
      'cash_boxes': results[2],
      'currency': results[3],
      'vehicles': results[4],
    };
  }

  /// يحسب الرصيد السابق للحساب بالعملة المحددة قبل تاريخ ورقم الفاتورة.
  Future<List<Map<String, Object?>>> accountsWithBalances({
    required String saleType,
    required String currencyName,
    required String currencySymbol,
    required DateTime date,
    required int code,
    String? excludeSaleId,
  }) async {
    final isDeferred = saleType == 'deferred';
    if (!isDeferred && saleType != 'cash') {
      throw StateError('نوع البيع غير صحيح');
    }
    final accountTable = isDeferred ? 'customers' : 'cash_boxes';
    final balanceTable = isDeferred
        ? 'customer_opening_balances'
        : 'cash_box_opening_balances';
    final ownerColumn = isDeferred ? 'customer_id' : 'cash_box_id';
    final db = await _database.database;
    final dateText = '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final rows = await db.rawQuery('''
      SELECT a.id, a.code, a.name, ${isDeferred ? 'a.phone' : 'NULL AS phone'},
             COALESCE(ob.opening_signed, 0) AS opening_signed,
             COALESCE((
               SELECT SUM(s.total_amount - COALESCE((
                 SELECT SUM(sr.total_amount) FROM sales_returns sr WHERE sr.sales_id = s.id AND substr(sr.date, 1, 10) <= ?
               ), 0))
               FROM sales s
               WHERE s.account_id = a.id
                 AND s.sale_type = ?
                 AND (substr(s.date, 1, 10) < ?
                      OR (substr(s.date, 1, 10) = ? AND s.code < ?))
                 AND (? IS NULL OR s.id <> ?)
             ), 0) AS sales_amount
      FROM $accountTable a
      LEFT JOIN (
        SELECT $ownerColumn,
               SUM(CASE WHEN balance_side = 'credit' THEN -amount ELSE amount END) AS opening_signed
        FROM $balanceTable
        WHERE currency_name = ? AND currency_symbol = ?
        GROUP BY $ownerColumn
      ) ob ON ob.$ownerColumn = a.id
      WHERE a.status = 'active'
      ORDER BY a.code
    ''', [
      dateText, saleType, dateText, dateText, code,
      excludeSaleId, excludeSaleId, currencyName, currencySymbol,
    ]);
    return rows.map((row) {
      final openingSigned = (row['opening_signed'] as num).toDouble();
      final sales = (row['sales_amount'] as num).toDouble();
      final balance = openingSigned + sales;
      return {
        ...row,
        'previous_balance': balance.abs(),
        'previous_balance_side': balance > 0
            ? 'debit'
            : balance < 0
                ? 'credit'
                : 'zero',
      };
    }).toList();
  }

  Future<int> nextCode() async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS next_code FROM sales',
    );
    return rows.first['next_code'] as int;
  }

  /// يعيد أصناف المركبة مع الرصيد المتبقي بعد استبعاد التسجيل الجاري تعديله.
  Future<List<Map<String, Object?>>> availableItems(
    String vehicleId, {
    String? excludeSaleId,
  }) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT vi.id AS vehicle_item_id, vi.item_id, i.code AS item_code,
             i.name AS item_name, i.unit AS item_unit,
             vi.quantity AS original_quantity,
             vi.selling_price AS source_selling_price,
             COALESCE((
               SELECT SUM(si.quantity - COALESCE((
                  SELECT SUM(sri.quantity)
                  FROM sales_return_items sri
                  WHERE sri.sales_item_id = si.id
                ), 0))
               FROM sales_items si
               JOIN sales s ON s.id = si.sales_id
               WHERE si.vehicle_item_id = vi.id
                 AND (? IS NULL OR s.id <> ?)
             ), 0) AS sold_quantity,
             COALESCE((
               SELECT SUM(ri.quantity)
               FROM vehicle_return_items ri
               WHERE ri.vehicle_item_id = vi.id
             ), 0) AS returned_quantity,
             vi.quantity
               - COALESCE((
                   SELECT SUM(si.quantity - COALESCE((
                  SELECT SUM(sri.quantity)
                  FROM sales_return_items sri
                  WHERE sri.sales_item_id = si.id
                ), 0))
                   FROM sales_items si
                   JOIN sales s ON s.id = si.sales_id
                   WHERE si.vehicle_item_id = vi.id
                     AND (? IS NULL OR s.id <> ?)
                 ), 0)
               - COALESCE((
                   SELECT SUM(ri.quantity)
                   FROM vehicle_return_items ri
                   WHERE ri.vehicle_item_id = vi.id
                 ), 0) AS remaining_quantity
      FROM vehicle_items vi
      JOIN items i ON i.id = vi.item_id
      WHERE vi.vehicle_id = ?
      ORDER BY vi.code
    ''', [excludeSaleId, excludeSaleId, excludeSaleId, excludeSaleId, vehicleId]);
  }

  /// يحفظ رأس البيع وتفاصيله في معاملة واحدة بعد التحقق من الرصيد المتاح.
  Future<String> save({
    String? id,
    String? draftId,
    int? code,
    required String employeeId,
    required String vehicleId,
    required String saleType,
    String? accountId,
    required String accountName,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    if (items.isEmpty) throw StateError('أضف صنفاً واحداً على الأقل');
    if (saleType != 'deferred' && saleType != 'cash') {
      throw StateError('حدد نوع البيع');
    }
    final db = await _database.database;
    final saleId = id ?? _uuid();
    await db.transaction((txn) async {
      final closedVehicle = await txn.query(
        'vehicle_closures', columns: ['id'],
        where: "vehicle_id = ? AND status = 'closed'",
        whereArgs: [vehicleId], limit: 1,
      );
      if (closedVehicle.isNotEmpty) throw StateError('لا يمكن تسجيل أو تعديل مبيعات مركبة مقفلة');
      final existingTime = id == null
          ? <Map<String, Object?>>[]
          : await txn.query('sales', columns: ['time', 'sale_type', 'account_id', 'total_amount'],
              where: 'id = ?', whereArgs: [saleId], limit: 1);
      final draftTimeRows = id == null && draftId != null
          ? await txn.query('sales_drafts', columns: ['time'],
              where: 'id = ?', whereArgs: [draftId], limit: 1)
          : <Map<String, Object?>>[];
      final recordTime = existingTime.isNotEmpty
          ? existingTime.first['time']
          : (draftTimeRows.isNotEmpty ? draftTimeRows.first['time'] : _currentTime());
      final nextCode = code ??
          ((await txn.rawQuery(
            'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales',
          )).first['n'] as int);

      if (accountId == null) throw StateError('اختر الحساب');
      final accountTable = saleType == 'deferred' ? 'customers' : 'cash_boxes';
      final accountRows = await txn.query(
        accountTable,
        columns: saleType == 'deferred' ? ['id', 'credit_limit'] : ['id'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (accountRows.isEmpty) throw StateError('الحساب المحدد غير موجود');

      final vehicleRows = await txn.query(
        'vehicles',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [vehicleId],
        limit: 1,
      );
      if (vehicleRows.isEmpty) throw StateError('رقم تسجيل المركبة غير موجود');

      final totalsBySource = <String, double>{};
      for (final item in items) {
        final sourceId = item['vehicle_item_id'] as String;
        final quantity = (item['quantity'] as num).toDouble();
        final price = (item['selling_price'] as num).toDouble();
        if (quantity <= 0 || price < 0) {
          throw StateError('أدخل كمية وسعر بيع صحيحين');
        }
        totalsBySource.update(sourceId, (value) => value + quantity,
            ifAbsent: () => quantity);
      }

      for (final entry in totalsBySource.entries) {
        final stockRows = await txn.rawQuery('''
          SELECT vi.quantity
            - COALESCE((
                SELECT SUM(si.quantity - COALESCE((
                  SELECT SUM(sri.quantity)
                  FROM sales_return_items sri
                  WHERE sri.sales_item_id = si.id
                ), 0))
                FROM sales_items si
                JOIN sales s ON s.id = si.sales_id
                WHERE si.vehicle_item_id = vi.id
                  AND (? IS NULL OR s.id <> ?)
              ), 0)
            - COALESCE((
                SELECT SUM(ri.quantity)
                FROM vehicle_return_items ri
                WHERE ri.vehicle_item_id = vi.id
              ), 0) AS available
          FROM vehicle_items vi
          WHERE vi.id = ? AND vi.vehicle_id = ?
        ''', [id, id, entry.key, vehicleId]);
        if (stockRows.isEmpty) {
          throw StateError('الصنف المحدد لا يتبع تسجيل المركبة');
        }
        final available = (stockRows.first['available'] as num).toDouble();
        if (entry.value > available) {
          throw StateError('الكمية المطلوبة أكبر من المتبقي: $available');
        }
      }

      final totalQuantity = items.fold<double>(
        0,
        (sum, item) => sum + (item['quantity'] as num).toDouble(),
      );
      final totalAmount = items.fold<double>(
        0,
        (sum, item) => sum +
            (item['quantity'] as num).toDouble() *
                (item['selling_price'] as num).toDouble(),
      );

      // يتحقق من سقف مديونية العميل داخل المعاملة لمنع تجاوز الحد عند الحفظ المتزامن.
      if (saleType == 'deferred') {
        final creditLimit = (accountRows.first['credit_limit'] as num?)?.toDouble();
        if (creditLimit != null) {
          final institutionRows = await txn.query(
            'institutions',
            columns: ['currency_name', 'currency_symbol'],
            limit: 1,
          );
          final currencyName = institutionRows.isEmpty
              ? ''
              : (institutionRows.first['currency_name'] ?? '').toString();
          final currencySymbol = institutionRows.isEmpty
              ? ''
              : (institutionRows.first['currency_symbol'] ?? '').toString();
          final openingRows = await txn.rawQuery('''
            SELECT COALESCE(SUM(
              CASE WHEN balance_side = 'credit' THEN -amount ELSE amount END
            ), 0) AS balance
            FROM customer_opening_balances
            WHERE customer_id = ? AND currency_name = ? AND currency_symbol = ?
          ''', [accountId, currencyName, currencySymbol]);
          final otherSalesRows = await txn.rawQuery('''
            SELECT COALESCE(SUM(s.total_amount - COALESCE((
              SELECT SUM(sr.total_amount) FROM sales_returns sr WHERE sr.sales_id = s.id
            ), 0)), 0) AS amount
            FROM sales s
            WHERE s.sale_type = 'deferred' AND s.account_id = ?
              AND (? IS NULL OR s.id <> ?)
          ''', [accountId, id, id]);
          final balanceWithoutCurrentSale =
              (openingRows.first['balance'] as num).toDouble() +
              (otherSalesRows.first['amount'] as num).toDouble();
          final previousSale = existingTime.isEmpty ? null : existingTime.first;
          final previousAmount = previousSale != null &&
                  previousSale['sale_type'] == 'deferred' &&
                  previousSale['account_id'] == accountId
              ? (previousSale['total_amount'] as num).toDouble()
              : 0.0;
          final previousBalance = balanceWithoutCurrentSale + previousAmount;
          final resultingBalance = balanceWithoutCurrentSale + totalAmount;
          if (resultingBalance > creditLimit &&
              resultingBalance > previousBalance + 0.000000001) {
            throw StateError(
              'لا يمكن إتمام البيع؛ سيصبح رصيد العميل ${resultingBalance.toStringAsFixed(2)} أكبر من أقصى رصيد ${creditLimit.toStringAsFixed(2)}',
            );
          }
        }
      }

      final values = <String, Object?>{
        'id': saleId,
        'code': nextCode,
        'employee_id': employeeId,
        'vehicle_id': vehicleId,
        'sale_type': saleType,
        'account_id': accountId,
        'account_name': accountName.trim(),
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': recordTime,
        'total_quantity': totalQuantity,
        'total_amount': totalAmount,
      };

      if (id == null) {
        await txn.insert('sales', values, conflictAlgorithm: ConflictAlgorithm.abort);
      } else {
        await txn.update('sales', values..remove('id'),
            where: 'id = ?', whereArgs: [saleId]);
        await txn.delete('sales_items', where: 'sales_id = ?', whereArgs: [saleId]);
      }

      for (final item in items) {
        await txn.insert('sales_items', {
          'id': _uuid(),
          'sales_id': saleId,
          'vehicle_item_id': item['vehicle_item_id'],
          'item_id': item['item_id'],
          'quantity': item['quantity'],
          'selling_price': item['selling_price'],
          'amount': (item['quantity'] as num).toDouble() *
              (item['selling_price'] as num).toDouble(),
        });
      }
      if (draftId != null) {
        await txn.delete('sales_drafts', where: 'id = ?', whereArgs: [draftId]);
      }
    });
    return saleId;
  }

  Future<Map<String, Object?>?> byId(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT s.*, e.name AS employee_name, v.code AS vehicle_code,
             v.vehicle_number, sp.name AS supplier_name
      FROM sales s
      JOIN employees e ON e.id = s.employee_id
      JOIN vehicles v ON v.id = s.vehicle_id
      JOIN suppliers sp ON sp.id = v.supplier_id
      WHERE s.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT si.id, si.vehicle_item_id, si.item_id, si.quantity,
             si.selling_price, si.amount, i.name AS item_name, i.unit AS item_unit
      FROM sales_items si
      JOIN items i ON i.id = si.item_id
      WHERE si.sales_id = ?
      ORDER BY si.rowid
    ''', [id]);
    return record;
  }

  Future<List<Map<String, Object?>>> all() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT s.id, s.code, s.date, s.time, s.sale_type, s.account_name,
             s.total_quantity, s.total_amount, s.reference,
             (SELECT currency_symbol FROM institutions LIMIT 1) AS currency_symbol,
             e.name AS employee_name, v.code AS vehicle_code,
             v.vehicle_number, sp.name AS supplier_name,
             (SELECT GROUP_CONCAT(
                       CASE WHEN si.quantity = CAST(si.quantity AS INTEGER)
                            THEN CAST(CAST(si.quantity AS INTEGER) AS TEXT)
                            ELSE CAST(si.quantity AS TEXT) END || i.name, '، ')
                FROM sales_items si JOIN items i ON i.id = si.item_id
               WHERE si.sales_id = s.id) AS item_names
      FROM sales s
      JOIN employees e ON e.id = s.employee_id
      JOIN vehicles v ON v.id = s.vehicle_id
      JOIN suppliers sp ON sp.id = v.supplier_id
      ORDER BY s.code DESC
    ''');
  }

  /// يحفظ بيانات التسجيل غير المكتمل وأصنافه كمسودة مستقلة.
  Future<String> saveDraft({
    String? id,
    String? employeeId,
    String? vehicleId,
    required String saleType,
    String? accountId,
    required String accountName,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    final db = await _database.database;
    final draftId = id ?? _uuid();
    await db.transaction((txn) async {
      final existing = id == null ? <Map<String, Object?>>[] : await txn.query(
        'sales_drafts', columns: ['code', 'time'],
        where: 'id = ?', whereArgs: [draftId],
      );
      final next = await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM sales_drafts',
      );
      await txn.insert('sales_drafts', {
        'id': draftId,
        'code': existing.isEmpty ? next.first['n'] : existing.first['code'],
        'employee_id': employeeId,
        'vehicle_id': vehicleId,
        'sale_type': saleType,
        'account_id': accountId,
        'account_name': accountName.trim(),
        'reference': _clean(reference),
        'statement': _clean(statement),
        'date': date.toIso8601String(),
        'time': existing.isNotEmpty ? existing.first['time'] : _currentTime(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('sales_draft_items', where: 'draft_id = ?', whereArgs: [draftId]);
      for (var index = 0; index < items.length; index++) {
        final item = items[index];
        await txn.insert('sales_draft_items', {
          'id': _uuid(),
          'code': index + 1,
          'draft_id': draftId,
          'vehicle_item_id': item['vehicle_item_id'],
          'item_id': item['item_id'],
          'quantity': item['quantity'],
          'selling_price': item['selling_price'],
        });
      }
    });
    return draftId;
  }

  /// يجلب مسودة واحدة مع بيانات البائع والمركبة والحساب وأصنافها.
  Future<Map<String, Object?>?> draftById(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT d.*, e.name AS employee_name, v.code AS vehicle_code,
             v.vehicle_number, sp.name AS supplier_name
      FROM sales_drafts d
      LEFT JOIN employees e ON e.id = d.employee_id
      LEFT JOIN vehicles v ON v.id = d.vehicle_id
      LEFT JOIN suppliers sp ON sp.id = v.supplier_id
      WHERE d.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT di.id, di.vehicle_item_id, di.item_id, di.quantity,
             di.selling_price,
             di.quantity * di.selling_price AS amount,
             i.name AS item_name, i.unit AS item_unit
      FROM sales_draft_items di
      JOIN items i ON i.id = di.item_id
      WHERE di.draft_id = ?
      ORDER BY di.code
    ''', [id]);
    return record;
  }

  /// يعرض قائمة المسودات مع ملخص الأصناف وبيانات السجل.
  Future<List<Map<String, Object?>>> allDrafts() async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT d.id, d.code, d.date, d.time, d.sale_type, d.account_name,
             e.name AS employee_name, v.code AS vehicle_code, v.vehicle_number,
             sp.name AS supplier_name,
             (SELECT currency_symbol FROM institutions LIMIT 1) AS currency_symbol,
             COALESCE((SELECT SUM(di.quantity) FROM sales_draft_items di
                       WHERE di.draft_id = d.id), 0) AS total_quantity,
             COALESCE((SELECT SUM(di.quantity * di.selling_price)
                       FROM sales_draft_items di WHERE di.draft_id = d.id), 0) AS total_amount,
             (SELECT GROUP_CONCAT(i.name || '-' ||
                       CASE WHEN di.quantity = CAST(di.quantity AS INTEGER)
                            THEN CAST(CAST(di.quantity AS INTEGER) AS TEXT)
                            ELSE CAST(di.quantity AS TEXT) END, '، ')
                FROM sales_draft_items di JOIN items i ON i.id = di.item_id
               WHERE di.draft_id = d.id) AS item_names
      FROM sales_drafts d
      LEFT JOIN employees e ON e.id = d.employee_id
      LEFT JOIN vehicles v ON v.id = d.vehicle_id
      LEFT JOIN suppliers sp ON sp.id = v.supplier_id
      ORDER BY d.code DESC
    ''');
  }

  Future<void> deleteDraft(String id) async {
    final db = await _database.database;
    await db.delete('sales_drafts', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> delete(String id) async {
    final db = await _database.database;
    final closed = await db.rawQuery("""
      SELECT vc.id FROM sales s
      JOIN vehicle_closures vc ON vc.vehicle_id = s.vehicle_id
      WHERE s.id = ? AND vc.status = 'closed' LIMIT 1
    """, [id]);
    if (closed.isNotEmpty) throw StateError('لا يمكن حذف مبيعات مركبة مقفلة');
    await db.delete('sales', where: 'id = ?', whereArgs: [id]);
  }

  /// يعيد وقت الجهاز بصيغة مستقلة عن التاريخ.
  String _currentTime() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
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
