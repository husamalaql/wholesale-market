import 'package:sqflite/sqflite.dart';

import '../../auth/data/auth_database.dart';
import '../../reports/data/financial_reports_repository.dart';

/// يدير مستلمي الرسائل ويجهز محتواها ويحفظ سجل محاولات الإرسال.
class MessageCenterRepository {
  MessageCenterRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;
  final _reports = FinancialReportsRepository();

  static const groups = <(String, String)>[
    ('customers', 'العملاء'),
    ('suppliers', 'الموردون'),
    ('employees', 'الموظفون'),
  ];

  Future<void> ensureLogsTable() async {
    final db = await _database.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS message_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        channel TEXT NOT NULL,
        account_type TEXT NOT NULL,
        account_id TEXT NOT NULL,
        account_name TEXT NOT NULL,
        phone TEXT NOT NULL,
        message TEXT NOT NULL,
        status TEXT NOT NULL,
        error TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_message_logs_date ON message_logs(created_at)',
    );
  }

  Future<List<Map<String, Object?>>> recipients(String type) async {
    if (!groups.any((group) => group.$1 == type)) {
      throw StateError('مجموعة الحسابات غير مدعومة');
    }
    final db = await _database.database;
    return db.rawQuery('''
      SELECT id, name, phone FROM $type
      WHERE status = 'active' AND phone IS NOT NULL AND TRIM(phone) <> ''
      ORDER BY code
    ''');
  }

  Future<String> compose({
    required String type,
    required Map<String, Object?> recipient,
    required String template,
    String customText = '',
  }) async {
    final name = (recipient['name'] ?? '').toString();
    final phone = (recipient['phone'] ?? '').toString();
    final today = _date(DateTime.now());
    if (template == 'custom') {
      return customText
          .replaceAll('{{name}}', name)
          .replaceAll('{{phone}}', phone)
          .replaceAll('{{date}}', today);
    }
    if (template == 'daily_invoice') {
      final total = await _dailyTotal(type, recipient['id'].toString(), today);
      return 'مرحباً $name، ملخص حركة اليوم $today: إجمالي العمليات ' +
          _money(total) + '.';
    }
    if (template == 'collections') {
      final total = await _collectionsTotal(type, recipient['id'].toString(), today);
      return 'مرحباً $name، إجمالي التحصيلات المسجلة بتاريخ $today هو ' +
          _money(total) + '.';
    }
    if (template == 'final_balance') {
      final rows = await _reports.accountStatement(
        type: type,
        accountId: recipient['id'].toString(),
        from: DateTime(2000),
        to: DateTime.now(),
      );
      final balance = rows.isEmpty ? 0.0 : (rows.last['balance'] as num?)?.toDouble() ?? 0;
      final side = rows.isEmpty ? 'متزن' : (rows.last['balance_side'] ?? 'متزن').toString();
      return 'مرحباً $name، رصيد حسابك النهائي حتى $today: ' +
          _money(balance.abs()) + ' ($side).';
    }
    throw StateError('نوع الرسالة غير مدعوم');
  }

  Future<double> _dailyTotal(String type, String id, String date) async {
    final db = await _database.database;
    String sql;
    switch (type) {
      case 'customers':
        sql = "SELECT COALESCE(SUM(total_amount),0) AS total FROM sales WHERE account_id=? AND sale_type='deferred' AND substr(date,1,10)=?";
        break;
      case 'suppliers':
        sql = 'SELECT COALESCE(SUM(s.total_amount),0) AS total FROM sales s JOIN vehicles v ON v.id=s.vehicle_id WHERE v.supplier_id=? AND substr(s.date,1,10)=?';
        break;
      default:
        sql = 'SELECT COALESCE(SUM(total_amount),0) AS total FROM sales WHERE employee_id=? AND substr(date,1,10)=?';
    }
    final rows = await db.rawQuery(sql, [id, date]);
    return (rows.first['total'] as num?)?.toDouble() ?? 0;
  }

  Future<double> _collectionsTotal(String type, String id, String date) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(ri.amount),0) AS total
      FROM receipt_items ri JOIN receipts r ON r.id=ri.receipt_id
      WHERE ri.account_type=? AND ri.account_id=? AND substr(r.date,1,10)=?
    ''', [type, id, date]);
    return (rows.first['total'] as num?)?.toDouble() ?? 0;
  }

  Future<void> saveLog({
    required String channel,
    required String type,
    required Map<String, Object?> recipient,
    required String message,
    required String status,
    String? error,
  }) async {
    await ensureLogsTable();
    final db = await _database.database;
    await db.insert('message_logs', {
      'channel': channel,
      'account_type': type,
      'account_id': recipient['id'].toString(),
      'account_name': (recipient['name'] ?? '').toString(),
      'phone': (recipient['phone'] ?? '').toString(),
      'message': message,
      'status': status,
      'error': error,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, Object?>>> logs({String? channel}) async {
    await ensureLogsTable();
    final db = await _database.database;
    return db.query(
      'message_logs',
      where: channel == null ? null : 'channel = ?',
      whereArgs: channel == null ? null : [channel],
      orderBy: 'id DESC',
      limit: 300,
    );
  }

  Future<void> saveSetting(String key, String value) async {
    final db = await _database.database;
    await db.insert(
      'app_settings',
      {'setting_key': key, 'setting_value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String> setting(String key) async {
    final db = await _database.database;
    final rows = await db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? '' : (rows.first['setting_value'] ?? '').toString();
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _money(double value) => value.toStringAsFixed(2);
}
