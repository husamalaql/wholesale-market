import { cp, mkdir } from "node:fs/promises";

/**
 * ينسخ وحدات JavaScript إلى مجلد الويب الذي يضمّنه Capacitor في تطبيق Android.
 */
await mkdir("www/src", { recursive: true });
await cp("src", "www/src", { recursive: true, force: true });
console.log("تم تجهيز ملفات التطبيق داخل www.");
