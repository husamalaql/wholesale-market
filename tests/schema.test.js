import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import {migrations} from "../src/storage/migrations.js";
test("تحتوي قاعدة البيانات على ترقية أولى",()=>{assert.equal(migrations[0].version,1);assert.ok(migrations[0].sql.includes("CREATE TABLE IF NOT EXISTS suppliers"));});
test("ترقية الشحنات تضيف فهارس دون إعادة إنشاء البيانات",()=>{assert.equal(migrations[1].version,2);assert.ok(migrations[1].sql.includes("idx_shipments_received_at"));});
test("قيود اليومية تمنع الجمع بين المدين والدائن",()=>{const s=migrations[0].sql;assert.ok(s.includes("debit_minor > 0 AND credit_minor = 0"));assert.ok(s.includes("credit_minor > 0 AND debit_minor = 0"));});
test("بنود البيع مرتبطة ببنود الشحنات",()=>assert.ok(migrations[0].sql.includes("shipment_item_id TEXT NOT NULL REFERENCES shipment_items(id)")));
test("وظائف الشحنات تمنع تكرار المنتج والتعديل بعد البيع",async()=>{const s=await readFile(new URL("../src/data/shipments.js",import.meta.url),"utf8");assert.match(s,/لا يمكن تكرار المنتج/);assert.match(s,/لا يمكن تعديل الشحنة بعد تسجيل مبيعات عليها/);});

test("طبقة المبيعات تتحقق من البيانات وتخصم المخزون داخل معاملة",async()=>{const s=await readFile(new URL("../src/data/sales.js",import.meta.url),"utf8");assert.match(s,/BEGIN IMMEDIATE/);assert.match(s,/ROLLBACK/);assert.ok(s.includes("available_quantity=available_quantity-?"));assert.match(s,/startingQuantities/);});
test("واجهة المبيعات مرتبطة بالوحدة الرئيسية",async()=>{const s=await readFile(new URL("../src/main.js",import.meta.url),"utf8");assert.match(s,/initializeSalesScreen/);});

test("ترقية الحسابات والعمليات تنشئ الجداول المالية والأمانات والمرتجعات",()=>{
  assert.equal(migrations[2].version,3);
  for(const table of ["ledger_accounts","shipment_expenses","market_expenses","supplier_advances","supplier_settlements","customer_receipts","account_transfers","basket_movements","sale_returns","sale_return_items","stock_adjustments","sync_conflicts"]) {
    assert.ok(migrations[2].sql.includes("CREATE TABLE IF NOT EXISTS "+table));
  }
});
test("تهيئة قاعدة البيانات تستخدم آخر إصدار للمخطط",async()=>{
  const source=await readFile(new URL("../src/storage/database.js",import.meta.url),"utf8");
  assert.match(source,/DATABASE_VERSION = 6/);
});

test("ترقية دفتر الأطراف تنشئ قيود الموردين والعملاء والدلالين",()=>{
  assert.equal(migrations[3].version,4);
  assert.ok(migrations[3].sql.includes("CREATE TABLE IF NOT EXISTS party_ledger_entries"));
});

test("ترقية المصادقة تنشئ حسابات المستخدمين وربط الجهاز بحساب واحد",()=>{
  assert.equal(migrations[4].version,5);
  for(const role of ["manager","broker","cashier"]) assert.ok(migrations[4].sql.includes("'" + role + "'"));
  assert.ok(migrations[4].sql.includes("CREATE TABLE IF NOT EXISTS app_device_auth"));
});
test("المصادقة تستخدم اشتقاق كلمة المرور وتقييد المحاولات",async()=>{
  const source=await readFile(new URL("../src/auth/auth-service.js",import.meta.url),"utf8");
  assert.match(source,/PBKDF2/);
  assert.match(source,/password_iterations/);
  assert.match(source,/failed_attempts/);
  assert.match(source,/locked_until/);
});
test("واجهة التطبيق تشترط المصادقة قبل إظهار لوحة الإدارة",async()=>{
  const source=await readFile(new URL("../src/main.js",import.meta.url),"utf8");
  assert.match(source,/initializeAuthScreen/);
});
test("خدمة التحديث تتحقق من إصدار OTA وبصمة الحزمة",async()=>{
  const source=await readFile(new URL("../src/platform/update-service.js",import.meta.url),"utf8");
  assert.match(source,/SHA|checksum/);
  assert.match(source,/minAppVersion/);
  assert.match(source,/setNextBundle/);
});

