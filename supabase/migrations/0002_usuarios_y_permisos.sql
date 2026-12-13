-- ============================================================================
-- 0002 · Usuarios con Supabase Auth y permisos por rol (D10–D12, MEJORAS 2.4 y 2.5)
-- ============================================================================
-- Hasta acá todo entraba con la clave anon y las cuatro tablas tenían
-- «Full Access» (S-03, S-04). Desde esta migración:
--
--   1. anon no puede leer ni escribir nada. Sin sesión no se ve ningún dato.
--   2. Cada persona tiene su cuenta (public.perfiles) con rol admin, gerente o
--      analista. El rol lo decide la base (rol_actual), nunca la pantalla.
--   3. Contraseña base fija (D12): el alta y cada restablecer dejan una
--      contraseña temporal pendiente que vence a los 15 minutos. Mientras esté
--      pendiente, la persona NO tiene rol: con ella solo se puede cambiarla.
--      La contraseña nunca se guarda acá: Auth guarda su hash.
--   4. Sesión de 24 h desde el ingreso, como en Electricidad: pasado ese plazo
--      la base deja de darle rol aunque el token siga vivo.
--   5. Nada se borra (regla primordial):
--      · sin DELETE ni TRUNCATE para la app en ninguna tabla;
--      · los movimientos no se pueden modificar ni borrar, ni siquiera como
--        postgres (trigger), igual que un registro en papel;
--      · los usuarios se desactivan, no se eliminan.
--   6. Cada movimiento queda firmado por la cuenta que lo cargó (usuario_id) y
--      con su nombre real: la app ya no elige el nombre. Los 305 movimientos
--      anteriores conservan el nombre que tenían.
--   7. image_cache pasa a tener RLS (no tenía).
--   8. config: solo con sesión; escriben solo Admin y Gerente; la fila
--      manager_password queda oculta para todos (ya no se usa, D10).
--
-- Las operaciones sobre cuentas (crear, restablecer, desactivar, reactivar y
-- cambiar la contraseña) las hace la Edge Function `usuarios` con la clave
-- secreta, DESPUÉS de que la base dijo que quien llama puede. Las funciones
-- de servicio de esta migración no tienen execute para anon ni authenticated.
--
-- Modelo: Inspecciones Eléctricas, 0045_contrasena_temporal.sql.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. Esquema interno y privilegios por defecto
-- ----------------------------------------------------------------------------
create schema if not exists interno;
revoke all on schema interno from public, anon, authenticated;

-- Las tablas, funciones y secuencias nuevas ya no nacen abiertas para anon ni
-- authenticated: cada una recibe sus permisos a mano.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, public;

-- Bloqueos genéricos (los usan los triggers de abajo).
create or replace function interno.fn_bloquear_cambio()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using
    errcode = '42501',
    message = format('NO_PERMITIDO: en %s no se modifica ni se borra (%s).', tg_table_name, tg_op);
end;
$$;

-- ----------------------------------------------------------------------------
-- 1. Perfiles: una fila por cuenta de Auth
-- ----------------------------------------------------------------------------
create table public.perfiles (
  id           uuid primary key references auth.users (id),
  -- D11: NOMBRE + inicial del apellido, en mayúsculas, sin espacios ni tildes.
  usuario      text not null unique check (usuario ~ '^[A-Z][A-Z0-9]{1,29}$'),
  nombre       text not null check (length(btrim(nombre)) between 2 and 80),
  departamento text check (departamento in ('Fisicoquímico', 'Microbiología', 'Molecular')),
  rol          text not null check (rol in ('admin', 'gerente', 'analista')),
  activo       boolean not null default true,
  creado_at    timestamptz not null default now(),
  creado_por   uuid references auth.users (id),
  cambiado_at  timestamptz,
  cambiado_por uuid references auth.users (id),
  -- Un analista trabaja siempre en un departamento (filtra sus reactivos).
  check (rol <> 'analista' or departamento is not null)
);

comment on table public.perfiles is
  'D10: una fila por cuenta. Se escribe solo desde la Edge Function usuarios (funciones de servicio). Nunca se borra: se desactiva.';

alter table public.perfiles enable row level security;
revoke all on public.perfiles from public, anon, authenticated;

