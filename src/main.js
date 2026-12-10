import { initializeDatabase } from "./storage/database.js";

const databaseStatus = document.querySelector("#database-status");

/**
 * يبدأ التطبيق بتهيئة قاعدة البيانات المحلية قبل إظهار حالة التخزين.
 */
async function startApplication() {
  try {
    await initializeDatabase();
    databaseStatus.textContent = "SQLite جاهزة على هذا الجهاز.";
    databaseStatus.dataset.state = "ready";
  } catch (error) {
    console.error("تعذر تهيئة قاعدة البيانات:", error);
    databaseStatus.textContent = "تعذر فتح SQLite. تحقق من تشغيل التطبيق على Android.";
    databaseStatus.dataset.state = "error";
  }
}

startApplication();