test("ترقية تسجيل الأجهزة تضيف حالة الربط ورمز جلسة",()=>{
  assert.equal(migrations[5].version,6);
  assert.ok(migrations[5].sql.includes("CREATE TABLE IF NOT EXISTS app_device_pairings"));
  assert.ok(migrations[5].sql.includes("session_token TEXT NOT NULL"));
});
test("خدمة الربط تستخدم تحدي HMAC وتشفير AES-GCM",async()=>{
  const source=await readFile(new URL("../src/sync/pairing-service.js",import.meta.url),"utf8");
  assert.ok(source.includes("HMAC"));
  assert.ok(source.includes("AES-GCM"));
  assert.ok(source.includes("/pair/challenge"));
  assert.ok(source.includes("/pair/register"));
});

test("تحمي الشحنة من حذف بنود مخزون مرتبطة بتسويات سابقة", async () => {
  const source = await readFile(new URL("../src/data/shipments.js", import.meta.url), "utf8");
  assert.match(source, /FROM stock_adjustments a JOIN shipment_items i ON i.id=a.shipment_item_id WHERE i.shipment_id=\?/);
});


test("إنشاء الحسابات يقبل كلمات مرور بأي طول غير فارغ دون قيد لغوي",async()=>{
  const auth=await readFile(new URL("../src/auth/auth-service.js",import.meta.url),"utf8");
  const screen=await readFile(new URL("../src/ui/auth-screen.js",import.meta.url),"utf8");
  assert.ok(auth.includes("!normalized.password"));
  assert.ok(auth.includes("!password || ![\"broker\", \"cashier\"]"));
  assert.ok(!auth.includes("password.length < 6"));
  assert.match(screen,/makeField\("password", "كلمة المرور", "password"\)/);
  assert.match(screen,/makeField\("confirm_password", "تأكيد كلمة المرور", "password"\)/);
  const managerSetupStart = screen.indexOf('if (state.needsManagerSetup) {');
  const managerSetupEnd = screen.indexOf('if (!state.registered) {', managerSetupStart);
  assert.ok(managerSetupStart >= 0 && managerSetupEnd > managerSetupStart);
  const managerSetup = screen.slice(managerSetupStart, managerSetupEnd);
  assert.match(managerSetup,/makeField\("password", "كلمة المرور", "password"\)/);
  assert.match(managerSetup,/makeField\("confirm_password", "تأكيد كلمة المرور", "password"\)/);
  assert.doesNotMatch(managerSetup,/makeField\("(?:password|confirm_password)".*?,\s*6\)/);
});


test("جميع واجهات إنشاء الحسابات وتسجيل الدخول تقبل كلمة مرور من محرف واحد", async () => {
  const auth = await readFile(new URL("../src/auth/auth-service.js", import.meta.url), "utf8");
  const login = await readFile(new URL("../src/ui/auth-screen.js", import.meta.url), "utf8");
  const html = await readFile(new URL("../www/index.html", import.meta.url), "utf8");
  assert.doesNotMatch(auth, /password\.length\s*<\s*6|6 أحرف أو أرقام على الأقل/);
  assert.match(login, /makeField\("password", "كلمة المرور", "password"\)/);
  assert.doesNotMatch(login, /makeField\("password", "كلمة المرور", "password",\s*6\)/);
  assert.doesNotMatch(html, /minlength=["']6["']|6 أحرف أو أرقام على الأقل/);
  assert.match(auth, /!normalized\.username \|\| !normalized\.displayName \|\| !normalized\.password/);
});

test("تحديث APK يتحقق من معمارية الجهاز والحجم وبصمة الملف", async () => {
  const updater = await readFile(new URL("../src/platform/apk-updater.js", import.meta.url), "utf8");
  const workflow = await readFile(new URL("../.github/workflows/android-build.yml", import.meta.url), "utf8");
  assert.match(updater, /getSupportedAbis/);
  assert.match(updater, /SHA-256/);
  assert.match(updater, /Directory\.External/);
  assert.match(workflow, /Generate APK update manifest/);
  assert.match(workflow, /apk-update-manifest\.json/);
});

test("تهيئة المدير تمرر الاسم الظاهر إلى خدمة المصادقة بالاسم المتوقع وتقبل كلمة مرور من محرف واحد", async () => {
  const screen = await readFile(new URL("../src/ui/auth-screen.js", import.meta.url), "utf8");
  const service = await readFile(new URL("../src/auth/auth-service.js", import.meta.url), "utf8");
  assert.match(screen, /username:\s*values\.username[\s\S]*?displayName:\s*values\.display_name[\s\S]*?password:\s*values\.password/);
  assert.match(screen, /setupInitialManager\(\{/);
  assert.match(service, /setupInitialManager\(\{\s*username,\s*displayName,\s*password\s*\}\)/);
  assert.match(service, /!normalized\.username \|\| !normalized\.displayName \|\| !normalized\.password/);
  assert.doesNotMatch(screen, /makeField\("password", "كلمة المرور", "password",\s*\d+\)/);
  assert.doesNotMatch(screen, /makeField\("confirm_password", "تأكيد كلمة المرور", "password",\s*\d+\)/);
});
