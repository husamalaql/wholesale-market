import { isValidISODate } from "./date-validation.js";
import { initializeDatabase } from "../storage/database.js";
import { validateJournalLines, validateMoneyMovement } from "./finance-validation.js";

const uid = () => crypto.randomUUID();


/** يتحقق من التاريخ والمبلغ قبل تسجيل أي حركة مالية. */
function validateMovement(data) {
  if (!validateMoneyMovement(data.date, data.amount_minor)) throw new Error("التاريخ أو المبلغ غير صحيح.");
}

/** ينشئ قيداً يومياً متوازناً داخل معاملة ذرية. */
export async function postJournalEntry(db, { date, description, sourceType, sourceId, lines }) {
  if (!isValidISODate(date)) throw new Error("بيانات القيد غير مكتملة.");
  if (!validateJournalLines(lines).valid) throw new Error("القيد غير متوازن أو يحتوي أطرافاً غير صحيحة.");
  const id = uid();
  const entryNo = `J-${Date.now()}-${id.slice(0, 6).toUpperCase()}`;
  await db.run(
    "INSERT INTO journal_entries(id,entry_no,entry_date,description,source_type,source_id,status) VALUES(?,?,?,?,?,?,'posted')",
    [id, entryNo, date, String(description).trim(), sourceType ?? null, sourceId ?? null]
  );
  for (const line of lines) {
    await db.run(
      "INSERT INTO journal_lines(id,journal_entry_id,account_id,debit_minor,credit_minor) VALUES(?,?,?,?,?)",
      [uid(), id, line.account_id, Number(line.debit_minor ?? 0), Number(line.credit_minor ?? 0)]
    );
  }
  return { id, entry_no: entryNo };
}

/** يعرض الحسابات المالية النشطة مع رصيدها المحسوب من القيود المرحلة. */
export async function listFinancialAccounts() {
  const db = await initializeDatabase();
  const result = await db.query(`
    SELECT f.*, COALESCE(SUM(CASE WHEN e.id IS NOT NULL THEN j.debit_minor-j.credit_minor ELSE 0 END),0) balance_minor
    FROM financial_accounts f LEFT JOIN journal_lines j ON j.account_id=f.id
    LEFT JOIN journal_entries e ON e.id=j.journal_entry_id AND e.status='posted'
    WHERE f.is_active=1 GROUP BY f.id ORDER BY f.name
  `);
  return result.values ?? [];
}

/** ينشئ حساباً مالياً ويربطه بحساب أصول في دليل الحسابات. */
export async function createFinancialAccount(data) {
  const name = String(data.name ?? "").trim();
  const currency = String(data.currency_code ?? "YER").trim().toUpperCase();
  if (!name || !["cashbox", "bank", "exchange", "wallet", "network"].includes(data.account_type)) {
    throw new Error("اسم الحساب ونوعه مطلوبان.");
  }
  if (!/^[A-Z]{3}$/.test(currency)) throw new Error("رمز العملة يجب أن يتكون من ثلاثة أحرف.");
  const db = await initializeDatabase(), id = uid();
  await db.execute("BEGIN IMMEDIATE;");
  try {
    await db.run("INSERT INTO ledger_accounts(id,code,name,account_type,is_system) VALUES(?,?,?,?,0)",
      [id, `FA-${id}`, name, "asset"]);
    await db.run("INSERT INTO financial_accounts(id,name,account_type,currency_code,ledger_account_id) VALUES(?,?,?,?,?)",
      [id, name, data.account_type, currency, id]);
    await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'insert','financial_account',?)", [uid(), id]);
    await db.execute("COMMIT;");
    return id;
  } catch (error) {
    await db.execute("ROLLBACK;");
    throw error;
  }
}

