import { App } from "@capacitor/app";
import { Capacitor } from "@capacitor/core";
import { ErrorCode, LiveUpdate } from "@capawesome/capacitor-live-update";

const MANIFEST_URL = "https://raw.githubusercontent.com/husamalaql/wholesale-market/main/live-update-manifest.json";
const RELEASE_PREFIX = "https://github.com/husamalaql/wholesale-market/releases/download/ota-latest/";

function compareVersions(left, right) {
  const a = String(left || "").split(".").map(Number);
  const b = String(right || "").split(".").map(Number);
  for (let i = 0; i < Math.max(a.length, b.length); i += 1) {
    const delta = (a[i] || 0) - (b[i] || 0);
    if (delta) return delta > 0 ? 1 : -1;
  }
  return 0;
}

/* يجلب بيان OTA ويتحقق من الإصدار والرابط وبصمة الحزمة قبل قبولها. */
async function fetchManifest() {
  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 15000);
  try {
    const response = await fetch(MANIFEST_URL + "?t=" + Date.now(), {
      cache: "no-store",
      signal: controller.signal
    });
    if (!response.ok) throw new Error("تعذر الوصول إلى بيانات التحديث.");
    const manifest = await response.json();
    if (
      typeof manifest.version !== "string" ||
      !/^\\d+\\.\\d+\\.\\d+\\.\\d+$/.test(manifest.version) ||
      typeof manifest.bundleId !== "string" ||
      typeof manifest.url !== "string" ||
      !manifest.url.startsWith(RELEASE_PREFIX) ||
      !/^[a-f0-9]{64}$/i.test(manifest.checksum || "")
    ) throw new Error("بيانات التحديث غير صالحة.");
    return manifest;
  } catch (error) {
    if (controller.signal.aborted) throw new Error("انتهت مهلة التحقق من التحديث.");
    if (error instanceof TypeError) throw new Error("تعذر الاتصال للتحقق من التحديث.");
    throw error;
  } finally {
    window.clearTimeout(timeout);
  }
}

/* يدير فحص حزمة الواجهة وتنزيلها والتحقق منها وتفعيلها بعد موافقة المستخدم. */
export function createUpdateService() {
  let pendingManifest = null;
  return {
    async getInstalledVersion() {
      const info = await App.getInfo();
      return info.version || "غير معروف";
    },
    async checkForUpdate() {
      if (Capacitor.getPlatform() !== "android") throw new Error("التحديث متاح في تطبيق Android فقط.");
      if (!navigator.onLine) throw new Error("لا يوجد اتصال بالإنترنت.");
      pendingManifest = null;
      const [manifest, appInfo] = await Promise.all([fetchManifest(), App.getInfo()]);
      if (manifest.minAppVersion && compareVersions(appInfo.version, manifest.minAppVersion) < 0) {
        return { available: true, type: "apk-required", version: manifest.version, minAppVersion: manifest.minAppVersion };
      }
      await LiveUpdate.ready();
      const current = await LiveUpdate.getCurrentBundle();
      if (current?.bundleId === manifest.bundleId) return { available: false, version: manifest.version };
      const [next, bundles] = await Promise.all([LiveUpdate.getNextBundle(), LiveUpdate.getBundles()]);
      pendingManifest = {
        ...manifest,
        alreadyDownloaded: next?.bundleId === manifest.bundleId || (bundles.bundleIds || []).includes(manifest.bundleId)
      };
      return { available: true, type: "ota", version: manifest.version };
    },
    async applyPendingUpdate() {
      if (!pendingManifest) throw new Error("يجب فحص التحديث أولاً.");
      const manifest = pendingManifest;
      try {
        if (!manifest.alreadyDownloaded) {
          try {
            await LiveUpdate.downloadBundle({
              url: manifest.url,
              bundleId: manifest.bundleId,
              checksum: manifest.checksum,
              artifactType: "zip"
            });
          } catch (error) {
            if (error.code !== ErrorCode.BundleAlreadyExists) throw error;
            const bundles = await LiveUpdate.getBundles();
            if (!(bundles.bundleIds || []).includes(manifest.bundleId)) throw error;
          }
        }
        await LiveUpdate.setNextBundle({ bundleId: manifest.bundleId });
        await LiveUpdate.reload();
      } catch (error) {
        throw new Error("تعذر تنزيل أو تفعيل التحديث: " + (error.message || "خطأ غير معروف."));
      }
    }
  };
}
