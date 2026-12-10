import { isValidISODate } from "./date-validation.js";
import { initializeDatabase } from "../storage/database.js";
import { postJournalEntry } from "./finance.js";
import { calculateReturnCommission, validateSaleReturnItems } from "./operations-validation.js";

const uid = () => crypto.randomUUID();
const validDate = isValidISODate;

/** يسجل حركة عهدة السلال مع منع إرجاع كمية تتجاوز العهدة القائمة. */
export async function recordBasketMovement(data) {
  const quantity = Number(data.quantity);
  if (!data.basket_type_id || !["supplier","customer","broker"].includes(data.party_type) ||
      !data.party_id || !["out","returned","damaged","lost"].includes(data.movement_type) ||
      !Number.isSafeInteger(quantity) || quantity <= 0 || !validDate(data.movement_date)) {
    throw new Error("بيانات حركة السلال غير صحيحة.");
  }
  const db = await initializeDatabase();
  await db.execute("BEGIN IMMEDIATE;");
  try {
    const type = await db.query("SELECT id FROM basket_types WHERE id=? AND is_active=1", [data.basket_type_id]);
    if (!type.values?.length) throw new Error("نوع السلة غير موجود أو معطل.");
    const partyTables = { supplier: "suppliers", customer: "customers", broker: "brokers" };
    const party = await db.query(`SELECT id FROM ${partyTables[data.party_type]} WHERE id=? AND is_active=1`, [data.party_id]);
    if (!party.values?.length) throw new Error("الطرف غير موجود أو معطل.");
    const outstanding = await db.query(`
      SELECT COALESCE(SUM(CASE WHEN movement_type='out' THEN quantity ELSE -quantity END),0) quantity
      FROM basket_movements WHERE basket_type_id=? AND party_type=? AND party_id=?
    `, [data.basket_type_id, data.party_type, data.party_id]);
    if (data.movement_type !== "out" && Number(outstanding.values?.[0]?.quantity ?? 0) < quantity) {
      throw new Error("الكمية أكبر من عهدة السلال القائمة.");
    }
    const id = uid();
    await db.run("INSERT INTO basket_movements(id,basket_type_id,party_type,party_id,movement_type,quantity,movement_date,notes) VALUES(?,?,?,?,?,?,?,?)",
      [id,data.basket_type_id,data.party_type,data.party_id,data.movement_type,quantity,data.movement_date,data.notes?.trim() || null]);
    await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'insert','basket_movement',?)",[uid(),id]);
    await db.execute("COMMIT;");
    return id;
  } catch (error) { await db.execute("ROLLBACK;"); throw error; }
}

/** ينشئ نوعاً جديداً من السلال دون تكرار الاسم. */
export async function createBasketType(name) {
  const clean = String(name ?? "").trim();
  if (!clean) throw new Error("اسم نوع السلة مطلوب.");
  const db = await initializeDatabase(), id = uid();
  await db.run("INSERT INTO basket_types(id,name) VALUES(?,?)",[id,clean]);
  return id;
}

/** يعرض عهدة السلال المفتوحة لكل طرف ونوع. */
export async function listBasketBalances() {
  const db = await initializeDatabase();
  const r = await db.query(`
    SELECT m.basket_type_id,t.name basket_name,m.party_type,m.party_id,
      CASE m.party_type WHEN 'supplier' THEN s.name WHEN 'customer' THEN c.name ELSE b.name END party_name,
      SUM(CASE WHEN m.movement_type='out' THEN m.quantity ELSE -m.quantity END) outstanding
    FROM basket_movements m JOIN basket_types t ON t.id=m.basket_type_id
    LEFT JOIN suppliers s ON m.party_type='supplier' AND s.id=m.party_id
    LEFT JOIN customers c ON m.party_type='customer' AND c.id=m.party_id
    LEFT JOIN brokers b ON m.party_type='broker' AND b.id=m.party_id
    GROUP BY m.basket_type_id,m.party_type,m.party_id HAVING outstanding<>0
    ORDER BY party_name,t.name
  `);
  return r.values ?? [];
}

