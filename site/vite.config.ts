import { resolve } from "node:path";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite";

// Add one rollup input per HTML page. The ASCII runtime lives in public/ascii and is served as-is.
export default defineConfig({
  plugins: [tailwindcss()],
  build: { rollupOptions: { input: { home: resolve(import.meta.dirname, "index.html") } } },
});
