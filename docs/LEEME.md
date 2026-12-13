# PL125 Control de Reactivos (CUPY) — léeme primero

App web para llevar el stock y los movimientos de reactivos del laboratorio de Control Union Paraguay, a la par del registro en papel **PL-125**.
**Actualizado:** 2026-11-29.

---

## 1. Qué documento manda para qué (una sola fuente de verdad)

| Tema | Documento que manda |
|---|---|
| Decisiones (`Dnn`) y dudas abiertas (`E-nn`). **Gana ante contradicciones** | `DECISIONES-Y-DUDAS.md` |
| Qué hace la app: roles, módulos, reglas | `PRD.md` |
| Cómo se construye: stack, carpetas, base, flujo, seguridad | `ESTRUCTURA-Y-SEGURIDAD.md` |
| Qué falta hacer, en orden | `MEJORAS.md` |
| Qué cambió y cuándo | `HISTORIAL-DE-CAMBIOS.md` |
| Revisiones de seguridad | `seguridad/REVISION-AAAA-MM-DD.md` |
| Recetas traídas de otros proyectos (latido, lecciones de ACCURION) | `guias/` |
| Estado y próximos pasos | este archivo (§2 y §3) |

**Cómo se mantiene:**
1. Una decisión de Fabia se registra en DECISIONES §0.
2. Si cambia lo que hace la app, se corrige el PRD o la ESTRUCTURA citando la decisión.
3. Se suma una línea al HISTORIAL.
4. Si cambia el estado, se actualiza este archivo.

**Resguardo:** las copias previas a una modificación van a `_backup/`, fuera del repo. **Nada se borra.**

---

## 2. Estado al 29/11

- **Producción:**
  - app publicada en Netlify desde `main`: `https://pl125-control-reactivos.netlify.app`;
  - base Supabase `diohrpjhwnbwjomntpjk` (Free).
- **Repo:** `WinstronGer2195/lab-reactivos-app`. `main` sigue en `ab26777` (21/07), que es lo publicado. `dev` lleva adelante todo lo del 29/11 (documentación, base local, migración 0001, CI), subido a GitHub. Todavía no hay PR a `main`.
- **Seguridad:** la revisión del 29/11 encontró que la app **no tiene Auth** y que la base está abierta a la clave pública (S-03, confirmada en producción). La tabla `config` guarda la clave del gerente y la de Gemini. Detalle: `seguridad/REVISION-2026-11-29.md`.
- **Respaldo:** el 29/11 se respaldaron la base y el Excel en `../_respaldos/PL125/`, fuera del repo. El próximo respaldo, solo a pedido (D8).
- **Base local:** `npx supabase start` en los puertos 563xx y `npm run dev:local` en `localhost:3100` (D9). Probado por Fabia.
- **Migraciones y CI:** `0001_esquema_inicial.sql` es la línea base. La primera corrida en GitHub (29/11) pasó **CI** y **Migraciones/verificar**; `aplicar` no corrió porque era `dev`.

## 3. Próximos pasos (D3)

**▶ Próxima sesión, empezar por acá: SEGURIDAD (MEJORAS §2)**
1. **Fabia:** rotar la clave de **Gemini** en Google AI Studio (S-01).
2. **Claude:** `npm audit fix` (sin `--force`), probar con `npm run dev:local` y el CI (MEJORAS 2.2).
3. **Claude:** migración **0002**, que le quita a `anon` el `DELETE` en todas las tablas y la escritura en `config`, y activa RLS en `image_cache` (MEJORAS 2.4, S-03/S-04). Se prueba en la base local, con tests pgTAP, y pasa por el CI.
4. **Fabia, antes del primer PR a `main`:** crear en GitHub el environment `produccion` (solo `main`) con el secret `SUPABASE_DB_URL` (MEJORAS 1.5b). Claude la guía paso a paso.
5. **PR `dev` → `main`**: un solo deploy de Netlify, con todo lo anterior junto.

Después: el resto de §2 (IA por Edge Function, Supabase Auth); **estética y PL-125** (§3: título «PL125 Control de Reactivos V01» y formato nuevo de la PL-125 en papel, E-01); **latido** (D4).

Dudas abiertas: **E-01** a **E-04** en DECISIONES §1.