/** يعيد جزءاً من فاتورة البيع ويستعيد المخزون السليم ويعكس أثر العمولة بالقيد. */
export async function recordSaleReturn(data) {
  if (!data.sale_id || !validDate(data.return_date)) {
    throw new Error("بيانات المرتجع غير مكتملة.");
  }
  const validation = validateSaleReturnItems(data.items);
  if (!validation.valid) throw new Error(validation.message);
  const items = data.items.map(item => ({
    ...item,
    sale_item_id: String(item.sale_item_id ?? "").trim(),
    quantity: Number(item.quantity)
  }));
  const db = await initializeDatabase(), returnId = uid();
  await db.execute("BEGIN IMMEDIATE;");
  try {
    const sale = await db.query("SELECT * FROM sales WHERE id=? AND status='posted'",[data.sale_id]);
    if (!sale.values?.length) throw new Error("فاتورة البيع غير موجودة أو غير معتمدة.");
    const returnNo = "R-" + Date.now() + "-" + returnId.slice(0,6).toUpperCase();
    await db.run("INSERT INTO sale_returns(id,return_no,sale_id,return_date,notes) VALUES(?,?,?,?,?)",
      [returnId,returnNo,data.sale_id,data.return_date,data.notes?.trim() || null]);
    const journalLines = [];
    const partyRows = [];
    let grossTotal = 0;
    for (const item of items) {
      const quantity = Number(item.quantity);
      if (!item.sale_item_id || !Number.isSafeInteger(quantity) || quantity<=0 ||
          !["resalable","damaged"].includes(item.condition_type)) throw new Error("أحد بنود المرتجع غير صحيح.");
      const sold = await db.query("SELECT i.*,si.available_quantity,sh.supplier_id,s.sale_type,s.financial_account_id,s.customer_id,s.broker_id FROM sale_items i JOIN shipment_items si ON si.id=i.shipment_item_id JOIN shipments sh ON sh.id=si.shipment_id JOIN sales s ON s.id=i.sale_id WHERE i.id=? AND i.sale_id=?",
        [item.sale_item_id,data.sale_id]);
      if (!sold.values?.length) throw new Error("بند البيع غير موجود في الفاتورة.");
      const previous = await db.query("SELECT COALESCE(SUM(quantity),0) quantity FROM sale_return_items WHERE sale_item_id=?",[item.sale_item_id]);
      const remaining = Number(sold.values[0].quantity)-Number(previous.values?.[0]?.quantity ?? 0);
      if (quantity>remaining) throw new Error("كمية المرتجع أكبر من الكمية المباعة المتبقية.");
      const row=sold.values[0], unit=Number(row.unit_price_minor);
      const gross=quantity*unit;
      const previouslyReturned = Number(previous.values?.[0]?.quantity ?? 0);
      const soldQuantity = Number(row.quantity);
      const market = calculateReturnCommission(Number(row.market_commission_minor), soldQuantity, previouslyReturned, quantity);
      const broker = calculateReturnCommission(Number(row.broker_commission_minor), soldQuantity, previouslyReturned, quantity);
      const net=gross-market-broker;
      if (![gross, market, broker, net].every(Number.isSafeInteger) || net < 0) {
        throw new Error("قيمة المرتجع أو العمولات تتجاوز الحد المالي المسموح.");
      }
      grossTotal+=gross;
      if (!Number.isSafeInteger(grossTotal)) throw new Error("إجمالي المرتجع يتجاوز الحد المالي المسموح.");
      if(net>0){journalLines.push({account_id:"SYS-SUPPLIER-AP",debit_minor:net});partyRows.push({party_type:"supplier",party_id:row.supplier_id,debit_minor:net,credit_minor:0});}
      if(market>0)journalLines.push({account_id:"SYS-MARKET-COMMISSION",debit_minor:market});
      if(broker>0){journalLines.push({account_id:"SYS-BROKER-AP",debit_minor:broker});partyRows.push({party_type:"broker",party_id:row.broker_id,debit_minor:broker,credit_minor:0});}
      if(item.condition_type==="resalable") {
        await db.run("UPDATE shipment_items SET available_quantity=available_quantity+? WHERE id=?",[quantity,row.shipment_item_id]);
        await db.run("UPDATE shipments SET status='open' WHERE id=(SELECT shipment_id FROM shipment_items WHERE id=?) AND status='closed'",[row.shipment_item_id]);
      }
      await db.run("INSERT INTO sale_return_items(id,return_id,sale_item_id,quantity,condition_type,amount_minor) VALUES(?,?,?,?,?,?)",
        [uid(),returnId,item.sale_item_id,quantity,item.condition_type,gross]);
    }
    const first = (await db.query("SELECT sale_type,financial_account_id,customer_id FROM sales WHERE id=?",[data.sale_id])).values[0];
    journalLines.push({account_id:first.sale_type==="cash"?first.financial_account_id:"SYS-CUSTOMER-AR",credit_minor:grossTotal});
    if(first.sale_type==="credit")partyRows.push({party_type:"customer",party_id:first.customer_id,debit_minor:0,credit_minor:grossTotal});
    const journal=await postJournalEntry(db,{date:data.return_date,description:"مرتجع مبيعات "+returnNo,sourceType:"sale_return",sourceId:returnId,lines:journalLines});
    for(const row of partyRows)await db.run("INSERT INTO party_ledger_entries(id,party_type,party_id,entry_date,debit_minor,credit_minor,source_type,source_id,journal_entry_id) VALUES(?,?,?,?,?,?,?,?,?)",[uid(),row.party_type,row.party_id,data.return_date,row.debit_minor,row.credit_minor,"sale_return",returnId,journal.id]);
    await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'insert','sale_return',?)",[uid(),returnId]);
    await db.execute("COMMIT;");
    return {id:returnId,return_no:returnNo};
  } catch(error){await db.execute("ROLLBACK;");throw error;}
}

