
import { initializeDatabase } from "../storage/database.js";
import { LanBridge } from "./lan-bridge.js";
import { getLocalDeviceInfo } from "../auth/auth-service.js";

const PORT = 38765;
const encoder = new TextEncoder();
const challenges = new Map();
let listenerReady = false;
let serverInfo = null;

function encode(bytes) {
  let binary = "";
  for (const value of bytes) binary += String.fromCharCode(value);
  return btoa(binary).split("=").join("").split("+").join("-").split("/").join("_");
}
function decode(value) {
  const normalized = String(value).replaceAll("-", "+").replaceAll("_", "/");
  return Uint8Array.from(atob(normalized + "=".repeat((4 - normalized.length % 4) % 4)), c => c.charCodeAt(0));
}
function randomToken(size = 32) {
  return encode(crypto.getRandomValues(new Uint8Array(size)));
}
async function digest(value) {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", typeof value === "string" ? encoder.encode(value) : value));
}
async function hmac(secret, message) {
  const key = await crypto.subtle.importKey("raw", encoder.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return encode(new Uint8Array(await crypto.subtle.sign("HMAC", key, encoder.encode(message))));
}
async function encrypt(secret, value) {
  const key = await crypto.subtle.importKey("raw", await digest(secret), "AES-GCM", false, ["encrypt"]);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const data = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, encoder.encode(JSON.stringify(value)));
  return { iv: encode(iv), data: encode(new Uint8Array(data)) };
}
async function decrypt(secret, envelope) {
  const key = await crypto.subtle.importKey("raw", await digest(secret), "AES-GCM", false, ["decrypt"]);
  const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: decode(envelope.iv) }, key, decode(envelope.data));
  return JSON.parse(new TextDecoder().decode(plain));
}
async function setting(db, key) {
  const result = await db.query("SELECT setting_value FROM app_settings WHERE setting_key=?", [key]);
  return result.values?.[0]?.setting_value ?? "";
}
async function saveSetting(db, key, value) {
  await db.run("INSERT INTO app_settings(setting_key,setting_value) VALUES(?,?) ON CONFLICT(setting_key) DO UPDATE SET setting_value=excluded.setting_value,updated_at=CURRENT_TIMESTAMP", [key, String(value)]);
}
function privateAddressOnly(value) {
  let url;
  try { url = new URL(value.includes("://") ? value : "http://" + value); }
  catch { throw new Error("أدخل عنوان الجهاز الرئيسي بصيغة IP:PORT."); }
  if (url.protocol !== "http:" || !url.hostname || url.username || url.password || url.pathname !== "/" || url.search || url.hash) throw new Error("عنوان الربط غير صالح.");
  const parts = url.hostname.split(".").map(Number);
  const privateIp = parts.length === 4 && parts.every(n => Number.isInteger(n) && n >= 0 && n <= 255) &&
    (parts[0] === 10 || (parts[0] === 192 && parts[1] === 168) || (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31));
  if (!privateIp) throw new Error("استخدم عنوان IPv4 خاصاً بالشبكة المحلية.");
  return url.origin;
}
async function respond(request, status, body) {
  await LanBridge.respond({ requestId: request.id, status, body: JSON.stringify(body) });
}
async function verifyDeviceRequest(db, request, path) {
  const headers = Object.fromEntries(Object.entries(request.headers || {}).map(([key, value]) => [key.toLowerCase(), String(value)]));
  const deviceId = headers["x-device-id"] || "";
  const timestamp = headers["x-device-time"] || "";
  const signature = headers["x-device-signature"] || "";
  if (!deviceId || timestamp.length < 10 || timestamp.length > 13 || !Number.isSafeInteger(Number(timestamp)) || !signature) throw new Error("طلب جهاز غير مكتمل.");
  if (Math.abs(Date.now() - Number(timestamp)) > 5 * 60 * 1000) throw new Error("انتهت صلاحية طلب الاتصال.");
  const result = await db.query("SELECT session_token,status FROM app_device_pairings WHERE device_id=?", [deviceId]);
  if (!result.values?.length || result.values[0].status === "revoked") throw new Error("الجهاز غير مصرح له بالاتصال.");
  const token = result.values[0].session_token;
  const separator = String.fromCharCode(10);
  const expected = await hmac(token, timestamp + separator + path + separator + (request.body || ""));
  if (expected !== signature) throw new Error("فشل التحقق من هوية الجهاز.");
  await db.run("UPDATE app_device_pairings SET last_seen_at=CURRENT_TIMESTAMP WHERE device_id=?", [deviceId]);
  return { deviceId, token, status: result.values[0].status };
}
async function handleRequest(request) {
  const db = await initializeDatabase();
  const path = String(request.path || "").split("?")[0];
  const method = String(request.method || "GET").toUpperCase();
  if (method === "GET" && path === "/pair/challenge") {
    for (const [key, expiry] of challenges) if (expiry < Date.now()) challenges.delete(key);
    if (challenges.size > 100) throw new Error("خادم الربط مشغول. أعد المحاولة لاحقاً.");
    const nonce = randomToken(24);
    challenges.set(nonce, Date.now() + 120000);
    return respond(request, 200, { nonce, expiresIn: 120 });
  }
  if (method === "POST" && path === "/pair/register") {
    const data = JSON.parse(request.body || "{}");
    const secret = await setting(db, "pairing_code");
    const created = Number(await setting(db, "pairing_code_created_at"));
    if (!secret || !created || Date.now() - created > 10 * 60 * 1000) throw new Error("رمز الربط غير موجود أو انتهت صلاحيته.");
    const expiry = challenges.get(String(data.nonce || ""));
    if (!expiry || expiry < Date.now()) throw new Error("طلب الربط منتهي الصلاحية. أعد المحاولة.");
    challenges.delete(data.nonce);
    const separator = String.fromCharCode(10);
    const proof = await hmac(secret, data.nonce + separator + data.deviceId + separator + data.fingerprint);
    if (proof !== data.proof) throw new Error("رمز الربط غير صحيح.");
    if (!/^[0-9a-f-]{36}$/i.test(data.deviceId || "") || !String(data.fingerprint || "").trim()) throw new Error("بيانات الجهاز غير صالحة.");
    const token = randomToken(32);
    await db.execute("BEGIN IMMEDIATE;");
    try {
      await db.run("INSERT INTO app_devices(id,device_name,device_role) VALUES(?,?, 'client') ON CONFLICT(id) DO UPDATE SET device_name=excluded.device_name,device_role='client'", [data.deviceId, String(data.deviceName || "جهاز Android").slice(0,80)]);
      await db.run("INSERT INTO app_device_pairings(device_id,device_fingerprint,session_token,status) VALUES(?,?,?,'pending') ON CONFLICT(device_id) DO UPDATE SET device_fingerprint=excluded.device_fingerprint,session_token=excluded.session_token,status='pending',assigned_at=NULL", [data.deviceId, data.fingerprint, token]);
      await db.run("DELETE FROM app_settings WHERE setting_key IN ('pairing_code','pairing_code_created_at')");
      await db.execute("COMMIT;");
    } catch (error) {
      await db.execute("ROLLBACK;");
      throw error;
    }
    return respond(request, 200, await encrypt(secret, { token, deviceId: data.deviceId }));
  }
  if (method === "POST" && path === "/pair/status") {
    const auth = await verifyDeviceRequest(db, request, path);
    await decrypt(auth.token, JSON.parse(request.body || "{}"));
    const pair = await db.query(`
      SELECT p.status,a.user_id,u.username,u.display_name,u.role,u.broker_id,u.password_salt,u.password_hash,u.password_iterations,u.is_active
      FROM app_device_pairings p LEFT JOIN app_device_auth a ON a.device_id=p.device_id
      LEFT JOIN app_users u ON u.id=a.user_id WHERE p.device_id=?
    `, [auth.deviceId]);
    const masterId = await setting(db, "local_device_id");
    const user = pair.values?.[0]?.user_id ? {
      id: pair.values[0].user_id, username: pair.values[0].username, display_name: pair.values[0].display_name,
      role: pair.values[0].role, broker_id: pair.values[0].broker_id, password_salt: pair.values[0].password_salt,
      password_hash: pair.values[0].password_hash, password_iterations: pair.values[0].password_iterations,
      is_active: pair.values[0].is_active
    } : null;
    return respond(request, 200, await encrypt(auth.token, { status: pair.values?.[0]?.status || "pending", user, masterDeviceId: masterId }));
  }
  throw new Error("المسار المطلوب غير معروف.");
}
async function onHttpRequest(request) {
  try { await handleRequest(request); }
  catch (error) {
    await respond(request, 400, { error: error.message || "تعذر تنفيذ طلب الجهاز." }).catch(() => {});
  }
}

