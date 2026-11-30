# Decisiones y dudas — PL125 Control de Reactivos

**Este documento gana ante cualquier contradicción con los demás.**
Decisiones: `Dnn`. Dudas abiertas: `E-nn`. Una decisión nueva se anota acá en el momento, se cita por número en los otros documentos y suma una línea al HISTORIAL.

---

## §0 Decisiones

| N.º | Fecha | Decisión | Origen |
|---|---|---|---|
| D1 | 2026-11-29 | La documentación vive en `docs/`, con el mismo orden que Inspecciones Eléctricas: LEEME (índice y estado), PRD, ESTRUCTURA-Y-SEGURIDAD, DECISIONES-Y-DUDAS, MEJORAS e HISTORIAL. Cada tema va en un solo documento. | Fabia |
| D2 | 2026-11-29 | Trabajo en `dev`; a `main` solo por PR con merge commit (regla global §3). | Regla global |
| D3 | 2026-11-29 | **Orden de trabajo:** (1) base local en Docker con migraciones versionadas; (2) arreglos de seguridad de la revisión del 29/11; (3) cambios estéticos. | Fabia |
| D4 | 2026-11-29 | El **latido** de Supabase (`docs/guias/RECETA_LATIDO_SUPABASE.md`) se instala **después** de tener migraciones versionadas, como una migración más y no por SQL Editor. Hasta entonces sigue el keep-alive de la app (`App.tsx:271-279`). | Fabia |
| D5 | 2026-11-29 | Título de la app: **«PL125 Control de Reactivos V01»** (reemplaza «ReagentFlow»). Pendiente de aplicar. | Fabia |
| D6 | 2026-11-29 | Permisos de Claude Code: `.claude/settings.json` versionado con deny/ask y hook de borrado; se quitaron de `settings.local.json` `git push`, `git merge`, `curl` y `python3` (copia en `.claude/_backup/`). | Fabia |
| D7 | 2026-11-29 | El Excel no se completa con los 8 movimientos que faltan ni se marcan los 5 duplicados: queda como está. **La base es el registro de referencia.** | Fabia |
| D8 | 2026-11-29 | El respaldo de producción (`scripts/respaldo-produccion.ps1`) se corre **solo cuando Fabia lo pide**; no hay respaldo programado. | Fabia |
| D9 | 2026-11-29 | **Base local en Docker:** puertos 563xx (API 56321, DB 56322, Studio 56323, Mailpit 56324), para convivir con ACCURION (543xx) y Electricidad (553xx). La app contra la base local se levanta con `npm run dev:local` en el puerto **3100**, un origen distinto del 3000 para que el `localStorage` viejo (URL de producción, `cloud_url`) no se mezcle. El seed local nunca lleva `cloud_url` ni claves. | Fabia (pidió la base local); puertos por propuesta de Claude |

## §1 Dudas abiertas

| N.º | Fecha | Duda | Quién responde |
|---|---|---|---|
| E-01 | 2026-11-29 | **Formato nuevo de la PL-125 en papel.** Hay que pedirlo para sumar las columnas nuevas (CAS, marca, verificación Conforme/No Conforme, lote en salidas) y que el papel y la app queden a la par. ¿Quién lo emite y cuándo? | Fabia / Calidad CUPY |
| ~~E-02~~ | 2026-11-29 | Puertos de la base local → resuelta en **D9**. | — |
| E-03 | 2026-11-29 | `migrated_prompt_history/` (1,7 MB, resto de AI Studio): ¿sacarlo del repo (`git rm --cached` + mover a una carpeta fuera del repo)? Es un borrado del índice de Git: necesita OK explícito. | Fabia |
| E-04 | 2026-11-29 | Usuarios con Supabase Auth: ¿una cuenta por analista con correo propio, o cuentas por departamento? Define cómo queda la trazabilidad (S-08). | Fabia |
