import test from "node:test";
import assert from "node:assert/strict";
import { validateSale } from "../src/data/sales-validation.js";

const validSale = () => ({
  sold_at: "2026-12-10",
  sale_type: "cash",
  financial_account_id: "cash-1",
  broker_id: "broker-1",
  items: [{
    shipment_item_id: "stock-1",
    quantity: 2,
    unit_price_minor: 1500,
    market_commission_minor: 50,
    broker_commission_minor: 25
  }]
});

test("يقبل فاتورة نقدية صحيحة", () => assert.equal(validateSale(validSale()).valid, true));
test("يشترط عميلاً للبيع الآجل", () => {
  const sale = validSale(); sale.sale_type = "credit";
  assert.equal(validateSale(sale).valid, false);
  sale.customer_id = "customer-1";
  assert.equal(validateSale(sale).valid, true);
});
test("يرفض تكرار بند المخزون", () => {
  const sale = validSale(); sale.items.push({ ...sale.items[0] });
  assert.equal(validateSale(sale).valid, false);
});
test("يرفض كمية أو سعر غير صحيح", () => {
  const sale = validSale(); sale.items[0].quantity = 0;
  assert.equal(validateSale(sale).valid, false);
  sale.items[0].quantity = 1; sale.items[0].unit_price_minor = 1.5;
  assert.equal(validateSale(sale).valid, false);
});
test("يرفض عمولة سالبة أو قيمة مالية تتجاوز النطاق الآمن", () => {
  const sale = validSale(); sale.items[0].market_commission_minor = -1;
  assert.equal(validateSale(sale).valid, false);
  sale.items[0].market_commission_minor = Number.MAX_SAFE_INTEGER;
  assert.equal(validateSale(sale).valid, false);
});
