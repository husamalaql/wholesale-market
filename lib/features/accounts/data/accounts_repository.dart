import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// يعرّف أنواع السجلات وحقولها في صفحة البيانات الأساسية.
class AccountType {
  const AccountType({
    required this.table,
    required this.label,
    required this.nameLabel,
    this.phone = false,
    this.address = false,
    this.creditLimit = false,
    this.reference = false,
    this.unit = false,
    this.commission = false,
    this.expenseType = false,
  });

  final String table;
  final String label;
  final String nameLabel;
  final bool phone;
  final bool address;
  final bool creditLimit;
  final bool reference;
  final bool unit;
  final bool commission;
  final bool expenseType;

  static const all = <AccountType>[
    AccountType(table: 'customers', label: 'عميل', nameLabel: 'اسم العميل', phone: true, address: true, creditLimit: true),
    AccountType(table: 'suppliers', label: 'مورد', nameLabel: 'اسم المورد', phone: true, address: true),
    AccountType(table: 'items', label: 'صنف', nameLabel: 'اسم الصنف', unit: true, commission: true),
    AccountType(table: 'cash_boxes', label: 'صندوق', nameLabel: 'اسم الصندوق', reference: true),
    AccountType(table: 'employees', label: 'موظف', nameLabel: 'اسم الموظف', phone: true, address: true),
    AccountType(table: 'revenues', label: 'إيراد', nameLabel: 'اسم الإيراد'),
    AccountType(table: 'expenses', label: 'مصروف', nameLabel: 'اسم المصروف', expenseType: true),
  ];
}

/// ينفذ عمليات إدارة البيانات الأساسية داخل قاعدة SQLite المحلية.
class AccountsRepository {
  AccountsRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  Future<int> nextCode(AccountType type) async {
    final db = await _database.database;
    final rows = await db.rawQuery('SELECT COALESCE(MAX(code), 0) + 1 AS next_code FROM ${type.table}');
    return rows.first['next_code'] as int;
  }

  Future<String> save({
    required AccountType type,
    int? code,
    String? id,
    required String name,
    String? phone,
    String? address,
    double? creditLimit,
    String? reference,
    String? unit,
    double? commissionValue,
    double? commissionPercentage,
    String? appliedCommission,
    double? agencyCommissionValue,
    double? agencyCommissionPercentage,
    String? agencyAppliedCommission,
    String? expenseType,
    required bool active,
    List<Map<String, Object?>>? openingBalances,
  }) async {
    final db = await _database.database;
    final savedId = id ?? _uuid();
    await db.transaction((txn) async {
      final next = code ?? ((await txn.rawQuery(
        'SELECT COALESCE(MAX(code), 0) + 1 AS n FROM ${type.table}',
      )).first['n'] as int);
      final values = <String, Object?>{
        'id': savedId,
        'code': next,
        'name': name.trim(),
        'status': active ? 'active' : 'inactive',
      };
      if (type.phone) values['phone'] = _clean(phone);
      if (type.address) values['address'] = _clean(address);
      if (type.creditLimit) {
        if (creditLimit != null && (!creditLimit.isFinite || creditLimit < 0)) {
          throw StateError('أدخل أقصى رصيد صحيحاً');
        }
        values['credit_limit'] = creditLimit;
      }
      if (type.reference) values['reference'] = _clean(reference);
      if (type.unit) values['unit'] = _clean(unit);
      if (type.commission) {
        values['commission_value'] = commissionValue ?? 0;
        values['commission_percentage'] = commissionPercentage ?? 0;
        values['applied_commission'] = appliedCommission ?? 'value';
        values['agency_commission_value'] = agencyCommissionValue ?? 0;
        values['agency_commission_percentage'] = agencyCommissionPercentage ?? 0;
        values['agency_applied_commission'] = agencyAppliedCommission ?? 'value';
      }
      if (type.expenseType) values['expense_type'] = expenseType;
      if (id == null) {
        await txn.insert(type.table, values, conflictAlgorithm: ConflictAlgorithm.abort);
      } else {
        await txn.update(type.table, values..remove('id'), where: 'id = ?', whereArgs: [id]);
      }

      final balanceTable = _openingBalanceTable(type);
      if (balanceTable != null && openingBalances != null) {
        final ownerColumn = type.table == 'customers' ? 'customer_id' : 'cash_box_id';
        final balanceOwnerId = savedId;
        await txn.delete(
          balanceTable,
          where: '$ownerColumn = ?',
          whereArgs: [balanceOwnerId],
        );
        for (final balance in openingBalances) {
          final currencyName = balance['currency_name'] as String?;
          final currencySymbol = balance['currency_symbol'] as String?;
          final amount = (balance['amount'] as num?)?.toDouble();
          final side = balance['balance_side'] as String?;
          if (currencyName == null || currencySymbol == null || amount == null || amount < 0 ||
              (side != 'debit' && side != 'credit')) {
            throw StateError('تحقق من الأرصدة الافتتاحية والعملات المحددة');
          }
          await txn.insert(balanceTable, {
            'id': _uuid(),
            ownerColumn: balanceOwnerId,
            'currency_name': currencyName,
            'currency_symbol': currencySymbol,
            'amount': amount,
            'balance_side': side,
          });
        }
      }
    });
    return savedId;
  }

