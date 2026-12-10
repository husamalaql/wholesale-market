import { isValidISODate } from "./date-validation.js";

/** يتحقق من توازن القيد ومن صحة كل طرف مالي قبل الحفظ. */
export function validateJournalLines(lines) {
  if (!Array.isArray(lines) || lines.length < 2) return { valid: false, total: 0 };
  let debit = 0, credit = 0;
  for (const line of lines) {
    const d = Number(line.debit_minor ?? 0), c = Number(line.credit_minor ?? 0);
    if (!Number.isSafeInteger(d) || !Number.isSafeInteger(c) || d < 0 || c < 0 || (d > 0) === (c > 0)) {
      return { valid: false, total: 0 };
    }
    debit += d; credit += c;
  }
  return { valid: Number.isSafeInteger(debit) && Number.isSafeInteger(credit) && debit === credit && debit > 0, total: debit };
}

/** يتحقق من المبلغ والتاريخ قبل تسجيل حركة مالية. */
export function validateMoneyMovement(date, amount) {
  return isValidISODate(date) &&
    Number.isSafeInteger(Number(amount)) && Number(amount) > 0;
}
