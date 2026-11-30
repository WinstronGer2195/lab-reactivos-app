# Estructura del proyecto y seguridad — PL125 Control de Reactivos

**Versión:** 0.1 · **Fecha:** 2026-11-29
**Qué es:** el documento **técnico**: stack, carpetas, base de datos, flujo de trabajo y seguridad. Lo funcional está en `PRD.md`.
**Estado:** describe **lo que hay hoy** (§1 a §4) y **a dónde se va** (§5). La migración está planificada en `MEJORAS.md`.

---

## 1. Stack actual

| Pieza | Hoy | Nota |
|---|---|---|
| Frontend | React 19 + TypeScript + Vite 6, `react-router-dom` 7 | Nació en Google AI Studio (de ahí el `importmap` y `metadata.json`) |
| Estilos | Tailwind **por CDN** (`cdn.tailwindcss.com` en `index.html`) | Pasar a Tailwind compilado (S-06) |
| Base | Supabase `diohrpjhwnbwjomntpjk` (Free) con la clave **anon**, **sin Auth** | Ver §4 |
| IA | `@google/genai`, `@anthropic-ai/sdk` y `openai` **desde el navegador** | Pasar a Edge Function (S-01) |
| OCR local | `tesseract.js` | |
| Correo | EmailJS (clave pública en `App.tsx:35`) | |
| Respaldo | Apps Script → Google Sheets (`cloud_url`) | |
| Deploy | Netlify desde `main` (no hay `netlify.toml`) | |
| Repo | `WinstronGer2195/lab-reactivos-app` (privado) | `dev` → PR → `main` |

## 2. Carpetas

```
PL125 directorio base/
├── .claude/
│   ├── settings.json          permisos del proyecto (deny/ask) + hook, versionado
│   ├── hooks/confirmar-borrado.js
│   └── commands/analizar-proyecto.md
├── docs/                      ← toda la documentación (ver LEEME.md)
│   ├── guias/                 recetas traídas de otros proyectos (latido, lecciones ACCURION)
│   └── seguridad/             una revisión por fecha
├── App.tsx                    toda la lógica de estado y sincronización (≈ 900 líneas)
├── components/                una vista por archivo (Inventario, Ingreso, Salida, Historial…)
├── services/                  IA, OCR, caché de imágenes
├── src/supabaseClient.ts      cliente con VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY
├── types.ts · utils.ts
└── migrated_prompt_history/   resto de AI Studio (E-03: sacarlo del repo)
```

**Destino:**
- Pasar `App.tsx`, `components/` y `services/` a `src/` y agregar `supabase/` (§5). Es un refactor aparte, después de tener la base local.
- **Partir `App.tsx`:** con 900 líneas hoy junta estado, sincronización y pantallas.

## 3. Base de datos (hoy)

**El esquema no está versionado.** La única definición escrita está embebida en `components/CloudSyncView.tsx:30-61`:

| Tabla | Clave | Contenido |
|---|---|---|
| `config` | `key` texto | pares clave/valor: `manager_email`, `manager_password`, `analysts` (JSON), `gemini_api_key`, `anthropic_api_key`, `cloud_url` |
| `reagents` | `id` texto | ver PRD §4; `is_deleted` para archivar |
| `transactions` | `id` texto | movimientos `IN` / `OUT` / `ADJUSTMENT`, `analyst` es texto libre |
| `image_cache` | `hash` | resultado de la IA por imagen (no figura en el esquema embebido) |

Políticas: `"Full Access" FOR ALL USING (true) WITH CHECK (true)` en las tres primeras. Hay que confirmar qué tiene producción (consultas de `seguridad/REVISION-2026-11-29.md`).

## 4. Seguridad: estado

Detalle completo en **`seguridad/REVISION-2026-11-29.md`**. En una línea: sin Auth, toda la base es accesible con la clave pública, incluida `config`, que guarda la clave del gerente y las claves de IA. Arreglos en `MEJORAS.md` §1 y §2.

Protecciones de trabajo ya activas:
- `.claude/settings.json`:
  - **deny:** `db push`, `supabase link`, force push, push a `main` y lectura de `.env*`;
  - **ask:** borrados, `git checkout --`, `git restore`, push, merge, `curl`, `node` y `python`;
  - **hook:** `confirmar-borrado.js`.
- Reglas globales de Fabia (`~/.claude-personal/CLAUDE.md`): nada se borra sin permiso, migraciones solo desde CI, `db dump` siempre con `--schema public`.

## 5. Hacia dónde va (igual que Electricidad y ACCURION)

```
rama dev ──push──► CI (typecheck · build · gitleaks · migraciones + seed en Supabase limpio)
   └─ PR dev → main (Fabia mergea con «Create a merge commit»)
        main ──► migraciones.yml: verificar → dry run → db push --db-url (session pooler :5432)
         └────► Netlify despliega
```

- **Base local en Docker (hecho el 29/11, D9):** `npx supabase start` en puertos **563xx** y `npm run dev:local` en `http://localhost:3100`. Studio local: `http://127.0.0.1:56323`. Configuración en `supabase/config.jsonc`.
- **Migraciones versionadas** en `supabase/migrations/`:
  - `0001` es la línea base, tomada de producción con `db dump --schema public` (solo esquema);
  - después, una migración por cambio.
- **Seed local** sin datos reales sensibles. Va **sin** `config` (tiene claves) y se barre por secretos antes de commitear.
- Después: **Supabase Auth** con rol en `app_metadata`, RLS por rol, borrado bloqueado para la API y `auth.uid()` en cada movimiento.
