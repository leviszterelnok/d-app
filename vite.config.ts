import { defineConfig } from "vite";

// Tauri-hoz ajánlott beállítás: fix port, nincs képernyő-törlés a terminálban.
export default defineConfig({
  clearScreen: false,
  server: {
    port: 1420,
    strictPort: true,
  },
  build: {
    target: "es2022",
    outDir: "dist",
  },
});
