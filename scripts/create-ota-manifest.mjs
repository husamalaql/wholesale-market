import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { execFileSync } from "node:child_process";

const source = await readFile("src/platform/version.js", "utf8");
const version = source.match(/APP_VERSION\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)"/)?.[1];
if (!version) throw new Error("رقم الإصدار الرباعي غير صالح.");
const [major, minor, patch] = version.split(".").map(Number);
const appVersion = [major,minor,patch].join(".");
const versionCode = major * 1000000 + minor * 1000 + patch;
const bundleId = "wholesale-web-" + version.replaceAll(".","-") + "-" + String(process.env.GITHUB_SHA || "local").slice(0,8);
const archive = "wholesale-web-" + version + ".zip";
execFileSync("zip", ["-qr", "../" + archive, "."], { cwd: "dist" });
const checksum = createHash("sha256").update(await readFile(archive)).digest("hex");
const manifest = {
  version,
  bundleId,
  minAppVersion: appVersion,
  minAppBuild: versionCode,
  url: "https://github.com/husamalaql/wholesale-market/releases/download/ota-latest/" + archive,
  checksum
};
await writeFile("live-update-manifest.json", JSON.stringify(manifest, null, 2) + "\n", "utf8");
console.log("Created", archive, "SHA-256", checksum);
