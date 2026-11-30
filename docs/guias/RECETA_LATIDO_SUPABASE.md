# Receta: latido diario para que un proyecto Supabase gratis no se pause

> **Para Claude:** Fabia pega este archivo en la terminal de un proyecto. Pegarlo **es el pedido
> explícito** de instalar el latido en ese proyecto (regla §9 de su `CLAUDE.md` global). Seguí los
> pasos en orden, adaptá los nombres al proyecto y **preguntá antes** de cualquier cosa marcada con ⚠️.
> Nada de esto autoriza borrar: si hay un keep-alive viejo, se propone desactivarlo y se espera su OK.

Origen: Inspecciones Eléctricas (IECUPY/inspecciones-electricas), migración `0035_latido_diario.sql`,
decisión D112, 24/10/2026. Probado en local de punta a punta.

---

## 1. Qué problema resuelve y qué no

- El plan gratuito de Supabase **pausa el proyecto** si en 7 días no recibe «suficiente actividad de
  base de datos de usuarios». Supabase **no publica el criterio exacto**
  (https://supabase.com/docs/guides/platform/free-project-pausing).
- Lo más fuerte que se puede hacer es un pedido que **entre por la API pública y termine en una
  escritura**. Eso hace el latido: una vez por día, pg_cron llama por pg_net a una función RPC con la
  **clave pública**, y la función actualiza una sola fila.
- **Vive entero dentro del proyecto:** no depende de GitHub Actions ni de otra cuenta. Sirve aunque el
  repo deje de usarse después de la entrega.
- **Límite:** no hay garantía total. Si el proyecto igual se pausa, la tarea se pausa con él y no lo
  despierta. Para producción seria, lo correcto es el plan Pro (sin pausas, con respaldos diarios).

Por qué no las alternativas:
- **Ping a `/auth/v1/health`** (como el keep-alive viejo de PATTortas): no toca la base de datos; para
  este criterio probablemente no cuenta.
- **Escribir en la tabla de auditoría:** ensucia un registro legal con eventos que no pasaron y obliga a
  abrir permisos en la tabla más protegida.
- **GitHub Actions:** depende de que el repo siga activo (GitHub desactiva los workflows programados
  tras 60 días sin actividad). El keep-alive viejo de la cuenta NFdev95 fallaba con `curl exit code 6`
  = **no resolvía el host** (URL mal escrita, secret vacío o con salto de línea, o proyecto borrado).

---

## 2. Antes de escribir nada (verificar en el disco, no de memoria)

1. **¿Hay ya un keep-alive?** Buscar en el repo: `grep -ril "keep.alive\|keepalive\|ping\|health" .github/ supabase/`
   y preguntarle a Fabia si hay una Rutina en claude.ai/code que haga lo mismo. ⚠️ Si existe, **no
   borrarlo**: proponer desactivarlo después de que el latido funcione en producción.
2. **¿El proyecto usa migraciones de la CLI** (`supabase/migrations/`)? Si sí, el latido va como
   migración nueva con el **número siguiente** (las migraciones se numeran en orden de creación; `db
   push` rechaza números menores que el último aplicado).
   ⚠️ Si el proyecto **no** tiene migraciones versionadas, preguntarle a Fabia cómo aplicarlo: el SQL de la
   sección 3 se puede correr en el SQL Editor, pero queda fuera del historial.
3. **¿Las migraciones salen solo de CI?** (regla §8: `.github/workflows/migraciones.yml`). Si sí, la
   migración llega a producción **solo** por PR `dev` → `main`. Nunca `db push` desde la máquina.
4. **Esquema privado.** Este proyecto usa el esquema `interno` para lo que no se expone por la API.
   Buscar si el proyecto tiene uno (`grep -ril "create schema" supabase/migrations/`). Si no hay, crear la
   tabla en un esquema que **no** esté en `[api] schemas` de `supabase/config.toml` (por ejemplo
   `create schema if not exists privado;` + `revoke all on schema privado from anon, authenticated;`).
5. **Extensiones.** `pg_cron` y `pg_net` están en el plan gratuito. Ver si alguna migración ya las crea;
   si no, la migración las crea con `create extension if not exists`.

---

## 3. La migración (adaptar `interno` y el número)

```sql
-- ============================================================================
-- NNNN · Latido diario para que el proyecto gratis no se pause
-- ============================================================================
-- Una vez por día pg_cron llama por pg_net a public.registrar_latido() con la
-- clave pública (nunca la service_role). La función actualiza la única fila de
-- interno.latido: no crece y no se mezcla con auditoría ni datos de negocio.
-- La URL y la clave van en el Vault y se cargan a mano en cada base:
--   select vault.create_secret('<url>/rest/v1/rpc/registrar_latido', 'latido_url');
--   select vault.create_secret('<clave pública>', 'latido_clave_publica');
-- Sin esos dos la tarea no hace nada (así pasa en CI).
-- ============================================================================

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

create table interno.latido (
  id        smallint primary key default 1 check (id = 1),
  ultimo_at timestamptz not null default now(),
  veces     bigint not null default 0
);

revoke all on interno.latido from public, anon, authenticated;
insert into interno.latido (id) values (1);

create or replace function public.registrar_latido()
returns timestamptz
language sql
volatile
security definer
set search_path = ''
as $$
  update interno.latido set ultimo_at = now(), veces = veces + 1 where id = 1
  returning ultimo_at;
$$;

revoke all on function public.registrar_latido() from public, anon, authenticated;
grant execute on function public.registrar_latido() to anon;

create or replace function interno.disparar_latido()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url   text;
  v_clave text;
begin
  select decrypted_secret into v_url   from vault.decrypted_secrets where name = 'latido_url';
  select decrypted_secret into v_clave from vault.decrypted_secrets where name = 'latido_clave_publica';
  if v_url is null or v_clave is null then
    raise notice 'Latido: faltan latido_url o latido_clave_publica en el Vault; no se llama.';
    return;
  end if;
  perform net.http_post(
    url                  := v_url,
    headers              := jsonb_build_object('Content-Type', 'application/json', 'apikey', v_clave),
    body                 := '{}'::jsonb,
    timeout_milliseconds := 30000);
end;
$$;

revoke all on function interno.disparar_latido() from public, anon, authenticated;

-- 12:00 UTC = 09:00 de Paraguay. Si el proyecto ya tiene otra tarea a esa hora, mover esta.
select cron.schedule('latido', '0 12 * * *', 'select interno.disparar_latido()');
```

Puntos de seguridad que no se cambian:
- `registrar_latido()` **solo** para `anon` (ni `authenticated` ni `public`). Lo único que puede hacer
  alguien de afuera es mantener el proyecto activo.
- La tabla no se lee ni se escribe por la API (`revoke all`).
- **Nunca** la `service_role` key en el Vault, en GitHub ni en el código (regla §9).
- `security definer` siempre con `set search_path = ''`.

---

## 4. El test (pgTAP, si el proyecto lo usa: `supabase/tests/database/`)

```sql
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

create temp table antes as select veces from interno.latido where id = 1;

set local role anon;
select isnt(public.registrar_latido(), null, 'con la clave pública se registra el latido');
select throws_ok($$ select * from interno.latido $$, '42501', null, 'la clave pública no lee la tabla');
reset role;

select is((select veces from interno.latido where id = 1), (select veces + 1 from antes), 'cada latido suma uno');
select is((select count(*)::integer from interno.latido), 1, 'la tabla tiene una sola fila');

set local role authenticated;
select throws_ok($$ select public.registrar_latido() $$, '42501', null, 'un usuario con sesión no lo puede llamar');
reset role;

select is((select schedule from cron.job where jobname = 'latido'), '0 12 * * *', 'el latido corre una vez por día');

select * from finish();
rollback;
```

---

## 5. Probar en local (stack de la CLI con Docker)

1. Aplicar sin borrar datos: `npx supabase migration up --local` (**no** `db reset`, que borra la base local).
2. Cargar el Vault **local**. Desde adentro del contenedor de la base, `127.0.0.1` no es la API: se usa
   el gateway por su nombre de contenedor, `supabase_kong_<project_id>:8000` (el `project_id` está en
   `supabase/config.toml`; confirmarlo con `docker ps --format "{{.Names}}" | grep kong`).
   ```sql
   select vault.create_secret('http://supabase_kong_<project_id>:8000/rest/v1/rpc/registrar_latido', 'latido_url');
   select vault.create_secret('<PUBLISHABLE_KEY o ANON_KEY de npx supabase status>', 'latido_clave_publica');
   ```
3. Disparar y verificar:
   ```sql
   select interno.disparar_latido();
   -- unos segundos después:
   select veces, ultimo_at from interno.latido;                     -- veces sube en 1
   select status_code, content from net._http_response order by created desc limit 1;  -- 200
   ```
4. Comprobar que la clave pública no abre otra cosa: llamar con ella a otra RPC privada del proyecto
   (por `curl` a `http://127.0.0.1:<puerto API>/rest/v1/rpc/<otra>`) y ver 401/permission denied.

Detalle conocido: **el gateway local acepta cualquier `apikey`**; en Supabase alojado una clave mala da
401 y queda registrado en `net._http_response`. Funcionan las dos claves públicas: la publicable nueva
(`sb_publishable_…`) y la anon vieja (`eyJ…`).

---

## 6. Producción (lo hace Fabia; Claude le da el paso a paso)

1. La migración llega por el camino del proyecto (PR `dev` → `main` y workflow de migraciones).
   Si el proyecto cuida créditos de Netlify, puede esperar al próximo PR.
2. En el **SQL Editor del proyecto de producción** (confirmar el `<ref>` en la URL del panel):
   ```sql
   select vault.create_secret('https://<ref>.supabase.co/rest/v1/rpc/registrar_latido', 'latido_url');
   select vault.create_secret('<clave pública de producción>', 'latido_clave_publica');
   select name, created_at from vault.secrets where name like 'latido%';   -- dos filas, sin mostrar valores
   ```
   La clave pública es la misma que usa la app (`VITE_SUPABASE_ANON_KEY` en Netlify, o en el panel:
   Project Settings → API Keys). Es pública: no es un secreto, pero no va al repo porque cambia por base.
3. Probar en el momento:
   ```sql
   select interno.disparar_latido();
   select status_code, content from net._http_response order by created desc limit 1;  -- 200 y una fecha
   select veces, ultimo_at from interno.latido;
   ```
4. Al día siguiente, confirmar que corrió solo: `select veces, ultimo_at from interno.latido;`
5. ⚠️ Recién entonces, si había un keep-alive viejo, proponerle a Fabia desactivarlo (no borrarlo).

---

## 7. Registrar

- En el registro de decisiones del proyecto (si existe), una línea con la decisión y el número de migración.
- En la bitácora/HISTORIAL, qué se tocó.
- Barrer secretos antes del commit (el Vault no va al repo; en la migración solo hay nombres, no valores).