/** يسجل حركة مالية عامة بقيد مدين ودائن متوازن. */
async function saveMovement({ table, values, date, description, sourceType, lines, auditType, partyEffect }) {
  const allowedTables = new Set(["customer_receipts", "supplier_settlements", "supplier_advances", "market_expenses", "shipment_expenses", "account_transfers"]);
  if (!allowedTables.has(table)) throw new Error("نوع الحركة المالية غير مدعوم.");
  const db = await initializeDatabase(), id = uid();
  await db.execute("BEGIN IMMEDIATE;");
  try {
    const accountIds = [...new Set(lines.map(x => x.account_id))];
    for (const accountId of accountIds) {
      const exists = await db.query("SELECT id FROM ledger_accounts WHERE id=? AND is_active=1 UNION SELECT id FROM financial_accounts WHERE id=? AND is_active=1", [accountId, accountId]);
      if (!exists.values?.length) throw new Error("الحساب المالي غير موجود أو معطل.");
    }
    const journal = await postJournalEntry(db, {
      date, description, sourceType, sourceId: id, lines
    });
    const columns = ["id", ...Object.keys(values), "journal_entry_id"];
    const params = [id, ...Object.values(values), journal.id];
    await db.run(
      `INSERT INTO ${table}(${columns.join(",")}) VALUES(${columns.map(() => "?").join(",")})`,
      params
    );
    if (partyEffect) {
      await db.run(
        "INSERT INTO party_ledger_entries(id,party_type,party_id,entry_date,debit_minor,credit_minor,source_type,source_id,journal_entry_id) VALUES(?,?,?,?,?,?,?,?,?)",
        [uid(),partyEffect.party_type,partyEffect.party_id,date,partyEffect.debit_minor??0,partyEffect.credit_minor??0,sourceType,id,journal.id]
      );
    }
    await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'insert',?,?)", [uid(), auditType, id]);
    await db.execute("COMMIT;");
    return { id, journal_entry_id: journal.id, entry_no: journal.entry_no };
  } catch (error) {
    await db.execute("ROLLBACK;");
    throw error;
  }
}

/** يسجل قبضاً من عميل ويخفض ذمته المدينة. */
export async function recordCustomerReceipt(data) {
  validateMovement(data);
  if (!data.customer_id || !data.financial_account_id) throw new Error("اختر العميل والحساب المالي.");
  return saveMovement({
    table: "customer_receipts",
    values: { customer_id: data.customer_id, financial_account_id: data.financial_account_id, amount_minor: Number(data.amount_minor), receipt_date: data.date, notes: data.notes || null },
    date: data.date, description: "قبض من عميل", sourceType: "customer_receipt", auditType: "customer_receipt",
    lines: [{ account_id: data.financial_account_id, debit_minor: Number(data.amount_minor) }, { account_id: "SYS-CUSTOMER-AR", credit_minor: Number(data.amount_minor) }],
    partyEffect: {party_type:"customer",party_id:data.customer_id,credit_minor:Number(data.amount_minor)}
  });
}

/** يسجل دفعة للمورد ويخفض مستحقاته. */
export async function recordSupplierPayment(data) {
  validateMovement(data);
  if (!data.supplier_id || !data.financial_account_id) throw new Error("اختر المورد والحساب المالي.");
  return saveMovement({
    table: "supplier_settlements",
    values: { supplier_id: data.supplier_id, financial_account_id: data.financial_account_id, amount_minor: Number(data.amount_minor), settlement_date: data.date, notes: data.notes || null },
    date: data.date, description: "تسوية مستحقات مورد", sourceType: "supplier_settlement", auditType: "supplier_settlement",
    lines: [{ account_id: "SYS-SUPPLIER-AP", debit_minor: Number(data.amount_minor) }, { account_id: data.financial_account_id, credit_minor: Number(data.amount_minor) }],
    partyEffect: {party_type:"supplier",party_id:data.supplier_id,debit_minor:Number(data.amount_minor)}
  });
}

/** يسجل سلفة للمورد كذمة مدينة منفصلة عن المصروفات. */
export async function recordSupplierAdvance(data) {
  validateMovement(data);
  if (!data.supplier_id || !data.financial_account_id) throw new Error("اختر المورد والحساب المالي.");
  return saveMovement({
    table: "supplier_advances",
    values: { supplier_id: data.supplier_id, financial_account_id: data.financial_account_id, amount_minor: Number(data.amount_minor), advance_date: data.date, notes: data.notes || null },
    date: data.date, description: "سلفة مورد", sourceType: "supplier_advance", auditType: "supplier_advance",
    lines: [{ account_id: "SYS-SUPPLIER-ADVANCES", debit_minor: Number(data.amount_minor) }, { account_id: data.financial_account_id, credit_minor: Number(data.amount_minor) }],
    partyEffect: {party_type:"supplier",party_id:data.supplier_id,debit_minor:Number(data.amount_minor)}
  });
}

