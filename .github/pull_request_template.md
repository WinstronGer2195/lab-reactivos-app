## Qué cambia

## Checklist
- [ ] Probado contra la base local (`npm run dev:local`), no contra producción.
- [ ] Un cambio de la base va como migración nueva en `supabase/migrations/` (nunca a mano en el panel).
- [ ] La migración es compatible con la app que ya está en producción.
- [ ] Toda tabla nueva tiene RLS; ninguna política deja borrar a `anon`.
- [ ] El seed no trae `config` real (claves, `cloud_url`) y `bash scripts/barrer-secretos.sh --todo` da limpio.
- [ ] Se anotó en `docs/HISTORIAL-DE-CAMBIOS.md` (y en DECISIONES si hubo decisión).
