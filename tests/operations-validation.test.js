import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { validateSaleReturnItems } from "../src/data/operations-validation.js";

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
