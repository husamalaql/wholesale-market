import { mkdir, readFile, writeFile, readdir } from "node:fs/promises";
import { dirname, join } from "node:path";

/* يضيف جسر تثبيت APK مع الحفاظ على تسجيل إضافات Android الموجودة. */
const appId = JSON.parse(await readFile("capacitor.config.json", "utf8")).appId;
const packagePath = appId.replaceAll(".", "/");
const javaRoot = "android/app/src/main/java";
const pluginPath = join(javaRoot, packagePath, "MarketDevicePlugin.java");
const manifestPath = "android/app/src/main/AndroidManifest.xml";
const pathsPath = "android/app/src/main/res/xml/file_paths.xml";

async function findFile(folder, name) {
  for (const entry of await readdir(folder, { withFileTypes: true })) {
    const path = join(folder, entry.name);
    if (entry.isDirectory()) {
      const found = await findFile(path, name);
      if (found) return found;
    } else if (entry.name === name) return path;
  }
  return null;
}

await mkdir(dirname(pluginPath), { recursive: true });
await writeFile(pluginPath, [
  "package " + appId + ";", "",
  "import android.content.Intent;",
  "import android.net.Uri;",
  "import android.os.Build;",
  "import android.provider.Settings;",
  "import androidx.core.content.FileProvider;",
  "import java.io.File;",
  "import com.getcapacitor.JSArray;",
  "import com.getcapacitor.JSObject;",
  "import com.getcapacitor.Plugin;",
  "import com.getcapacitor.PluginCall;",
  "import com.getcapacitor.PluginMethod;",
  "import com.getcapacitor.annotation.CapacitorPlugin;", "",
  "/* يتيح قراءة معمارية الجهاز وفتح مثبت Android بعد موافقة المستخدم. */",
  '@CapacitorPlugin(name = "MarketDevice")',
  "public class MarketDevicePlugin extends Plugin {",
  "    @PluginMethod",
  "    public void getSupportedAbis(PluginCall call) {",
  "        JSArray abis = new JSArray();",
  "        for (String abi : Build.SUPPORTED_ABIS) abis.put(abi);",
  '        JSObject result = new JSObject(); result.put("abis", abis); call.resolve(result);',
  "    }",
  "    @PluginMethod",
  "    public void canInstallUnknownApps(PluginCall call) {",
  "        boolean granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.O || getContext().getPackageManager().canRequestPackageInstalls();",
  '        JSObject result = new JSObject(); result.put("granted", granted); call.resolve(result);',
  "    }",
  "    @PluginMethod",
  "    public void openInstallUnknownAppsSettings(PluginCall call) {",
  "        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {",
  '            Intent intent = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + getContext().getPackageName()));',
  "            getActivity().startActivity(intent);",
  "        }",
  "        call.resolve();",
  "    }",
  "    @PluginMethod",
  "    public void installApk(PluginCall call) {",
  '        String filePath = call.getString("filePath");',
  '        if (filePath == null || filePath.trim().isEmpty()) { call.reject("مسار APK غير صالح."); return; }',
  "        File apk = new File(filePath);",
  '        if (!apk.isFile()) { call.reject("ملف APK غير موجود."); return; }',
  "        try {",
  '            Uri uri = FileProvider.getUriForFile(getContext(), getContext().getPackageName() + ".fileprovider", apk);',
  '            Intent intent = new Intent(Intent.ACTION_VIEW);',
  '            intent.setDataAndType(uri, "application/vnd.android.package-archive");',
  "            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);",
  "            getActivity().startActivity(intent);",
  '            JSObject result = new JSObject(); result.put("completed", true); result.put("message", "تم فتح مثبت Android."); call.resolve(result);',
  '        } catch (Exception error) { call.reject("تعذر فتح مثبت Android.", error); }',
  "    }",
  "}", ""
].join("\n"), "utf8");

const activityPath = await findFile(javaRoot, "MainActivity.java");
if (!activityPath) throw new Error("لم يتم العثور على MainActivity.java.");
let activity = await readFile(activityPath, "utf8");
const importLine = "import " + appId + ".MarketDevicePlugin;";
if (!activity.includes(importLine)) activity = activity.replace(/(package [^;]+;)/, "$1\n\n" + importLine);
if (!activity.includes("registerPlugin(MarketDevicePlugin.class)")) {
  if (activity.includes("super.onCreate(savedInstanceState);")) {
    activity = activity.replace("super.onCreate(savedInstanceState);", "registerPlugin(MarketDevicePlugin.class);\n        super.onCreate(savedInstanceState);");
  } else {
    activity = activity.replace(/extends BridgeActivity\\s*\\{/, "extends BridgeActivity {\n    @Override\n    public void onCreate(android.os.Bundle savedInstanceState) {\n        registerPlugin(MarketDevicePlugin.class);\n        super.onCreate(savedInstanceState);\n    }");
  }
}
await writeFile(activityPath, activity, "utf8");

let manifest = await readFile(manifestPath, "utf8");
if (!manifest.includes("android.permission.REQUEST_INSTALL_PACKAGES")) {
  manifest = manifest.replace(/<application\\b/, '<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />\n    <application');
}
if (!manifest.includes("androidx.core.content.FileProvider")) {
  manifest = manifest.replace("</application>", '    <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.fileprovider" android:exported="false" android:grantUriPermissions="true"><meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/file_paths" /></provider>\n  </application>');
}
await writeFile(manifestPath, manifest, "utf8");
await mkdir(dirname(pathsPath), { recursive: true });
await writeFile(pathsPath, [
  '<?xml version="1.0" encoding="utf-8"?>',
  '<paths xmlns:android="http://schemas.android.com/apk/res/android">',
  '  <files-path name="files" path="." />',
  '  <cache-path name="cache" path="." />',
  '  <external-files-path name="external_files" path="." />',
  '  <external-cache-path name="external_cache" path="." />',
  '</paths>', ''
].join("\n"), "utf8");
console.log("تم إعداد جسر تحديث APK مع الحفاظ على إضافات Android المسجلة.");