create trigger perfiles_sin_delete
  before delete on public.perfiles
  for each row execute function interno.fn_bloquear_cambio();
create trigger perfiles_sin_truncate
  before truncate on public.perfiles
  for each statement execute function interno.fn_bloquear_cambio();

-- ----------------------------------------------------------------------------
-- 2. Contraseñas temporales emitidas (nunca la contraseña en sí)
-- ----------------------------------------------------------------------------
create table interno.claves_temporales (
  id             bigint generated always as identity primary key,
  usuario_id     uuid not null references auth.users (id),
  creada_por     uuid references auth.users (id),
  motivo         text not null check (motivo in ('alta', 'restablecer', 'reactivacion')),
  creada_at      timestamptz not null default now(),
  vence_at       timestamptz not null default now() + interval '15 minutes',
  cambiada_at    timestamptz,
  reemplazada_at timestamptz,
  check (cambiada_at is null or reemplazada_at is null)
);

comment on table interno.claves_temporales is
  'D12: contraseñas temporales emitidas. Pendiente = sin cambiada_at ni reemplazada_at. Nada se borra.';

-- Una sola pendiente por persona: emitir otra reemplaza la anterior.
create unique index claves_temporales_pendiente_idx
  on interno.claves_temporales (usuario_id)
  where cambiada_at is null and reemplazada_at is null;

revoke all on interno.claves_temporales from public, anon, authenticated;

create trigger claves_temporales_sin_delete
  before delete on interno.claves_temporales
  for each row execute function interno.fn_bloquear_cambio();
create trigger claves_temporales_sin_truncate
  before truncate on interno.claves_temporales
  for each statement execute function interno.fn_bloquear_cambio();

-- ----------------------------------------------------------------------------
-- 3. Funciones de estado: ¿debe cambiar la clave? ¿sesión vigente? ¿qué rol?
-- ----------------------------------------------------------------------------
create or replace function interno.debe_cambiar_clave(p_usuario uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from interno.claves_temporales c
    where c.usuario_id = p_usuario and c.cambiada_at is null and c.reemplazada_at is null);
$$;

-- D12: 24 h desde el ingreso (el primer «amr» del token) y la sesión tiene que
-- seguir existiendo en Auth sin estar cerrada. Auth borra la sesión al cambiar
-- la contraseña y la Edge Function la cierra (not_after) al restablecer o
-- desactivar: en los dos casos el token viejo deja de servir en el acto.
create or replace function interno.sesion_vigente()
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_claims  jsonb := auth.jwt();
  v_ingreso numeric;
  v_sesion  text;
begin
  if v_claims is null or jsonb_typeof(v_claims -> 'amr') is distinct from 'array' then
    return false;
  end if;

  select min((m ->> 'timestamp')::numeric) into v_ingreso
  from jsonb_array_elements(v_claims -> 'amr') m
  where jsonb_typeof(m -> 'timestamp') = 'number' and (m ->> 'timestamp')::numeric > 0;

  if v_ingreso is null or now() >= to_timestamp(v_ingreso) + interval '24 hours' then
    return false;
  end if;

  v_sesion := v_claims ->> 'session_id';
  if v_sesion is null or v_sesion !~ '^[0-9a-fA-F-]{36}$' then
    return false;
  end if;

  return exists (
    select 1 from auth.sessions s
    where s.id = v_sesion::uuid and (s.not_after is null or s.not_after > now()));
end;
$$;

-- El rol de quien llama, o null si no tiene: sin perfil, desactivado, con la
-- contraseña temporal pendiente o con la sesión vencida.
create or replace function public.rol_actual()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.rol
  from public.perfiles p
  where p.id = (select auth.uid())
    and p.activo
    and not interno.debe_cambiar_clave(p.id)
    and interno.sesion_vigente();
$$;

revoke all on function public.rol_actual() from public, anon;
grant execute on function public.rol_actual() to authenticated, service_role;

