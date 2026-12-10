import test from "node:test";
import assert from "node:assert/strict";
import { isValidISODate } from "../src/data/date-validation.js";

test("يقبل التواريخ الصحيحة والسنة الكبيسة", () => {
  assert.equal(isValidISODate("2026-12-10"), true);
  assert.equal(isValidISODate("2024-02-29"), true);
});

test("يرفض الأيام غير الموجودة والسنوات غير الكبيسة", () => {
  assert.equal(isValidISODate("2026-02-29"), false);
  assert.equal(isValidISODate("2024-02-30"), false);
  assert.equal(isValidISODate("2026-04-31"), false);
});

test("يرفض الصيغ الناقصة والأشهر والأيام خارج النطاق", () => {
  for (const value of ["", "2026-2-01", "2026-13-01", "2026-00-10", "2026-01-00", "0000-01-01"]) {
    assert.equal(isValidISODate(value), false);
  }
});
