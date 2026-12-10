import { Device } from "@capacitor/device";
import { initializeDatabase } from "../storage/database.js";

const ITERATIONS = 310000;
const encoder = new TextEncoder();
const uid = () => crypto.randomUUID();

function toBase64(bytes) {
  let binary = "";
  for (const value of bytes) binary += String.fromCharCode(value);
  return btoa(binary);
}

function fromBase64(value) {
  return Uint8Array.from(atob(value), character => character.charCodeAt(0));
}

async function derivePassword(password, salt, iterations = ITERATIONS) {
  const key = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt, iterations },
    key,
    256
  );
  return toBase64(new Uint8Array(bits));
}

/* ينشئ هوية محلية ثابتة للجهاز داخل قاعدة SQLite. */
async function getLocalDevice(db) {
  const setting = await db.query("SELECT setting_value FROM app_settings WHERE setting_key='local_device_id'");
  let deviceId = setting.values?.[0]?.setting_value;
  if (!deviceId) {
    deviceId = uid();
    await db.run("INSERT INTO app_settings(setting_key,setting_value) VALUES('local_device_id',?)", [deviceId]);
  }
  const existing = await db.query("SELECT id,device_name,device_role FROM app_devices WHERE id=?", [deviceId]);
  if (!existing.values?.length) {
    await db.run(
      "INSERT INTO app_devices(id,device_name,device_role) VALUES(?,?,?)",
      [deviceId, "جهاز Android", "client"]
    );
  }
  const deviceInfo = await Device.getId();
  const fingerprint = String(deviceInfo.identifier || "").trim();
  if (!fingerprint) throw new Error("تعذر قراءة هوية جهاز Android.");
  const fingerprintSetting = await db.query("SELECT setting_value FROM app_settings WHERE setting_key='device_fingerprint'");
  const savedFingerprint = fingerprintSetting.values?.[0]?.setting_value;
  if (savedFingerprint && savedFingerprint !== fingerprint) {
    throw new Error("قاعدة البيانات مرتبطة بجهاز آخر. اطلب تسجيل هذا الجهاز من المدير الرئيسي.");
  }
  if (!savedFingerprint) {
    await db.run("INSERT INTO app_settings(setting_key,setting_value) VALUES('device_fingerprint',?)", [fingerprint]);
  }
  return { id: deviceId, fingerprint };
}

/* يهيئ حالة المصادقة ويحدد إن كان الجهاز يحتاج إعداد المدير أو تسجيله. */
export async function getAuthenticationState() {
  const db = await initializeDatabase();
  const device = await getLocalDevice(db);
  const users = await db.query("SELECT COUNT(*) AS total FROM app_users WHERE is_active=1");
  const modeResult = await db.query("SELECT setting_value FROM app_settings WHERE setting_key='device_mode'");
  const deviceMode = modeResult.values?.[0]?.setting_value || "";
  const binding = await db.query(`
    SELECT u.id,u.username,u.display_name,u.role,u.is_active,d.is_active device_active
    FROM app_device_auth d JOIN app_users u ON u.id=d.user_id
    WHERE d.device_id=? LIMIT 1
  `, [device.id]);
  return {
    deviceId: device.id,
    needsManagerSetup: Number(users.values?.[0]?.total ?? 0) === 0 && deviceMode !== "client",
    needsDeviceRegistration: Number(users.values?.[0]?.total ?? 0) === 0 && deviceMode === "client",
    registered: Boolean(binding.values?.length && Number(binding.values[0].device_active) === 1),
    assignedUser: binding.values?.[0] ?? null
  };
}

