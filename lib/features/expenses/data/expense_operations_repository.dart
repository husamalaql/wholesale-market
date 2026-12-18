import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// يدير مصروفات المركبات والمصروفات العامة ومسوداتها وأثر المصروف العام على الصندوق.
class ExpenseOperationsRepository {
  ExpenseOperationsRepository({AuthDatabase? database})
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

  Future<int> nextCode(String type) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM expense_operations',
    );
    return rows.first['n'] as int;
  }

  /// يجلب قوائم المصروفات والمركبات والبائعين والصناديق النشطة.
  Future<Map<String, List<Map<String, Object?>>>> lookups(String type) async {
    final db = await _database.database;
    final results = await Future.wait([
      db.query('expenses',
        where: "status = 'active' AND expense_type = ?",
        whereArgs: [type], orderBy: 'name COLLATE NOCASE'),
      if (type == 'truck')
        db.rawQuery('''
          SELECT v.id, v.code, v.vehicle_number, s.name AS supplier_name,
                 s.phone AS supplier_phone,
                 EXISTS(
                   SELECT 1 FROM vehicle_closures vc
                   WHERE vc.vehicle_id = v.id AND vc.status = 'closed'
                 ) AS is_closed
          FROM vehicles v
          JOIN suppliers s ON s.id = v.supplier_id
          ORDER BY v.code DESC
        ''')
      else
        db.query('cash_boxes', where: "status = 'active'", orderBy: 'name COLLATE NOCASE'),
      if (type == 'truck')
        db.query('employees', where: "status = 'active'", orderBy: 'name COLLATE NOCASE')
      else
        Future.value(<Map<String, Object?>>[]),
      db.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1),
    ]);
    return {
      'expenses': results[0],
      type == 'truck' ? 'vehicles' : 'cash_boxes': results[1],
      'employees': results[2],
      'currency': results[3],
    };
  }

  /// يحفظ العملية وتفاصيلها ذرياً ويتحقق من نوع المصروف وحالة المركبة.
  Future<String> save({
    String? id,
    String? draftId,
    required String type,
    String? employeeId,
    String? vehicleId,
    String? cashBoxId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    if (type != 'truck' && type != 'general') throw StateError('نوع المصروف غير صحيح');
    if (items.isEmpty) throw StateError('أضف مصروفاً واحداً على الأقل');
    if (type == 'truck' && (vehicleId == null || employeeId == null)) {
      throw StateError('اختر المركبة والبائع');
    }
    if (type == 'general' && cashBoxId == null) throw StateError('اختر الصندوق');
    final total = items.fold<double>(0, (sum, row) {
      final amount = (row['amount'] as num?)?.toDouble() ?? 0;
      return sum + amount;
    });
    if (!total.isFinite || total <= 0) throw StateError('أدخل مبالغ مصروفات صحيحة');
    final db = await _database.database;
    final operationId = id ?? _uuid();
    await db.transaction((txn) async {
      if (type == 'truck') {
        final closed = await txn.query(
          'vehicle_closures', columns: ['id'],
          where: "vehicle_id = ? AND status = 'closed'",
          whereArgs: [vehicleId], limit: 1,
        );
        if (closed.isNotEmpty) throw StateError('لا يمكن إضافة مصروف لمركبة مقفلة');
        final vehicle = await txn.query('vehicles', columns: ['id'],
          where: 'id = ?', whereArgs: [vehicleId], limit: 1);
        if (vehicle.isEmpty) throw StateError('المركبة المحددة غير موجودة');
        final employee = await txn.query('employees', columns: ['id'],
          where: 'id = ?', whereArgs: [employeeId], limit: 1);
        if (employee.isEmpty) throw StateError('البائع المحدد غير موجود');
      } else {
        final box = await txn.query('cash_boxes', columns: ['id'],
          where: 'id = ?', whereArgs: [cashBoxId], limit: 1);
        if (box.isEmpty) throw StateError('الصندوق المحدد غير موجود');
      }

      final old = id == null ? <Map<String, Object?>>[] : await txn.query(
        'expense_operations', columns: ['code', 'time', 'expense_type'],
        where: 'id = ?', whereArgs: [operationId], limit: 1,
      );
      if (old.isNotEmpty && old.first['expense_type'] != type) {
        throw StateError('لا يمكن تغيير نوع المصروف بعد حفظه');
      }
      final draft = id == null && draftId != null
          ? await txn.query('expense_drafts', columns: ['time'],
              where: 'id = ? AND expense_type = ?', whereArgs: [draftId, type], limit: 1)
          : <Map<String, Object?>>[];
      final nextCode = old.isNotEmpty
          ? old.first['code'] as int
          : (await txn.rawQuery(
              'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM expense_operations',
            )).first['n'] as int;
      final time = old.isNotEmpty
          ? old.first['time'].toString()
          : (draft.isNotEmpty ? draft.first['time'].toString() : _time());

      for (final row in items) {
        final expenseId = row['expense_id'] as String?;
        final amount = (row['amount'] as num?)?.toDouble() ?? 0;
        if (expenseId == null || !amount.isFinite || amount <= 0) {
          throw StateError('تحقق من نوع المصروف والمبلغ');
        }
        final expenseRows = await txn.query('expenses',
          columns: ['id', 'expense_type'], where: 'id = ?', whereArgs: [expenseId], limit: 1);
        if (expenseRows.isEmpty || expenseRows.first['expense_type'] != type) {
          throw StateError('نوع المصروف لا يتوافق مع الصفحة');
        }
      }

      await txn.insert('expense_operations', {
        'id': operationId,
        'code': nextCode,
        'expense_type': type,
        'employee_id': type == 'truck' ? employeeId : null,
        'vehicle_id': type == 'truck' ? vehicleId : null,
        'cash_box_id': type == 'general' ? cashBoxId : null,
        'reference': null,
        'statement': null,
        'date': date.toIso8601String(),
        'time': time,
        'total_amount': total,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('expense_operation_items',
        where: 'operation_id = ?', whereArgs: [operationId]);
      var lineCode = 0;
      for (final row in items) {
        lineCode++;
        await txn.insert('expense_operation_items', {
          'id': _uuid(),
          'code': lineCode,
          'operation_id': operationId,
          'expense_id': row['expense_id'],
          'amount': row['amount'],
          'statement': _clean(row['statement']?.toString()),
          'reference': _clean(row['reference']?.toString()),
        });
      }
      if (draftId != null) {
        await txn.delete('expense_drafts',
          where: 'id = ? AND expense_type = ?', whereArgs: [draftId, type]);
      }
    });
    return operationId;
  }

  Future<String> saveDraft({
    String? id,
    required String type,
    String? employeeId,
    String? vehicleId,
    String? cashBoxId,
    String? reference,
    String? statement,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    final db = await _database.database;
    final draftId = id ?? _uuid();
    await db.transaction((txn) async {
      final old = id == null ? <Map<String, Object?>>[] : await txn.query(
        'expense_drafts', columns: ['code', 'time'],
        where: 'id = ? AND expense_type = ?', whereArgs: [draftId, type], limit: 1,
      );
      final next = (await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM expense_drafts WHERE expense_type = ?',
        [type],
      )).first['n'] as int;
      await txn.insert('expense_drafts', {
        'id': draftId,
        'code': old.isEmpty ? next : old.first['code'],
        'expense_type': type,
        'employee_id': type == 'truck' ? employeeId : null,
        'vehicle_id': type == 'truck' ? vehicleId : null,
        'cash_box_id': type == 'general' ? cashBoxId : null,
        'reference': null,
        'statement': null,
        'date': date.toIso8601String(),
        'time': old.isEmpty ? _time() : old.first['time'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('expense_draft_items', where: 'draft_id = ?', whereArgs: [draftId]);
      var lineCode = 0;
      for (final row in items) {
        final expenseId = row['expense_id'] as String?;
        final amount = (row['amount'] as num?)?.toDouble() ?? 0;
        if (expenseId == null || !amount.isFinite || amount <= 0) continue;
        lineCode++;
        await txn.insert('expense_draft_items', {
          'id': _uuid(),
          'code': lineCode,
          'draft_id': draftId,
          'expense_id': expenseId,
          'amount': amount,
          'statement': _clean(row['statement']?.toString()),
          'reference': _clean(row['reference']?.toString()),
        });
      }
    });
    return draftId;
  }

  Future<Map<String, Object?>?> byId(String id, String type) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT eo.*, v.code AS vehicle_code, v.vehicle_number,
             s.name AS supplier_name, e.name AS employee_name,
             cb.name AS cash_box_name
      FROM expense_operations eo
      LEFT JOIN vehicles v ON v.id = eo.vehicle_id
      LEFT JOIN suppliers s ON s.id = v.supplier_id
      LEFT JOIN employees e ON e.id = eo.employee_id
      LEFT JOIN cash_boxes cb ON cb.id = eo.cash_box_id
      WHERE eo.id = ? AND eo.expense_type = ?
    ''', [id, type]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT oi.*, ex.name AS expense_name
      FROM expense_operation_items oi
      JOIN expenses ex ON ex.id = oi.expense_id
      WHERE oi.operation_id = ?
      ORDER BY oi.code
    ''', [id]);
    return record;
  }

  Future<Map<String, Object?>?> draftById(String id, String type) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT d.*, v.code AS vehicle_code, v.vehicle_number,
             s.name AS supplier_name, e.name AS employee_name,
             cb.name AS cash_box_name
      FROM expense_drafts d
      LEFT JOIN vehicles v ON v.id = d.vehicle_id
      LEFT JOIN suppliers s ON s.id = v.supplier_id
      LEFT JOIN employees e ON e.id = d.employee_id
      LEFT JOIN cash_boxes cb ON cb.id = d.cash_box_id
      WHERE d.id = ? AND d.expense_type = ?
    ''', [id, type]);
    if (rows.isEmpty) return null;
    final record = Map<String, Object?>.from(rows.first);
    record['items'] = await db.rawQuery('''
      SELECT di.*, ex.name AS expense_name
      FROM expense_draft_items di
      JOIN expenses ex ON ex.id = di.expense_id
      WHERE di.draft_id = ?
      ORDER BY di.code
    ''', [id]);
    return record;
  }

  Future<List<Map<String, Object?>>> all(String type) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT eo.id, eo.code, eo.expense_type, eo.date, eo.time,
             eo.reference, eo.statement, eo.total_amount,
             v.vehicle_number, v.code AS vehicle_code,
             s.name AS supplier_name, e.name AS employee_name,
             cb.name AS cash_box_name,
             (SELECT GROUP_CONCAT(ex.name, '، ')
              FROM expense_operation_items oi JOIN expenses ex ON ex.id = oi.expense_id
              WHERE oi.operation_id = eo.id) AS expense_names,
             COALESCE(NULLIF((SELECT GROUP_CONCAT(oi.statement, '، ')
              FROM expense_operation_items oi
              WHERE oi.operation_id = eo.id AND oi.statement IS NOT NULL AND oi.statement != ''), ''),
              eo.statement) AS item_statements,
             COALESCE(NULLIF((SELECT GROUP_CONCAT(oi.reference, '، ')
              FROM expense_operation_items oi
              WHERE oi.operation_id = eo.id AND oi.reference IS NOT NULL AND oi.reference != ''), ''),
              eo.reference) AS item_references
      FROM expense_operations eo
      LEFT JOIN vehicles v ON v.id = eo.vehicle_id
      LEFT JOIN suppliers s ON s.id = v.supplier_id
      LEFT JOIN employees e ON e.id = eo.employee_id
      LEFT JOIN cash_boxes cb ON cb.id = eo.cash_box_id
      WHERE eo.expense_type = ?
      ORDER BY eo.code DESC
    ''', [type]);
  }

  Future<List<Map<String, Object?>>> allDrafts(String type) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT d.id, d.code, d.expense_type, d.date, d.time,
             d.reference, d.statement,
             v.vehicle_number, v.code AS vehicle_code,
             s.name AS supplier_name, e.name AS employee_name,
             cb.name AS cash_box_name,
             (SELECT GROUP_CONCAT(ex.name, '، ')
              FROM expense_draft_items di JOIN expenses ex ON ex.id = di.expense_id
              WHERE di.draft_id = d.id) AS expense_names,
             (SELECT COALESCE(SUM(di.amount), 0)
              FROM expense_draft_items di WHERE di.draft_id = d.id) AS total_amount,
             COALESCE(NULLIF((SELECT GROUP_CONCAT(di.statement, '، ')
              FROM expense_draft_items di
              WHERE di.draft_id = d.id AND di.statement IS NOT NULL AND di.statement != ''), ''),
              d.statement) AS item_statements,
             COALESCE(NULLIF((SELECT GROUP_CONCAT(di.reference, '، ')
              FROM expense_draft_items di
              WHERE di.draft_id = d.id AND di.reference IS NOT NULL AND di.reference != ''), ''),
              d.reference) AS item_references
      FROM expense_drafts d
      LEFT JOIN vehicles v ON v.id = d.vehicle_id
      LEFT JOIN suppliers s ON s.id = v.supplier_id
      LEFT JOIN employees e ON e.id = d.employee_id
      LEFT JOIN cash_boxes cb ON cb.id = d.cash_box_id
      WHERE d.expense_type = ?
      ORDER BY d.code DESC
    ''', [type]);
  }

  Future<void> delete(String id, String type) async {
    final db = await _database.database;
    if (type == 'truck') {
      final closed = await db.rawQuery("""
        SELECT vc.id FROM expense_operations eo
        JOIN vehicle_closures vc ON vc.vehicle_id = eo.vehicle_id
        WHERE eo.id = ? AND vc.status = 'closed' LIMIT 1
      """, [id]);
      if (closed.isNotEmpty) throw StateError('لا يمكن حذف مصروف مركبة مقفلة');
    }
    await db.delete('expense_operations',
      where: 'id = ? AND expense_type = ?', whereArgs: [id, type]);
  }

  Future<void> deleteDraft(String id, String type) async {
    final db = await _database.database;
    await db.delete('expense_drafts',
      where: 'id = ? AND expense_type = ?', whereArgs: [id, type]);
  }

  /// يحسب رصيد الصندوق من الرصيد الافتتاحي والمبيعات النقدية والمرتجعات والمصروفات العامة.
  Future<double> cashBoxBalance(String cashBoxId) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT
        COALESCE((
          SELECT SUM(CASE WHEN balance_side = 'credit' THEN -amount ELSE amount END)
          FROM cash_box_opening_balances WHERE cash_box_id = ?
        ), 0)
        + COALESCE((
          SELECT SUM(s.total_amount) FROM sales s
          WHERE s.sale_type = 'cash' AND s.account_id = ?
        ), 0)
        - COALESCE((
          SELECT SUM(sr.total_amount)
          FROM sales_returns sr JOIN sales s ON s.id = sr.sales_id
          WHERE s.sale_type = 'cash' AND s.account_id = ?
        ), 0)
        - COALESCE((
          SELECT SUM(eo.total_amount) FROM expense_operations eo
          WHERE eo.expense_type = 'general' AND eo.cash_box_id = ?
        ), 0)
        + COALESCE((SELECT SUM(r.total_amount) FROM receipts r WHERE r.cash_box_id = ?), 0)
        + COALESCE((SELECT SUM(CASE WHEN ji.side = 'debit' THEN ji.amount ELSE -ji.amount END)
          FROM journal_entry_items ji WHERE ji.account_type = 'cash_boxes' AND ji.account_id = ?), 0) AS balance
    ''', [cashBoxId, cashBoxId, cashBoxId, cashBoxId, cashBoxId, cashBoxId]);
    return (rows.first['balance'] as num).toDouble();
  }
}
