import { defineConfig } from "vite";

/** يبني ملفات الواجهة والوحدات البرمجية في مجلد Capacitor النهائي. */
export default defineConfig({
  root: "www",
  base: "./",
  build: {
    outDir: "../dist",
    emptyOutDir: true,
    sourcemap: false
  }
});
