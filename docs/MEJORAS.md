# Mejoras y pendientes — PL125 Control de Reactivos

Backlog ordenado según **D3**. Cada punto cita su origen (`S-nn` = `seguridad/REVISION-2026-11-29.md`). Al terminar un punto: se marca `[x]` con la fecha, se anota una línea en el HISTORIAL y, si hubo decisión, en DECISIONES.

> **▶ PRIMER PENDIENTE DE LA PRÓXIMA SESIÓN: §2 Seguridad**, en este orden:
> rotar Gemini (Fabia) → 2.2 `npm audit fix` → 2.4 migración 0002 (sin `DELETE` para `anon`, `config` sin escritura pública, RLS en `image_cache`) → 1.5b environment `produccion` y secret → PR `dev` → `main`.
> El detalle está en `LEEME.md` §3. §0 y §1 ya están hechos (29/11).

> **Lo único que no espera:** rotar las claves de Gemini y Anthropic (S-01). Lo hace Fabia en las consolas de Google AI Studio y de Anthropic, en cualquier momento. Mientras sigan guardadas en `config`, la clave nueva vuelve a quedar expuesta, así que conviene rotarlas **otra vez** cuando se termine §2.3.

---

## §0 Respaldo antes de tocar nada (prioridad 0)

- [x] **0.1** (29/11) Respaldo de la base con `scripts/respaldo-produccion.ps1` en `../_respaldos/PL125/2026-11-29_2307/`: 305 movimientos, 129 reactivos, 5 filas de `config` y 21 de `image_cache`. Se reseteó la contraseña de la base, porque ninguna de las dos conocidas funcionaba; nada la usaba.
- [x] **0.2** (29/11) Excel descargado y Apps Script copiado, en `../_respaldos/PL125/2026-11-29/`. El Apps Script desplegado es idéntico al de `CloudSyncView.tsx`.
- [x] **0.3** (29/11) Comparación con `scripts/comparar-base-vs-excel.py`, resultado en `COMPARACION-base-vs-excel.txt`:
  - **faltan 8 movimientos en el Excel**: 6 ajustes, que la app nunca envía, y 2 movimientos comunes (12/04 y 01/06), anteriores a la cola del 11/06;
  - **5 filas duplicadas** (03/07, 24/07, 01/09 y dos el 18/11), producidas por la cola al reenviar algo que ya había llegado;
  - en el Excel no hay nada que falte en la base.
- [x] **0.3b** ~~Completar el Excel~~ → **no se hace** (D7). El Excel queda como está y la base es la referencia.
- [x] **0.3c** Respaldo periódico → **solo cuando Fabia lo pida** (D8). Se corre `scripts/respaldo-produccion.ps1`.
- [ ] **0.4** Corregir por qué el Excel puede perder datos:
  - La app envía con `mode: 'no-cors'` (`App.tsx:291`), así que nunca ve la respuesta. Saca el movimiento de la cola aunque el Apps Script haya respondido `ERROR`.
  - `lock.tryLock` no se comprueba: si el lock no se consigue, igual escribe.
  - Los ajustes del gerente **no se envían nunca** al Excel: `handleEditReagent` no llama a `syncToSheets`. Y si llegaran, el script los anotaría como «SALIDA».
  - El script tiene que ignorar un `ID TRANSACCIÓN` que ya está en la hoja, para que un reenvío no duplique.
  - Marca y CAS no llegan a la planilla.
- [ ] **0.5** El botón **«Recuperar historial»** vuelve a enviar todos los movimientos uno por uno, así que **duplica filas**. Además, la acción `BULK_LOG_TRANSACTIONS` del script **borra la hoja** (`sheet.clear()`). No usarlo hasta corregirlo.

## §1 Próxima sesión — base local en Docker y migraciones versionadas (prioridad 1)

- [x] **1.1** (29/11) `npx supabase init` (CLI 3.4). Genera `supabase/config.jsonc`, no `config.toml`. Queda con `project_id: "pl125"`, puertos 563xx (D9), signups apagados y analytics apagado.
- [x] **1.2** (29/11) `supabase/migrations/0001_esquema_inicial.sql`: el `esquema.sql` del respaldo 2026-11-29_2307, con un encabezado. Es copia **fiel** de producción, problemas de seguridad incluidos.
- [x] **1.3** (29/11) `supabase/seed.sql`, generado con `scripts/generar-seed.py`:
  - reagents y transactions reales;
  - **config inventada**: sin claves de IA, **sin `cloud_url`** (así no se escribe en el Excel real) y con la clave de gerente `local1234`;
  - sin image_cache.

  Barrido de secretos en 0 y control positivo con 437 filas.
