export const migrations = [
  {
    version: 1,
    sql: `
      CREATE TABLE IF NOT EXISTS app_devices (
        id TEXT PRIMARY KEY NOT NULL,
        device_name TEXT NOT NULL,
        device_role TEXT NOT NULL CHECK (device_role IN ('master', 'client')),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS suppliers (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        opening_balance_minor INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS customers (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        credit_limit_minor INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS brokers (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS products (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        unit_name TEXT NOT NULL DEFAULT 'كيس',
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS shipments (
        id TEXT PRIMARY KEY NOT NULL,
        supplier_id TEXT NOT NULL REFERENCES suppliers(id),
        reference_no TEXT,
        vehicle_plate TEXT,
        received_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'settled', 'closed')),
        notes TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS shipment_items (
        id TEXT PRIMARY KEY NOT NULL,
        shipment_id TEXT NOT NULL REFERENCES shipments(id),
        product_id TEXT NOT NULL REFERENCES products(id),
        received_quantity INTEGER NOT NULL CHECK (received_quantity > 0),
        available_quantity INTEGER NOT NULL CHECK (available_quantity >= 0),
        purchase_cost_minor INTEGER NOT NULL DEFAULT 0 CHECK (purchase_cost_minor >= 0),
        UNIQUE (shipment_id, product_id)
      );

      CREATE TABLE IF NOT EXISTS sales (
        id TEXT PRIMARY KEY NOT NULL,
        sale_no TEXT NOT NULL UNIQUE,
        broker_id TEXT REFERENCES brokers(id),
        customer_id TEXT REFERENCES customers(id),
        sale_type TEXT NOT NULL CHECK (sale_type IN ('cash', 'credit')),
        sold_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('draft', 'posted', 'reversed')),
        notes TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS sale_items (
        id TEXT PRIMARY KEY NOT NULL,
        sale_id TEXT NOT NULL REFERENCES sales(id),
        shipment_item_id TEXT NOT NULL REFERENCES shipment_items(id),
        quantity INTEGER NOT NULL CHECK (quantity > 0),
        unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor >= 0),
        market_commission_minor INTEGER NOT NULL DEFAULT 0 CHECK (market_commission_minor >= 0),
        broker_commission_minor INTEGER NOT NULL DEFAULT 0 CHECK (broker_commission_minor >= 0)
      );

      CREATE TABLE IF NOT EXISTS financial_accounts (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        account_type TEXT NOT NULL CHECK (account_type IN ('cashbox', 'bank', 'exchange', 'wallet', 'network')),
        currency_code TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))
      );

      CREATE TABLE IF NOT EXISTS journal_entries (
        id TEXT PRIMARY KEY NOT NULL,
        entry_no TEXT NOT NULL UNIQUE,
        entry_date TEXT NOT NULL,
        description TEXT NOT NULL,
        source_type TEXT,
        source_id TEXT,
        status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'posted', 'reversed')),
        reversed_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS journal_lines (
        id TEXT PRIMARY KEY NOT NULL,
        journal_entry_id TEXT NOT NULL REFERENCES journal_entries(id),
        account_id TEXT NOT NULL,
        debit_minor INTEGER NOT NULL DEFAULT 0 CHECK (debit_minor >= 0),
        credit_minor INTEGER NOT NULL DEFAULT 0 CHECK (credit_minor >= 0),
        CHECK ((debit_minor > 0 AND credit_minor = 0) OR (credit_minor > 0 AND debit_minor = 0))
      );

      CREATE TABLE IF NOT EXISTS sync_outbox (
        id TEXT PRIMARY KEY NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL CHECK (operation IN ('insert', 'update', 'reverse')),
        payload_json TEXT NOT NULL,
        device_id TEXT NOT NULL,
        local_sequence INTEGER NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        synced_at TEXT,
        UNIQUE (device_id, local_sequence)
      );

      CREATE TABLE IF NOT EXISTS sync_inbox (
        id TEXT PRIMARY KEY NOT NULL,
        source_device_id TEXT NOT NULL,
        source_sequence INTEGER NOT NULL,
        payload_hash TEXT NOT NULL,
        received_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        applied_at TEXT,
        UNIQUE (source_device_id, source_sequence),
        UNIQUE (payload_hash)
      );

      CREATE TABLE IF NOT EXISTS audit_logs (
        id TEXT PRIMARY KEY NOT NULL,
        actor_id TEXT,
        action TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        details_json TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE INDEX IF NOT EXISTS idx_shipments_supplier ON shipments(supplier_id);
      CREATE INDEX IF NOT EXISTS idx_shipment_items_shipment ON shipment_items(shipment_id);
      CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(sold_at);
      CREATE INDEX IF NOT EXISTS idx_journal_entries_date ON journal_entries(entry_date);
      CREATE INDEX IF NOT EXISTS idx_sync_outbox_pending ON sync_outbox(synced_at, created_at);
    `
  },
  {
    version: 2,
    sql: `
      CREATE INDEX IF NOT EXISTS idx_shipments_received_at ON shipments(received_at);
      CREATE INDEX IF NOT EXISTS idx_shipments_status ON shipments(status);
      CREATE INDEX IF NOT EXISTS idx_shipment_items_product ON shipment_items(product_id);
    `
  }
];