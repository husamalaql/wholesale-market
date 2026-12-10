import test from "node:test";
import assert from "node:assert/strict";
import { migrations } from "../src/storage/migrations.js";

test("تحتوي قاعدة البيانات على ترقية أولى مرتبة", () => {
  assert.equal(migrations[0].version, 1);
  assert.ok(migrations[0].sql.includes("CREATE TABLE IF NOT EXISTS suppliers"));
  assert.ok(migrations[0].sql.includes("CREATE TABLE IF NOT EXISTS sync_outbox"));
});

test("تمنع قيود اليومية أن يكون السطر مديناً ودائناً معاً", () => {
  const sql = migrations[0].sql;
  assert.ok(sql.includes("debit_minor > 0 AND credit_minor = 0"));
  assert.ok(sql.includes("credit_minor > 0 AND debit_minor = 0"));
});

test("تربط بنود البيع ببنود الشحنات", () => {
  const sql = migrations[0].sql;
  assert.ok(sql.includes("shipment_item_id TEXT NOT NULL REFERENCES shipment_items(id)"));
});
