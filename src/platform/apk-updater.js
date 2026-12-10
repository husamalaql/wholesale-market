import { Capacitor, registerPlugin } from "@capacitor/core";
import { App } from "@capacitor/app";
import { FileTransfer } from "@capacitor/file-transfer";
import { Filesystem, Directory } from "@capacitor/filesystem";
import { showToast } from "../ui/toast.js";
import { showDialog, closeDialog } from "../ui/dialog.js";

const MarketDevice = registerPlugin("MarketDevice");
const MANIFEST_URL = "https://raw.githubusercontent.com/husamalaql/wholesale-market/main/apk-update-manifest.json";
const RELEASE_PREFIX = "https://github.com/husamalaql/wholesale-market/releases/download/android-latest/";
const DOWNLOAD_PATH = "updates/wholesale-market-update.apk";

let updateInfo = null;
let fileUri = null;
let downloadComplete = false;
let downloadInProgress = false;
let waitingForPermission = false;
let permissionListenerReady = false;

/* يتحقق من بيان APK ويقيد روابط التنزيل بإصدار سوق الجملة الرسمي. */
async function fetchManifest() {
  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 15000);
  try {
    const response = await fetch(MANIFEST_URL + "?t=" + Date.now(), { cache: "no-store", signal: controller.signal });
    if (!response.ok) throw new Error("تعذر الوصول إلى بيانات تحديث APK.");
    const data = await response.json();
    validateManifest(data);
    return data;
  } catch (error) {
    if (controller.signal.aborted) throw new Error("انتهت مهلة التحقق من تحديث APK.");
    if (error instanceof TypeError) throw new Error("تعذر الاتصال للتحقق من تحديث APK.");
    throw error;
  } finally {
    window.clearTimeout(timeout);
  }
}

/* يفحص رقم البناء ويختار ملف APK المطابق لمعمارية الجهاز. */
export async function checkForApkUpdate() {
  if (Capacitor.getPlatform() !== "android") return { available: false };
  const [manifest, appInfo, device] = await Promise.all([fetchManifest(), App.getInfo(), MarketDevice.getSupportedAbis()]);
  if (Number(manifest.versionCode) <= Number(appInfo.build || 0)) {
    updateInfo = null;
    downloadComplete = false;
    return { available: false };
  }
  const supported = Array.isArray(device?.abis) ? device.abis : [];
  const asset = manifest.assets.find(item => supported.includes(item.abi));
  if (!asset) throw new Error("لا يتوفر ملف APK متوافق مع معمارية هذا الجهاز.");
  updateInfo = { ...manifest, asset };
  fileUri = (await Filesystem.getUri({ directory: Directory.External, path: DOWNLOAD_PATH })).uri;
  downloadComplete = false;
  try {
    const existing = await Filesystem.stat({ directory: Directory.External, path: DOWNLOAD_PATH });
    if (Number(existing.size) === Number(asset.size)) {
      try {
        await verifyDownloadedFile();
        downloadComplete = true;
        return { available: true, version: manifest.version, currentVersion: appInfo.version, downloaded: true, notes: manifest.releaseNotes || "" };
      } catch {
        await Filesystem.deleteFile({ directory: Directory.External, path: DOWNLOAD_PATH }).catch(() => {});
      }
    } else {
      await Filesystem.deleteFile({ directory: Directory.External, path: DOWNLOAD_PATH }).catch(() => {});
    }
  } catch {}
  return { available: true, version: manifest.version, currentVersion: appInfo.version, downloaded: false, notes: manifest.releaseNotes || "" };
}

/* يبدأ تنزيل APK أو يفتح مثبت Android إذا كان الملف قد نُزّل وتحقق منه سابقاً. */
export async function applyApkUpdate() {
  if (!updateInfo) throw new Error("يجب التحقق من وجود تحديث APK أولاً.");
  if (downloadInProgress) throw new Error("يوجد تنزيل تحديث جارٍ بالفعل.");
  if (downloadComplete) return installUpdate();
  return beginDownload();
}