/** يسجل تلفاً أو فقداً من المخزون المتاح دون السماح برصيد سالب. */
export async function recordStockAdjustment(data) {
  const quantity=Number(data.quantity);
  if(!data.shipment_item_id||!["damage","loss","correction"].includes(data.adjustment_type)||
    !Number.isSafeInteger(quantity)||quantity<=0||!validDate(data.adjustment_date)) throw new Error("بيانات التسوية المخزنية غير صحيحة.");
  const db=await initializeDatabase();await db.execute("BEGIN IMMEDIATE;");
  try{
    const r=await db.query("SELECT available_quantity FROM shipment_items WHERE id=?",[data.shipment_item_id]);
    if(!r.values?.length||Number(r.values[0].available_quantity)<quantity)throw new Error("الكمية أكبر من المخزون المتاح.");
    await db.run("UPDATE shipment_items SET available_quantity=available_quantity-? WHERE id=? AND available_quantity>=?",[quantity,data.shipment_item_id,quantity]);
    const id=uid();
    await db.run("INSERT INTO stock_adjustments(id,shipment_item_id,adjustment_type,quantity,adjustment_date,notes) VALUES(?,?,?,?,?,?)",
      [id,data.shipment_item_id,data.adjustment_type,quantity,data.adjustment_date,data.notes?.trim()||null]);
    await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'insert','stock_adjustment',?)",[uid(),id]);
    await db.execute("COMMIT;");return id;
  }catch(error){await db.execute("ROLLBACK;");throw error;}
}

/** يجمع المبيعات والمخزون والمصروفات والعمولات للفترة المحددة. */
export async function getOperationalReports(from,to) {
  if(!validDate(from)||!validDate(to)||from>to)throw new Error("الفترة الزمنية غير صحيحة.");
  const db=await initializeDatabase();
  const [sales,marketExpenses,shipmentExpenses,stock,commissions]=await Promise.all([
    db.query(`
      SELECT COUNT(DISTINCT s.id) invoice_count,
        COALESCE(SUM(i.quantity*i.unit_price_minor),0) gross_total,
        COALESCE((SELECT SUM(ri.amount_minor) FROM sale_returns sr
          JOIN sale_return_items ri ON ri.return_id=sr.id
          WHERE sr.return_date BETWEEN ? AND ?),0) return_total
      FROM sales s JOIN sale_items i ON i.sale_id=s.id
      WHERE s.status='posted' AND s.sold_at BETWEEN ? AND ?
    `,[from,to,from,to]),
    db.query("SELECT COALESCE(SUM(amount_minor),0) total FROM market_expenses WHERE expense_date BETWEEN ? AND ?",[from,to]),
    db.query("SELECT COALESCE(SUM(amount_minor),0) total FROM shipment_expenses WHERE expense_date BETWEEN ? AND ?",[from,to]),
    db.query("SELECT p.name product_name,u.name supplier_name,sh.reference_no,si.received_quantity,si.available_quantity FROM shipment_items si JOIN products p ON p.id=si.product_id JOIN shipments sh ON sh.id=si.shipment_id JOIN suppliers u ON u.id=sh.supplier_id WHERE si.available_quantity>0 ORDER BY p.name,u.name"),
    db.query("SELECT COALESCE(SUM(market_commission_minor),0) market_total,COALESCE(SUM(broker_commission_minor),0) broker_total FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.status='posted' AND s.sold_at BETWEEN ? AND ?",[from,to])
  ]);
  const salesSummary = sales.values?.[0] ?? {};
  salesSummary.net_total = Number(salesSummary.gross_total ?? 0) - Number(salesSummary.return_total ?? 0);
  return {
    sales: salesSummary,
    expenses: { market_total: Number(marketExpenses.values?.[0]?.total ?? 0), shipment_total: Number(shipmentExpenses.values?.[0]?.total ?? 0) },
    stock: stock.values ?? [],
    commissions: commissions.values?.[0] ?? {}
  };
}

/** تعرض بنود الفاتورة التي ما زالت قابلة للمرتجع مع الكمية المتبقية. */
export async function listReturnableSaleItems(saleId) {
  if (!String(saleId ?? "").trim()) return [];
  const db = await initializeDatabase();
  const result = await db.query("SELECT i.id, p.name product_name, p.unit_name, i.quantity, i.unit_price_minor, i.quantity-COALESCE(SUM(r.quantity),0) remaining_quantity FROM sale_items i JOIN shipment_items si ON si.id=i.shipment_item_id JOIN products p ON p.id=si.product_id LEFT JOIN sale_return_items r ON r.sale_item_id=i.id WHERE i.sale_id=? GROUP BY i.id HAVING i.quantity-COALESCE(SUM(r.quantity),0)>0 ORDER BY p.name", [saleId]);
  return result.values ?? [];
}

/** تعرض بنود المخزون المتاحة للتسوية مع بيانات المنتج والمورد والشحنة. */
export async function listStockAdjustableItems() {
  const db = await initializeDatabase();
  const result = await db.query("SELECT i.id, p.name product_name, p.unit_name, u.name supplier_name, s.reference_no, i.available_quantity FROM shipment_items i JOIN shipments s ON s.id=i.shipment_id JOIN suppliers u ON u.id=s.supplier_id JOIN products p ON p.id=i.product_id WHERE i.available_quantity>0 AND s.status='open' ORDER BY s.received_at,p.name");
  return result.values ?? [];
}
