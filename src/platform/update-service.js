import { Capacitor } from "@capacitor/core";
import { App } from "@capacitor/app";
import { LiveUpdate } from "@capawesome/capacitor-live-update";
import { checkForApkUpdate, applyApkUpdate } from "./apk-updater.js";
import { isValidUpdateVersion } from "./update-validation.js";

const OTA_MANIFEST_URL = "https://raw.githubusercontent.com/husamalaql/wholesale-market/main/live-update-manifest.json";
const OTA_RELEASE_PREFIX = "https://github.com/husamalaql/wholesale-market/releases/download/ota-latest/";

function compareVersions(left, right) {
  const a = String(left || "").split(".").map(Number);
  const b = String(right || "").split(".").map(Number);
  for (let i = 0; i < Math.max(a.length, b.length); i += 1) {
    const difference = (a[i] || 0) - (b[i] || 0);
    if (difference) return difference > 0 ? 1 : -1;
  }
  return 0;
}

/* يجلب بيان OTA ويتحقق من رابط الحزمة وبصمتها قبل قبول التحديث. */
async function fetchOtaManifest() {
  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 15000);
  try {
    const response = await fetch(OTA_MANIFEST_URL + "?t=" + Date.now(), { cache: "no-store", signal: controller.signal });
    if (!response.ok) throw new Error("تعذر الوصول إلى بيانات تحديث الواجهة.");
    const manifest = await response.json();
    if (typeof manifest.version !== "string" || !isValidUpdateVersion(manifest.version) || typeof manifest.bundleId !== "string" ||
        typeof manifest.url !== "string" || !manifest.url.startsWith(OTA_RELEASE_PREFIX) ||
        !/^[a-f0-9]{64}$/i.test(manifest.checksum || "")) {
      throw new Error("بيانات تحديث الواجهة غير صالحة.");
    }
    return manifest;
  } catch (error) {
    if (controller.signal.aborted) throw new Error("انتهت مهلة التحقق من التحديث.");
    if (error instanceof TypeError) throw new Error("تعذر الاتصال للتحقق من التحديث.");
    throw error;
  } finally {
    window.clearTimeout(timeout);
  }
}

/* يدير تحديث APK أولاً عند توفره، ثم تحديث الواجهة OTA مع إبقاء الحزمتين منفصلتين. */
export function createUpdateService() {
  let pendingUpdate = null;
  return {
    async getInstalledVersion() {
      const info = await App.getInfo();
      return info.version || "غير معروف";
    },

    async checkForUpdate() {
      if (Capacitor.getPlatform() !== "android") throw new Error("التحقق من التحديثات متاح في تطبيق Android فقط.");
      if (!navigator.onLine) throw new Error("لا يوجد اتصال بالإنترنت.");
      pendingUpdate = null;

      let apkResult = null;
      let apkError = null;
      try {
        apkResult = await checkForApkUpdate();
      } catch (error) {
        apkError = error;
      }
      if (apkResult?.available) {
        pendingUpdate = { type: "apk" };
        return { available: true, type: "apk", version: apkResult.version, downloaded: apkResult.downloaded, notes: apkResult.notes || "" };
      }

      const manifest = await fetchOtaManifest();
      const appInfo = await App.getInfo();
      const requiresNewerApp =
        (manifest.minAppVersion && compareVersions(appInfo.version, manifest.minAppVersion) < 0) ||
        (manifest.minAppBuild && Number(appInfo.build || 0) < Number(manifest.minAppBuild));
      if (requiresNewerApp) {
        if (apkError) throw new Error("يتطلب تحديث الواجهة APK أحدث، وتعذر التحقق من تحديث APK: " + apkError.message);
        throw new Error("يتطلب تحديث الواجهة تثبيت APK أحدث أولاً.");
      }

      await LiveUpdate.ready();
      const [current, next, bundles] = await Promise.all([
        LiveUpdate.getCurrentBundle(),
        LiveUpdate.getNextBundle(),
        LiveUpdate.getBundles()
      ]);
      if (current?.bundleId !== manifest.bundleId) {
        pendingUpdate = {
          type: "ota",
          manifest,
          alreadyDownloaded: next?.bundleId === manifest.bundleId || (bundles.bundleIds || []).includes(manifest.bundleId)
        };
        return { available: true, type: "ota", version: manifest.version };
      }
      if (apkError) throw new Error("الواجهة محدثة، لكن تعذر التحقق من تحديث APK: " + apkError.message);
      return { available: false };
    },

    async applyPendingUpdate() {
      if (!pendingUpdate) throw new Error("يجب فحص التحديث أولاً.");
      if (pendingUpdate.type === "apk") {
        await applyApkUpdate();
        return;
      }
      const { manifest, alreadyDownloaded } = pendingUpdate;
      try {
        if (!alreadyDownloaded) {
          try {
            await LiveUpdate.downloadBundle({ url: manifest.url, bundleId: manifest.bundleId, checksum: manifest.checksum, artifactType: "zip" });
          } catch (error) {
            if (String(error.code || "") !== "BundleAlreadyExists" && !String(error.message || "").toLowerCase().includes("bundle already exists")) throw error;
            const bundles = await LiveUpdate.getBundles();
            if (!(bundles.bundleIds || []).includes(manifest.bundleId)) throw error;
          }
        }
        await LiveUpdate.setNextBundle({ bundleId: manifest.bundleId });
        await LiveUpdate.reload();
      } catch (error) {
        throw new Error("تعذر تنزيل أو تطبيق تحديث الواجهة: " + (error.message || "خطأ غير معروف."));
      }
    }
  };
}
