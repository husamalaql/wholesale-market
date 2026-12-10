import { readFile, writeFile } from "node:fs/promises";

/* يضبط رقم إصدار Android من الأجزاء الثلاثة الأولى ويترك رقم OTA لحزمة الويب. */
const source = await readFile("src/platform/version.js", "utf8");
const version = source.match(/APP_VERSION\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)"/)?.[1];
if (!version) throw new Error("رقم الإصدار الرباعي غير صالح.");
const [major, minor, patch] = version.split(".").map(Number);
if ([major, minor, patch].some(value => !Number.isSafeInteger(value) || value < 0 || value > 999)) {
  throw new Error("يجب أن تكون أجزاء إصدار APK بين 0 و999.");
}
const versionCode = major * 1000000 + minor * 1000 + patch;
const path = "android/app/build.gradle";
let gradle = await readFile(path, "utf8");
if (!/versionCode\s+\d+/.test(gradle) || !/versionName\s+["'][^"']+["']/.test(gradle)) {
  throw new Error("تعذر العثور على versionCode أو versionName في build.gradle.");
}
gradle = gradle.replace(/versionCode\s+\d+/, "versionCode " + versionCode);
gradle = gradle.replace(/versionName\s+["'][^"']+["']/, 'versionName "' + [major,minor,patch].join(".") + '"');
await writeFile(path, gradle, "utf8");
console.log("Android version:", [major,minor,patch].join("."), "build:", versionCode);
