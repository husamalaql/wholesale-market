/** يتحقق من رقم إصدار OTA الرباعي بصيغة major.minor.patch.counter. */
export function isValidUpdateVersion(version) {
  return typeof version === "string" && /^\d+\.\d+\.\d+\.\d+$/.test(version);
}
