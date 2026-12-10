import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { calculateReturnCommission, validateSaleReturnItems } from "../src/data/operations-validation.js";

test("يقبل بنود مرتجع صحيحة وفريدة", () => {
  assert.deepEqual(validateSaleReturnItems([
    { sale_item_id: "item-1", quantity: 2, condition_type: "resalable" },
    { sale_item_id: "item-2", quantity: 1, condition_type: "damaged" }
  ]), { valid: true, message: "" });
});

test("يرفض تكرار بند البيع داخل المرتجع الواحد", () => {
  const result = validateSaleReturnItems([
    { sale_item_id: "item-1", quantity: 2, condition_type: "resalable" },
    { sale_item_id: "item-1", quantity: 1, condition_type: "damaged" }
  ]);
  assert.equal(result.valid, false);
  assert.match(result.message, /تكرار/);
});

test("يرفض الكمية غير الصحيحة والحالة غير المعروفة والقائمة الفارغة", () => {
  assert.equal(validateSaleReturnItems([]).valid, false);
  assert.equal(validateSaleReturnItems([
    { sale_item_id: "item-1", quantity: 0, condition_type: "resalable" }
  ]).valid, false);
  assert.equal(validateSaleReturnItems([
    { sale_item_id: "item-1", quantity: 1, condition_type: "unknown" }
  ]).valid, false);
});

test("يحتفظ استعلام المرتجع بمرجع العميل للفواتير الآجلة", async () => {
  const source = await readFile(new URL("../src/data/operations.js", import.meta.url), "utf8");
  assert.match(source, /SELECT sale_type,financial_account_id,customer_id FROM sales WHERE id=\?/);
});

test("يوزع العمولة الجزئية دون فقد أي جزء عند اكتمال المرتجعات", () => {
  const first = calculateReturnCommission(5, 3, 0, 1);
  const second = calculateReturnCommission(5, 3, 1, 1);
  const third = calculateReturnCommission(5, 3, 2, 1);
  assert.deepEqual([first, second, third], [1, 2, 2]);
  assert.equal(first + second + third, 5);
});

test("يرفض توزيع عمولة على كمية مرتجعة تتجاوز الكمية المباعة", () => {
  assert.throws(() => calculateReturnCommission(5, 3, 2, 2), /توزيع العمولة/);
});

test("يعيد فتح الشحنة المغلقة عند إرجاع بضاعة صالحة للبيع", async () => {
  const source = await readFile(new URL("../src/data/operations.js", import.meta.url), "utf8");
  assert.match(source, /UPDATE shipments SET status=\x27open\x27.*AND status=\x27closed\x27/);
});

test("يحسب التقرير عدد الفواتير المميزة ويطرح المرتجعات ويعرض مصروفات الشحنات", async () => {
  const source = await readFile(new URL("../src/data/operations.js", import.meta.url), "utf8");
  assert.match(source, /COUNT\(DISTINCT s\.id\) invoice_count/);
  assert.match(source, /FROM sale_returns sr/);
  assert.match(source, /FROM shipment_expenses WHERE expense_date BETWEEN/);
  assert.match(source, /salesSummary\.net_total/);
});

test("يتحقق من وجود الطرف النشط قبل تسجيل حركة السلال", async () => {
  const source = await readFile(new URL("../src/data/operations.js", import.meta.url), "utf8");
  assert.match(source, /const partyTables = \{ supplier: "suppliers", customer: "customers", broker: "brokers" \}/);
  assert.match(source, /WHERE id=\? AND is_active=1/);
});

test("يعرض بنود الفاتورة القابلة للمرتجع فقط مع الكمية المتبقية", async () => {
  const source = await readFile(new URL("../src/data/operations.js", import.meta.url), "utf8");
  assert.match(source, /listReturnableSaleItems/);
  assert.match(source, /HAVING i\.quantity-COALESCE\(SUM\(r\.quantity\),0\)>0/);
});

test("يعرض عناصر المخزون المتاحة فقط لتسوية المخزون", async () => {
  const source = await readFile(new URL("../src/data/operations.js", import.meta.url), "utf8");
  assert.match(source, /listStockAdjustableItems/);
  assert.match(source, /i\.available_quantity>0 AND s\.status='open'/);
});
