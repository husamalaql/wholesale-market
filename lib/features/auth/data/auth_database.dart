import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// يدير قاعدة بيانات SQLite المحلية وجداول التأسيس والمستخدمين والأجهزة والإعدادات.
class AuthDatabase {
  AuthDatabase._();

  static final AuthDatabase instance = AuthDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final databasePath = path.join(
      await getDatabasesPath(),
      'wholesale_market.db',
    );
    _database = await openDatabase(
      databasePath,
      version: 3,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createCoreTables(db);
        await _createSettingsTable(db);
        await _createAccountsTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createSettingsTable(db);
        }
        if (oldVersion < 3) {
          await _createAccountsTables(db);
        }
      },
    );
    return _database!;
  }

  /// ينشئ الجداول الأساسية عند التثبيت الأول.
  Future<void> _createCoreTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE institutions (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        latin_name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        owner TEXT,
        logo_webp BLOB
      )
    ''');
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL UNIQUE COLLATE NOCASE,
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        password_type TEXT NOT NULL
          CHECK (password_type IN ('text', 'fourDigits', 'sixDigits')),
        job TEXT NOT NULL,
        full_name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        photo BLOB,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE devices (
        id TEXT PRIMARY KEY,
        android_id TEXT NOT NULL UNIQUE,
        user_id TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_devices_user_id ON devices(user_id)',
    );
  }

  /// يحفظ تفضيلات التطبيق محلياً مع ترحيل آمن لقواعد البيانات السابقة.
  Future<void> _createSettingsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');
  }
  /// ينشئ جداول البيانات الأساسية مع أكواد تسلسلية مستقلة لكل نوع.
  Future<void> _createAccountsTables(DatabaseExecutor db) async {
    final definitions = <String, String>{
      'customers': 'name TEXT NOT NULL, phone TEXT, address TEXT',
      'suppliers': 'name TEXT NOT NULL, phone TEXT, address TEXT',
      'cash_boxes': 'name TEXT NOT NULL, reference TEXT',
      'employees': 'name TEXT NOT NULL, phone TEXT, address TEXT',
      'revenues': 'name TEXT NOT NULL',
      'expenses': "name TEXT NOT NULL, expense_type TEXT NOT NULL CHECK (expense_type IN ('truck', 'general'))",
      'items': 'name TEXT NOT NULL, unit TEXT NOT NULL',
      'warehouses': 'name TEXT NOT NULL',
      'currencies': 'name TEXT NOT NULL, symbol TEXT NOT NULL, exchange_rate REAL NOT NULL CHECK (exchange_rate > 0)',
    };
    for (final entry in definitions.entries) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ${entry.key} (
          id TEXT PRIMARY KEY,
          code INTEGER NOT NULL UNIQUE,
          ${entry.value},
          status TEXT NOT NULL DEFAULT 'active'
            CHECK (status IN ('active', 'inactive'))
        )
      ''');
    }
  }

}
