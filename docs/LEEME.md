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
  - app publicada en Netlify desde `main` (URL a confirmar, MEJORAS 4.4);
  - base Supabase `diohrpjhwnbwjomntpjk` (Free).
- **Repo:** `WinstronGer2195/lab-reactivos-app`. `dev` está igual a `main` en `ab26777` (21/07), más los cambios de documentación del 29/11, todavía sin commitear.
- **Seguridad:** la revisión del 29/11 encontró que la app **no tiene Auth** y la base está abierta a la clave pública, con la clave del gerente y las claves de IA en la tabla `config`. Detalle: `seguridad/REVISION-2026-11-29.md`.
- **Sin base local, sin migraciones versionadas y sin CI.**

## 3. Próximos pasos (D3)

1. **Base local en Docker y migraciones versionadas**: MEJORAS §1.
2. **Seguridad**: MEJORAS §2. Rotar las claves de IA no espera a nada (lo hace Fabia).
3. **Estética y PL-125**: título «PL125 Control de Reactivos V01» y formato nuevo de la PL-125 en papel. MEJORAS §3, E-01.
4. Latido de Supabase: después de §1 (D4).

Dudas abiertas: **E-01** a **E-04** en DECISIONES §1.
