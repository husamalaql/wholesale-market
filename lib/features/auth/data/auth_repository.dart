import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../services/password_hasher.dart';
import 'auth_database.dart';

/// ينفذ عمليات القراءة والحفظ الذرية لبيانات المؤسسة والمستخدم والجهاز والإعدادات.
class AuthRepository {
  AuthRepository({AuthDatabase? database})
      : _database = database ?? AuthDatabase.instance;

  final AuthDatabase _database;

  Future<Map<String, Object?>?> getInstitution() async {
    final db = await _database.database;
    final rows = await db.query('institutions', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// يتحقق من وجود عمليات أو أرصدة تمنع تغيير عملة المؤسسة.
  Future<bool> hasAnyOperations() async {
    final db = await _database.database;
    return _hasAnyOperations(db);
  }

  /// يفحص جداول العمليات والمسودات والأرصدة الافتتاحية داخل منفذ قاعدة البيانات.
  Future<bool> _hasAnyOperations(DatabaseExecutor executor) async {
    final rows = await executor.rawQuery('''
      SELECT
        EXISTS (SELECT 1 FROM vehicles LIMIT 1) OR
        EXISTS (SELECT 1 FROM vehicle_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM sales LIMIT 1) OR
        EXISTS (SELECT 1 FROM sales_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM customer_opening_balances LIMIT 1) OR
        EXISTS (SELECT 1 FROM cash_box_opening_balances LIMIT 1)
        AS has_operations
    ''');
    return (rows.first['has_operations'] as int? ?? 0) == 1;
  }

  Future<bool> hasUsers() async {
    final db = await _database.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM users');
    return (rows.first['total'] as int? ?? 0) > 0;
  }

  Future<Map<String, Object?>?> getUserForDevice(String androidId) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '''
      SELECT users.*
      FROM users
      INNER JOIN devices ON devices.user_id = users.id
      WHERE devices.android_id = ?
      LIMIT 1
      ''',
      [androidId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// يقرأ تفعيل الدخول بالبصمة من إعدادات الجهاز المحلية.
  Future<bool> isBiometricLoginEnabled() async {
    final db = await _database.database;
    final rows = await db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: ['biometric_login_enabled'],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['setting_value'] == '1';
  }

  /// يحفظ حالة الدخول بالبصمة دون تخزين أي بيانات حيوية.
  Future<void> setBiometricLoginEnabled(bool enabled) async {
    final db = await _database.database;
    await db.insert(
      'app_settings',
      {
        'setting_key': 'biometric_login_enabled',
        'setting_value': enabled ? '1' : '0',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> createInstitution({
    required String name,
    required String latinName,
    required String currencyName,
    required String currencySymbol,
    String? phone,
    String? address,
    String? owner,
    List<int>? logoWebp,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final existing = await txn.query('institutions', limit: 1);
      if (existing.isNotEmpty) {
        throw StateError('بيانات المؤسسة مسجلة مسبقاً');
      }
      await txn.insert('institutions', {
        'id': _newUuid(),
        'name': name.trim(),
        'latin_name': latinName.trim(),
        'currency_name': currencyName.trim(),
        'currency_symbol': currencySymbol.trim(),
        'phone': _nullable(phone),
        'address': _nullable(address),
        'owner': _nullable(owner),
        'logo_webp': logoWebp,
      });
    });
  }

  /// يحدث بيانات المؤسسة المسجلة مع الاحتفاظ بمعرف السجل الحالي.
  Future<Map<String, Object?>> updateInstitution({
    required String id,
    required String name,
    required String latinName,
    required String currencyName,
    required String currencySymbol,
    String? phone,
    String? address,
    String? owner,
    List<int>? logoWebp,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final currentRows = await txn.query(
        'institutions',
        columns: ['currency_name', 'currency_symbol'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (currentRows.isEmpty) {
        throw StateError('تعذر العثور على بيانات المؤسسة');
      }
      final current = currentRows.first;
      final currencyChanged =
          current['currency_name'] != currencyName.trim() ||
          current['currency_symbol'] != currencySymbol.trim();
      if (currencyChanged && await _hasAnyOperations(txn)) {
        throw StateError('لا يمكن تغيير العملة أو رمزها بعد تسجيل العمليات');
      }
      await txn.update(
        'institutions',
        {
          'name': name.trim(),
          'latin_name': latinName.trim(),
          'currency_name': currencyName.trim(),
          'currency_symbol': currencySymbol.trim(),
          'phone': _nullable(phone),
          'address': _nullable(address),
          'owner': _nullable(owner),
          'logo_webp': logoWebp,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
    final rows = await db.query(
      'institutions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('تعذر العثور على بيانات المؤسسة بعد الحفظ');
    }
    return rows.first;
  }

  Future<Map<String, Object?>> createFirstUserWithDevice({
    required String username,
    required PasswordDigest password,
    required String passwordType,
    required String job,
    required String fullName,
    required String androidId,
    String? phone,
    String? address,
    List<int>? photo,
  }) async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final institution = await txn.query('institutions', limit: 1);
      if (institution.isEmpty) {
        throw StateError('يجب تسجيل المؤسسة أولاً');
      }
      final existingUsers = await txn.rawQuery(
        'SELECT COUNT(*) AS total FROM users',
      );
      if ((existingUsers.first['total'] as int? ?? 0) > 0) {
        throw StateError('تم تسجيل المستخدم الأول مسبقاً');
      }

      final userId = _newUuid();
      final createdAt = DateTime.now().toUtc().toIso8601String();
      final user = <String, Object?>{
        'id': userId,
        'username': username.trim(),
        'password_hash': password.hash,
        'password_salt': password.salt,
        'password_type': passwordType,
        'job': job.trim(),
        'full_name': fullName.trim(),
        'phone': _nullable(phone),
        'address': _nullable(address),
        'photo': photo,
        'created_at': createdAt,
      };
      await txn.insert('users', user, conflictAlgorithm: ConflictAlgorithm.abort);
      await txn.insert('devices', {
        'id': _newUuid(),
        'android_id': androidId,
        'user_id': userId,
        'created_at': createdAt,
      }, conflictAlgorithm: ConflictAlgorithm.abort);
      return user;
    });
  }


  /// يحفظ بيانات المستخدم القابل تعديلها ويعيد الصف بعد الحفظ.
  Future<Map<String, Object?>> updateUser({
    required String id,
    required String username,
    required String job,
    required String fullName,
    String? phone,
    String? address,
    List<int>? photo,
    PasswordDigest? password,
    String? passwordType,
  }) async {
    final db = await _database.database;
    final values = <String, Object?>{
        'username': username.trim(),
        'job': job.trim(),
        'full_name': fullName.trim(),
        'phone': _nullable(phone),
        'address': _nullable(address),
        'photo': photo,
      };
    if (password != null) {
      values['password_hash'] = password.hash;
      values['password_salt'] = password.salt;
      values['password_type'] = passwordType;
    }
    await db.update(
      'users',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    final rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('تعذر العثور على المستخدم بعد الحفظ');
    }
    return rows.first;
  }

  String? _nullable(String? value) {
    final cleaned = value?.trim();
    return cleaned == null || cleaned.isEmpty ? null : cleaned;
  }

  String _newUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
