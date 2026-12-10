import { readFile, writeFile } from "node:fs/promises";

/* يحدد معماريات Android المدعومة حتى ينتج Gradle ملف APK مستقلاً لكل معمارية. */
const path = "android/app/build.gradle";
let gradle = await readFile(path, "utf8");

if (!/android\\s*\\{/.test(gradle)) {
  throw new Error("تعذر العثور على كتلة android في build.gradle.");
}
if (/splits\\s*\\{[\\s\\S]*?abi\\s*\\{/.test(gradle)) {
  throw new Error("إعداد تقسيم ABI موجود مسبقاً؛ أوقف الإعداد لتجنب تكراره.");
}

const abiConfig = [
  "    // إنشاء APK مستقل لكل معمارية مدعومة.",
  "    splits {",
  "        abi {",
  "            enable true",
  "            reset()",
  "            include 'arm64-v8a', 'armeabi-v7a', 'x86_64', 'x86'",
  "            universalApk false",
  "        }",
  "    }",
  ""
].join("\\n");

gradle = gradle.replace(/android\\s*\\{/, match => match + "\\n" + abiConfig);
await writeFile(path, gradle, "utf8");
console.log("تم ضبط بناء APK منفصل للمعماريات الأربع.");