-- Lo que la app necesita saber de la propia cuenta al ingresar: quién es y en
-- qué estado está (para mostrar «cambie su contraseña» o «venció»).
create or replace function public.mi_perfil()
returns table (
  usuario        text,
  nombre         text,
  departamento   text,
  rol            text,
  activo         boolean,
  debe_cambiar   boolean,
  clave_vencida  boolean,
  sesion_vigente boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.usuario, p.nombre, p.departamento, p.rol, p.activo,
         interno.debe_cambiar_clave(p.id),
         coalesce((
           select c.vence_at <= now() from interno.claves_temporales c
           where c.usuario_id = p.id and c.cambiada_at is null and c.reemplazada_at is null), false),
         interno.sesion_vigente()
  from public.perfiles p
  where p.id = (select auth.uid());
$$;

revoke all on function public.mi_perfil() from public, anon;
grant execute on function public.mi_perfil() to authenticated;

-- Lista de cuentas para la pantalla de gestión. Admin ve a todos; Gerente ve a
-- todos pero solo puede gestionar analistas (lo decide puede_gestionar).
create or replace function public.listar_usuarios()
returns table (
  id            uuid,
  usuario       text,
  nombre        text,
  departamento  text,
  rol           text,
  activo        boolean,
  debe_cambiar  boolean,
  creado_at     timestamptz,
  gestionable   boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_rol text := public.rol_actual();
begin
  if v_rol is null or v_rol not in ('admin', 'gerente') then
    raise exception using errcode = '42501', message = 'SIN_PERMISO';
  end if;
  return query
    select p.id, p.usuario, p.nombre, p.departamento, p.rol, p.activo,
           interno.debe_cambiar_clave(p.id), p.creado_at,
           (p.id <> auth.uid() and (v_rol = 'admin' or p.rol = 'analista'))
    from public.perfiles p
    order by p.activo desc, p.rol, p.nombre;
end;
$$;

revoke all on function public.listar_usuarios() from public, anon;
grant execute on function public.listar_usuarios() to authenticated;

-- ----------------------------------------------------------------------------
-- 4. Funciones de servicio (solo service_role: las llama la Edge Function)
-- ----------------------------------------------------------------------------
-- Escala de D10: el Admin gestiona a todos; el Gerente, solo analistas. Nadie
-- se gestiona a sí mismo (no se puede desactivar ni restablecer solo).
create or replace function interno.puede_gestionar(p_por uuid, p_rol_objetivo text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.perfiles p
    where p.id = p_por
      and p.activo
      and not interno.debe_cambiar_clave(p.id)
      and (p.rol = 'admin' or (p.rol = 'gerente' and p_rol_objetivo = 'analista')));
$$;

create or replace function interno.emitir_clave(p_objetivo uuid, p_por uuid, p_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update interno.claves_temporales
     set reemplazada_at = now()
   where usuario_id = p_objetivo and cambiada_at is null and reemplazada_at is null;

  insert into interno.claves_temporales (usuario_id, creada_por, motivo)
  values (p_objetivo, p_por, p_motivo);

  -- Cierra las sesiones abiertas: quien entraba con la contraseña anterior deja
  -- de tener rol en el acto (sesion_vigente mira not_after).
  update auth.sessions
     set not_after = now()
   where user_id = p_objetivo and (not_after is null or not_after > now());
end;
$$;

-- ¿Se puede dar de alta esta cuenta? Se pregunta ANTES de crearla en Auth.
-- Sin ninguna cuenta todavía, la única alta posible es la del Admin inicial
-- (ADMINLAB): quien la dispare no gana nada, porque no conoce la contraseña base.
create or replace function public.verificar_alta(p_usuario text, p_rol text, p_por uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.perfiles) then
    if p_usuario = 'ADMINLAB' and p_rol = 'admin' then
      return 'ok';
    end if;
    return 'SIN_PERMISO';
  end if;
  if p_por is null or not interno.puede_gestionar(p_por, p_rol) then
    return 'SIN_PERMISO';
  end if;
  if exists (select 1 from public.perfiles where usuario = p_usuario) then
    return 'USUARIO_EXISTE';
  end if;
  return 'ok';
end;
$$;

create or replace function public.registrar_alta(
  p_id uuid, p_usuario text, p_nombre text, p_departamento text, p_rol text, p_por uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.verificar_alta(p_usuario, p_rol, p_por) <> 'ok' then
    raise exception using errcode = '42501', message = 'SIN_PERMISO';
  end if;
  insert into public.perfiles (id, usuario, nombre, departamento, rol, creado_por)
  values (p_id, p_usuario, btrim(p_nombre), nullif(p_departamento, ''), p_rol, p_por);
  perform interno.emitir_clave(p_id, p_por, 'alta');
end;
$$;

-- Restablecer: deja la contraseña base pendiente de cambio. Después la Edge
-- Function pone la contraseña base en Auth.
create or replace function public.registrar_restablecer(p_objetivo uuid, p_por uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rol    text;
  v_activo boolean;
begin
  select rol, activo into v_rol, v_activo from public.perfiles where id = p_objetivo;
  if v_rol is null or p_objetivo = p_por or not interno.puede_gestionar(p_por, v_rol) then
    raise exception using errcode = '42501', message = 'SIN_PERMISO';
  end if;
  if not v_activo then
    raise exception using errcode = '22023', message = 'DESACTIVADO';
  end if;
  perform interno.emitir_clave(p_objetivo, p_por, 'restablecer');
end;
$$;

-- Desactivar o reactivar. Reactivar deja además una contraseña base pendiente.
create or replace function public.registrar_estado(p_objetivo uuid, p_por uuid, p_activo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rol text;
begin
  select rol into v_rol from public.perfiles where id = p_objetivo;
  if v_rol is null or p_objetivo = p_por or not interno.puede_gestionar(p_por, v_rol) then
    raise exception using errcode = '42501', message = 'SIN_PERMISO';
  end if;
  update public.perfiles
     set activo = p_activo, cambiado_at = now(), cambiado_por = p_por
   where id = p_objetivo;
  if p_activo then
    perform interno.emitir_clave(p_objetivo, p_por, 'reactivacion');
  else
    update auth.sessions
       set not_after = now()
     where user_id = p_objetivo and (not_after is null or not_after > now());
  end if;
end;
$$;

-- Para cambiar la contraseña: ¿tiene una temporal pendiente? ¿venció?
create or replace function public.clave_temporal_pendiente(p_usuario uuid)
returns table (vencida boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select c.vence_at <= now()
  from interno.claves_temporales c
  where c.usuario_id = p_usuario and c.cambiada_at is null and c.reemplazada_at is null;
$$;

create or replace function public.confirmar_cambio_de_clave(p_usuario uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update interno.claves_temporales
     set cambiada_at = now()
   where usuario_id = p_usuario and cambiada_at is null and reemplazada_at is null;
$$;

-- Si un alta quedó a medias (la cuenta se creó en Auth pero no el perfil), se
-- reutiliza esa cuenta en vez de crear otra.
create or replace function public.cuenta_sin_perfil(p_correo text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select u.id from auth.users u
  where lower(u.email) = lower(p_correo)
    and not exists (select 1 from public.perfiles p where p.id = u.id);
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'public.verificar_alta(text, text, uuid)',
    'public.registrar_alta(uuid, text, text, text, text, uuid)',
    'public.registrar_restablecer(uuid, uuid)',
    'public.registrar_estado(uuid, uuid, boolean)',
    'public.clave_temporal_pendiente(uuid)',
    'public.confirmar_cambio_de_clave(uuid)',
    'public.cuenta_sin_perfil(text)'
  ] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end;
$$;

-- ----------------------------------------------------------------------------
-- 5. Tablas existentes: fuera anon, fuera DELETE y TRUNCATE
-- ----------------------------------------------------------------------------
revoke all on public.config, public.reagents, public.transactions, public.image_cache
  from public, anon, authenticated;

-- «Full Access» (USING true) se reemplaza por políticas por rol.
drop policy if exists "Full Access" on public.config;
drop policy if exists "Full Access" on public.reagents;
drop policy if exists "Full Access" on public.transactions;

-- reagents: cualquier rol lee, da de alta y actualiza stock (ingresos y
-- salidas). Archivar (is_deleted) es solo de Admin y Gerente (trigger abajo).
grant select, insert, update on public.reagents to authenticated;

create policy reagents_leer on public.reagents
  for select to authenticated
  using ((select public.rol_actual()) is not null);
create policy reagents_alta on public.reagents
  for insert to authenticated
  with check ((select public.rol_actual()) is not null);
create policy reagents_actualizar on public.reagents
  for update to authenticated
  using ((select public.rol_actual()) is not null)
  with check ((select public.rol_actual()) is not null);

create or replace function interno.reagents_archivar_solo_gerente()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.role() = 'authenticated'
     and new.is_deleted is distinct from old.is_deleted
     and coalesce(public.rol_actual(), '') not in ('admin', 'gerente') then
    raise exception using errcode = '42501', message = 'SOLO_GERENTE: archivar un reactivo es del Gerente.';
  end if;
  return new;
end;
$$;

create trigger reagents_archivar_solo_gerente
  before update on public.reagents
  for each row execute function interno.reagents_archivar_solo_gerente();

-- transactions: se lee y se agrega; nunca se modifica ni se borra.
alter table public.transactions
  add column usuario_id uuid references auth.users (id);

comment on column public.transactions.usuario_id is
  'D10: cuenta que cargó el movimiento (la pone el trigger). Null en los movimientos anteriores a 0002.';

grant select, insert on public.transactions to authenticated;

create policy transactions_leer on public.transactions
  for select to authenticated
  using ((select public.rol_actual()) is not null);
create policy transactions_agregar on public.transactions
  for insert to authenticated
  with check (
    (select public.rol_actual()) is not null
    and (type <> 'ADJUSTMENT' or (select public.rol_actual()) in ('admin', 'gerente')));

-- Firma: la cuenta, el nombre real y la hora del servidor. Lo que mande la app
-- en analyst, usuario_id o timestamp se ignora. Solo actúa con sesión de
-- usuario (el seed y las migraciones no pasan por acá).
create or replace function interno.firmar_movimiento()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_nombre text;
begin
  if auth.role() is distinct from 'authenticated' then
    return new;
  end if;
  select p.nombre into v_nombre from public.perfiles p where p.id = auth.uid();
  if v_nombre is null then
    raise exception using errcode = '42501', message = 'SIN_PERFIL';
  end if;
  new.usuario_id  := auth.uid();
  new.analyst     := case when new.type = 'ADJUSTMENT' then v_nombre || ' (Ajuste)' else v_nombre end;
  new."timestamp" := now();
  return new;
end;
$$;

create trigger transactions_firmar
  before insert on public.transactions
  for each row execute function interno.firmar_movimiento();
create trigger transactions_sin_cambios
  before update or delete on public.transactions
  for each row execute function interno.fn_bloquear_cambio();
create trigger transactions_sin_truncate
  before truncate on public.transactions
  for each statement execute function interno.fn_bloquear_cambio();

-- config: cualquier rol lee; escriben Admin y Gerente. manager_password queda
-- oculta y sin escritura (D10: la reemplazan las cuentas de Auth).
grant select, insert, update on public.config to authenticated;

create policy config_leer on public.config
  for select to authenticated
  using ((select public.rol_actual()) is not null and key <> 'manager_password');
create policy config_escribir on public.config
  for insert to authenticated
  with check ((select public.rol_actual()) in ('admin', 'gerente') and key <> 'manager_password');
create policy config_actualizar on public.config
  for update to authenticated
  using ((select public.rol_actual()) in ('admin', 'gerente') and key <> 'manager_password')
  with check ((select public.rol_actual()) in ('admin', 'gerente') and key <> 'manager_password');

-- image_cache: tenía RLS apagado (S-04). Cualquier rol lee y guarda.
alter table public.image_cache enable row level security;
grant select, insert, update on public.image_cache to authenticated;

create policy image_cache_leer on public.image_cache
  for select to authenticated
  using ((select public.rol_actual()) is not null);
create policy image_cache_guardar on public.image_cache
  for insert to authenticated
  with check ((select public.rol_actual()) is not null);
create policy image_cache_actualizar on public.image_cache
  for update to authenticated
  using ((select public.rol_actual()) is not null)
  with check ((select public.rol_actual()) is not null);

-- perfiles: cada uno ve el suyo (la lista completa va por listar_usuarios).
grant select on public.perfiles to authenticated;

create policy perfiles_propio on public.perfiles
  for select to authenticated
  using (id = (select auth.uid()));
