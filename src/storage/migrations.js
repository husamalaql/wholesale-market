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
  },
  {
    version: 3,
    sql: `
      CREATE TABLE IF NOT EXISTS ledger_accounts (
        id TEXT PRIMARY KEY NOT NULL,
        code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        account_type TEXT NOT NULL CHECK (account_type IN ('asset','liability','equity','income','expense')),
        is_system INTEGER NOT NULL DEFAULT 1 CHECK (is_system IN (0,1)),
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1))
      );

      ALTER TABLE financial_accounts ADD COLUMN ledger_account_id TEXT;
      ALTER TABLE sales ADD COLUMN financial_account_id TEXT REFERENCES financial_accounts(id);

      CREATE TABLE IF NOT EXISTS shipment_expenses (
        id TEXT PRIMARY KEY NOT NULL,
        shipment_id TEXT NOT NULL REFERENCES shipments(id),
        financial_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        expense_type TEXT NOT NULL,
        expense_date TEXT NOT NULL,
        notes TEXT,
        journal_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS market_expenses (
        id TEXT PRIMARY KEY NOT NULL,
        financial_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        expense_type TEXT NOT NULL,
        expense_date TEXT NOT NULL,
        notes TEXT,
        journal_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS supplier_advances (
        id TEXT PRIMARY KEY NOT NULL,
        supplier_id TEXT NOT NULL REFERENCES suppliers(id),
        financial_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        advance_date TEXT NOT NULL,
        notes TEXT,
        journal_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS supplier_settlements (
        id TEXT PRIMARY KEY NOT NULL,
        supplier_id TEXT NOT NULL REFERENCES suppliers(id),
        financial_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        settlement_date TEXT NOT NULL,
        notes TEXT,
        journal_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS customer_receipts (
        id TEXT PRIMARY KEY NOT NULL,
        customer_id TEXT NOT NULL REFERENCES customers(id),
        financial_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        receipt_date TEXT NOT NULL,
        notes TEXT,
        journal_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS account_transfers (
        id TEXT PRIMARY KEY NOT NULL,
        source_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        destination_account_id TEXT NOT NULL REFERENCES financial_accounts(id),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        transfer_date TEXT NOT NULL,
        notes TEXT,
        journal_entry_id TEXT REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        CHECK (source_account_id <> destination_account_id)
      );

      CREATE TABLE IF NOT EXISTS basket_types (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL UNIQUE,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1))
      );

      CREATE TABLE IF NOT EXISTS basket_movements (
        id TEXT PRIMARY KEY NOT NULL,
        basket_type_id TEXT NOT NULL REFERENCES basket_types(id),
        party_type TEXT NOT NULL CHECK (party_type IN ('supplier','customer','broker')),
        party_id TEXT NOT NULL,
        movement_type TEXT NOT NULL CHECK (movement_type IN ('out','returned','damaged','lost')),
        quantity INTEGER NOT NULL CHECK (quantity > 0),
        movement_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS sale_returns (
        id TEXT PRIMARY KEY NOT NULL,
        return_no TEXT NOT NULL UNIQUE,
        sale_id TEXT NOT NULL REFERENCES sales(id),
        return_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS sale_return_items (
        id TEXT PRIMARY KEY NOT NULL,
        return_id TEXT NOT NULL REFERENCES sale_returns(id),
        sale_item_id TEXT NOT NULL REFERENCES sale_items(id),
        quantity INTEGER NOT NULL CHECK (quantity > 0),
        condition_type TEXT NOT NULL CHECK (condition_type IN ('resalable','damaged')),
        amount_minor INTEGER NOT NULL CHECK (amount_minor >= 0)
      );

      CREATE TABLE IF NOT EXISTS stock_adjustments (
        id TEXT PRIMARY KEY NOT NULL,
        shipment_item_id TEXT NOT NULL REFERENCES shipment_items(id),
        adjustment_type TEXT NOT NULL CHECK (adjustment_type IN ('damage','loss','correction')),
        quantity INTEGER NOT NULL CHECK (quantity > 0),
        adjustment_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS sync_device_state (
        device_id TEXT PRIMARY KEY NOT NULL REFERENCES app_devices(id),
        last_sent_sequence INTEGER NOT NULL DEFAULT 0,
        last_received_sequence INTEGER NOT NULL DEFAULT 0,
        last_sync_at TEXT,
        sync_endpoint TEXT
      );

      CREATE TABLE IF NOT EXISTS sync_conflicts (
        id TEXT PRIMARY KEY NOT NULL,
        batch_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        conflict_type TEXT NOT NULL,
        local_payload TEXT NOT NULL,
        remote_payload TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','resolved','rejected')),
        resolution TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        resolved_at TEXT
      );

      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY NOT NULL,
        setting_value TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE INDEX IF NOT EXISTS idx_shipment_expenses_shipment ON shipment_expenses(shipment_id);
      CREATE INDEX IF NOT EXISTS idx_market_expenses_date ON market_expenses(expense_date);
      CREATE INDEX IF NOT EXISTS idx_supplier_advances_supplier ON supplier_advances(supplier_id,advance_date);
      CREATE INDEX IF NOT EXISTS idx_supplier_settlements_supplier ON supplier_settlements(supplier_id,settlement_date);
      CREATE INDEX IF NOT EXISTS idx_customer_receipts_customer ON customer_receipts(customer_id,receipt_date);
      CREATE INDEX IF NOT EXISTS idx_basket_movements_party ON basket_movements(party_type,party_id,movement_date);
      CREATE INDEX IF NOT EXISTS idx_sale_returns_sale ON sale_returns(sale_id);
      CREATE INDEX IF NOT EXISTS idx_sync_conflicts_status ON sync_conflicts(status,created_at);

      INSERT OR IGNORE INTO ledger_accounts(id,code,name,account_type) VALUES
        ('SYS-CASH-CLEARING','1000','حسابات النقد والبنوك','asset'),
        ('SYS-CUSTOMER-AR','1100','ذمم العملاء','asset'),
        ('SYS-SUPPLIER-ADVANCES','1200','سلف الموردين','asset'),
        ('SYS-SUPPLIER-AP','2000','مستحقات الموردين','liability'),
        ('SYS-BROKER-AP','2100','مستحقات الدلالين','liability'),
        ('SYS-MARKET-COMMISSION','4000','عمولات السوق','income'),
        ('SYS-MARKET-EXPENSE','5000','مصروفات السوق','expense'),
        ('SYS-SHIPMENT-CLEARING','5100','مصروفات الشحنات','expense'),
        ('SYS-BASKET-DEPOSIT','2200','أمانات السلال','liability'),
        ('SYS-STOCK-LOSS','5200','فاقد وتالف المخزون','expense');
      INSERT OR IGNORE INTO ledger_accounts(id,code,name,account_type,is_system)
        VALUES('FA-CASH-DEFAULT','FA-CASH-DEFAULT','الصندوق الرئيسي','asset',1);
      INSERT OR IGNORE INTO financial_accounts(id,name,account_type,currency_code,ledger_account_id)
        VALUES('FA-CASH-DEFAULT','الصندوق الرئيسي','cashbox','YER','FA-CASH-DEFAULT');
    `
  },
  {
    version: 4,
    sql: `
      CREATE TABLE IF NOT EXISTS party_ledger_entries (
        id TEXT PRIMARY KEY NOT NULL,
        party_type TEXT NOT NULL CHECK (party_type IN ('supplier','customer','broker')),
        party_id TEXT NOT NULL,
        entry_date TEXT NOT NULL,
        debit_minor INTEGER NOT NULL DEFAULT 0 CHECK (debit_minor >= 0),
        credit_minor INTEGER NOT NULL DEFAULT 0 CHECK (credit_minor >= 0),
        source_type TEXT NOT NULL,
        source_id TEXT NOT NULL,
        journal_entry_id TEXT NOT NULL REFERENCES journal_entries(id),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        CHECK ((debit_minor > 0 AND credit_minor = 0) OR (credit_minor > 0 AND debit_minor = 0))
      );
      CREATE INDEX IF NOT EXISTS idx_party_ledger_party_date ON party_ledger_entries(party_type,party_id,entry_date);
      CREATE INDEX IF NOT EXISTS idx_party_ledger_source ON party_ledger_entries(source_type,source_id);
    `
  }
  ,
  {
    version: 5,
    sql: `
      CREATE TABLE IF NOT EXISTS app_users (
        id TEXT PRIMARY KEY NOT NULL,
        username TEXT NOT NULL UNIQUE,
        display_name TEXT NOT NULL,
        role TEXT NOT NULL CHECK (role IN ('manager','broker','cashier')),
        broker_id TEXT REFERENCES brokers(id),
        password_salt TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        password_iterations INTEGER NOT NULL DEFAULT 310000,
        failed_attempts INTEGER NOT NULL DEFAULT 0 CHECK (failed_attempts >= 0),
        locked_until TEXT,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );

      CREATE UNIQUE INDEX IF NOT EXISTS idx_app_users_single_manager
        ON app_users(role) WHERE role='manager';

      CREATE TABLE IF NOT EXISTS app_device_auth (
        device_id TEXT PRIMARY KEY NOT NULL REFERENCES app_devices(id),
        user_id TEXT NOT NULL REFERENCES app_users(id),
        device_fingerprint TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
        registered_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        last_authenticated_at TEXT
      );

      CREATE INDEX IF NOT EXISTS idx_app_device_auth_user ON app_device_auth(user_id);
      CREATE INDEX IF NOT EXISTS idx_app_users_role ON app_users(role,is_active);
    `
  }
  ,
  {
    version: 6,
    sql: `
      CREATE TABLE IF NOT EXISTS app_device_pairings (
        device_id TEXT PRIMARY KEY NOT NULL REFERENCES app_devices(id),
        device_fingerprint TEXT NOT NULL,
        session_token TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','assigned','revoked')),
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        assigned_at TEXT,
        last_seen_at TEXT
      );
      CREATE INDEX IF NOT EXISTS idx_app_device_pairings_status ON app_device_pairings(status,created_at);
    `
  }

];