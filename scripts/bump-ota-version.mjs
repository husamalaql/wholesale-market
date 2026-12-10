import { readFile, writeFile } from "node:fs/promises";

/* يزيد رقم OTA الرابع عند كل بناء منشور دون تغيير إصدار APK. */
const path = new URL("../src/platform/version.js", import.meta.url);
const source = await readFile(path, "utf8");
const match = source.match(/APP_VERSION\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+\.([0-9]+))"/);
if (!match) throw new Error("تعذر قراءة رقم الإصدار الرباعي.");
const parts = match[1].split(".");
parts[3] = String(Number(parts[3]) + 1);
const version = parts.join(".");
await writeFile(path, source.replace(match[1], version), "utf8");
console.log("OTA version:", version);
