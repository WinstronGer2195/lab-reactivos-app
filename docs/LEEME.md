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
- **Repo:** `WinstronGer2195/lab-reactivos-app`. `main` = producción, al día con `dev` desde el PR #1 (merge `4c51e9f`, 12/12). Para `gh` hace falta la cuenta WinstronGer2195 (la activa por defecto es IECUPY): usar `GH_TOKEN=$(gh auth token -u WinstronGer2195)` por comando.
- **Seguridad:** desde el 12/12 la app tiene **Supabase Auth** (D10–D12): una cuenta por persona, roles Admin/Gerente/Analista, `anon` sin acceso y movimientos firmados e inmodificables. Siguen pendientes las claves de IA en `config` (S-01, MEJORAS 2.3) y el resto de §2. Revisión original: `seguridad/REVISION-2026-11-29.md`.
- **Función `usuarios`:** se publica a mano desde el panel (Edge Functions → editor), pegando el archivo único generado a partir de `supabase/functions/`, con el nombre `usuarios` desde el inicio y el JWT apagado. Secret: `CLAVE_BASE` (mínimo 10).
- **Respaldo:** el 29/11 se respaldaron la base y el Excel en `../_respaldos/PL125/`, fuera del repo. El próximo respaldo, solo a pedido (D8).
- **Base local:** `npx supabase start` en los puertos 563xx y `npm run dev:local` en `localhost:3100` (D9). Probado por Fabia.
- **Migraciones y CI:** `0001` (línea base) y `0002` (usuarios y permisos) aplicadas en producción por el CI el 12/12. Los 36 tests pgTAP corren en cada push.

## 3. Próximos pasos (D3)

**▶ Próxima sesión, empezar por acá** (detalle en MEJORAS):
1. **Fabia:** dar de alta a CLARAN y a los 6 analistas desde Configuración → Usuarios (2.5e).
2. **Claude, con OK de Fabia:** anular la fila `manager_password` de `config` (2.5c).
3. **Claude:** IA por Edge Function y fuera las claves de `config` (2.3); después 2.6 a 2.9.
4. Excel (0.4, 0.5), **latido** (1.7, D4) y **estética y PL-125** (§3, E-01).
5. **Fabia, al final:** rotar Gemini y Anthropic (2.1).

Dudas abiertas: **E-01** y **E-03** en DECISIONES §1.
