import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// يدير سندات القبض والقيود المحاسبية ومسوداتها داخل قاعدة البيانات المحلية.
class VoucherOperationsRepository {
  VoucherOperationsRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  static const receiptAccountTypes = ['customers', 'employees'];
  static const journalAccountTypes = [
    'customers', 'suppliers', 'cash_boxes', 'employees', 'revenues', 'expenses',
  ];

  String _uuid() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String _time() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
  }

  String? _clean(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  Future<int> nextCode(String type) async {
    final db = await _database.database;
    final table = type == 'receipt' ? 'receipts' : 'journal_entries';
    return (await db.rawQuery('SELECT COALESCE(MAX(code), 0) + 1 AS n FROM $table')).first['n'] as int;
  }

  Future<Map<String, List<Map<String, Object?>>>> lookups(String type) async {
    final db = await _database.database;
    final types = type == 'receipt' ? receiptAccountTypes : journalAccountTypes;
    final result = <String, List<Map<String, Object?>>>{};
    for (final table in types) {
      result[table] = await db.query(
        table,
        where: "status = 'active'",
        orderBy: 'name COLLATE NOCASE',
      );
    }
    if (type == 'receipt') {
      result['cash_boxes'] = await db.query(
        'cash_boxes',
        where: "status = 'active'",
        orderBy: 'name COLLATE NOCASE',
      );
    }
    return result;
  }

  Future<String> save({
    String? id,
    String? draftId,
    required String type,
    String? cashBoxId,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    if (items.isEmpty) throw StateError('أضف بنداً واحداً على الأقل');
    final db = await _database.database;
    final savedId = id ?? _uuid();
    final table = type == 'receipt' ? 'receipts' : 'journal_entries';
    final itemTable = type == 'receipt' ? 'receipt_items' : 'journal_entry_items';
    final allowedTypes = type == 'receipt' ? receiptAccountTypes : journalAccountTypes;

    if (type == 'receipt' && (cashBoxId == null || cashBoxId.isEmpty)) {
      throw StateError('اختر الصندوق');
    }

    var debit = 0.0;
    var credit = 0.0;
    var total = 0.0;
    for (final row in items) {
      final amount = (row['amount'] as num?)?.toDouble() ?? 0;
      final accountType = row['account_type']?.toString() ?? '';
      final accountId = row['account_id']?.toString();
      if (!amount.isFinite || amount <= 0 || accountId == null ||
          !allowedTypes.contains(accountType)) {
        throw StateError('تحقق من الحساب والمبلغ');
      }
      total += amount;
      if (type == 'journal') {
        if (row['side'] == 'debit') {
          debit += amount;
        } else if (row['side'] == 'credit') {
          credit += amount;
        } else {
          throw StateError('حدد نوع القيد مدين أو دائن');
        }
      }
    }
    if (!total.isFinite) throw StateError('إجمالي المبلغ خارج النطاق المسموح');
    if (type == 'journal') {
      if (!debit.isFinite || !credit.isFinite || debit <= 0 || credit <= 0) {
        throw StateError('يجب إدخال مبالغ في المدين والدائن');
      }
      if ((debit - credit).abs() > 0.000001) {
        throw StateError('القيد غير متوازن: إجمالي المدين لا يساوي إجمالي الدائن');
      }
    }

    await db.transaction((txn) async {
      if (type == 'receipt') {
        final boxes = await txn.query('cash_boxes', columns: ['id'],
          where: "id = ? AND status = 'active'", whereArgs: [cashBoxId], limit: 1);
        if (boxes.isEmpty) throw StateError('الصندوق المحدد غير موجود أو غير نشط');
      }
      for (final row in items) {
        final accountType = row['account_type'].toString();
        final accountId = row['account_id'].toString();
        final accounts = await txn.query(accountType, columns: ['id', 'name'],
          where: "id = ? AND status = 'active'", whereArgs: [accountId], limit: 1);
        if (accounts.isEmpty) throw StateError('الحساب المحدد غير موجود أو غير نشط');
        row['account_name'] = accounts.first['name'];
      }

      final old = id == null ? <Map<String, Object?>>[] : await txn.query(
        table, columns: ['code', 'time'], where: 'id = ?', whereArgs: [savedId], limit: 1);
      final code = old.isEmpty
          ? (await txn.rawQuery('SELECT COALESCE(MAX(code), 0) + 1 AS n FROM $table')).first['n'] as int
          : old.first['code'] as int;
      final time = old.isEmpty ? _time() : old.first['time'].toString();

      await txn.insert(table, {
        'id': savedId,
        'code': code,
        if (type == 'receipt') 'cash_box_id': cashBoxId,
        'date': date.toIso8601String(),
        'time': time,
        if (type == 'receipt') 'total_amount': total,
        if (type == 'journal') 'total_debit': debit,
        if (type == 'journal') 'total_credit': credit,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await txn.delete(itemTable,
        where: type == 'receipt' ? 'receipt_id = ?' : 'journal_entry_id = ?',
        whereArgs: [savedId]);
      var lineCode = 0;
      for (final row in items) {
        lineCode++;
        await txn.insert(itemTable, {
          'id': _uuid(),
          'code': lineCode,
          if (type == 'receipt') 'receipt_id': savedId,
          if (type == 'journal') 'journal_entry_id': savedId,
          'account_type': row['account_type'],
          'account_id': row['account_id'],
          'account_name': row['account_name'],
          if (type == 'journal') 'side': row['side'],
          'amount': row['amount'],
          'statement': _clean(row['statement']),
          'reference': _clean(row['reference']),
        });
      }
      if (draftId != null) {
        final draftTable = type == 'receipt' ? 'receipt_drafts' : 'journal_entry_drafts';
        await txn.delete(draftTable, where: 'id = ?', whereArgs: [draftId]);
      }
    });
    return savedId;
  }

  Future<String> saveDraft({
    String? id,
    required String type,
    String? cashBoxId,
    required DateTime date,
    required List<Map<String, Object?>> items,
  }) async {
    final db = await _database.database;
    final draftTable = type == 'receipt' ? 'receipt_drafts' : 'journal_entry_drafts';
    final itemTable = type == 'receipt' ? 'receipt_draft_items' : 'journal_entry_draft_items';
    final draftId = id ?? _uuid();
    await db.transaction((txn) async {
      final old = id == null ? <Map<String, Object?>>[] : await txn.query(
        draftTable, columns: ['code', 'time'], where: 'id = ?', whereArgs: [draftId], limit: 1);
      final code = old.isEmpty
          ? (await txn.rawQuery('SELECT COALESCE(MAX(code), 0) + 1 AS n FROM $draftTable')).first['n'] as int
          : old.first['code'] as int;
      await txn.insert(draftTable, {
        'id': draftId,
        'code': code,
        if (type == 'receipt') 'cash_box_id': cashBoxId,
        'date': date.toIso8601String(),
        'time': old.isEmpty ? _time() : old.first['time'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete(itemTable,
        where: type == 'receipt' ? 'draft_id = ?' : 'draft_id = ?',
        whereArgs: [draftId]);
      var lineCode = 0;
      for (final row in items) {
        final accountType = row['account_type']?.toString() ?? '';
        final accountId = row['account_id']?.toString();
        if (accountId == null || accountType.isEmpty) continue;
        lineCode++;
        await txn.insert(itemTable, {
          'id': _uuid(),
          'code': lineCode,
          'draft_id': draftId,
          'account_type': accountType,
          'account_id': accountId,
          'account_name': row['account_name'] ?? '',
          if (type == 'journal') 'side': row['side'] ?? 'debit',
          'amount': (row['amount'] as num?)?.toDouble() ?? 0,
          'statement': _clean(row['statement']),
          'reference': _clean(row['reference']),
        });
      }
    });
    return draftId;
  }

  Future<Map<String, Object?>?> byId(String id, String type) async {
    final db = await _database.database;
    final table = type == 'receipt' ? 'receipts' : 'journal_entries';
    final itemTable = type == 'receipt' ? 'receipt_items' : 'journal_entry_items';
    final foreign = type == 'receipt' ? 'receipt_id' : 'journal_entry_id';
    final rows = type == 'receipt'
        ? await db.rawQuery('SELECT h.*, cb.name AS cash_box_name FROM $table h LEFT JOIN cash_boxes cb ON cb.id = h.cash_box_id WHERE h.id = ?', [id])
        : await db.query(table, where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final result = Map<String, Object?>.from(rows.first);
    result['items'] = await db.query(itemTable, where: '$foreign = ?', whereArgs: [id], orderBy: 'code');
    return result;
  }

  Future<Map<String, Object?>?> draftById(String id, String type) async {
    final db = await _database.database;
    final table = type == 'receipt' ? 'receipt_drafts' : 'journal_entry_drafts';
    final itemTable = type == 'receipt' ? 'receipt_draft_items' : 'journal_entry_draft_items';
    final rows = type == 'receipt'
        ? await db.rawQuery('SELECT h.*, cb.name AS cash_box_name FROM $table h LEFT JOIN cash_boxes cb ON cb.id = h.cash_box_id WHERE h.id = ?', [id])
        : await db.query(table, where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final result = Map<String, Object?>.from(rows.first);
    result['items'] = await db.query(itemTable, where: 'draft_id = ?', whereArgs: [id], orderBy: 'code');
    return result;
  }

  Future<List<Map<String, Object?>>> all(String type) async {
    final db = await _database.database;
    final table = type == 'receipt' ? 'receipts' : 'journal_entries';
    final itemTable = type == 'receipt' ? 'receipt_items' : 'journal_entry_items';
    final foreign = type == 'receipt' ? 'receipt_id' : 'journal_entry_id';
    final boxJoin = type == 'receipt' ? 'LEFT JOIN cash_boxes cb ON cb.id = h.cash_box_id' : '';
    final boxName = type == 'receipt' ? 'cb.name AS cash_box_name,' : '';
    return db.rawQuery('''
      SELECT h.*, $boxName
        (SELECT GROUP_CONCAT(i.account_name, '، ') FROM $itemTable i
         WHERE i.$foreign = h.id) AS account_names,
        (SELECT GROUP_CONCAT(i.statement, '، ') FROM $itemTable i
         WHERE i.$foreign = h.id AND COALESCE(i.statement, '') != '') AS statements,
        (SELECT GROUP_CONCAT(i.reference, '، ') FROM $itemTable i
         WHERE i.$foreign = h.id AND COALESCE(i.reference, '') != '') AS references_text
      FROM $table h $boxJoin
      ORDER BY h.code DESC
    ''');
  }

  Future<List<Map<String, Object?>>> allDrafts(String type) async {
    final db = await _database.database;
    final table = type == 'receipt' ? 'receipt_drafts' : 'journal_entry_drafts';
    final itemTable = type == 'receipt' ? 'receipt_draft_items' : 'journal_entry_draft_items';
    final boxJoin = type == 'receipt' ? 'LEFT JOIN cash_boxes cb ON cb.id = h.cash_box_id' : '';
    final boxName = type == 'receipt' ? 'cb.name AS cash_box_name,' : '';
    final journalTotals = type == 'journal'
        ? ",(SELECT COALESCE(SUM(CASE WHEN i.side = 'debit' THEN i.amount ELSE 0 END), 0) FROM $itemTable i WHERE i.draft_id = h.id) AS total_debit, (SELECT COALESCE(SUM(CASE WHEN i.side = 'credit' THEN i.amount ELSE 0 END), 0) FROM $itemTable i WHERE i.draft_id = h.id) AS total_credit"
        : '';
    return db.rawQuery('''
      SELECT h.*, $boxName
        (SELECT GROUP_CONCAT(i.account_name, '، ') FROM $itemTable i WHERE i.draft_id = h.id) AS account_names,
        (SELECT GROUP_CONCAT(i.statement, '، ') FROM $itemTable i
         WHERE i.draft_id = h.id AND COALESCE(i.statement, '') != '') AS statements,
        (SELECT GROUP_CONCAT(i.reference, '، ') FROM $itemTable i
         WHERE i.draft_id = h.id AND COALESCE(i.reference, '') != '') AS references_text,
        (SELECT COALESCE(SUM(i.amount), 0) FROM $itemTable i WHERE i.draft_id = h.id) AS total_amount
        $journalTotals
      FROM $table h $boxJoin
      ORDER BY h.code DESC
    ''');
  }

  Future<void> delete(String id, String type, {required bool draft}) async {
    final db = await _database.database;
    final table = type == 'receipt'
        ? (draft ? 'receipt_drafts' : 'receipts')
        : (draft ? 'journal_entry_drafts' : 'journal_entries');
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }
}
