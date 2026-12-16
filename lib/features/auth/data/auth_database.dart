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
      version: 8,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createCoreTables(db);
        await _createSettingsTable(db);
        await _createAccountsTables(db);
        await _createVehicleTables(db);
        await _createVehicleDraftTables(db);
        await _createSalesTables(db);
        await _createSalesDraftTables(db);
        await _createOpeningBalanceTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createSettingsTable(db);
        }
        if (oldVersion < 3) {
          await _createAccountsTables(db);
        }
        if (oldVersion < 4) {
          await _createVehicleTables(db);
        }
        if (oldVersion < 5) {
          await _createVehicleDraftTables(db);
        }
        if (oldVersion < 6) {
          await _createSalesTables(db);
        }
        if (oldVersion < 7) {
          await _createOpeningBalanceTables(db);
        }
        if (oldVersion < 8) {
          if (oldVersion >= 6) {
            await db.execute("ALTER TABLE sales ADD COLUMN created_at TEXT NOT NULL DEFAULT ''");
            await db.execute("UPDATE sales SET created_at = date WHERE created_at = ''");
          }
          await _createSalesDraftTables(db);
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

  /// ينشئ جداول المركبات وأصنافها مع المفاتيح الخارجية والفهارس.
  Future<void> _createVehicleTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicles (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        supplier_id TEXT NOT NULL,
        vehicle_number TEXT NOT NULL,
        driver_name TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        currency_id TEXT NOT NULL,
        warehouse_id TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT,
        FOREIGN KEY (currency_id) REFERENCES currencies(id) ON DELETE RESTRICT,
        FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        vehicle_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        selling_price REAL NOT NULL CHECK (selling_price >= 0),
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicles_supplier ON vehicles(supplier_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicles_date ON vehicles(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_items_vehicle ON vehicle_items(vehicle_id)');
  }

  /// ينشئ جداول المسودات وأصنافها بعلاقات مستقلة عن الفواتير المحفوظة.
  Future<void> _createVehicleDraftTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        supplier_id TEXT,
        vehicle_number TEXT NOT NULL DEFAULT '',
        driver_name TEXT NOT NULL DEFAULT '',
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        currency_id TEXT,
        warehouse_id TEXT,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT,
        FOREIGN KEY (currency_id) REFERENCES currencies(id) ON DELETE RESTRICT,
        FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        selling_price REAL NOT NULL CHECK (selling_price >= 0),
        FOREIGN KEY (draft_id) REFERENCES vehicle_drafts(id) ON DELETE CASCADE,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_drafts_date ON vehicle_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_draft_items_draft ON vehicle_draft_items(draft_id)');
  }


  /// ينشئ جداول المبيعات وتفاصيلها مع ربط كل كمية مباعة بصنف المركبة الأصلي.
  Future<void> _createSalesTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        employee_id TEXT NOT NULL,
        vehicle_id TEXT NOT NULL,
        currency_id TEXT NOT NULL,
        sale_type TEXT NOT NULL CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT,
        account_name TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        total_quantity REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT,
        FOREIGN KEY (currency_id) REFERENCES currencies(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_items (
        id TEXT PRIMARY KEY,
        sales_id TEXT NOT NULL,
        vehicle_item_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        selling_price REAL NOT NULL CHECK (selling_price >= 0),
        amount REAL NOT NULL CHECK (amount >= 0),
        FOREIGN KEY (sales_id) REFERENCES sales(id) ON DELETE CASCADE,
        FOREIGN KEY (vehicle_item_id) REFERENCES vehicle_items(id) ON DELETE RESTRICT,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_vehicle ON sales(vehicle_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_items_source ON sales_items(vehicle_item_id)');
  }

  /// ينشئ جداول مسودات المبيعات منفصلة عن التسجيلات المعتمدة.
  Future<void> _createSalesDraftTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        employee_id TEXT,
        vehicle_id TEXT,
        currency_id TEXT,
        sale_type TEXT NOT NULL DEFAULT 'deferred'
          CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT,
        account_name TEXT NOT NULL DEFAULT '',
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        vehicle_item_id TEXT,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        selling_price REAL NOT NULL CHECK (selling_price >= 0),
        FOREIGN KEY (draft_id) REFERENCES sales_drafts(id) ON DELETE CASCADE,
        FOREIGN KEY (vehicle_item_id) REFERENCES vehicle_items(id) ON DELETE RESTRICT,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_drafts_date ON sales_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_draft_items_draft ON sales_draft_items(draft_id)');
  }

  /// ينشئ أرصدة افتتاحية مستقلة لكل حساب وعملة مع حماية العلاقات.
  Future<void> _createOpeningBalanceTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS customer_opening_balances (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        currency_id TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount >= 0),
        balance_side TEXT NOT NULL CHECK (balance_side IN ('debit', 'credit')),
        UNIQUE(customer_id, currency_id),
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE,
        FOREIGN KEY (currency_id) REFERENCES currencies(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_box_opening_balances (
        id TEXT PRIMARY KEY,
        cash_box_id TEXT NOT NULL,
        currency_id TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount >= 0),
        balance_side TEXT NOT NULL CHECK (balance_side IN ('debit', 'credit')),
        UNIQUE(cash_box_id, currency_id),
        FOREIGN KEY (cash_box_id) REFERENCES cash_boxes(id) ON DELETE CASCADE,
        FOREIGN KEY (currency_id) REFERENCES currencies(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_customer_opening_currency ON customer_opening_balances(currency_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cash_box_opening_currency ON cash_box_opening_balances(currency_id)',
    );
  }


}
