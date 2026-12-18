import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';

/// يجمع بيانات التقارير من الحركات الأصلية مع فصل أرصدة المدين والدائن.
class FinancialReportsRepository {
  FinancialReportsRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  static const accountGroups = <(String, String)>[
    ('customers', 'العملاء'),
    ('suppliers', 'الموردون'),
    ('cash_boxes', 'الصناديق'),
    ('employees', 'الموظفون'),
    ('revenues', 'الإيرادات'),
    ('expenses', 'المصروفات'),
  ];

  Future<Map<String, Object?>> lookups() async {
    final db = await _database.database;
    final results = await Future.wait([
      db.query('institutions', columns: ['currency_name', 'currency_symbol'], limit: 1),
      db.rawQuery('''
        SELECT v.id, v.code, v.vehicle_number, s.name AS supplier_name
        FROM vehicles v JOIN suppliers s ON s.id = v.supplier_id
        ORDER BY v.code DESC
      '''),
    ]);
    return {
      'currency': results[0].isEmpty ? <String, Object?>{} : results[0].first,
      'vehicles': results[1],
    };
  }

  Future<List<Map<String, Object?>>> accounts(String type) async {
    if (!accountGroups.any((entry) => entry.$1 == type)) {
      throw StateError('نوع مجموعة الحسابات غير مدعوم');
    }
    final db = await _database.database;
    return db.query(type, columns: ['id', 'code', 'name'], orderBy: 'code');
  }