/* ينشئ رمز ربط عشوائياً صالحاً لعشر دقائق ولمحاولة تسجيل جهاز واحد. */
export async function createPairingCode(manager) {
  if (manager?.role !== "manager") throw new Error("إنشاء رمز الربط متاح للمدير فقط.");
  if (!serverInfo) throw new Error("خادم الربط المحلي غير جاهز. أعد فتح شاشة الإدارة وحاول مجدداً.");
  const db = await initializeDatabase();
  const code = randomToken(24);
  await saveSetting(db, "pairing_code", code);
  await saveSetting(db, "pairing_code_created_at", Date.now());
  return code;
}

/* يشغل خادم الربط المحلي ويعرض عناوين الشبكة التي يمكن للأجهزة الوصول إليها. */
export async function startMasterPairingServer(manager) {
  if (manager?.role !== "manager") throw new Error("خادم تسجيل الأجهزة متاح للمدير فقط.");
  if (!listenerReady) {
    await LanBridge.addListener("httpRequest", request => { void onHttpRequest(request); });
    listenerReady = true;
  }
  serverInfo = await LanBridge.startServer({ port: PORT });
  return serverInfo;
}
export function getPairingServerInfo() {
  return serverInfo;
}

/* يربط هذا الجهاز بالجهاز الرئيسي باستخدام تحدٍّ عشوائي ورمز ربط لمرة واحدة. */
export async function pairDevice(address, code) {
  const baseUrl = privateAddressOnly(String(address || "").trim());
  const secret = String(code || "").trim().replaceAll(" ", "");
  if (secret.length !== 32) throw new Error("رمز الربط غير مكتمل.");
  const device = await getLocalDeviceInfo();
  const challengeResponse = await LanBridge.request({ url: baseUrl + "/pair/challenge", method: "GET", headers: {}, body: "" });
  if (challengeResponse.status !== 200) throw new Error("تعذر الاتصال بالجهاز الرئيسي.");
  const challenge = JSON.parse(challengeResponse.body);
  const separator = String.fromCharCode(10);
  const proof = await hmac(secret, challenge.nonce + separator + device.id + separator + device.fingerprint);
  const registration = await LanBridge.request({
    url: baseUrl + "/pair/register", method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ nonce: challenge.nonce, proof, deviceId: device.id, fingerprint: device.fingerprint, deviceName: "جهاز Android" })
  });
  if (registration.status !== 200) {
    let message = "رفض الجهاز الرئيسي طلب الربط.";
    try { message = JSON.parse(registration.body).error || message; } catch {}
    throw new Error(message);
  }
  const tokenData = await decrypt(secret, JSON.parse(registration.body));
  const db = await initializeDatabase();
  await saveSetting(db, "device_mode", "client");
  await saveSetting(db, "master_url", baseUrl);
  await saveSetting(db, "device_session_token", tokenData.token);
  return true;
}
async function signedRequest(path, payload = {}) {
  const db = await initializeDatabase();
  const device = await getLocalDeviceInfo();
  const baseUrl = await setting(db, "master_url");
  const token = await setting(db, "device_session_token");
  if (!baseUrl || !token) throw new Error("هذا الجهاز غير مرتبط بالجهاز الرئيسي.");
  const body = JSON.stringify(await encrypt(token, payload));
  const timestamp = String(Date.now());
  const separator = String.fromCharCode(10);
  const signature = await hmac(token, timestamp + separator + path + separator + body);
  const response = await LanBridge.request({
    url: baseUrl + path, method: "POST",
    headers: { "Content-Type": "application/json", "X-Device-Id": device.id, "X-Device-Time": timestamp, "X-Device-Signature": signature },
    body
  });
  if (response.status !== 200) {
    let message = "تعذر إكمال طلب الربط.";
    try { message = JSON.parse(response.body).error || message; } catch {}
    throw new Error(message);
  }
  return decrypt(token, JSON.parse(response.body));
}