/* ينشئ حساب المدير الأول ويربط الجهاز الحالي به بصفته الجهاز الرئيسي. */
export async function setupInitialManager({ username, displayName, password }) {
  const normalized = {
    username: String(username || "").trim(),
    displayName: String(displayName || "").trim(),
    password: String(password || "")
  };
  if (!normalized.username || !normalized.displayName || normalized.password.length < 6) {
    throw new Error("أدخل اسم المستخدم والاسم الظاهر وكلمة مرور من 6 أحرف أو أرقام على الأقل.");
  }
  const db = await initializeDatabase();
  const device = await getLocalDevice(db);
  await db.execute("BEGIN IMMEDIATE;");
  try {
    const count = await db.query("SELECT COUNT(*) AS total FROM app_users");
    if (Number(count.values?.[0]?.total ?? 0) !== 0) throw new Error("تم إعداد حسابات النظام مسبقاً.");
    const salt = crypto.getRandomValues(new Uint8Array(16));
    const passwordHash = await derivePassword(normalized.password, salt);
    const userId = uid();
    await db.run(`
      INSERT INTO app_users(id,username,display_name,role,password_salt,password_hash,password_iterations)
      VALUES(?,?,?,'manager',?,?,?)
    `, [userId, normalized.username, normalized.displayName, toBase64(salt), passwordHash, ITERATIONS]);
    await db.run("UPDATE app_devices SET device_role='master',device_name='الجهاز الرئيسي' WHERE id=?", [device.id]);
    await db.run("INSERT INTO app_settings(setting_key,setting_value) VALUES('device_mode','master') ON CONFLICT(setting_key) DO UPDATE SET setting_value='master'");
    await db.run(
      "INSERT INTO app_device_auth(device_id,user_id,device_fingerprint) VALUES(?,?,?)",
      [device.id, userId, device.fingerprint]
    );
    await db.execute("COMMIT;");
    return { id: userId, username: normalized.username, display_name: normalized.displayName, role: "manager" };
  } catch (error) {
    await db.execute("ROLLBACK;");
    throw error;
  }
}

/* يتحقق من كلمة مرور الحساب المربوط بهذا الجهاز فقط مع قفل مؤقت للمحاولات المتكررة. */
export async function authenticateCurrentDevice(password) {
  const db = await initializeDatabase();
  const device = await getLocalDevice(db);
  const result = await db.query(`
    SELECT u.*,d.device_fingerprint,d.is_active device_active
    FROM app_device_auth d JOIN app_users u ON u.id=d.user_id
    WHERE d.device_id=? LIMIT 1
  `, [device.id]);
  if (!result.values?.length || Number(result.values[0].device_active) !== 1 || Number(result.values[0].is_active) !== 1) {
    throw new Error("هذا الجهاز غير مسجل لمستخدم. اطلب تسجيله من المدير الرئيسي.");
  }
  const user = result.values[0];
  if (user.device_fingerprint !== device.fingerprint) throw new Error("تعذر التحقق من هوية الجهاز.");
  if (user.locked_until && new Date(user.locked_until).getTime() > Date.now()) {
    throw new Error("تم إيقاف المحاولات مؤقتاً. حاول بعد خمس دقائق.");
  }
  const actual = await derivePassword(String(password || ""), fromBase64(user.password_salt), Number(user.password_iterations));
  if (actual !== user.password_hash) {
    const attempts = Number(user.failed_attempts) + 1;
    const lockedUntil = attempts >= 5 ? new Date(Date.now() + 5 * 60 * 1000).toISOString() : null;
    await db.run("UPDATE app_users SET failed_attempts=?,locked_until=? WHERE id=?", [attempts >= 5 ? 0 : attempts, lockedUntil, user.id]);
    throw new Error(lockedUntil ? "كلمة المرور غير صحيحة. تم إيقاف المحاولات خمس دقائق." : "كلمة المرور غير صحيحة.");
  }
  await db.run("UPDATE app_users SET failed_attempts=0,locked_until=NULL WHERE id=?", [user.id]);
  await db.run("UPDATE app_device_auth SET last_authenticated_at=CURRENT_TIMESTAMP WHERE device_id=?", [device.id]);
  return { id: user.id, username: user.username, display_name: user.display_name, role: user.role, broker_id: user.broker_id, device_id: device.id };
}

/* يضيف المدير حساباً مستقلاً لدلال أو للصندوق دون تخزين كلمة المرور كنص صريح. */
export async function createManagedUser(manager, data) {
  if (manager?.role !== "manager") throw new Error("هذه العملية متاحة للمدير فقط.");
  const username = String(data.username || "").trim();
  const displayName = String(data.display_name || "").trim();
  const password = String(data.password || "");
  const role = String(data.role || "");
  const brokerId = String(data.broker_id || "").trim();
  if (!username || !displayName || password.length < 6 || !["broker", "cashier"].includes(role)) {
    throw new Error("تحقق من بيانات المستخدم وكلمة المرور ونوع الحساب.");
  }
  if (role === "broker" && !brokerId) throw new Error("يجب ربط حساب الدلال بسجل دلال موجود.");
  const db = await initializeDatabase();
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const passwordHash = await derivePassword(password, salt);
  const id = uid();
  await db.run(`
    INSERT INTO app_users(id,username,display_name,role,broker_id,password_salt,password_hash,password_iterations)
    VALUES(?,?,?,?,?,?,?,?)
  `, [id, username, displayName, role, role === "broker" ? brokerId : null, toBase64(salt), passwordHash, ITERATIONS]);
  return { id, username, display_name: displayName, role, broker_id: role === "broker" ? brokerId : null };
}