  Future<Map<String, Object?>?> institutionCurrency() async {
    final db = await _database.database;
    final rows = await db.query(
      'institutions',
      columns: ['currency_name', 'currency_symbol'],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, Object?>>> all(AccountType type) async {
    final db = await _database.database;
    if (type.table == 'cash_boxes') {
      return db.rawQuery('''
        SELECT cb.*,
          COALESCE((
            SELECT SUM(CASE WHEN ob.balance_side = 'credit' THEN -ob.amount ELSE ob.amount END)
            FROM cash_box_opening_balances ob WHERE ob.cash_box_id = cb.id
          ), 0)
          + COALESCE((
            SELECT SUM(s.total_amount) FROM sales s
            WHERE s.sale_type = 'cash' AND s.account_id = cb.id
          ), 0)
          - COALESCE((
            SELECT SUM(sr.total_amount)
            FROM sales_returns sr JOIN sales s ON s.id = sr.sales_id
            WHERE s.sale_type = 'cash' AND s.account_id = cb.id
          ), 0)
          - COALESCE((
            SELECT SUM(eo.total_amount) FROM expense_operations eo
            WHERE eo.expense_type = 'general' AND eo.cash_box_id = cb.id
          ), 0)
          + COALESCE((
            SELECT SUM(r.total_amount) FROM receipts r WHERE r.cash_box_id = cb.id
          ), 0)
          + COALESCE((
            SELECT SUM(CASE WHEN ji.side = 'debit' THEN ji.amount ELSE -ji.amount END)
            FROM journal_entry_items ji
            WHERE ji.account_type = 'cash_boxes' AND ji.account_id = cb.id
          ), 0) AS current_balance,
          (SELECT currency_symbol FROM institutions LIMIT 1) AS currency_symbol
        FROM cash_boxes cb
        ORDER BY cb.code ASC
      ''');
    }
    return db.query(type.table, orderBy: 'code ASC');
  }

  /// يعيد الأرصدة الافتتاحية للحساب مع اسم ورمز كل عملة.
  Future<List<Map<String, Object?>>> openingBalances(
    AccountType type,
    String accountId,
  ) async {
    final table = _openingBalanceTable(type);
    if (table == null) return const [];
    final ownerColumn = type.table == 'customers' ? 'customer_id' : 'cash_box_id';
    final db = await _database.database;
    return db.rawQuery('''
      SELECT ob.currency_name, ob.currency_symbol, ob.amount, ob.balance_side
      FROM $table ob
      WHERE ob.$ownerColumn = ?
      ORDER BY c.code
    ''', [accountId]);
  }

  String? _openingBalanceTable(AccountType type) {
    if (type.table == 'customers') return 'customer_opening_balances';
    if (type.table == 'cash_boxes') return 'cash_box_opening_balances';
    return null;
  }

  Future<void> delete(AccountType type, String id) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      if (type.table == 'customers' || type.table == 'cash_boxes') {
        final saleType = type.table == 'customers' ? 'deferred' : 'cash';
        final sales = await txn.query(
          'sales',
          columns: ['id'],
          where: 'account_id = ? AND sale_type = ?',
          whereArgs: [id, saleType],
          limit: 1,
        );
        if (sales.isNotEmpty) {
          throw StateError('لا يمكن حذف الحساب لوجود مبيعات مرتبطة به');
        }
      }
      if (type.table == 'cash_boxes') {
        final expenses = await txn.query('expense_operations',
          columns: ['id'], where: 'cash_box_id = ?', whereArgs: [id], limit: 1);
        final drafts = await txn.query('expense_drafts',
          columns: ['id'], where: 'cash_box_id = ?', whereArgs: [id], limit: 1);
        if (expenses.isNotEmpty || drafts.isNotEmpty) {
          throw StateError('لا يمكن حذف الصندوق لوجود مصروفات مرتبطة به');
        }
      }
      if (type.table == 'employees') {
        final expenses = await txn.query('expense_operations',
          columns: ['id'], where: 'employee_id = ?', whereArgs: [id], limit: 1);
        final drafts = await txn.query('expense_drafts',
          columns: ['id'], where: 'employee_id = ?', whereArgs: [id], limit: 1);
        if (expenses.isNotEmpty || drafts.isNotEmpty) {
          throw StateError('لا يمكن حذف البائع لوجود مصروفات مرتبطة به');
        }
      }
      if (type.table == 'expenses') {
        final entries = await txn.query('expense_operation_items',
          columns: ['id'], where: 'expense_id = ?', whereArgs: [id], limit: 1);
        final drafts = await txn.query('expense_draft_items',
          columns: ['id'], where: 'expense_id = ?', whereArgs: [id], limit: 1);
        if (entries.isNotEmpty || drafts.isNotEmpty) {
          throw StateError('لا يمكن حذف نوع مصروف مستخدم في عمليات أو مسودات');
        }
      }
      if ([
        'customers', 'suppliers', 'cash_boxes', 'employees', 'revenues', 'expenses',
      ].contains(type.table)) {
        final receiptItems = await txn.query('receipt_items', columns: ['id'],
          where: 'account_type = ? AND account_id = ?', whereArgs: [type.table, id], limit: 1);
        final receiptDraftItems = await txn.query('receipt_draft_items', columns: ['id'],
          where: 'account_type = ? AND account_id = ?', whereArgs: [type.table, id], limit: 1);
        final journalItems = await txn.query('journal_entry_items', columns: ['id'],
          where: 'account_type = ? AND account_id = ?', whereArgs: [type.table, id], limit: 1);
        final journalDraftItems = await txn.query('journal_entry_draft_items', columns: ['id'],
          where: 'account_type = ? AND account_id = ?', whereArgs: [type.table, id], limit: 1);
        if (receiptItems.isNotEmpty || receiptDraftItems.isNotEmpty ||
            journalItems.isNotEmpty || journalDraftItems.isNotEmpty) {
          throw StateError('لا يمكن حذف الحساب لارتباطه بسند قبض أو قيد محاسبي');
        }
        if (type.table == 'cash_boxes') {
          final receiptDrafts = await txn.query('receipt_drafts', columns: ['id'],
            where: 'cash_box_id = ?', whereArgs: [id], limit: 1);
          if (receiptDrafts.isNotEmpty) {
            throw StateError('لا يمكن حذف الصندوق لوجود سند قبض في المسودات');
          }
        }
      }
      await txn.delete(type.table, where: 'id = ?', whereArgs: [id]);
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
