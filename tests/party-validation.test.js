import test from "node:test";
import assert from "node:assert/strict";
import { validateParty } from "../src/data/party-validation.js";

test("يرفض السجل دون اسم", () => {
  assert.equal(validateParty("suppliers", { name: " " }).valid, false);
});

test("يقبل مورداً مع رصيد افتتاحي صحيح", () => {
  assert.equal(validateParty("suppliers", { name: "مورد تجريبي", opening_balance_minor: 250 }).valid, true);
});

test("يرفض الرصيد السالب أو الكسري", () => {
  assert.equal(validateParty("customers", { name: "عميل", credit_limit_minor: -1 }).valid, false);
  assert.equal(validateParty("customers", { name: "عميل", credit_limit_minor: 1.5 }).valid, false);
});

test("يشترط وحدة بيع للمنتج", () => {
  assert.equal(validateParty("products", { name: "أرز", unit_name: "" }).valid, false);
  assert.equal(validateParty("products", { name: "أرز", unit_name: "كيس" }).valid, true);
});

import { getPartySaveFields } from "../src/data/party-validation.js";

test("يحافظ تعديل المورد على الرصيد الافتتاحي غير المعروض", () => {
  assert.deepEqual(getPartySaveFields("suppliers", { name: "مورد معدل", phone: "", address: "" }, true), ["name", "phone", "address"]);
});

test("يحافظ تعديل العميل على حد الائتمان غير المعروض", () => {
  assert.deepEqual(getPartySaveFields("customers", { name: "عميل معدل", phone: "", address: "" }, true), ["name", "phone", "address"]);
});

test("يشمل إنشاء المورد حقول الرصيد الافتراضية", () => {
  assert.deepEqual(getPartySaveFields("suppliers", { name: "مورد جديد" }, false), ["name", "phone", "address", "opening_balance_minor"]);
});