/* يستعلم عن موافقة المدير ويحفظ بيانات الحساب المشتقة على الجهاز الفرعي عند اعتماده. */
export async function checkPairingStatus() {
  const response = await signedRequest("/pair/status", {});
  if (response.status !== "assigned" || !response.user) return { assigned: false };
  const db = await initializeDatabase();
  const device = await getLocalDeviceInfo();
  const user = response.user;
  await db.execute("BEGIN IMMEDIATE;");
  try {
    await db.run(`
      INSERT INTO app_users(id,username,display_name,role,broker_id,password_salt,password_hash,password_iterations,is_active)
      VALUES(?,?,?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET username=excluded.username,display_name=excluded.display_name,role=excluded.role,
        broker_id=excluded.broker_id,password_salt=excluded.password_salt,password_hash=excluded.password_hash,
        password_iterations=excluded.password_iterations,is_active=excluded.is_active
    `, [user.id,user.username,user.display_name,user.role,user.broker_id,user.password_salt,user.password_hash,user.password_iterations,user.is_active]);
    await db.run("INSERT INTO app_device_auth(device_id,user_id,device_fingerprint) VALUES(?,?,?) ON CONFLICT(device_id) DO UPDATE SET user_id=excluded.user_id,device_fingerprint=excluded.device_fingerprint,is_active=1", [device.id,user.id,device.fingerprint]);
    await db.run("UPDATE app_devices SET device_role='client',device_name='جهاز Android فرعي' WHERE id=?", [device.id]);
    await db.execute("COMMIT;");
  } catch (error) {
    await db.execute("ROLLBACK;");
    throw error;
  }
  return { assigned: true, user: { id:user.id,username:user.username,display_name:user.display_name,role:user.role,broker_id:user.broker_id,device_id:device.id } };
}
