---
id: 261110-obsidian-plugin-vaz
cim: Obsidian-plugin váz (manifest, build, deploy)
statusz: nyitott
prioritas: magas
felelos:
ag:
letrehozta: claude
letrehozva: 2026-11-10
frissitve: 2026-11-10
fugg: []
---

## Cél
A plugin üres, de építhető és betölthető váza a repó gyökerében, modulregiszterrel. Minden további feladat erre épül.

## Kész, ha
- [ ] `manifest.json`, `package.json`, `tsconfig.json`, `esbuild.config.mjs`, `versions.json`, `styles.css`
- [ ] `src/main.ts` + `src/modules/index.ts` (új modul = új mappa + egy import)
- [ ] `npm run build` és `npm run dev` (watch + másolás a `D_VAULT` alatti plugin-mappába)
- [ ] egy próbaparancs, ami megjelenik az Obsidian parancspalettáján
- [ ] beállítási panel váz (`data.json`)
- [ ] mobilbarát: `isDesktopOnly: false`, nincs Node API
- [ ] `docs/DOCS.md` 5. szakasza és állapottáblája frissítve

## Megjegyzések
A terv: `docs/DOCS.md` 2. és 5. szakasz. A kimenet: `main.js`, `manifest.json`, `styles.css`. Az `obsidian` és `@codemirror/*` csomagok `external`.

## Napló
- 2026-11-10 (claude): felvéve.
