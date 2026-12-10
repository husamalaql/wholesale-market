import { isValidISODate } from "./date-validation.js";

/** تتحقق من بيانات فاتورة البيع قبل فتح معاملة قاعدة البيانات. */
export function validateSale(data) {
  if (!isValidISODate(data.sold_at)) {
    return { valid: false, message: "تاريخ البيع غير صحيح." };
  }
  if (!["cash", "credit"].includes(data.sale_type)) {
    return { valid: false, message: "حدد نوع البيع." };
  }
  if (data.sale_type === "cash" && !String(data.financial_account_id ?? "").trim()) {
    return { valid: false, message: "اختر حساب استلام المبلغ النقدي." };
  }
  if (data.sale_type === "credit" && !String(data.customer_id ?? "").trim()) {
    return { valid: false, message: "اختر العميل للبيع الآجل." };
  }
  if (!Array.isArray(data.items) || data.items.length === 0) {
    return { valid: false, message: "أضف منتجاً واحداً على الأقل." };
  }
  if (data.items.some(item => item.broker_commission_minor > 0) && !String(data.broker_id ?? "").trim()) {
    return { valid: false, message: "اختر الدلال عند تسجيل عمولة دلال." };
  }
  const seen = new Set();
  let invoiceGross = 0;
  for (const item of data.items) {
    const id = String(item.shipment_item_id ?? "").trim();
    if (!id || seen.has(id)) return { valid: false, message: "لا يمكن تكرار بند المخزون في الفاتورة." };
    seen.add(id);
    if (!Number.isSafeInteger(item.quantity) || item.quantity <= 0) {
      return { valid: false, message: "الكمية المباعة يجب أن تكون عدداً صحيحاً أكبر من صفر." };
    }
    if (!Number.isSafeInteger(item.unit_price_minor) || item.unit_price_minor <= 0) {
      return { valid: false, message: "سعر البيع يجب أن يكون عدداً صحيحاً أكبر من صفر." };
    }
    for (const field of ["market_commission_minor", "broker_commission_minor"]) {
      if (!Number.isSafeInteger(item[field]) || item[field] < 0) {
        return { valid: false, message: "قيمة العمولة غير صحيحة." };
      }
    }
    const gross = item.quantity * item.unit_price_minor;
    const commissions = item.market_commission_minor + item.broker_commission_minor;
    invoiceGross += gross;
    if (!Number.isSafeInteger(gross) || !Number.isSafeInteger(commissions) ||
        commissions > gross || !Number.isSafeInteger(gross - commissions) ||
        !Number.isSafeInteger(invoiceGross)) {
      return { valid: false, message: "قيمة بند البيع تتجاوز النطاق المالي المسموح." };
    }
  }
  return { valid: true, message: "" };
}
