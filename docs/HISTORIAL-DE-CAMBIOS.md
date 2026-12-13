# Historial de cambios — PL125 Control de Reactivos

Lo más reciente arriba. Una línea por cambio, citando la decisión (`Dnn`) o el hallazgo (`S-nn`) que lo origina. El detalle de cada commit está en Git.

---

## 2026-12-12
- **Dependencias** (MEJORAS 2.2, S-05): `npm audit fix` sin `--force`; de 13 avisos queda 1 moderado en `@anthropic-ai/sdk` que no aplica a la app. Lint y build OK.
- **Usuarios y permisos, en local** (MEJORAS 2.4 y 2.5, D10–D12): migración `0002_usuarios_y_permisos.sql` con tests pgTAP, Edge Function `usuarios`, login por usuario, cambio obligatorio de contraseña, sesión de 24 h y gestión de usuarios en Configuración. Falta llevarlo a producción (2.5b).
- **Usuarios con Supabase Auth** decididos (D10–D12, cierra E-04); abre E-05. `ci.yml`: la auditoría de dependencias ya frena el CI ante avisos altos.
- **En producción** (PR #1, merge `4c51e9f`): `0001` registrada como línea base, `0002` aplicada por el CI, función `usuarios` publicada y alta de `ADMINLAB`. Desde ahora se entra con usuario y contraseña.
- Se eliminó la función sobrante `smart-handler` del panel (Fabia).
- CI: los tests pgTAP en subcarpetas no se ejecutaban; corregido (`b32faaf`).
- URL de Netlify anotada (MEJORAS 4.4).
- MEJORAS: se quitó el 1.4b duplicado; la rotación de Gemini pasa al final del orden.

## 2026-11-29
- **Cierre de sesión**: primera corrida del CI en GitHub, verde (CI y Migraciones/verificar). Próxima sesión: seguridad (LEEME §3, MEJORAS §2).
- **CI de GitHub** (MEJORAS 1.5): `.github/workflows/ci.yml`, `migraciones.yml` (con paso de línea base para 0001), `dependabot.yml`, plantilla de PR y `scripts/barrer-secretos.sh`.
- **Base local en Docker** (D9, MEJORAS §1.1–1.4):
  - `supabase/config.jsonc` con puertos 563xx;
  - migración `0001_esquema_inicial.sql`, copia fiel de producción;
  - `supabase/seed.sql`, con datos reales de reactivos y movimientos y la config inventada, generado con `scripts/generar-seed.py`;
  - script `npm run dev:local`, que levanta la app en el puerto 3100 contra la base local.
- **Revisión de seguridad**: `docs/seguridad/REVISION-2026-11-29.md` (3 críticas, 2 altas, 4 medias, 2 bajas, 2 info).
- **Respaldo de producción** (MEJORAS §0): `scripts/respaldo-produccion.ps1` y `scripts/comparar-base-vs-excel.py`; contraseña de la base reseteada; el Excel tiene 8 movimientos faltantes y 5 duplicados frente a la base; S-03 confirmada.
- **Permisos de Claude Code** (D6, S-10): se quitaron de `.claude/settings.local.json` `git push`, `git merge`, `curl` y `python3`, más los `curl` a producción; se agregó `.claude/settings.json` con deny/ask y el hook `confirmar-borrado.js`; `.claude/_backup/` va a `.gitignore`.
- **Documentación ordenada** (D1): se creó `docs/` con LEEME, PRD, ESTRUCTURA-Y-SEGURIDAD, DECISIONES-Y-DUDAS, MEJORAS y este HISTORIAL; `guias/` pasó a `docs/guias/`; `CLAUDE.md` del proyecto; README reescrito (antes era el texto genérico de AI Studio).
- **Orden de trabajo** (D3), **latido postergado** (D4) y **título nuevo** (D5) registrados.
- El Excel queda como está (D7); el respaldo se hace solo a pedido (D8).

## Antes del 29/11 (resumen de Git)
- **2026-07-21** FIFO por ingreso salvo que el vencimiento lo contradiga (popup al analista); arreglos de diseño responsive.
- **2026-07-17** El Historial busca en la base, no solo en los últimos 100 movimientos.
- **2026-06-15** Variable de entorno corregida a `VITE_SUPABASE_ANON_KEY`.
- **2026-06-11** Transacciones con patrón pesimista y cola persistente para Sheets; CAS y marca en el historial; banners de error de IA con «Reintentar».
- **2026-05-22** Caché de IA en Supabase, Claude como proveedor, modal de vencimientos con filtro por departamento.
- **2026-04-10** Edición para el gerente, conversión de unidades, varias marcas para el mismo producto.
- **2026-03** OCR local, botón de verificación de Microbiología, FIFO en salidas, lote y vencimiento.
- **2026-02** Primer commit (desde Google AI Studio), Supabase, gerente y analistas, eliminar (archivar) reactivo.
