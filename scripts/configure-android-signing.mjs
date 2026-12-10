import { readFile, writeFile } from "node:fs/promises";

/* يربط بناء Release بمفتاح التوقيع المخزن في أسرار GitHub دون حفظه في المستودع. */
const required = ["ANDROID_KEYSTORE_PATH","ANDROID_KEYSTORE_PASSWORD","ANDROID_KEY_ALIAS","ANDROID_KEY_PASSWORD"];
for (const key of required) {
  if (!process.env[key]) throw new Error("متغير التوقيع غير متوفر: " + key);
}
const path = "android/app/build.gradle";
let gradle = await readFile(path, "utf8");
if (!gradle.includes("signingConfigs")) {
  const signing = [
    "android {",
    "    signingConfigs {",
    "        release {",
    '            storeFile file(System.getenv("ANDROID_KEYSTORE_PATH"))',
    '            storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")',
    '            keyAlias System.getenv("ANDROID_KEY_ALIAS")',
    '            keyPassword System.getenv("ANDROID_KEY_PASSWORD")',
    "        }",
    "    }"
  ].join("\n");
  gradle = gradle.replace(/android\s*\{/, signing);
}
const releaseBlock = /buildTypes\s*\{\s*release\s*\{/;
if (!releaseBlock.test(gradle)) throw new Error("تعذر العثور على buildTypes.release في إعدادات Android.");
gradle = gradle.replace(releaseBlock, match => match + "\n            signingConfig signingConfigs.release");
await writeFile(path, gradle, "utf8");
console.log("تم إعداد توقيع Android Release باستخدام أسرار GitHub.");