/* ينزّل الملف مع عرض التقدم ثم يتحقق من الحجم والبصمة قبل عرض خيار التثبيت. */
async function beginDownload() {
  downloadInProgress = true;
  let listener = null;
  let progressText = null;
  let progressBar = null;
  try {
    await Filesystem.mkdir({ directory: Directory.External, path: "updates", recursive: true }).catch(() => {});
    fileUri = (await Filesystem.getUri({ directory: Directory.External, path: DOWNLOAD_PATH })).uri;
    await Filesystem.deleteFile({ directory: Directory.External, path: DOWNLOAD_PATH }).catch(() => {});
    const progressBody = document.createElement("div");
    progressBody.className = "apk-download-progress";
    progressBar = document.createElement("progress");
    progressBar.max = 100;
    progressBar.value = 0;
    progressText = document.createElement("p");
    progressText.textContent = "0%";
    progressBody.append(progressBar, progressText);
    showDialog({
      title: "تنزيل تحديث التطبيق",
      message: "جارٍ تنزيل الإصدار " + updateInfo.version + ".",
      body: progressBody,
      type: "info",
      actions: [{ label: "إخفاء", value: "hide", type: "info" }]
    });
    listener = await FileTransfer.addListener("progress", event => {
      const total = Number(event.contentLength || event.total || updateInfo.asset.size);
      const received = Number(event.bytes || event.loaded || 0);
      const percent = total > 0 ? Math.max(0, Math.min(99, received / total * 100)) : 0;
      if (progressBar?.isConnected) {
        progressBar.value = percent;
        progressText.textContent = Math.floor(percent) + "%";
      }
    });
    await FileTransfer.downloadFile({ url: updateInfo.asset.downloadUrl, path: fileUri, progress: true });
    const stat = await Filesystem.stat({ directory: Directory.External, path: DOWNLOAD_PATH });
    if (Number(stat.size) !== Number(updateInfo.asset.size)) throw new Error("حجم ملف APK لا يطابق الحجم المنشور.");
    await verifyDownloadedFile();
    downloadComplete = true;
    if (progressBar) progressBar.value = 100;
    if (progressText) progressText.textContent = "100%";
    closeDialog();
    const answer = await showDialog({
      title: "اكتمل تنزيل التحديث",
      message: "تم التحقق من سلامة الملف. هل تريد فتح مثبت Android الآن؟",
      details: "الإصدار: " + updateInfo.version,
      type: "success",
      actions: [
        { label: "تثبيت", value: "install", type: "success" },
        { label: "لاحقاً", value: "later", type: "info" }
      ]
    });
    if (answer === "install") await installUpdate();
  } catch (error) {
    closeDialog();
    downloadComplete = false;
    await Filesystem.deleteFile({ directory: Directory.External, path: DOWNLOAD_PATH }).catch(() => {});
    showToast(error.message || "تعذر تنزيل تحديث التطبيق.", "error");
  } finally {
    if (listener) await listener.remove();
    downloadInProgress = false;
  }
}

/* يتحقق من SHA-256 لملف APK بعد تنزيله. */
async function verifyDownloadedFile() {
  const saved = await Filesystem.readFile({ directory: Directory.External, path: DOWNLOAD_PATH });
  const binary = atob(saved.data);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  const actual = Array.from(new Uint8Array(digest), value => value.toString(16).padStart(2, "0")).join("");
  if (actual.toLowerCase() !== updateInfo.asset.sha256.toLowerCase()) throw new Error("فشل التحقق من بصمة SHA-256 لملف APK.");
}

/* يطلب إذن التثبيت عند الحاجة ثم يفتح مثبت Android الرسمي بموافقة المستخدم. */
async function installUpdate() {
  if (!fileUri || !downloadComplete) return;
  try {
    await ensurePermissionListener();
    const permission = await MarketDevice.canInstallUnknownApps();
    if (!permission.granted) {
      const answer = await showDialog({
        title: "السماح بتثبيت التحديث",
        message: "يحتاج Android إلى السماح لتطبيق سوق الجملة بتثبيت التطبيقات من هذا المصدر.",
        type: "warning",
        actions: [
          { label: "فتح الإعدادات", value: "settings", type: "success" },
          { label: "إلغاء", value: "cancel", type: "info" }
        ]
      });
      if (answer === "settings") {
        waitingForPermission = true;
        await MarketDevice.openInstallUnknownAppsSettings();
      }
      return;
    }
    await launchInstaller();
  } catch (error) {
    showToast(error.message || "تعذر فتح مثبت Android.", "error");
  }
}

/* يعيد فحص إذن التثبيت عند عودة المستخدم من إعدادات Android. */
async function ensurePermissionListener() {
  if (permissionListenerReady) return;
  await App.addListener("appStateChange", async ({ isActive }) => {
    if (!isActive || !waitingForPermission) return;
    waitingForPermission = false;
    const permission = await MarketDevice.canInstallUnknownApps();
    if (permission.granted) await launchInstaller();
    else showToast("لم يتم منح إذن تثبيت التطبيقات.", "warning");
  });
  permissionListenerReady = true;
}

/* يفتح مثبت النظام عبر FileProvider دون محاولة تثبيت صامت. */
async function launchInstaller() {
  const path = decodeURIComponent(fileUri.replace(/^file:\/\//, ""));
  const result = await MarketDevice.installApk({ filePath: path });
  if (!result.completed) throw new Error(result.message || "تعذر فتح مثبت Android.");
  showToast("تم فتح مثبت Android لإكمال التحديث.", "success");
}

/* يرفض بيانات APK الناقصة أو روابط الملفات الخارجة عن إصدار المستودع. */
function validateManifest(data) {
  if (!data || data.appId !== "com.wholesale.market" || typeof data.version !== "string" ||
      !Number.isSafeInteger(Number(data.versionCode)) || !Array.isArray(data.assets) || data.assets.length !== 4) {
    throw new Error("بيانات تحديث APK غير صالحة.");
  }
  const seen = new Set();
  for (const item of data.assets) {
    if (!["arm64-v8a", "armeabi-v7a", "x86", "x86_64"].includes(item.abi) || seen.has(item.abi) ||
        typeof item.downloadUrl !== "string" || !item.downloadUrl.startsWith(RELEASE_PREFIX) ||
        !Number.isSafeInteger(Number(item.size)) || Number(item.size) <= 0 || !/^[a-f0-9]{64}$/i.test(item.sha256 || "")) {
      throw new Error("بيانات إحدى حزم APK غير صالحة.");
    }
    seen.add(item.abi);
  }
}