/** يسجل مصروفاً عاماً للسوق ولا يخلطه بمصروفات الشحنات. */
export async function recordMarketExpense(data) {
  validateMovement(data);
  if (!data.financial_account_id || !String(data.expense_type ?? "").trim()) throw new Error("حدد نوع المصروف والحساب المالي.");
  return saveMovement({
    table: "market_expenses",
    values: { financial_account_id: data.financial_account_id, amount_minor: Number(data.amount_minor), expense_type: data.expense_type.trim(), expense_date: data.date, notes: data.notes || null },
    date: data.date, description: `مصروف سوق: ${data.expense_type}`, sourceType: "market_expense", auditType: "market_expense",
    lines: [{ account_id: "SYS-MARKET-EXPENSE", debit_minor: Number(data.amount_minor) }, { account_id: data.financial_account_id, credit_minor: Number(data.amount_minor) }]
  });
}

/** يسجل مصروفاً خاصاً بشحنة ويخصمه من مستحق المورد. */
export async function recordShipmentExpense(data) {
  validateMovement(data);
  if (!data.shipment_id || !data.financial_account_id || !String(data.expense_type ?? "").trim()) throw new Error("حدد الشحنة ونوع المصروف والحساب المالي.");
  const db = await initializeDatabase();
  const shipment = await db.query("SELECT id,supplier_id FROM shipments WHERE id=? AND status<>'closed'", [data.shipment_id]);
  if (!shipment.values?.length) throw new Error("الشحنة غير موجودة أو مغلقة.");
  return saveMovement({
    table: "shipment_expenses",
    values: { shipment_id: data.shipment_id, financial_account_id: data.financial_account_id, amount_minor: Number(data.amount_minor), expense_type: data.expense_type.trim(), expense_date: data.date, notes: data.notes || null },
    date: data.date, description: `مصروف شحنة: ${data.expense_type}`, sourceType: "shipment_expense", auditType: "shipment_expense",
    lines: [{ account_id: "SYS-SUPPLIER-AP", debit_minor: Number(data.amount_minor) }, { account_id: data.financial_account_id, credit_minor: Number(data.amount_minor) }],
    partyEffect: {party_type:"supplier",party_id:shipment.values[0].supplier_id,debit_minor:Number(data.amount_minor)}
  });
}

/** ينقل مبلغاً بين حسابين دون تسجيل إيراد أو مصروف. */
export async function transferBetweenAccounts(data) {
  validateMovement(data);
  if (!data.source_account_id || !data.destination_account_id || data.source_account_id === data.destination_account_id) {
    throw new Error("اختر حسابين مختلفين للتحويل.");
  }
  return saveMovement({
    table: "account_transfers",
    values: { source_account_id: data.source_account_id, destination_account_id: data.destination_account_id, amount_minor: Number(data.amount_minor), transfer_date: data.date, notes: data.notes || null },
    date: data.date, description: "تحويل بين حسابين", sourceType: "account_transfer", auditType: "account_transfer",
    lines: [{ account_id: data.destination_account_id, debit_minor: Number(data.amount_minor) }, { account_id: data.source_account_id, credit_minor: Number(data.amount_minor) }]
  });
}

/** يعرض القيود المرحلة مرتبة من الأحدث مع مجموع المدين والدائن. */
export async function listJournalEntries() {
  const db = await initializeDatabase();
  const result = await db.query(`
    SELECT e.*, COALESCE(SUM(l.debit_minor),0) debit_total,
      COALESCE(SUM(l.credit_minor),0) credit_total, COUNT(l.id) line_count
    FROM journal_entries e LEFT JOIN journal_lines l ON l.journal_entry_id=e.id
    GROUP BY e.id ORDER BY e.entry_date DESC,e.created_at DESC
  `);
  return result.values ?? [];
}

