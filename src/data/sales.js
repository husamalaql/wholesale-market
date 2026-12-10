import { initializeDatabase } from "../storage/database.js";
import { validateSale } from "./sales-validation.js";
import { postJournalEntry } from "./finance.js";

const uid = () => crypto.randomUUID();

/** تعرض بنود المخزون المتاحة للبيع من الشحنات المفتوحة فقط. */
export async function listAvailableSaleItems(search = "") {
  const db = await initializeDatabase();
  const term = String(search).trim();
  const where = term ? "AND (p.name LIKE ? OR s.reference_no LIKE ? OR u.name LIKE ?)" : "";
  const args = term ? [`%${term}%`, `%${term}%`, `%${term}%`] : [];
  const result = await db.query(`
    SELECT i.id shipment_item_id, i.available_quantity, i.purchase_cost_minor,
      p.name product_name, p.unit_name, s.id shipment_id, s.reference_no,
      s.received_at, u.name supplier_name
    FROM shipment_items i
    JOIN shipments s ON s.id=i.shipment_id
    JOIN suppliers u ON u.id=s.supplier_id
    JOIN products p ON p.id=i.product_id
    WHERE s.status='open' AND i.available_quantity>0 AND p.is_active=1 ${where}
    ORDER BY s.received_at, p.name
  `, args);
  return result.values ?? [];
}

/** تعرض فواتير البيع مع إجمالي المبيعات والعمولات. */
export async function listSales(search = "", saleType = "all", brokerId = null) {
  const db = await initializeDatabase();
  const filters = [], args = [];
  const term = String(search).trim();
  if (term) {
    filters.push("(s.sale_no LIKE ? OR c.name LIKE ? OR b.name LIKE ?)");
    args.push(`%${term}%`, `%${term}%`, `%${term}%`);
  }
  if (saleType !== "all") { filters.push("s.sale_type=?"); args.push(saleType); }
  if (brokerId) { filters.push("s.broker_id=?"); args.push(brokerId); }
  const result = await db.query(`
    SELECT s.*, c.name customer_name, b.name broker_name,
      COALESCE(SUM(i.quantity*i.unit_price_minor),0) gross_total,
      COALESCE(SUM(i.market_commission_minor),0) market_commission_total,
      COALESCE(SUM(i.broker_commission_minor),0) broker_commission_total,
      COUNT(i.id) item_count
    FROM sales s
    LEFT JOIN customers c ON c.id=s.customer_id
    LEFT JOIN brokers b ON b.id=s.broker_id
    LEFT JOIN sale_items i ON i.sale_id=s.id
    ${filters.length ? "WHERE " + filters.join(" AND ") : ""}
    GROUP BY s.id ORDER BY s.sold_at DESC, s.created_at DESC
  `, args);
  return result.values ?? [];
}

/** تجلب الفاتورة وبنودها مع مرجع الشحنة والمورد والمنتج. */
export async function getSale(id, brokerId = null) {
  const db = await initializeDatabase();
  const head = await db.query(`
    SELECT s.*, c.name customer_name, b.name broker_name
    FROM sales s LEFT JOIN customers c ON c.id=s.customer_id
    LEFT JOIN brokers b ON b.id=s.broker_id WHERE s.id=? AND (? IS NULL OR s.broker_id=?)
  `, [id, brokerId, brokerId]);
  if (!head.values?.length) return null;
  const lines = await db.query(`
    SELECT i.*, p.name product_name, p.unit_name, u.name supplier_name,
      sh.reference_no, sh.received_at
    FROM sale_items i
    JOIN shipment_items si ON si.id=i.shipment_item_id
    JOIN products p ON p.id=si.product_id
    JOIN shipments sh ON sh.id=si.shipment_id
    JOIN suppliers u ON u.id=sh.supplier_id
    WHERE i.sale_id=? ORDER BY p.name
  `, [id]);
  return { ...head.values[0], items: lines.values ?? [] };
}