  Future<List<Map<String, Object?>>> groupBalances({
    required String type,
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await _database.database;
    final start = _date(from);
    final end = _date(to);
    final rows = await _balanceRows(db, type, start, end);
    return rows.map(_balanceDisplay).toList();
  }

  Future<List<Map<String, Object?>>> trialBalance({
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = <Map<String, Object?>>[];
    for (final group in accountGroups) {
      rows.addAll(await groupBalances(type: group.$1, from: from, to: to));
    }
    rows.sort((a, b) {
      final group = (a['group_name'] ?? '').toString().compareTo((b['group_name'] ?? '').toString());
      return group != 0 ? group : (a['code'] as int).compareTo(b['code'] as int);
    });
    return rows;
  }

  Future<List<Map<String, Object?>>> _balanceRows(
    Database db, String type, String from, String to,
  ) async {
    final journal = '''
      COALESCE((SELECT SUM(CASE WHEN ji.side = 'debit' THEN ji.amount ELSE -ji.amount END)
        FROM journal_entry_items ji JOIN journal_entries j ON j.id = ji.journal_entry_id
        WHERE ji.account_type = '$type' AND ji.account_id = a.id
          AND substr(j.date, 1, 10) <= ?), 0)
    ''';
    String sql;
    List<Object?> args;
    switch (type) {
      case 'customers':
        sql = '''
          SELECT a.id, a.code, a.name, 'العملاء' AS group_name,
            COALESCE((SELECT SUM(CASE WHEN ob.balance_side='credit' THEN -ob.amount ELSE ob.amount END)
              FROM customer_opening_balances ob WHERE ob.customer_id=a.id AND ob.currency_name=(SELECT currency_name FROM institutions LIMIT 1) AND ob.currency_symbol=(SELECT currency_symbol FROM institutions LIMIT 1)),0)
            + COALESCE((SELECT SUM(s.total_amount) FROM sales s
              WHERE s.account_id=a.id AND s.sale_type='deferred' AND substr(s.date,1,10)<=?),0)
            - COALESCE((SELECT SUM(sr.total_amount) FROM sales_returns sr JOIN sales s ON s.id=sr.sales_id
              WHERE s.account_id=a.id AND s.sale_type='deferred' AND substr(sr.date,1,10)<=?),0)
            - COALESCE((SELECT SUM(ri.amount) FROM receipt_items ri JOIN receipts r ON r.id=ri.receipt_id
              WHERE ri.account_type='customers' AND ri.account_id=a.id AND substr(r.date,1,10)<=?),0)
            + $journal AS signed_balance
          FROM customers a ORDER BY a.code
        ''';
        args = [to, to, to, to];
        break;
      case 'cash_boxes':
        sql = '''
          SELECT a.id, a.code, a.name, 'الصناديق' AS group_name,
            COALESCE((SELECT SUM(CASE WHEN ob.balance_side='credit' THEN -ob.amount ELSE ob.amount END)
              FROM cash_box_opening_balances ob WHERE ob.cash_box_id=a.id AND ob.currency_name=(SELECT currency_name FROM institutions LIMIT 1) AND ob.currency_symbol=(SELECT currency_symbol FROM institutions LIMIT 1)),0)
            + COALESCE((SELECT SUM(s.total_amount) FROM sales s
              WHERE s.account_id=a.id AND s.sale_type='cash' AND substr(s.date,1,10)<=?),0)
            - COALESCE((SELECT SUM(sr.total_amount) FROM sales_returns sr JOIN sales s ON s.id=sr.sales_id
              WHERE s.account_id=a.id AND s.sale_type='cash' AND substr(sr.date,1,10)<=?),0)
            - COALESCE((SELECT SUM(eo.total_amount) FROM expense_operations eo
              WHERE eo.expense_type='general' AND eo.cash_box_id=a.id AND substr(eo.date,1,10)<=?),0)
            + COALESCE((SELECT SUM(r.total_amount) FROM receipts r
              WHERE r.cash_box_id=a.id AND substr(r.date,1,10)<=?),0)
            + $journal AS signed_balance
          FROM cash_boxes a ORDER BY a.code
        ''';
        args = [to, to, to, to, to];
        break;
      case 'employees':
        sql = '''
          SELECT a.id, a.code, a.name, 'الموظفون' AS group_name,
            -COALESCE((SELECT SUM(ri.amount) FROM receipt_items ri JOIN receipts r ON r.id=ri.receipt_id
              WHERE ri.account_type='employees' AND ri.account_id=a.id AND substr(r.date,1,10)<=?),0)
            + $journal AS signed_balance
          FROM employees a ORDER BY a.code
        ''';
        args = [to, to];
        break;
      case 'suppliers':
        sql = '''
          SELECT a.id, a.code, a.name, 'الموردون' AS group_name,
            COALESCE((SELECT SUM(sa.total_amount) FROM sales sa
              JOIN vehicles v ON v.id=sa.vehicle_id
              WHERE v.supplier_id=a.id AND substr(sa.date,1,10)<=?),0) * -1
            + COALESCE((SELECT SUM(sr.total_amount) FROM sales_returns sr
              JOIN sales sa ON sa.id=sr.sales_id JOIN vehicles v ON v.id=sa.vehicle_id
              WHERE v.supplier_id=a.id AND substr(sr.date,1,10)<=?),0)
            + COALESCE((SELECT SUM(eoi.amount) FROM expense_operation_items eoi
              JOIN expense_operations eo ON eo.id=eoi.operation_id
              JOIN vehicles v ON v.id=eo.vehicle_id
              WHERE eo.expense_type='truck' AND v.supplier_id=a.id AND substr(eo.date,1,10)<=?),0)
            + $journal AS signed_balance
          FROM suppliers a ORDER BY a.code
        ''';
        args = [to, to, to, to];
        break;
      case 'revenues':
        sql = '''
          SELECT a.id, a.code, a.name, 'الإيرادات' AS group_name,
            $journal AS signed_balance
          FROM revenues a ORDER BY a.code
        ''';
        args = [to];
        break;
      case 'expenses':
        sql = '''
          SELECT a.id, a.code, a.name, 'المصروفات' AS group_name,
            COALESCE((SELECT SUM(eoi.amount) FROM expense_operation_items eoi
              JOIN expense_operations eo ON eo.id=eoi.operation_id
              WHERE eoi.expense_id=a.id AND eo.expense_type='general'
                AND substr(eo.date,1,10)<=?),0)
            + $journal AS signed_balance
          FROM expenses a ORDER BY a.code
        ''';
        args = [to, to];
        break;
      default:
        throw StateError('نوع الحساب غير مدعوم');
    }
    // تحسب الأرصدة حتى نهاية الفترة، ثم يعاد احتساب رصيد بداية الفترة من تاريخها.
    final balances = await db.rawQuery(sql, args);
    final previousDate = DateTime.parse(from).subtract(const Duration(days: 1));
    final previousText = _date(previousDate);
    final openingRows = await db.rawQuery(sql, List<Object?>.filled(args.length, previousText));
    final opening = <String, double>{
      for (final row in openingRows)
        row['id'].toString(): (row['signed_balance'] as num?)?.toDouble() ?? 0,
    };
    return balances.map((row) {
      final item = Map<String, Object?>.from(row);
      final signed = (item['signed_balance'] as num?)?.toDouble() ?? 0;
      final before = opening[item['id'].toString()] ?? 0;
      item['opening_balance'] = before;
      item['period_balance'] = signed - before;
      return item;
    }).toList();
  }

  Future<List<Map<String, Object?>>> accountStatement({
    required String type,
    required String accountId,
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await _database.database;
    final fromText = _date(from);
    final toText = _date(to);
    final all = await _accountMovements(db, type, accountId, toText, includeOpening: true);
    all.sort((a, b) {
      final date = a['date'].toString().compareTo(b['date'].toString());
      return date != 0 ? date : (a['code'] as int).compareTo(b['code'] as int);
    });
    var balance = 0.0;
    final result = <Map<String, Object?>>[];
    for (final movement in all) {
      final rawAmount = (movement['signed_amount'] as num?)?.toDouble() ?? 0;
      final amount = rawAmount;
      if (movement['date'].toString().compareTo(fromText) < 0) {
        balance += amount;
        continue;
      }
      balance += amount;
      result.add({
        ...movement,
        'debit': amount > 0 ? amount : 0,
        'credit': amount < 0 ? -amount : 0,
        'balance': balance,
        'balance_side': balance > 0 ? 'مدين' : balance < 0 ? 'دائن' : 'متزن',
      });
    }
    return result;
  }

  Future<List<Map<String, Object?>>> _accountMovements(
    Database db, String type, String? accountId, String through, {
    required bool includeOpening,
  }) async {
    final rows = <Map<String, Object?>>[];
    Future<void> add(String sql, List<Object?> args) async {
      rows.addAll((await db.rawQuery(sql, args)).map(Map<String, Object?>.from));
    }
    if (type == 'customers' && includeOpening) {
      await add('''SELECT customer_id AS account_id, '0000-01-01' AS date, 0 AS code,
        'رصيد افتتاحي' AS description, CASE WHEN balance_side='credit' THEN -amount ELSE amount END AS signed_amount
        FROM customer_opening_balances WHERE customer_id = ? AND currency_name=(SELECT currency_name FROM institutions LIMIT 1) AND currency_symbol=(SELECT currency_symbol FROM institutions LIMIT 1)''', [accountId]);
    }
    if (type == 'cash_boxes' && includeOpening) {
      await add('''SELECT cash_box_id AS account_id, '0000-01-01' AS date, 0 AS code,
        'رصيد افتتاحي' AS description, CASE WHEN balance_side='credit' THEN -amount ELSE amount END AS signed_amount
        FROM cash_box_opening_balances WHERE cash_box_id = ? AND currency_name=(SELECT currency_name FROM institutions LIMIT 1) AND currency_symbol=(SELECT currency_symbol FROM institutions LIMIT 1)''', [accountId]);
    }
    switch (type) {
      case 'customers':
        await add('''SELECT s.account_id, substr(s.date,1,10) AS date, s.code,
          'مبيعات آجلة (' || COALESCE((
            SELECT group_concat(
              CASE WHEN si.quantity = CAST(si.quantity AS INTEGER)
                THEN CAST(CAST(si.quantity AS INTEGER) AS TEXT)
                ELSE CAST(si.quantity AS TEXT) END || i.name, '، ')
            FROM sales_items si JOIN items i ON i.id = si.item_id
            WHERE si.sales_id = s.id
          ), '') || ')' AS description,
          s.total_amount AS signed_amount
          FROM sales s WHERE s.sale_type='deferred' AND s.account_id=? AND substr(s.date,1,10)<=?''',
          [accountId, through]);
        await add('''SELECT s.account_id, substr(sr.date,1,10) AS date, sr.code,
          'مردود مبيعات' AS description, -sr.total_amount AS signed_amount
          FROM sales_returns sr JOIN sales s ON s.id=sr.sales_id
          WHERE s.sale_type='deferred' AND s.account_id=? AND substr(sr.date,1,10)<=?''',
          [accountId, through]);
        await add('''SELECT ri.account_id, substr(r.date,1,10) AS date, r.code,
          'سند قبض' AS description, -ri.amount AS signed_amount
          FROM receipt_items ri JOIN receipts r ON r.id=ri.receipt_id
          WHERE ri.account_type='customers' AND ri.account_id=? AND substr(r.date,1,10)<=?''',
          [accountId, through]);
        break;
      case 'cash_boxes':
        await add('''SELECT s.account_id, substr(s.date,1,10) AS date, s.code,
          'مبيعات نقدية (' || COALESCE((
            SELECT group_concat(
              CASE WHEN si.quantity = CAST(si.quantity AS INTEGER)
                THEN CAST(CAST(si.quantity AS INTEGER) AS TEXT)
                ELSE CAST(si.quantity AS TEXT) END || i.name, '، ')
            FROM sales_items si JOIN items i ON i.id = si.item_id
            WHERE si.sales_id = s.id
          ), '') || ')' AS description,
          s.total_amount AS signed_amount
          FROM sales s WHERE s.sale_type='cash' AND s.account_id=? AND substr(s.date,1,10)<=?''',
          [accountId, through]);
        await add('''SELECT s.account_id, substr(sr.date,1,10) AS date, sr.code,
          'مردود مبيعات نقدية' AS description, -sr.total_amount AS signed_amount
          FROM sales_returns sr JOIN sales s ON s.id=sr.sales_id
          WHERE s.sale_type='cash' AND s.account_id=? AND substr(sr.date,1,10)<=?''',
          [accountId, through]);
        await add('''SELECT eo.cash_box_id AS account_id, substr(eo.date,1,10) AS date, eo.code,
          'مصروف عام' AS description, -eo.total_amount AS signed_amount
          FROM expense_operations eo WHERE eo.expense_type='general' AND eo.cash_box_id=? AND substr(eo.date,1,10)<=?''',
          [accountId, through]);
        await add('''SELECT r.cash_box_id AS account_id, substr(r.date,1,10) AS date, r.code,
          'سند قبض' AS description, r.total_amount AS signed_amount
          FROM receipts r WHERE r.cash_box_id=? AND substr(r.date,1,10)<=?''',
          [accountId, through]);
        break;
      case 'suppliers':
        await add('''SELECT v.supplier_id AS account_id, substr(sa.date,1,10) AS date, sa.code,
          'مبيعات مركبة' AS description, -sa.total_amount AS signed_amount
          FROM sales sa JOIN vehicles v ON v.id=sa.vehicle_id
          WHERE v.supplier_id=? AND substr(sa.date,1,10)<=?''', [accountId, through]);
        await add('''SELECT v.supplier_id AS account_id, substr(sr.date,1,10) AS date, sr.code,
          'مردود مبيعات' AS description, sr.total_amount AS signed_amount
          FROM sales_returns sr JOIN sales sa ON sa.id=sr.sales_id JOIN vehicles v ON v.id=sa.vehicle_id
          WHERE v.supplier_id=? AND substr(sr.date,1,10)<=?''', [accountId, through]);
        await add('''SELECT v.supplier_id AS account_id, substr(eo.date,1,10) AS date, eo.code,
          'مصروف مركبة' AS description, eoi.amount AS signed_amount
          FROM expense_operation_items eoi JOIN expense_operations eo ON eo.id=eoi.operation_id
          JOIN vehicles v ON v.id=eo.vehicle_id
          WHERE eo.expense_type='truck' AND v.supplier_id=? AND substr(eo.date,1,10)<=?''',
          [accountId, through]);
        break;
      case 'employees':
        await add('''SELECT ri.account_id, substr(r.date,1,10) AS date, r.code,
          'سند قبض من الموظف' AS description, -ri.amount AS signed_amount
          FROM receipt_items ri JOIN receipts r ON r.id=ri.receipt_id
          WHERE ri.account_type='employees' AND ri.account_id=? AND substr(r.date,1,10)<=?''',
          [accountId, through]);
        break;
      case 'expenses':
        await add('''SELECT eoi.expense_id AS account_id, substr(eo.date,1,10) AS date, eo.code,
          'مصروف عام' AS description, eoi.amount AS signed_amount
          FROM expense_operation_items eoi JOIN expense_operations eo ON eo.id=eoi.operation_id
          WHERE eoi.expense_id=? AND eo.expense_type='general' AND substr(eo.date,1,10)<=?''',
          [accountId, through]);
        break;
    }
    if (type != 'items') {
      await add('''SELECT ji.account_id, substr(j.date,1,10) AS date, j.code,
        'قيد محاسبي' AS description,
        CASE WHEN ji.side='debit' THEN ji.amount ELSE -ji.amount END AS signed_amount
        FROM journal_entry_items ji JOIN journal_entries j ON j.id=ji.journal_entry_id
        WHERE ji.account_type=? AND ji.account_id=? AND substr(j.date,1,10)<=?''',
        [type, accountId, through]);
    }
    return rows;
  }

  Future<List<Map<String, Object?>>> vehicleReport({
    required DateTime from,
    required DateTime to,
    String? vehicleId,
  }) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT v.id, v.code, v.vehicle_number, v.date, s.name AS supplier_name,
        COALESCE((SELECT SUM(vi.quantity) FROM vehicle_items vi WHERE vi.vehicle_id=v.id),0) AS original_quantity,
        COALESCE((SELECT SUM(si.quantity) FROM sales_items si JOIN sales sa ON sa.id=si.sales_id
          WHERE sa.vehicle_id=v.id),0)
        - COALESCE((SELECT SUM(sri.quantity) FROM sales_return_items sri
          JOIN sales_returns sr ON sr.id=sri.return_id JOIN sales sa ON sa.id=sr.sales_id
          WHERE sa.vehicle_id=v.id),0) AS sold_quantity,
        COALESCE((SELECT SUM(vri.quantity) FROM vehicle_return_items vri
          JOIN vehicle_returns vr ON vr.id=vri.return_id WHERE vr.vehicle_id=v.id),0) AS returned_quantity,
        COALESCE((SELECT SUM(sa.total_amount) FROM sales sa WHERE sa.vehicle_id=v.id),0)
        - COALESCE((SELECT SUM(sr.total_amount) FROM sales_returns sr JOIN sales sa ON sa.id=sr.sales_id
          WHERE sa.vehicle_id=v.id),0) AS net_sales,
        COALESCE((SELECT SUM(eoi.amount) FROM expense_operation_items eoi
          JOIN expense_operations eo ON eo.id=eoi.operation_id
          WHERE eo.vehicle_id=v.id AND eo.expense_type='truck'),0) AS truck_expenses,
        CASE WHEN EXISTS(SELECT 1 FROM vehicle_closures vc
          WHERE vc.vehicle_id=v.id AND vc.status='closed') THEN 'مقفلة' ELSE 'مفتوحة' END AS closure_status
      FROM vehicles v JOIN suppliers s ON s.id=v.supplier_id
      WHERE substr(v.date,1,10)>=? AND substr(v.date,1,10)<=?
        AND (? IS NULL OR v.id=?)
      ORDER BY v.code DESC
    ''', [_date(from), _date(to), vehicleId, vehicleId]);
  }

  Future<List<Map<String, Object?>>> incomeCenter({
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await _database.database;
    return db.rawQuery('''
      SELECT 'إيراد' AS kind, a.name AS account_name,
        COALESCE(SUM(CASE WHEN ji.side='credit' THEN ji.amount ELSE -ji.amount END),0) AS amount
      FROM revenues a LEFT JOIN journal_entry_items ji
        ON ji.account_type='revenues' AND ji.account_id=a.id
      LEFT JOIN journal_entries j ON j.id=ji.journal_entry_id
      WHERE j.id IS NULL OR (substr(j.date,1,10)>=? AND substr(j.date,1,10)<=?)
      GROUP BY a.id, a.name
      HAVING ABS(amount)>0.0000001
      UNION ALL
      SELECT 'مصروف عام' AS kind, e.name AS account_name,
        COALESCE(SUM(eoi.amount),0) AS amount
      FROM expenses e JOIN expense_operation_items eoi ON eoi.expense_id=e.id
      JOIN expense_operations eo ON eo.id=eoi.operation_id
      WHERE eo.expense_type='general' AND substr(eo.date,1,10)>=? AND substr(eo.date,1,10)<=?
      GROUP BY e.id,e.name
      UNION ALL
      SELECT 'قيد على المصروف' AS kind, e.name AS account_name,
        COALESCE(SUM(CASE WHEN ji.side='debit' THEN ji.amount ELSE -ji.amount END),0) AS amount
      FROM expenses e JOIN journal_entry_items ji ON ji.account_type='expenses' AND ji.account_id=e.id
      JOIN journal_entries j ON j.id=ji.journal_entry_id
      WHERE substr(j.date,1,10)>=? AND substr(j.date,1,10)<=?
      GROUP BY e.id,e.name
      ORDER BY kind, account_name
    ''', [_date(from), _date(to), _date(from), _date(to), _date(from), _date(to)]);
  }

  Map<String, Object?> _balanceDisplay(Map<String, Object?> row) {
    final signed = (row['signed_balance'] as num?)?.toDouble() ?? 0;
    final period = (row['period_balance'] as num?)?.toDouble() ?? 0;
    return {
      'code': row['code'],
      'group_name': row['group_name'],
      'account_name': row['name'],
      'opening_debit': (row['opening_balance'] as num) > 0 ? row['opening_balance'] : 0,
      'opening_credit': (row['opening_balance'] as num) < 0 ? -(row['opening_balance'] as num) : 0,
      'period_debit': period > 0 ? period : 0,
      'period_credit': period < 0 ? -period : 0,
      'closing_debit': signed > 0 ? signed : 0,
      'closing_credit': signed < 0 ? -signed : 0,
    };
  }

  String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