/** يعرض ملخص الذمم والمصروفات والأرصدة ضمن فترة محددة. */
export async function getFinancialSummary(from, to) {
  if (!isValidISODate(from) || !isValidISODate(to) || from > to) throw new Error("الفترة الزمنية غير صحيحة.");
  const db = await initializeDatabase();
  const result = await db.query(`
    SELECT
      (SELECT COALESCE(SUM(debit_minor-credit_minor),0) FROM journal_lines l JOIN journal_entries e ON e.id=l.journal_entry_id WHERE l.account_id='SYS-CUSTOMER-AR' AND e.status='posted') customer_receivables,
      (SELECT COALESCE(SUM(credit_minor-debit_minor),0) FROM journal_lines l JOIN journal_entries e ON e.id=l.journal_entry_id WHERE l.account_id='SYS-SUPPLIER-AP' AND e.status='posted') supplier_payables,
      (SELECT COALESCE(SUM(debit_minor-credit_minor),0) FROM journal_lines l JOIN journal_entries e ON e.id=l.journal_entry_id WHERE l.account_id='SYS-SUPPLIER-ADVANCES' AND e.status='posted') supplier_advances,
      (SELECT COALESCE(SUM(debit_minor),0) FROM journal_lines l JOIN journal_entries e ON e.id=l.journal_entry_id WHERE l.account_id='SYS-MARKET-EXPENSE' AND e.status='posted' AND e.entry_date BETWEEN ? AND ?) market_expenses,
      (SELECT COALESCE(SUM(credit_minor-debit_minor),0) FROM journal_lines l JOIN journal_entries e ON e.id=l.journal_entry_id WHERE l.account_id='SYS-MARKET-COMMISSION' AND e.status='posted' AND e.entry_date BETWEEN ? AND ?) market_commissions
  `, [from, to, from, to]);
  return result.values?.[0] ?? {};
}


/** يعرض كشف حساب تفصيلياً لطرف واحد مع رصيد افتتاحي وحركة الفترة. */
export async function getPartyStatement(partyType,partyId,from,to) {
  if(!["supplier","customer","broker"].includes(partyType)||!partyId||
    !isValidISODate(from)||!isValidISODate(to)||from>to) throw new Error("بيانات كشف الحساب غير صحيحة.");
  const db=await initializeDatabase();
  const partyTables={supplier:"suppliers",customer:"customers",broker:"brokers"};
  const party=await db.query(`SELECT id FROM ${partyTables[partyType]} WHERE id=? AND is_active=1`,[partyId]);
  if(!party.values?.length)throw new Error("الطرف غير موجود أو معطل.");
  let opening=0;
  if(partyType==="supplier") {
    const p=await db.query("SELECT opening_balance_minor FROM suppliers WHERE id=?",[partyId]);
    opening=Number(p.values?.[0]?.opening_balance_minor??0);
  }
  const prior=await db.query("SELECT COALESCE(SUM(debit_minor),0) debit,COALESCE(SUM(credit_minor),0) credit FROM party_ledger_entries WHERE party_type=? AND party_id=? AND entry_date<?",[partyType,partyId,from]);
  const reverse=partyType==="customer"?1:-1;
  const openingBalance=opening+(Number(prior.values?.[0]?.debit??0)-Number(prior.values?.[0]?.credit??0))*reverse;
  const r=await db.query(`
    SELECT entry_date,source_type,source_id,debit_minor,credit_minor,
      SUM(debit_minor-credit_minor) OVER(ORDER BY entry_date,created_at,id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) running_balance
    FROM party_ledger_entries
    WHERE party_type=? AND party_id=? AND entry_date BETWEEN ? AND ?
    ORDER BY entry_date,created_at,id
  `,[partyType,partyId,from,to]);
  const entries=(r.values??[]).map(row=>({...row,running_balance:openingBalance+(Number(row.running_balance)*reverse)}));
  return {opening_balance_minor:openingBalance,entries,closing_balance_minor:entries.length?entries[entries.length-1].running_balance:openingBalance};
}

/** يعرض أرصدة الموردين والعملاء والدلالين من دفاترهم الفرعية. */
export async function listPartyBalances() {
  const db=await initializeDatabase();
  const r=await db.query(`
    SELECT 'supplier' party_type,s.id party_id,s.name party_name,
      s.opening_balance_minor+COALESCE(SUM(l.credit_minor-l.debit_minor),0) balance_minor
    FROM suppliers s LEFT JOIN party_ledger_entries l ON l.party_type='supplier' AND l.party_id=s.id
    WHERE s.is_active=1 GROUP BY s.id
    UNION ALL
    SELECT 'customer',c.id,c.name,COALESCE(SUM(l.debit_minor-l.credit_minor),0)
    FROM customers c LEFT JOIN party_ledger_entries l ON l.party_type='customer' AND l.party_id=c.id
    WHERE c.is_active=1 GROUP BY c.id
    UNION ALL
    SELECT 'broker',b.id,b.name,COALESCE(SUM(l.credit_minor-l.debit_minor),0)
    FROM brokers b LEFT JOIN party_ledger_entries l ON l.party_type='broker' AND l.party_id=b.id
    WHERE b.is_active=1 GROUP BY b.id
    ORDER BY party_name
  `);
  return r.values??[];
}
