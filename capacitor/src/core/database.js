import { Capacitor } from '@capacitor/core';
import { Preferences } from '@capacitor/preferences';
import { CapacitorSQLite, SQLiteConnection } from '@capacitor-community/sqlite';

const DATABASE_NAME = 'wholesale_market';
const DATABASE_VERSION = 11;
const sqlite = new SQLiteConnection(CapacitorSQLite);
let connection;

/** ينشئ اتصال SQLite محلياً ويحافظ على رقم إصدار قاعدة البيانات. */
export async function openDatabase() {
  if (!Capacitor.isNativePlatform()) {
    throw new Error('قاعدة SQLite الأصلية متاحة داخل تطبيق Android فقط.');
  }

  // ينقل ملف sqflite القديم إلى تسمية إضافة SQLite مرة واحدة قبل فتح قاعدة البيانات.
  const migrationFlag = await Preferences.get({ key: 'legacy_sqflite_database_migrated' });
  if (migrationFlag.value !== '1') {
    const legacy = await CapacitorSQLite.getMigratableDbList({ folderPath: 'default', dbNameList: ['wholesale_market.db'] });
    const legacyNames = legacy.values ?? [];
    if (legacyNames.includes('wholesale_market.db')) {
      await CapacitorSQLite.addSQLiteSuffix({ folderPath: 'default', dbNameList: ['wholesale_market.db'] });
    }
  }

  const consistency = await sqlite.checkConnectionsConsistency();
  const connected = await sqlite.isConnection(DATABASE_NAME, false);

  if (consistency.result && connected.result) {
    connection = await sqlite.retrieveConnection(DATABASE_NAME, false);
  } else {
    connection = await sqlite.createConnection(
      DATABASE_NAME, false, 'no-encryption', DATABASE_VERSION, false
    );
  }

  await connection.open();
  await connection.execute('PRAGMA foreign_keys = ON;');
  const existing = await connection.query(\"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'institutions'\");
  if ((existing.values ?? []).length === 0) {
    await createCurrentSchema(connection);
  } else {
    const version = await connection.query('PRAGMA user_version;');
    const schemaVersion = Number(version.values?.[0]?.user_version ?? 0);
    if (schemaVersion < DATABASE_VERSION) {
      throw new Error('قاعدة البيانات الحالية أقدم من الإصدار 11. تم إيقاف التهيئة لحماية البيانات؛ يلزم تنفيذ ترحيل مطابق لإصدارات Flutter السابقة.');
    }
  }

  const integrity = await connection.query('PRAGMA integrity_check;');
  if (integrity.values?.[0]?.integrity_check !== 'ok') {
    throw new Error('فشل فحص سلامة قاعدة البيانات. لم يتم تنفيذ أي حذف للملف القديم.');
  }
  await Preferences.set({ key: 'legacy_sqflite_database_migrated', value: '1' });
  return connection;
}

/** ينشئ بنية قاعدة البيانات الحالية عند التثبيت الجديد دون تغيير قواعد البيانات الموجودة. */
async function createCurrentSchema(db) {
  const statements = [
    `CREATE TABLE IF NOT EXISTS institutions (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, latin_name TEXT NOT NULL,
      phone TEXT, address TEXT, owner TEXT, logo_webp BLOB,
      currency_name TEXT NOT NULL, currency_symbol TEXT NOT NULL
    )`,
    `CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY, username TEXT NOT NULL UNIQUE COLLATE NOCASE,
      password_hash TEXT NOT NULL, password_salt TEXT NOT NULL,
      password_type TEXT NOT NULL CHECK(password_type IN ('text','fourDigits','sixDigits')),
      job TEXT NOT NULL, full_name TEXT NOT NULL, phone TEXT, address TEXT,
      photo BLOB, created_at TEXT NOT NULL
    )`,
    `CREATE TABLE IF NOT EXISTS devices (
      id TEXT PRIMARY KEY, android_id TEXT NOT NULL UNIQUE, user_id TEXT NOT NULL UNIQUE,
      created_at TEXT NOT NULL, FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
    )`,
    `CREATE TABLE IF NOT EXISTS app_settings (
      setting_key TEXT PRIMARY KEY, setting_value TEXT NOT NULL
    )`,
    `CREATE TABLE IF NOT EXISTS customers (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      phone TEXT, address TEXT, status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS suppliers (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      phone TEXT, address TEXT, status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS cash_boxes (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      reference TEXT, status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS employees (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      phone TEXT, address TEXT, status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS revenues (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS expenses (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      expense_type TEXT NOT NULL CHECK(expense_type IN ('truck','general')),
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS items (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL, unit TEXT NOT NULL,
      unit2 TEXT, conversion_factor REAL NOT NULL DEFAULT 1 CHECK(conversion_factor > 0),
      agency_commission_type TEXT NOT NULL DEFAULT 'fixed' CHECK(agency_commission_type IN ('percentage','fixed')),
      agency_commission_value REAL NOT NULL DEFAULT 0 CHECK(agency_commission_value >= 0),
      seller_commission_type TEXT NOT NULL DEFAULT 'fixed' CHECK(seller_commission_type IN ('percentage','fixed')),
      seller_commission_value REAL NOT NULL DEFAULT 0 CHECK(seller_commission_value >= 0),
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS warehouses (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, name TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive'))
    )`,
    `CREATE TABLE IF NOT EXISTS vehicles (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, supplier_id TEXT NOT NULL,
      vehicle_number TEXT NOT NULL, driver_name TEXT NOT NULL, reference TEXT, statement TEXT,
      date TEXT NOT NULL, time TEXT NOT NULL,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS vehicle_items (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, vehicle_id TEXT NOT NULL,
      item_id TEXT NOT NULL, quantity REAL NOT NULL CHECK(quantity > 0),
      selling_price REAL NOT NULL CHECK(selling_price >= 0),
      FOREIGN KEY(vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
      FOREIGN KEY(item_id) REFERENCES items(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS vehicle_drafts (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL, supplier_id TEXT,
      vehicle_number TEXT NOT NULL DEFAULT '', driver_name TEXT NOT NULL DEFAULT '',
      reference TEXT, statement TEXT, date TEXT NOT NULL, time TEXT NOT NULL,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS vehicle_draft_items (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL, draft_id TEXT NOT NULL,
      item_id TEXT NOT NULL, quantity REAL NOT NULL CHECK(quantity > 0),
      selling_price REAL NOT NULL CHECK(selling_price >= 0),
      FOREIGN KEY(draft_id) REFERENCES vehicle_drafts(id) ON DELETE CASCADE,
      FOREIGN KEY(item_id) REFERENCES items(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS sales (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL UNIQUE, employee_id TEXT NOT NULL,
      vehicle_id TEXT NOT NULL, sale_type TEXT NOT NULL CHECK(sale_type IN ('deferred','cash')),
      account_id TEXT, account_name TEXT NOT NULL, reference TEXT, statement TEXT,
      date TEXT NOT NULL, time TEXT NOT NULL, total_quantity REAL NOT NULL DEFAULT 0,
      total_amount REAL NOT NULL DEFAULT 0,
      FOREIGN KEY(employee_id) REFERENCES employees(id) ON DELETE RESTRICT,
      FOREIGN KEY(vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS sales_items (
      id TEXT PRIMARY KEY, sales_id TEXT NOT NULL, vehicle_item_id TEXT NOT NULL,
      item_id TEXT NOT NULL, quantity REAL NOT NULL CHECK(quantity > 0),
      selling_price REAL NOT NULL CHECK(selling_price >= 0), amount REAL NOT NULL CHECK(amount >= 0),
      FOREIGN KEY(sales_id) REFERENCES sales(id) ON DELETE CASCADE,
      FOREIGN KEY(vehicle_item_id) REFERENCES vehicle_items(id) ON DELETE RESTRICT,
      FOREIGN KEY(item_id) REFERENCES items(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS sales_drafts (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL, employee_id TEXT, vehicle_id TEXT,
      sale_type TEXT NOT NULL DEFAULT 'deferred' CHECK(sale_type IN ('deferred','cash')),
      account_id TEXT, account_name TEXT NOT NULL DEFAULT '', reference TEXT, statement TEXT,
      date TEXT NOT NULL, time TEXT NOT NULL
    )`,
    `CREATE TABLE IF NOT EXISTS sales_draft_items (
      id TEXT PRIMARY KEY, code INTEGER NOT NULL, draft_id TEXT NOT NULL, vehicle_item_id TEXT,
      item_id TEXT NOT NULL, quantity REAL NOT NULL CHECK(quantity > 0),
      selling_price REAL NOT NULL CHECK(selling_price >= 0),
      FOREIGN KEY(draft_id) REFERENCES sales_drafts(id) ON DELETE CASCADE,
      FOREIGN KEY(vehicle_item_id) REFERENCES vehicle_items(id) ON DELETE RESTRICT,
      FOREIGN KEY(item_id) REFERENCES items(id) ON DELETE RESTRICT
    )`,
    `CREATE TABLE IF NOT EXISTS customer_opening_balances (
      id TEXT PRIMARY KEY, customer_id TEXT NOT NULL, currency_name TEXT NOT NULL,
      currency_symbol TEXT NOT NULL, amount REAL NOT NULL CHECK(amount >= 0),
      balance_side TEXT NOT NULL CHECK(balance_side IN ('debit','credit')),
      FOREIGN KEY(customer_id) REFERENCES customers(id) ON DELETE CASCADE
    )`,
    `CREATE TABLE IF NOT EXISTS cash_box_opening_balances (
      id TEXT PRIMARY KEY, cash_box_id TEXT NOT NULL, currency_name TEXT NOT NULL,
      currency_symbol TEXT NOT NULL, amount REAL NOT NULL CHECK(amount >= 0),
      balance_side TEXT NOT NULL CHECK(balance_side IN ('debit','credit')),
      FOREIGN KEY(cash_box_id) REFERENCES cash_boxes(id) ON DELETE CASCADE
    )`
  ];

  for (const statement of statements) {
    await db.execute(statement);
  }
  const indexes = [
    'CREATE INDEX IF NOT EXISTS idx_devices_user_id ON devices(user_id)',
    'CREATE INDEX IF NOT EXISTS idx_vehicles_supplier ON vehicles(supplier_id)',
    'CREATE INDEX IF NOT EXISTS idx_vehicles_date ON vehicles(date)',
    'CREATE INDEX IF NOT EXISTS idx_vehicle_items_vehicle ON vehicle_items(vehicle_id)',
    'CREATE INDEX IF NOT EXISTS idx_vehicle_drafts_date ON vehicle_drafts(date)',
    'CREATE INDEX IF NOT EXISTS idx_vehicle_draft_items_draft ON vehicle_draft_items(draft_id)',
    'CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(date)',
    'CREATE INDEX IF NOT EXISTS idx_sales_vehicle ON sales(vehicle_id)',
    'CREATE INDEX IF NOT EXISTS idx_sales_items_source ON sales_items(vehicle_item_id)',
    'CREATE INDEX IF NOT EXISTS idx_sales_drafts_date ON sales_drafts(date)',
    'CREATE INDEX IF NOT EXISTS idx_sales_draft_items_draft ON sales_draft_items(draft_id)',
    'CREATE INDEX IF NOT EXISTS idx_customer_opening_currency ON customer_opening_balances(currency_name,currency_symbol)',
    'CREATE INDEX IF NOT EXISTS idx_cash_box_opening_currency ON cash_box_opening_balances(currency_name,currency_symbol)'
  ];
  for (const statement of indexes) await db.execute(statement);
}

export function getDatabase() {
  if (!connection) throw new Error('قاعدة البيانات لم تفتح بعد.');
  return connection;
}
