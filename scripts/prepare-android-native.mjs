import { mkdir, readFile, writeFile, readdir } from "node:fs/promises";
import { dirname, join } from "node:path";

const packageName = JSON.parse(await readFile("capacitor.config.json", "utf8")).appId;
const packagePath = packageName.replaceAll(".", "/");
const javaRoot = "android/app/src/main/java";
const pluginSource = await readFile("native/android/LanBridgePlugin.java", "utf8");
const pluginPath = join(javaRoot, packagePath, "LanBridgePlugin.java");
await mkdir(dirname(pluginPath), { recursive: true });
await writeFile(pluginPath, pluginSource.replace("package com.wholesale.market;", "package " + packageName + ";"), "utf8");

async function findMainActivity(folder) {
  for (const entry of await readdir(folder, { withFileTypes: true })) {
    const path = join(folder, entry.name);
    if (entry.isDirectory()) {
      const found = await findMainActivity(path);
      if (found) return found;
    } else if (entry.name === "MainActivity.java") return path;
  }
  return null;
}
const activityPath = await findMainActivity(javaRoot);
if (!activityPath) throw new Error("لم يتم العثور على MainActivity.java.");
let activity = await readFile(activityPath, "utf8");
const importLine = "import " + packageName + ".LanBridgePlugin;";
if (!activity.includes(importLine)) activity = activity.replace(/(package [^;]+;)/, match => match + "\n\n" + importLine);
if (!activity.includes("registerPlugin(LanBridgePlugin.class)")) {
  if (activity.includes("super.onCreate(savedInstanceState);")) {
    activity = activity.replace("super.onCreate(savedInstanceState);", "registerPlugin(LanBridgePlugin.class);\n        super.onCreate(savedInstanceState);");
  } else {
    activity = activity.replace(/extends BridgeActivity\s*\{/, "extends BridgeActivity {\n    @Override\n    public void onCreate(android.os.Bundle savedInstanceState) {\n        registerPlugin(LanBridgePlugin.class);\n        super.onCreate(savedInstanceState);\n    }");
  }
}
await writeFile(activityPath, activity, "utf8");

const manifestPath = "android/app/src/main/AndroidManifest.xml";
let manifest = await readFile(manifestPath, "utf8");
const permissions = ["android.permission.INTERNET", "android.permission.ACCESS_NETWORK_STATE", "android.permission.ACCESS_WIFI_STATE"];
const permissionLines = permissions.filter(permission => !manifest.includes(permission)).map(permission => '<uses-permission android:name="' + permission + '" />').join("\n    ");
if (permissionLines) manifest = manifest.replace("<application", permissionLines + "\n    <application");
if (!manifest.includes("android:usesCleartextTraffic=")) manifest = manifest.replace("<application", '<application android:usesCleartextTraffic="true"');
await writeFile(manifestPath, manifest, "utf8");
console.log("تم تسجيل جسر الشبكة المحلية وإعداد أذونات Android.");