/** تنشئ فاتورة بيع وتخصم المخزون داخل معاملة ذرية واحدة. */
export async function createSale(data) {
  const items = (data.items ?? []).map(item => ({
    shipment_item_id: String(item.shipment_item_id ?? "").trim(),
    quantity: Number(item.quantity),
    unit_price_minor: Number(item.unit_price_minor),
    market_commission_minor: Number(item.market_commission_minor ?? 0),
    broker_commission_minor: Number(item.broker_commission_minor ?? 0)
  }));
  const normalized = {
    ...data,
    sold_at: String(data.sold_at ?? "").trim(),
    sale_type: String(data.sale_type ?? ""),
    customer_id: String(data.customer_id ?? "").trim(),
    financial_account_id: String(data.financial_account_id ?? "").trim(),
    broker_id: String(data.broker_id ?? "").trim(),
    items
  };
  const validation = validateSale(normalized);
  if (!validation.valid) throw new Error(validation.message);

  const db = await initializeDatabase();
  const saleId = uid();
  const saleNo = `S-${Date.now()}-${crypto.randomUUID().slice(0, 6).toUpperCase()}`;
  await db.execute("BEGIN IMMEDIATE;");
  try {
    const startingQuantities = new Map();
    if (normalized.sale_type === "cash") {
      if (!normalized.financial_account_id) throw new Error("اختر حساب استلام المبلغ النقدي.");
      const account = await db.query("SELECT id FROM financial_accounts WHERE id=? AND is_active=1", [normalized.financial_account_id]);
      if (!account.values?.length) throw new Error("حساب الاستلام غير موجود أو معطل.");
    }
    if (normalized.customer_id) {
      const customer = await db.query("SELECT id FROM customers WHERE id=? AND is_active=1", [normalized.customer_id]);
      if (!customer.values?.length) throw new Error("العميل غير موجود أو معطل.");
    }
    if (normalized.broker_id) {
      const broker = await db.query("SELECT id FROM brokers WHERE id=? AND is_active=1", [normalized.broker_id]);
      if (!broker.values?.length) throw new Error("الدلال غير موجود أو معطل.");
    }

    for (const item of items) {
      const stock = await db.query(`
        SELECT i.available_quantity, s.status
        FROM shipment_items i JOIN shipments s ON s.id=i.shipment_id
        WHERE i.id=?
      `, [item.shipment_item_id]);
      if (!stock.values?.length || stock.values[0].status !== "open") {
        throw new Error("أحد بنود المخزون لم يعد متاحاً للبيع.");
      }
      const available = Number(stock.values[0].available_quantity);
      if (available < item.quantity) {
        throw new Error("الكمية المطلوبة أكبر من المخزون المتاح.");
      }
      startingQuantities.set(item.shipment_item_id, available);
    }

    await db.run(`
      INSERT INTO sales(id,sale_no,broker_id,customer_id,sale_type,sold_at,status,notes,financial_account_id)
      VALUES(?,?,?,?,?,?, 'posted',?,?)
    `, [saleId, saleNo, normalized.broker_id || null, normalized.customer_id || null,
      normalized.sale_type, normalized.sold_at, String(data.notes ?? "").trim() || null, normalized.financial_account_id || null]);

    for (const item of items) {
      await db.run(`
        UPDATE shipment_items SET available_quantity=available_quantity-?
        WHERE id=? AND available_quantity>=?
      `, [item.quantity, item.shipment_item_id, item.quantity]);
      const remaining = await db.query("SELECT available_quantity FROM shipment_items WHERE id=?", [item.shipment_item_id]);
      const expectedRemaining = startingQuantities.get(item.shipment_item_id) - item.quantity;
      if (!remaining.values?.length || Number(remaining.values[0].available_quantity) !== expectedRemaining) {
        throw new Error("تعذر خصم الكمية من المخزون؛ أُلغيت الفاتورة.");
      }
      await db.run(`
        INSERT INTO sale_items(id,sale_id,shipment_item_id,quantity,unit_price_minor,
          market_commission_minor,broker_commission_minor)
        VALUES(?,?,?,?,?,?,?)
      `, [uid(), saleId, item.shipment_item_id, item.quantity, item.unit_price_minor,
        item.market_commission_minor, item.broker_commission_minor]);
    }


    const journalLines = [];
    const partyRows = [];
    let grossTotal = 0;
    for (const item of items) {
      const gross = item.quantity * item.unit_price_minor;
      grossTotal += gross;
      const source = await db.query("SELECT sh.supplier_id FROM shipment_items si JOIN shipments sh ON sh.id=si.shipment_id WHERE si.id=?", [item.shipment_item_id]);
      if (!source.values?.length) throw new Error("تعذر تحديد مورد بند المخزون.");
      const net = gross - item.market_commission_minor - item.broker_commission_minor;
      if (net > 0) partyRows.push({party_type:"supplier",party_id:source.values[0].supplier_id,debit_minor:0,credit_minor:net});
      if (item.broker_commission_minor > 0) partyRows.push({party_type:"broker",party_id:normalized.broker_id,debit_minor:0,credit_minor:item.broker_commission_minor});
      if (net > 0) journalLines.push({ account_id: "SYS-SUPPLIER-AP", credit_minor: net });
      if (item.market_commission_minor > 0) journalLines.push({ account_id: "SYS-MARKET-COMMISSION", credit_minor: item.market_commission_minor });
      if (item.broker_commission_minor > 0) journalLines.push({ account_id: "SYS-BROKER-AP", credit_minor: item.broker_commission_minor });
    }
    journalLines.push({ account_id: normalized.sale_type === "cash" ? normalized.financial_account_id : "SYS-CUSTOMER-AR", debit_minor: grossTotal });
    if (normalized.sale_type === "credit") partyRows.push({party_type:"customer",party_id:normalized.customer_id,debit_minor:grossTotal,credit_minor:0});
    const journal = await postJournalEntry(db, { date: normalized.sold_at, description: "فاتورة بيع " + saleNo, sourceType: "sale", sourceId: saleId, lines: journalLines });
    for (const row of partyRows) await db.run("INSERT INTO party_ledger_entries(id,party_type,party_id,entry_date,debit_minor,credit_minor,source_type,source_id,journal_entry_id) VALUES(?,?,?,?,?,?,?,?,?)",[uid(),row.party_type,row.party_id,normalized.sold_at,row.debit_minor,row.credit_minor,"sale",saleId,journal.id]);
    await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'insert','sale',?)", [uid(), saleId]);
    await db.execute("COMMIT;");
    return { id: saleId, sale_no: saleNo };
  } catch (error) {
    await db.execute("ROLLBACK;");
    throw error;
  }
}