/* يعرض حسابات المستخدمين والأجهزة المسجلة للمدير مع إخفاء بيانات كلمات المرور. */
export async function listManagedUsers(manager) {
  if (manager?.role !== "manager") throw new Error("هذه البيانات متاحة للمدير فقط.");
  const db = await initializeDatabase();
  const result = await db.query(`
    SELECT u.id,u.username,u.display_name,u.role,u.is_active,b.name broker_name,
      d.device_id,d.is_active device_active,ad.device_name,ad.device_role,d.last_authenticated_at
    FROM app_users u
    LEFT JOIN brokers b ON b.id=u.broker_id
    LEFT JOIN app_device_auth d ON d.user_id=u.id
    LEFT JOIN app_devices ad ON ad.id=d.device_id
    ORDER BY u.created_at,u.display_name
  `);
  return result.values ?? [];
}

/* يربط جهازاً مسجلاً بحساب واحد حصراً؛ ولا يسمح بإسناد جهاز رئيسي إلى دور فرعي. */
export async function assignUserToDevice(manager, deviceId, userId, deviceFingerprint) {
  if (manager?.role !== "manager") throw new Error("تسجيل الأجهزة متاح للمدير فقط.");
  if (!String(deviceFingerprint || "").trim()) throw new Error("تعذر التحقق من بصمة الجهاز الجديد.");
  const db = await initializeDatabase();
  const device = await db.query("SELECT id,device_role FROM app_devices WHERE id=?", [deviceId]);
  const user = await db.query("SELECT id,role FROM app_users WHERE id=? AND is_active=1", [userId]);
  if (!device.values?.length || !user.values?.length) throw new Error("الجهاز أو المستخدم غير موجود.");
  if (device.values[0].device_role === "master" && user.values[0].role !== "manager") {
    throw new Error("لا يمكن إسناد الجهاز الرئيسي إلى حساب فرعي.");
  }
  const localDevice = await getLocalDevice(db);
  if (localDevice.id === deviceId) throw new Error("لا يمكن تغيير مستخدم الجهاز الحالي من هذه الشاشة.");
  const pairing = await db.query("SELECT device_fingerprint,status FROM app_device_pairings WHERE device_id=?", [deviceId]);
  if (!pairing.values?.length || pairing.values[0].status !== "pending") throw new Error("الجهاز ليس في انتظار الموافقة على التسجيل.");
  const verifiedFingerprint = String(deviceFingerprint || pairing.values[0].device_fingerprint).trim();
  if (verifiedFingerprint !== pairing.values[0].device_fingerprint) throw new Error("بصمة الجهاز لا تطابق طلب التسجيل.");
  await db.execute("BEGIN IMMEDIATE;");
  try {
    await db.run(`
      INSERT INTO app_device_auth(device_id,user_id,device_fingerprint)
      VALUES(?,?,?)
      ON CONFLICT(device_id) DO UPDATE SET user_id=excluded.user_id,device_fingerprint=excluded.device_fingerprint,is_active=1
    `, [deviceId, userId, verifiedFingerprint]);
    await db.run("UPDATE app_device_pairings SET status='assigned',assigned_at=CURRENT_TIMESTAMP WHERE device_id=?", [deviceId]);
    await db.execute("COMMIT;");
  } catch (error) {
    await db.execute("ROLLBACK;");
    throw error;
  }
  return true;
}

export async function listRegisteredDevices(manager) {
  if (manager?.role !== "manager") throw new Error("قائمة الأجهزة متاحة للمدير فقط.");
  const db = await initializeDatabase();
  const result = await db.query("SELECT d.id,d.device_name,d.device_role,d.created_at,a.user_id,a.is_active auth_active,u.display_name,u.role,p.status pairing_status,p.device_fingerprint,p.last_seen_at FROM app_devices d LEFT JOIN app_device_auth a ON a.device_id=d.id LEFT JOIN app_users u ON u.id=a.user_id LEFT JOIN app_device_pairings p ON p.device_id=d.id ORDER BY d.created_at,d.device_name");
  return result.values ?? [];
}


/* يعيد معرف الجهاز وبصمته الأصلية لاستخدامهما في طلب الربط مع الجهاز الرئيسي. */
export async function getLocalDeviceInfo() {
  const db = await initializeDatabase();
  return getLocalDevice(db);
}
