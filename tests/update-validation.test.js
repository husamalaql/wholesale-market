import test from "node:test";
import assert from "node:assert/strict";
import { isValidUpdateVersion } from "../src/platform/update-validation.js";

test("يقبل أرقام OTA الرباعية الصحيحة", () => {
  for (const version of ["1.0.1.1", "1.0.1.9", "12.34.56.789"]) {
    assert.equal(isValidUpdateVersion(version), true);
  }
});

test("يرفض رقم الإصدار الناقص أو غير الرقمي", () => {
  for (const version of ["1.0.1", "1.0.1.x", "1.0.1.1.5", "\\d.0.1.1", ""]) {
    assert.equal(isValidUpdateVersion(version), false);
  }
});

test("يعتمد فحص البيان على مدقق رقم الإصدار المشترك", async () => {
  const { readFile } = await import("node:fs/promises");
  const source = await readFile(new URL("../src/platform/update-service.js", import.meta.url), "utf8");
  assert.match(source, /isValidUpdateVersion\(manifest\.version\)/);
});
