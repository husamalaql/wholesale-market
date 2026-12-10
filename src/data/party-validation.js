const definitions = {
  suppliers: ["name", "phone", "address", "opening_balance_minor"],
  customers: ["name", "phone", "address", "credit_limit_minor"],
  brokers: ["name", "phone"],
  products: ["name", "unit_name"]
};

/** يتحقق من اكتمال حقول النموذج قبل إرسالها إلى طبقة SQLite. */
export function validateParty(type, values) {
  const fields = definitions[type];
  if (!fields) return { valid: false, message: "نوع البيانات غير مدعوم." };
  if (!String(values.name ?? "").trim()) return { valid: false, message: "يرجى إدخال الاسم." };
  if (type === "products" && !String(values.unit_name ?? "").trim()) {
    return { valid: false, message: "يرجى إدخال وحدة البيع." };
  }
  for (const field of ["opening_balance_minor", "credit_limit_minor"]) {
    if (fields.includes(field)) {
      const value = Number(values[field] || 0);
      if (!Number.isSafeInteger(value) || value < 0) {
        return { valid: false, message: "الرصيد يجب أن يكون رقماً صحيحاً غير سالب." };
      }
    }
  }
  return { valid: true, message: "" };
}

/** يحدد الحقول التي يسمح بتحديثها مع إبقاء الحقول غير المعروضة كما هي. */
export function getPartySaveFields(type, values, isUpdate = false) {
  const fields = definitions[type];
  if (!fields) return [];
  return fields.filter(field => !isUpdate || Object.hasOwn(values, field));
}
