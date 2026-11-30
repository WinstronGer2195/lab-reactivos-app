# PL125 Control de Reactivos — reglas del proyecto

App web (React + TypeScript + Vite + Supabase, en Netlify) para el stock y los movimientos de reactivos del laboratorio de **Control Union Paraguay (CUPY)**, a la par del registro en papel **PL-125**.

Las reglas globales de Fabia (`~/.claude*/CLAUDE.md`) se cargan solas y **mandan sobre este archivo**:
- no se borra nada sin permiso explícito;
- español;
- `dev` → PR → `main` con merge commit;
- migraciones solo desde CI;
- secretos nunca al repo;
- `db dump` siempre con `--schema public`.

Acá van solo las reglas propias de este proyecto.

## Documentos (una sola fuente de verdad)

| Tema | Documento |
|---|---|
| Índice, estado y próximos pasos | `docs/LEEME.md` |
| Decisiones (`Dnn`) y dudas (`E-nn`). **Gana ante cualquier contradicción** | `docs/DECISIONES-Y-DUDAS.md` |
| Qué hace la app | `docs/PRD.md` |
| Cómo se construye | `docs/ESTRUCTURA-Y-SEGURIDAD.md` |
| Qué falta, en orden | `docs/MEJORAS.md` |
| Qué cambió y cuándo | `docs/HISTORIAL-DE-CAMBIOS.md` |

Una decisión nueva se registra en DECISIONES §0 **en el momento**. Los demás documentos la citan por número, sin copiarla, y se suma una línea al HISTORIAL.

## Estado delicado (leer antes de tocar la base)

- **No hay Supabase Auth:** todo entra con la clave anon. La tabla `config` guarda la clave del gerente y las claves de IA (S-01 a S-03 de `docs/seguridad/REVISION-2026-11-29.md`).
- **Seeds:** `config` **nunca** entra en un seed ni en un dump de datos (`-x public.config`).
- **Sin `supabase link`:** para leer de producción se usa `--db-url` con el session pooler. Fabia carga la cadena en su terminal.
- **Puertos de Supabase local:** 563xx (E-02), para convivir con ACCURION (543xx) y Electricidad (553xx).

## Comandos

```
npm run dev      # Vite en http://localhost:3000 (vite.config.ts)
npm run lint     # tsc --noEmit
npm run build    # nunca con dev corriendo
```

## Cómo trabaja Fabia

Por puntos: se hace uno, se reporta corto y se espera su OK. Las decisiones son suyas y la implementación, de Claude. Commit o push solo cuando lo pide.
