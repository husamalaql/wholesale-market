import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// يدير قاعدة SQLite المحلية وجداول المؤسسة والمستخدمين والعمليات.
class AuthDatabase {
  AuthDatabase._();

  static final AuthDatabase instance = AuthDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final databasePath = path.join(await getDatabasesPath(), 'wholesale_market.db');
    _database = await openDatabase(
      databasePath,
      version: 19,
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
        await _createVehicleReturnTables(db);
        await _createVehicleReturnDraftTables(db);
        await _createSalesReturnTables(db);
        await _createSalesReturnDraftTables(db);
        await _createVehicleClosureTables(db);
        await _createExpenseOperationTables(db);
        await _createExpenseDraftTables(db);
        await _createVoucherTables(db);
        await _createOpeningBalanceTables(db);
        await _createInstitutionCurrencyLockTrigger(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createSettingsTable(db);
        if (oldVersion < 3) await _createAccountsTables(db);
        if (oldVersion < 4) await _createVehicleTables(db);
        if (oldVersion < 5) await _createVehicleDraftTables(db);
        if (oldVersion < 6) await _createSalesTables(db);
        if (oldVersion < 7) await _createOpeningBalanceTables(db);
        if (oldVersion < 8) {
          if (oldVersion >= 6) {
            await db.execute("ALTER TABLE sales ADD COLUMN created_at TEXT NOT NULL DEFAULT ''");
            await db.execute("UPDATE sales SET created_at = date WHERE created_at = ''");
          }
          await _createSalesDraftTables(db);
        }
        if (oldVersion < 9) {
          await _ensureLegacyWarehouseTable(db);
          await _migrateToSingleInstitutionCurrency(db);
        }
        if (oldVersion < 10) await _migrateToSeparateTimeAndRemoveRecordFields(db);
        if (oldVersion < 11) await _migrateItemsCommissionFields(db);
        if (oldVersion < 12) {
          await _createInstitutionCurrencyLockTrigger(db);
        }
        if (oldVersion < 13) {
          // يزيل جدول المخازن القديم من قواعد البيانات التي لم تمر بترحيل الحذف.
          await db.execute('DROP TABLE IF EXISTS warehouses');
          await _migrateCustomerCreditLimit(db);
        }
        if (oldVersion < 14) {
          await _createVehicleReturnTables(db);
          await _createVehicleReturnDraftTables(db);
        }
        if (oldVersion < 15) {
          await _createSalesReturnTables(db);
          await _createSalesReturnDraftTables(db);
        }
        if (oldVersion < 16) {
          await _createVehicleClosureTables(db);
          await _createExpenseOperationTables(db);
          await _createExpenseDraftTables(db);
        }
        if (oldVersion < 17) await _migrateExpenseItemDescriptions(db);
        if (oldVersion < 18) {
          await _createVoucherTables(db);
          await _createInstitutionCurrencyLockTrigger(db);
        }
        if (oldVersion < 19) await _migrateAgencyCommissionFields(db);
      },
    );
    return _database!;
  }

  /// ينشئ جدول المخازن مؤقتاً فقط عند ترقية قواعد قديمة تحتاجه في ترحيل العملة.
  Future<void> _ensureLegacyWarehouseTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS warehouses (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        name TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active'
          CHECK (status IN ('active', 'inactive'))
      )
    ''');
  }

  /// يمنع تغيير عملة المؤسسة ورمزها بعد وجود أي عملية أو رصيد افتتاحي.
  Future<void> _createInstitutionCurrencyLockTrigger(DatabaseExecutor db) async {
    await db.execute('DROP TRIGGER IF EXISTS prevent_institution_currency_change_after_operations');
    await db.execute('''
      CREATE TRIGGER prevent_institution_currency_change_after_operations
      BEFORE UPDATE OF currency_name, currency_symbol ON institutions
      WHEN (
        NEW.currency_name IS NOT OLD.currency_name OR
        NEW.currency_symbol IS NOT OLD.currency_symbol
      ) AND (
        EXISTS (SELECT 1 FROM vehicles LIMIT 1) OR
        EXISTS (SELECT 1 FROM vehicle_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM sales LIMIT 1) OR
        EXISTS (SELECT 1 FROM sales_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM vehicle_closures LIMIT 1) OR
        EXISTS (SELECT 1 FROM expense_operations LIMIT 1) OR
        EXISTS (SELECT 1 FROM expense_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM receipts LIMIT 1) OR
        EXISTS (SELECT 1 FROM receipt_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM journal_entries LIMIT 1) OR
        EXISTS (SELECT 1 FROM journal_entry_drafts LIMIT 1) OR
        EXISTS (SELECT 1 FROM customer_opening_balances LIMIT 1) OR
        EXISTS (SELECT 1 FROM cash_box_opening_balances LIMIT 1)
      )
      BEGIN
        SELECT RAISE(ABORT, 'لا يمكن تغيير العملة أو رمزها بعد تسجيل العمليات');
      END
    ''');
  }

  /// ينشئ بيانات المؤسسة ويخزن عملتها الوحيدة ضمن سجل المؤسسة نفسه.
  Future<void> _createCoreTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE institutions (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        latin_name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        owner TEXT,
        logo_webp BLOB,
        currency_name TEXT NOT NULL,
        currency_symbol TEXT NOT NULL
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
    await db.execute('CREATE INDEX idx_devices_user_id ON devices(user_id)');
  }

  /// ينشئ تفضيلات التطبيق المحلية.
  Future<void> _createSettingsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');
  }

  /// ينشئ جداول الحسابات الأساسية دون جدول عملات مستقل.
  Future<void> _createAccountsTables(DatabaseExecutor db) async {
    final definitions = <String, String>{
      'customers': 'name TEXT NOT NULL, phone TEXT, address TEXT, credit_limit REAL CHECK (credit_limit IS NULL OR credit_limit >= 0)',
      'suppliers': 'name TEXT NOT NULL, phone TEXT, address TEXT',
      'cash_boxes': 'name TEXT NOT NULL, reference TEXT',
      'employees': 'name TEXT NOT NULL, phone TEXT, address TEXT',
      'revenues': 'name TEXT NOT NULL',
      'expenses': "name TEXT NOT NULL, expense_type TEXT NOT NULL CHECK (expense_type IN ('truck', 'general'))",
      'items': "name TEXT NOT NULL, unit TEXT NOT NULL, commission_value REAL NOT NULL DEFAULT 0, commission_percentage REAL NOT NULL DEFAULT 0, applied_commission TEXT NOT NULL DEFAULT 'value' CHECK (applied_commission IN ('value', 'percentage')), agency_commission_value REAL NOT NULL DEFAULT 0, agency_commission_percentage REAL NOT NULL DEFAULT 0, agency_applied_commission TEXT NOT NULL DEFAULT 'value' CHECK (agency_applied_commission IN ('value', 'percentage'))",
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

  /// يضيف حد المديونية إلى قواعد العملاء السابقة مع الحفاظ على السجلات الحالية.
  Future<void> _migrateCustomerCreditLimit(DatabaseExecutor db) async {
    final columns = await db.rawQuery("PRAGMA table_info('customers')");
    if (!columns.any((column) => column['name'] == 'credit_limit')) {
      await db.execute(
        'ALTER TABLE customers ADD COLUMN credit_limit REAL '
        'CHECK (credit_limit IS NULL OR credit_limit >= 0)',
      );
    }
  }

  /// ينشئ تسجيلات المركبات مع فصل وقت التسجيل عن التاريخ.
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
        time TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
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

  /// ينشئ مسودات المركبات مع حفظ وقت إنشائها.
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
        time TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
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

  /// ينشئ المبيعات مع فصل وقت التسجيل عن التاريخ.
  Future<void> _createSalesTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        employee_id TEXT NOT NULL,
        vehicle_id TEXT NOT NULL,
        sale_type TEXT NOT NULL CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT,
        account_name TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        total_quantity REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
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

  /// ينشئ مسودات المبيعات مع حفظ وقت إنشائها.
  Future<void> _createSalesDraftTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        employee_id TEXT,
        vehicle_id TEXT,
        sale_type TEXT NOT NULL DEFAULT 'deferred'
          CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT,
        account_name TEXT NOT NULL DEFAULT '',
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL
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

  /// ينشئ مردودات المركبات ويربط تفاصيل كل مردود بالصنف الأصلي.
  Future<void> _createVehicleReturnTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_returns (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        vehicle_id TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_return_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        return_id TEXT NOT NULL,
        vehicle_item_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        FOREIGN KEY (return_id) REFERENCES vehicle_returns(id) ON DELETE CASCADE,
        FOREIGN KEY (vehicle_item_id) REFERENCES vehicle_items(id) ON DELETE RESTRICT,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_returns_vehicle ON vehicle_returns(vehicle_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_returns_date ON vehicle_returns(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_return_items_source ON vehicle_return_items(vehicle_item_id)');
  }

  /// ينشئ مسودات مردود المركبات وتفاصيلها.
  Future<void> _createVehicleReturnDraftTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_return_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        vehicle_id TEXT,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_return_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        vehicle_item_id TEXT,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        FOREIGN KEY (draft_id) REFERENCES vehicle_return_drafts(id) ON DELETE CASCADE,
        FOREIGN KEY (vehicle_item_id) REFERENCES vehicle_items(id) ON DELETE RESTRICT,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_return_drafts_date ON vehicle_return_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_return_draft_items_draft ON vehicle_return_draft_items(draft_id)');
  }

  /// ينشئ مرتجعات المبيعات ويربط كل كمية بسطر الفاتورة الأصلي.
  Future<void> _createSalesReturnTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_returns (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        sales_id TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        total_quantity REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (sales_id) REFERENCES sales(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_return_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        return_id TEXT NOT NULL,
        sales_item_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        selling_price REAL NOT NULL CHECK (selling_price >= 0),
        amount REAL NOT NULL CHECK (amount >= 0),
        FOREIGN KEY (return_id) REFERENCES sales_returns(id) ON DELETE CASCADE,
        FOREIGN KEY (sales_item_id) REFERENCES sales_items(id) ON DELETE RESTRICT,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_returns_invoice ON sales_returns(sales_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_returns_date ON sales_returns(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_return_items_source ON sales_return_items(sales_item_id)');
  }

  /// ينشئ مسودات مرتجعات المبيعات وتفاصيلها.
  Future<void> _createSalesReturnDraftTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_return_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        sales_id TEXT,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        FOREIGN KEY (sales_id) REFERENCES sales(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_return_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        sales_item_id TEXT,
        item_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity > 0),
        selling_price REAL NOT NULL DEFAULT 0 CHECK (selling_price >= 0),
        FOREIGN KEY (draft_id) REFERENCES sales_return_drafts(id) ON DELETE CASCADE,
        FOREIGN KEY (sales_item_id) REFERENCES sales_items(id) ON DELETE RESTRICT,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_return_drafts_date ON sales_return_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_return_draft_items_draft ON sales_return_draft_items(draft_id)');
  }

  /// ينشئ سجلات إقفال المركبات مع الاحتفاظ بتاريخ الإقفالات الملغاة.
  Future<void> _createVehicleClosureTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicle_closures (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        vehicle_id TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'closed'
          CHECK (status IN ('closed', 'cancelled')),
        cancelled_at TEXT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_vehicle_closures_active_vehicle
      ON vehicle_closures(vehicle_id) WHERE status = 'closed'
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_closures_date ON vehicle_closures(date)');
  }

  /// ينشئ عمليات المصروفات وتفاصيلها مع فصل مصروف المركبة عن المصروف العام.
  Future<void> _createExpenseOperationTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_operations (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        expense_type TEXT NOT NULL CHECK (expense_type IN ('truck', 'general')),
        employee_id TEXT,
        vehicle_id TEXT,
        cash_box_id TEXT,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        total_amount REAL NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
        CHECK (
          (expense_type = 'truck' AND vehicle_id IS NOT NULL AND cash_box_id IS NULL) OR
          (expense_type = 'general' AND vehicle_id IS NULL AND employee_id IS NULL AND cash_box_id IS NOT NULL)
        ),
        FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT,
        FOREIGN KEY (cash_box_id) REFERENCES cash_boxes(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_operation_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        operation_id TEXT NOT NULL,
        expense_id TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount > 0),
        statement TEXT,
        reference TEXT,
        FOREIGN KEY (operation_id) REFERENCES expense_operations(id) ON DELETE CASCADE,
        FOREIGN KEY (expense_id) REFERENCES expenses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expense_operations_type_date ON expense_operations(expense_type, date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expense_operations_vehicle ON expense_operations(vehicle_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expense_operations_cash_box ON expense_operations(cash_box_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expense_operation_items_operation ON expense_operation_items(operation_id)');
  }

  /// ينشئ مسودات المصروفات وتفاصيلها دون التأثير على أرصدة الصناديق أو الموردين.
  Future<void> _createExpenseDraftTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        expense_type TEXT NOT NULL CHECK (expense_type IN ('truck', 'general')),
        employee_id TEXT,
        vehicle_id TEXT,
        cash_box_id TEXT,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        expense_id TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount > 0),
        statement TEXT,
        reference TEXT,
        FOREIGN KEY (draft_id) REFERENCES expense_drafts(id) ON DELETE CASCADE,
        FOREIGN KEY (expense_id) REFERENCES expenses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expense_drafts_type_date ON expense_drafts(expense_type, date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expense_draft_items_draft ON expense_draft_items(draft_id)');
  }

  /// يضيف حقول البيان والمرجع لكل بند مع نقل بيانات السجلات القديمة دون فقدها.
  Future<void> _migrateExpenseItemDescriptions(DatabaseExecutor db) async {
    for (final table in ['expense_operation_items', 'expense_draft_items']) {
      final columns = await db.rawQuery("PRAGMA table_info('$table')");
      if (!columns.any((column) => column['name'] == 'reference')) {
        await db.execute('ALTER TABLE $table ADD COLUMN reference TEXT');
      }
    }
    await db.execute('''
      UPDATE expense_operation_items
      SET statement = CASE
        WHEN COALESCE(statement, '') = '' THEN (
          SELECT statement FROM expense_operations
          WHERE expense_operations.id = expense_operation_items.operation_id
        )
        WHEN COALESCE((
          SELECT statement FROM expense_operations
          WHERE expense_operations.id = expense_operation_items.operation_id
        ), '') = '' THEN statement
        ELSE statement || ' - ' || (
          SELECT statement FROM expense_operations
          WHERE expense_operations.id = expense_operation_items.operation_id
        )
      END,
      reference = COALESCE(reference, (
        SELECT reference FROM expense_operations
        WHERE expense_operations.id = expense_operation_items.operation_id
      ))
    ''');
    await db.execute('''
      UPDATE expense_draft_items
      SET statement = CASE
        WHEN COALESCE(statement, '') = '' THEN (
          SELECT statement FROM expense_drafts
          WHERE expense_drafts.id = expense_draft_items.draft_id
        )
        WHEN COALESCE((
          SELECT statement FROM expense_drafts
          WHERE expense_drafts.id = expense_draft_items.draft_id
        ), '') = '' THEN statement
        ELSE statement || ' - ' || (
          SELECT statement FROM expense_drafts
          WHERE expense_drafts.id = expense_draft_items.draft_id
        )
      END,
      reference = COALESCE(reference, (
        SELECT reference FROM expense_drafts
        WHERE expense_drafts.id = expense_draft_items.draft_id
      ))
    ''');
  }

  /// ينشئ سندات القبض والقيود المحاسبية ومسوداتها مع تفاصيل كل عملية.
  Future<void> _createVoucherTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        cash_box_id TEXT NOT NULL,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        total_amount REAL NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
        FOREIGN KEY (cash_box_id) REFERENCES cash_boxes(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipt_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        receipt_id TEXT NOT NULL,
        account_type TEXT NOT NULL CHECK (account_type IN ('customers', 'employees')),
        account_id TEXT NOT NULL,
        account_name TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount > 0),
        statement TEXT,
        reference TEXT,
        FOREIGN KEY (receipt_id) REFERENCES receipts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipt_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        cash_box_id TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS receipt_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        account_type TEXT NOT NULL,
        account_id TEXT NOT NULL,
        account_name TEXT NOT NULL DEFAULT '',
        amount REAL NOT NULL DEFAULT 0,
        statement TEXT,
        reference TEXT,
        FOREIGN KEY (draft_id) REFERENCES receipt_drafts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_entries (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        total_debit REAL NOT NULL DEFAULT 0 CHECK (total_debit >= 0),
        total_credit REAL NOT NULL DEFAULT 0 CHECK (total_credit >= 0),
        CHECK (ABS(total_debit - total_credit) < 0.000001)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_entry_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        journal_entry_id TEXT NOT NULL,
        account_type TEXT NOT NULL CHECK (account_type IN
          ('customers', 'suppliers', 'cash_boxes', 'employees', 'revenues', 'expenses')),
        account_id TEXT NOT NULL,
        account_name TEXT NOT NULL,
        side TEXT NOT NULL CHECK (side IN ('debit', 'credit')),
        amount REAL NOT NULL CHECK (amount > 0),
        statement TEXT,
        reference TEXT,
        FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_entry_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        date TEXT NOT NULL,
        time TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_entry_draft_items (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        draft_id TEXT NOT NULL,
        account_type TEXT NOT NULL,
        account_id TEXT NOT NULL,
        account_name TEXT NOT NULL DEFAULT '',
        side TEXT NOT NULL DEFAULT 'debit',
        amount REAL NOT NULL DEFAULT 0,
        statement TEXT,
        reference TEXT,
        FOREIGN KEY (draft_id) REFERENCES journal_entry_drafts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_receipts_cash_box_date ON receipts(cash_box_id, date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_receipt_items_account ON receipt_items(account_type, account_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_receipt_items_receipt ON receipt_items(receipt_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_entries_date ON journal_entries(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_items_account ON journal_entry_items(account_type, account_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_items_entry ON journal_entry_items(journal_entry_id)');
  }

  /// ينشئ الأرصدة الافتتاحية مع لقطة نصية للعملة دون مفاتيح عملات خارجية.
  Future<void> _createOpeningBalanceTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS customer_opening_balances (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        currency_name TEXT NOT NULL,
        currency_symbol TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount >= 0),
        balance_side TEXT NOT NULL CHECK (balance_side IN ('debit', 'credit')),
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_box_opening_balances (
        id TEXT PRIMARY KEY,
        cash_box_id TEXT NOT NULL,
        currency_name TEXT NOT NULL,
        currency_symbol TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount >= 0),
        balance_side TEXT NOT NULL CHECK (balance_side IN ('debit', 'credit')),
        FOREIGN KEY (cash_box_id) REFERENCES cash_boxes(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_customer_opening_currency ON customer_opening_balances(currency_name, currency_symbol)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cash_box_opening_currency ON cash_box_opening_balances(currency_name, currency_symbol)');
    await db.execute('PRAGMA defer_foreign_keys = OFF');
  }

  /// يرحّل مراجع العملات القديمة إلى لقطات نصية ثم يعيد بناء الجداول التابعة.
  Future<void> _migrateToSingleInstitutionCurrency(DatabaseExecutor db) async {
    await db.execute('PRAGMA defer_foreign_keys = ON');
    final firstCurrency = await db.rawQuery(
      "SELECT name, symbol FROM currencies ORDER BY code ASC LIMIT 1",
    );
    final defaultName = firstCurrency.isEmpty ? '' : (firstCurrency.first['name'] ?? '').toString();
    final defaultSymbol = firstCurrency.isEmpty ? '' : (firstCurrency.first['symbol'] ?? '').toString();
    await db.execute(
      "ALTER TABLE institutions ADD COLUMN currency_name TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE institutions ADD COLUMN currency_symbol TEXT NOT NULL DEFAULT ''",
    );
    await db.rawUpdate(
      'UPDATE institutions SET currency_name = ?, currency_symbol = ?',
      [defaultName, defaultSymbol],
    );

    await db.execute('''
      CREATE TABLE vehicles_new (
        id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, supplier_id TEXT NOT NULL,
        vehicle_number TEXT NOT NULL, driver_name TEXT NOT NULL, reference TEXT,
        statement TEXT, date TEXT NOT NULL, currency_name TEXT NOT NULL,
        currency_symbol TEXT NOT NULL, warehouse_id TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT,
        FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      INSERT INTO vehicles_new
      SELECT v.id, v.code, v.supplier_id, v.vehicle_number, v.driver_name,
             v.reference, v.statement, v.date, COALESCE(c.name, ''),
             COALESCE(c.symbol, ''), v.warehouse_id
      FROM vehicles v LEFT JOIN currencies c ON c.id = v.currency_id
    ''');

    await db.execute('''
      CREATE TABLE vehicle_drafts_new (
        id TEXT PRIMARY KEY, code INTEGER NOT NULL, supplier_id TEXT,
        vehicle_number TEXT NOT NULL DEFAULT '', driver_name TEXT NOT NULL DEFAULT '',
        reference TEXT, statement TEXT, date TEXT NOT NULL, currency_name TEXT,
        currency_symbol TEXT, warehouse_id TEXT,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT,
        FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      INSERT INTO vehicle_drafts_new
      SELECT d.id, d.code, d.supplier_id, d.vehicle_number, d.driver_name,
             d.reference, d.statement, d.date, c.name, c.symbol, d.warehouse_id
      FROM vehicle_drafts d LEFT JOIN currencies c ON c.id = d.currency_id
    ''');

    await db.execute('''
      CREATE TABLE sales_new (
        id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, employee_id TEXT NOT NULL,
        vehicle_id TEXT NOT NULL, currency_name TEXT NOT NULL, currency_symbol TEXT NOT NULL,
        sale_type TEXT NOT NULL CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT, account_name TEXT NOT NULL, reference TEXT, statement TEXT,
        date TEXT NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        total_quantity REAL NOT NULL DEFAULT 0, total_amount REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      INSERT INTO sales_new
      SELECT s.id, s.code, s.employee_id, s.vehicle_id, COALESCE(c.name, ''),
             COALESCE(c.symbol, ''), s.sale_type, s.account_id, s.account_name,
             s.reference, s.statement, s.date, s.created_at, s.total_quantity,
             s.total_amount
      FROM sales s LEFT JOIN currencies c ON c.id = s.currency_id
    ''');

    await db.execute('''
      CREATE TABLE sales_drafts_new (
        id TEXT PRIMARY KEY, code INTEGER NOT NULL, employee_id TEXT, vehicle_id TEXT,
        currency_name TEXT, currency_symbol TEXT,
        sale_type TEXT NOT NULL DEFAULT 'deferred'
          CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT, account_name TEXT NOT NULL DEFAULT '', reference TEXT,
        statement TEXT, date TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');
    await db.execute('''
      INSERT INTO sales_drafts_new
      SELECT d.id, d.code, d.employee_id, d.vehicle_id, c.name, c.symbol,
             d.sale_type, d.account_id, d.account_name, d.reference, d.statement,
             d.date, d.created_at
      FROM sales_drafts d LEFT JOIN currencies c ON c.id = d.currency_id
    ''');

    await db.execute('''
      CREATE TABLE customer_opening_balances_new (
        id TEXT PRIMARY KEY, customer_id TEXT NOT NULL, currency_name TEXT NOT NULL,
        currency_symbol TEXT NOT NULL, amount REAL NOT NULL CHECK (amount >= 0),
        balance_side TEXT NOT NULL CHECK (balance_side IN ('debit', 'credit')),
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO customer_opening_balances_new
      SELECT ob.id, ob.customer_id, COALESCE(c.name, ''), COALESCE(c.symbol, ''),
             ob.amount, ob.balance_side
      FROM customer_opening_balances ob LEFT JOIN currencies c ON c.id = ob.currency_id
    ''');
    await db.execute('''
      CREATE TABLE cash_box_opening_balances_new (
        id TEXT PRIMARY KEY, cash_box_id TEXT NOT NULL, currency_name TEXT NOT NULL,
        currency_symbol TEXT NOT NULL, amount REAL NOT NULL CHECK (amount >= 0),
        balance_side TEXT NOT NULL CHECK (balance_side IN ('debit', 'credit')),
        FOREIGN KEY (cash_box_id) REFERENCES cash_boxes(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO cash_box_opening_balances_new
      SELECT ob.id, ob.cash_box_id, COALESCE(c.name, ''), COALESCE(c.symbol, ''),
             ob.amount, ob.balance_side
      FROM cash_box_opening_balances ob LEFT JOIN currencies c ON c.id = ob.currency_id
    ''');

    // تحفظ تفاصيل السجلات التابعة قبل إعادة بناء الجداول الأب حتى لا تحذفها علاقات CASCADE.
    await db.execute('CREATE TABLE sales_items_backup AS SELECT * FROM sales_items');
    await db.execute('CREATE TABLE vehicle_items_backup AS SELECT * FROM vehicle_items');
    await db.execute('CREATE TABLE vehicle_draft_items_backup AS SELECT * FROM vehicle_draft_items');
    await db.execute('CREATE TABLE sales_draft_items_backup AS SELECT * FROM sales_draft_items');

    await db.execute('DROP TABLE sales');
    await db.execute('DROP TABLE sales_drafts');
    await db.execute('DROP TABLE customer_opening_balances');
    await db.execute('DROP TABLE cash_box_opening_balances');
    await db.execute('DROP TABLE vehicles');
    await db.execute('DROP TABLE vehicle_drafts');
    await db.execute('ALTER TABLE vehicles_new RENAME TO vehicles');
    await db.execute('ALTER TABLE vehicle_drafts_new RENAME TO vehicle_drafts');
    await db.execute('ALTER TABLE sales_new RENAME TO sales');
    await db.execute('ALTER TABLE sales_drafts_new RENAME TO sales_drafts');
    await db.execute('ALTER TABLE customer_opening_balances_new RENAME TO customer_opening_balances');
    await db.execute('ALTER TABLE cash_box_opening_balances_new RENAME TO cash_box_opening_balances');
    await db.execute('DROP TABLE currencies');

    // تعيد تفاصيل المركبات والمبيعات والمسودات إلى الجداول ذات العلاقات الجديدة.
    await db.execute('INSERT INTO vehicle_items SELECT * FROM vehicle_items_backup');
    await db.execute('INSERT INTO sales_items SELECT * FROM sales_items_backup');
    await db.execute('INSERT INTO vehicle_draft_items SELECT * FROM vehicle_draft_items_backup');
    await db.execute('INSERT INTO sales_draft_items SELECT * FROM sales_draft_items_backup');
    await db.execute('DROP TABLE sales_items_backup');
    await db.execute('DROP TABLE vehicle_items_backup');
    await db.execute('DROP TABLE vehicle_draft_items_backup');
    await db.execute('DROP TABLE sales_draft_items_backup');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicles_supplier ON vehicles(supplier_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicles_date ON vehicles(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_drafts_date ON vehicle_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_vehicle ON sales(vehicle_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_customer_opening_currency ON customer_opening_balances(currency_name, currency_symbol)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cash_box_opening_currency ON cash_box_opening_balances(currency_name, currency_symbol)');
  }

  /// يضيف إعدادات العمولة إلى الأصناف الموجودة دون المساس ببياناتها.
  Future<void> _migrateItemsCommissionFields(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE items ADD COLUMN commission_value REAL NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE items ADD COLUMN commission_percentage REAL NOT NULL DEFAULT 0');
    await db.execute("ALTER TABLE items ADD COLUMN applied_commission TEXT NOT NULL DEFAULT 'value' CHECK (applied_commission IN ('value', 'percentage'))");
  }

  /// يضيف حقول عمولة الوكالة إلى الأصناف القديمة دون المساس ببيانات عمولة البائع.
  Future<void> _migrateAgencyCommissionFields(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE items ADD COLUMN agency_commission_value REAL NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE items ADD COLUMN agency_commission_percentage REAL NOT NULL DEFAULT 0');
    await db.execute("ALTER TABLE items ADD COLUMN agency_applied_commission TEXT NOT NULL DEFAULT 'value' CHECK (agency_applied_commission IN ('value', 'percentage'))");
  }

  /// يعيد بناء جداول العمليات لإزالة الحقول غير المستخدمة وإضافة وقت مستقل.
  Future<void> _migrateToSeparateTimeAndRemoveRecordFields(DatabaseExecutor db) async {
    await db.execute('PRAGMA defer_foreign_keys = ON');
    await db.delete('app_settings', where: 'setting_key = ?', whereArgs: ['vehicle_last_warehouse_id']);

    // تحفظ رؤوس العمليات وتفاصيلها مؤقتاً قبل حذف الجداول القديمة ذات العلاقات المتتابعة.
    await db.execute('CREATE TABLE vehicles_v10_backup AS SELECT * FROM vehicles');
    await db.execute('CREATE TABLE vehicle_drafts_v10_backup AS SELECT * FROM vehicle_drafts');
    await db.execute('CREATE TABLE sales_v10_backup AS SELECT * FROM sales');
    await db.execute('CREATE TABLE sales_drafts_v10_backup AS SELECT * FROM sales_drafts');
    await db.execute('CREATE TABLE vehicle_items_v10_backup AS SELECT * FROM vehicle_items');
    await db.execute('CREATE TABLE vehicle_draft_items_v10_backup AS SELECT * FROM vehicle_draft_items');
    await db.execute('CREATE TABLE sales_items_v10_backup AS SELECT * FROM sales_items');
    await db.execute('CREATE TABLE sales_draft_items_v10_backup AS SELECT * FROM sales_draft_items');

    // تحذف الجداول القديمة بالترتيب الذي يحافظ على سلامة المفاتيح الخارجية.
    await db.execute('DROP TABLE sales');
    await db.execute('DROP TABLE sales_drafts');
    await db.execute('DROP TABLE vehicles');
    await db.execute('DROP TABLE vehicle_drafts');

    await db.execute('''
      CREATE TABLE vehicles (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        supplier_id TEXT NOT NULL,
        vehicle_number TEXT NOT NULL,
        driver_name TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE vehicle_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        supplier_id TEXT,
        vehicle_number TEXT NOT NULL DEFAULT '',
        driver_name TEXT NOT NULL DEFAULT '',
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE sales (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL UNIQUE,
        employee_id TEXT NOT NULL,
        vehicle_id TEXT NOT NULL,
        sale_type TEXT NOT NULL CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT,
        account_name TEXT NOT NULL,
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        total_quantity REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE sales_drafts (
        id TEXT PRIMARY KEY,
        code INTEGER NOT NULL,
        employee_id TEXT,
        vehicle_id TEXT,
        sale_type TEXT NOT NULL DEFAULT 'deferred'
          CHECK (sale_type IN ('deferred', 'cash')),
        account_id TEXT,
        account_name TEXT NOT NULL DEFAULT '',
        reference TEXT,
        statement TEXT,
        date TEXT NOT NULL,
        time TEXT NOT NULL
      )
    ''');

    // تعيد الرؤوس مع فصل التاريخ عن الوقت وإسقاط حقول العملة والمستودع القديمة.
    await db.execute('''
      INSERT INTO vehicles
      SELECT id, code, supplier_id, vehicle_number, driver_name, reference,
             statement, date,
             COALESCE(NULLIF(strftime('%H:%M:%S', date), ''), '00:00:00')
      FROM vehicles_v10_backup
    ''');
    await db.execute('''
      INSERT INTO vehicle_drafts
      SELECT id, code, supplier_id, vehicle_number, driver_name, reference,
             statement, date,
             COALESCE(NULLIF(strftime('%H:%M:%S', date), ''), '00:00:00')
      FROM vehicle_drafts_v10_backup
    ''');
    await db.execute('''
      INSERT INTO sales
      SELECT id, code, employee_id, vehicle_id, sale_type, account_id,
             account_name, reference, statement, date,
             COALESCE(NULLIF(strftime('%H:%M:%S', created_at), ''),
                      NULLIF(strftime('%H:%M:%S', date), ''), '00:00:00'),
             total_quantity, total_amount
      FROM sales_v10_backup
    ''');
    await db.execute('''
      INSERT INTO sales_drafts
      SELECT id, code, employee_id, vehicle_id, sale_type, account_id,
             account_name, reference, statement, date,
             COALESCE(NULLIF(strftime('%H:%M:%S', created_at), ''),
                      NULLIF(strftime('%H:%M:%S', date), ''), '00:00:00')
      FROM sales_drafts_v10_backup
    ''');

    // تستعاد تفاصيل الأصناف بعد استعادة رؤوس المركبات والمبيعات والمسودات.
    await db.execute('INSERT INTO vehicle_items SELECT * FROM vehicle_items_v10_backup');
    await db.execute('INSERT INTO vehicle_draft_items SELECT * FROM vehicle_draft_items_v10_backup');
    await db.execute('INSERT INTO sales_items SELECT * FROM sales_items_v10_backup');
    await db.execute('INSERT INTO sales_draft_items SELECT * FROM sales_draft_items_v10_backup');

    await db.execute('DROP TABLE vehicles_v10_backup');
    await db.execute('DROP TABLE vehicle_drafts_v10_backup');
    await db.execute('DROP TABLE sales_v10_backup');
    await db.execute('DROP TABLE sales_drafts_v10_backup');
    await db.execute('DROP TABLE vehicle_items_v10_backup');
    await db.execute('DROP TABLE vehicle_draft_items_v10_backup');
    await db.execute('DROP TABLE sales_items_v10_backup');
    await db.execute('DROP TABLE sales_draft_items_v10_backup');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicles_supplier ON vehicles(supplier_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicles_date ON vehicles(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_items_vehicle ON vehicle_items(vehicle_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_drafts_date ON vehicle_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vehicle_draft_items_draft ON vehicle_draft_items(draft_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_vehicle ON sales(vehicle_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_items_source ON sales_items(vehicle_item_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_drafts_date ON sales_drafts(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_draft_items_draft ON sales_draft_items(draft_id)');
    await db.execute('PRAGMA defer_foreign_keys = OFF');
  }

}
