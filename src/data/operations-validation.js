/** يتحقق من بنود مرتجع المبيعات قبل بدء أي تعديل على المخزون أو الحسابات. */
export function validateSaleReturnItems(items) {
  if (!Array.isArray(items) || items.length === 0) {
    return { valid: false, message: "أضف بنداً واحداً على الأقل إلى المرتجع." };
  }

  const seen = new Set();
  for (const item of items) {
    const saleItemId = String(item?.sale_item_id ?? "").trim();
    const quantity = Number(item?.quantity);
    if (!saleItemId || seen.has(saleItemId)) {
      return { valid: false, message: "لا يمكن تكرار بند البيع في المرتجع." };
    }
    seen.add(saleItemId);

    if (!Number.isSafeInteger(quantity) || quantity <= 0 ||
        !["resalable", "damaged"].includes(item?.condition_type)) {
      return { valid: false, message: "بيانات أحد بنود المرتجع غير صحيحة." };
    }
  }

  return { valid: true, message: "" };
}