- [x] **1.4** (29/11) `npx supabase start` aplicó 0001 y el seed: 129 reactivos y 305 movimientos, igual que producción. `npm run dev:local` levanta la app en `http://localhost:3100` contra la base local (`.env.docker.local`, ignorado por Git). Verificado: la app usa `127.0.0.1:56321` y la API devuelve 305 movimientos.
- [ ] **1.4b** Fabia recorre la app en `localhost:3100`: entrar como gerente con `local1234`, hacer un ingreso y una salida, y confirmar que aparecen en Studio (`http://127.0.0.1:56323`).
- [x] **1.4b** (29/11) Fabia hizo una carga en `localhost:3100` y apareció en el Historial.
- [x] **1.5** (29/11) CI armado en `.github/`, adaptado de Electricidad:
  - `ci.yml`: barrido de secretos, `npm audit` (informativo hasta 2.2), tipos y build;
  - `migraciones.yml`:
    - `verificar`: Supabase limpio, lint y drift (leyendo el JSON de la CLI 3.4);
    - `aplicar`: solo `main`, `--db-url`, environment `produccion`;
  - `dependabot.yml` y la plantilla de PR.

  En local pasan los tipos, el lint, el drift y el barrido. Falta la primera corrida en GitHub.
- [ ] **1.5b** Fabia crea en GitHub el environment **`produccion`** (solo rama `main`) y su secret **`SUPABASE_DB_URL`** (session pooler con la contraseña nueva, percent-encodeada).
- [ ] **1.6** Registrar `0001` como aplicada en producción. Lo hace **solo** el paso «Línea base» de `aplicar`, en el primer merge a `main` que traiga `supabase/`. Ese paso solo marca la migración, no ejecuta su SQL, y se frena si producción no tiene las 4 tablas.
- [ ] **1.6b** Netlify: confirmar que los **branch deploys y deploy previews están apagados**, para que un push a `dev` o un PR no gaste créditos.
- [ ] **1.7** Recién después: el **latido** como migración (D4).

## §2 Seguridad (prioridad 2, revisión del 29/11)

- [ ] **2.1** Rotar las claves de Gemini y Anthropic (S-01). Lo hace Fabia; ver el aviso de arriba.
- [ ] **2.2** `npm audit fix`, **sin** `--force` (S-05): 1 crítica (`protobufjs`), 3 altas.
- [ ] **2.3** IA por Edge Function con la clave en los secrets de Supabase, y quitar las filas `*_api_key` de `config` con OK (S-01, S-07).
- [ ] **2.4** Parche rápido de RLS, como migración: sin `delete` para `anon` en ninguna tabla, y `config` sin escritura pública (S-03, S-04).
- [ ] **2.5** **Supabase Auth** (E-04): rol en `app_metadata`, RLS por rol, `auth.uid()` en cada movimiento por trigger y sin clave del gerente en `config` (S-02, S-03, S-08).
- [ ] **2.6** Quitar «Nube Dual» (URL y clave de Supabase editables desde la app) y fijar `cloud_url` (S-04).
- [ ] **2.7** Tailwind compilado, sin `importmap`, `netlify.toml` con CSP y headers (S-06).
- [ ] **2.8** Escapar `.` y `*` en la búsqueda del Historial (S-11).
- [ ] **2.9** Limitar EmailJS al dominio de la app desde su panel (S-12).

## §3 Estética y PL-125 (pendiente, prioridad 3)

- [ ] **3.1** Título de la app: **«PL125 Control de Reactivos V01»** en la pantalla de ingreso, `<title>` y la barra superior (D5).
- [ ] **3.2** **Pedir la PL-125 física con su formato nuevo** (E-01) y alinear las columnas de la app con las del papel, en las pantallas, en el Historial y en la exportación al Cuaderno Electrónico.
- [ ] **3.3** (a definir con Fabia) otros cambios visuales.

## §4 Orden y mantenimiento

- [ ] **4.1** Sacar `migrated_prompt_history/` del repo (E-03, necesita OK).
- [ ] **4.2** Pasar el código a `src/` y partir `App.tsx` (≈ 900 líneas): estado, sincronización y pantallas.
- [ ] **4.3** `package.json`: nombre `pl125-control-reactivos` y versión `0.1.0` (bumps menores, regla global §4).
- [ ] **4.4** Netlify: confirmar la URL del sitio y anotarla en LEEME §2.
