import { initializeDatabase } from "../storage/database.js";
import { getPartySaveFields } from "./party-validation.js";

const entities = {
  suppliers: {
    table: "suppliers",
    fields: ["name", "phone", "address", "opening_balance_minor"],
    searchable: ["name", "phone", "address"],
    defaults: { opening_balance_minor: 0 }
  },
  customers: {
    table: "customers",
    fields: ["name", "phone", "address", "credit_limit_minor"],
    searchable: ["name", "phone", "address"],
    defaults: { credit_limit_minor: 0 }
  },
  brokers: {
    table: "brokers",
    fields: ["name", "phone"],
    searchable: ["name", "phone"],
    defaults: {}
  },
  products: {
    table: "products",
    fields: ["name", "unit_name"],
    searchable: ["name", "unit_name"],
    defaults: { unit_name: "كيس" }
  }
};

/** يتحقق من نوع السجل ويمنع تمرير أسماء جداول أو أعمدة من خارج القائمة المعتمدة. */
function getEntity(type) {
  const entity = entities[type];
  if (!entity) throw new Error("نوع البيانات غير مدعوم.");
  return entity;
}

/** يعيد السجلات النشطة مرتبة بالاسم مع دعم البحث النصي. */
export async function listParties(type, search = "") {
  const entity = getEntity(type);
  const db = await initializeDatabase();
  const term = String(search).trim();
  const where = term
    ? ` AND (${entity.searchable.map((field) => `${field} LIKE ?`).join(" OR ")})`
    : "";
  const values = term ? entity.searchable.map(() => `%${term}%`) : [];
  const result = await db.query(
    `SELECT * FROM ${entity.table} WHERE is_active = 1${where} ORDER BY name COLLATE NOCASE ASC`,
    values
  );
  return result.values ?? [];
}

/** يحفظ سجلاً جديداً أو يحدث حقول السجل المحدد باستخدام معاملات SQL. */
export async function saveParty(type, data, id = null) {
  const entity = getEntity(type);
  const fields = getPartySaveFields(type, data, Boolean(id));
  const clean = {};
  for (const field of fields) {
    const value = data[field] ?? entity.defaults[field] ?? null;
    clean[field] = typeof value === "string" ? value.trim() : value;
  }
  if (!clean.name) throw new Error("الاسم مطلوب.");
  if (type === "products" && !clean.unit_name) throw new Error("وحدة البيع مطلوبة.");
  for (const field of ["opening_balance_minor", "credit_limit_minor"]) {
    if (field in clean && (!Number.isSafeInteger(clean[field]) || clean[field] < 0)) {
      throw new Error("قيمة الرصيد يجب أن تكون رقماً صحيحاً غير سالب.");
    }
  }

  const db = await initializeDatabase();
  if (id) {
    const assignments = fields.map((field) => `${field} = ?`).join(", ");
    await db.run(
      `UPDATE ${entity.table} SET ${assignments} WHERE id = ? AND is_active = 1`,
      [...fields.map((field) => clean[field]), id]
    );
    return id;
  }

  const newId = globalThis.crypto.randomUUID();
  const columns = ["id", ...entity.fields];
  const placeholders = columns.map(() => "?").join(", ");
  await db.run(
    `INSERT INTO ${entity.table} (${columns.join(", ")}) VALUES (${placeholders})`,
    [newId, ...entity.fields.map((field) => clean[field])]
  );
  return newId;
}

/** يعطل السجل بدلاً من حذفه نهائياً حتى لا تنكسر مراجع العمليات المالية السابقة. */
export async function deactivateParty(type, id) {
  const entity = getEntity(type);
  const db = await initializeDatabase();
  await db.run(`UPDATE ${entity.table} SET is_active = 0 WHERE id = ? AND is_active = 1`, [id]);
}
