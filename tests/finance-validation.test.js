import test from "node:test";
import assert from "node:assert/strict";
import { validateJournalLines, validateMoneyMovement } from "../src/data/finance-validation.js";

test("يقبل القيد المتوازن",()=>{
  assert.deepEqual(validateJournalLines([{account_id:"a",debit_minor:500},{account_id:"b",credit_minor:500}]),{valid:true,total:500});
});
test("يرفض القيد غير المتوازن",()=>{
  assert.equal(validateJournalLines([{account_id:"a",debit_minor:500},{account_id:"b",credit_minor:499}]).valid,false);
});
test("يرفض الطرف الذي يجمع المدين والدائن أو المبلغ الكسري",()=>{
  assert.equal(validateJournalLines([{debit_minor:10,credit_minor:10},{debit_minor:10}]).valid,false);
  assert.equal(validateJournalLines([{debit_minor:1.5},{credit_minor:1.5}]).valid,false);
});
test("يتحقق من التاريخ والمبلغ",()=>{
  assert.equal(validateMoneyMovement("2026-12-10",100),true);
  assert.equal(validateMoneyMovement("bad",100),false);
  assert.equal(validateMoneyMovement("2026-12-10",0),false);
  assert.equal(validateMoneyMovement("2026-12-10",1.2),false);
});

import { readFile } from "node:fs/promises";

test("يبني إدخال الحركات المالية باسم الجدول الفعلي مع قائمة سماح", async () => {
  const source = await readFile(new URL("../src/data/finance.js", import.meta.url), "utf8");
  assert.ok(source.includes('const allowedTables = new Set(["customer_receipts", "supplier_settlements", "supplier_advances", "market_expenses", "shipment_expenses", "account_transfers"]); '.trimEnd()));
  const insertPrefix = "`INSERT INTO ${" + "table}(";
  assert.ok(source.includes(insertPrefix));
  const escapedTable = "\\" + "${table}";
  assert.ok(!source.includes(escapedTable));
});

test("يحسب رصيد الحساب من القيود المرحلة فقط", async () => {
  const source = await readFile(new URL("../src/data/finance.js", import.meta.url), "utf8");
  assert.match(source, /SUM\(CASE WHEN e\.id IS NOT NULL THEN j\.debit_minor-j\.credit_minor ELSE 0 END\)/);
});

test("يستخدم كشف حساب الطرف مدقق التاريخ المشترك", async () => {
  const source = await readFile(new URL("../src/data/finance.js", import.meta.url), "utf8");
  assert.match(source, /!isValidISODate\(from\)\|\|!isValidISODate\(to\)\|\|from>to/);
  assert.doesNotMatch(source, /datePattern/);
});

test("يطرح قيود عكس عمولة السوق عند حساب صافي العمولة", async () => {
  const source = await readFile(new URL("../src/data/finance.js", import.meta.url), "utf8");
  assert.match(source, /SUM\(credit_minor-debit_minor\).*SYS-MARKET-COMMISSION/);
});

test("تعرض واجهة الحسابات كشف حساب للمورد والعميل والدلال", async () => {
  const source = await readFile(new URL("../src/finance-ui.js", import.meta.url), "utf8");
  assert.match(source, /getPartyStatement/);
  assert.match(source, /type==="supplier"\?"suppliers":type==="customer"\?"customers":"brokers"/);
  assert.match(source, /statement-run/);
});

test("يربط نموذج المرتجع بالفواتير وبنودها بدلاً من طلب المعرفات يدوياً", async () => {
  const source = await readFile(new URL("../src/finance-ui.js", import.meta.url), "utf8");
  assert.match(source, /listSales\(\)/);
  assert.match(source, /listReturnableSaleItems/);
  assert.match(source, /elements\.sale_id\.addEventListener\("change",loadReturnableItems\)/);
});

test("يتحقق كشف الحساب من وجود الطرف ونشاطه قبل قراءة الدفتر", async () => {
  const source = await readFile(new URL("../src/data/finance.js", import.meta.url), "utf8");
  assert.match(source, /partyTables=\{supplier:"suppliers",customer:"customers",broker:"brokers"\}/);
  assert.match(source, /الطرف غير موجود أو معطل/);
});

test("يعرض نموذج تسوية المخزون المنتجات المتاحة بدلاً من طلب المعرف", async () => {
  const source = await readFile(new URL("../src/finance-ui.js", import.meta.url), "utf8");
  assert.match(source, /listStockAdjustableItems\(\)/);
  assert.match(source, /stockForm\.elements\.shipment_item_id/);
});
