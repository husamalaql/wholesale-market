export const APP_VERSION = "1.0.1.13";
const [major, minor, patch] = APP_VERSION.split(".").slice(0, 3).map(Number);
export const APP_VERSION_CODE = major * 1000000 + minor * 1000 + patch;
export const APP_NAME = "سوق الجملة";
