-- Tests de 0002: usuarios, roles, contraseña temporal, sesión de 24 h y
-- permisos de cada tabla. Corre con `npx supabase test db` (y en CI).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(36);

-- ---------------------------------------------------------------------------
-- Preparación: cuatro cuentas con su sesión abierta
-- ---------------------------------------------------------------------------
insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000000a1', 'testadmin@pl125.local', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000b1', 'testger@pl125.local',   'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000c1', 'testana@pl125.local', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000c2', 'testanb@pl125.local',   'authenticated', 'authenticated');

insert into public.perfiles (id, usuario, nombre, departamento, rol) values
  ('00000000-0000-0000-0000-0000000000a1', 'TESTADMIN', 'Admin Prueba', null, 'admin'),
  ('00000000-0000-0000-0000-0000000000b1', 'TESTGER', 'Gerente Prueba', null, 'gerente'),
  ('00000000-0000-0000-0000-0000000000c1', 'TESTANA', 'Analista Uno', 'Fisicoquímico', 'analista'),
  ('00000000-0000-0000-0000-0000000000c2', 'TESTANB', 'Analista Dos', 'Fisicoquímico', 'analista');

insert into auth.sessions (id, user_id) values
  ('10000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000a1'),
  ('10000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000b1'),
  ('10000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000c1'),
  ('10000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000c2');

insert into public.reagents (id, name, brand, presentation, current_stock, min_stock, department,
                             base_unit, container_type, quantity_per_container, expiry_date)
values ('test-r1', 'Metanol', 'Merck', 'Líquido', 1000, 100, 'Fisicoquímico', 'mL', 'Frasco', 1000, 'N/A');

-- Simula una sesión: cuenta, sesión y hora de ingreso (horas atrás).
create function pg_temp.entrar(p_usuario uuid, p_sesion uuid, p_horas_atras int default 0)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object(
    'sub', p_usuario, 'role', 'authenticated', 'session_id', p_sesion,
    'amr', json_build_array(json_build_object(
      'method', 'password',
      'timestamp', extract(epoch from now() - make_interval(hours => p_horas_atras))::bigint))
  )::text, true);
  set local role authenticated;
end;
$$;
grant execute on function pg_temp.entrar(uuid, uuid, int) to authenticated;

-- ---------------------------------------------------------------------------
-- anon: no ve nada
-- ---------------------------------------------------------------------------
set local role anon;
select throws_ok($$ select * from public.reagents $$, '42501', null, 'anon no lee reactivos');
select throws_ok($$ select * from public.transactions $$, '42501', null, 'anon no lee movimientos');
select throws_ok($$ select * from public.config $$, '42501', null, 'anon no lee config');
select throws_ok($$ select * from public.image_cache $$, '42501', null, 'anon no lee image_cache');
select throws_ok($$ select * from public.perfiles $$, '42501', null, 'anon no lee perfiles');
select throws_ok($$ select public.rol_actual() $$, '42501', null, 'anon no consulta roles');
reset role;

-- ---------------------------------------------------------------------------
-- Analista con sesión vigente
-- ---------------------------------------------------------------------------
select pg_temp.entrar('00000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-0000000000c1');
select is(public.rol_actual(), 'analista', 'el analista tiene su rol');
select is((select count(*)::int from public.reagents where id = 'test-r1'), 1, 'el analista lee reactivos');
select lives_ok($$ update public.reagents set current_stock = 900 where id = 'test-r1' $$, 'el analista actualiza stock');
select throws_ok($$ update public.reagents set is_deleted = true where id = 'test-r1' $$, '42501', null, 'el analista no archiva reactivos');
select lives_ok($$
  insert into public.transactions (id, reagent_id, reagent_name, type, quantity, display_quantity, display_unit, analyst)
  values ('test-t1', 'test-r1', 'Metanol', 'OUT', 100, 100, 'mL', 'Otro Nombre') $$, 'el analista registra una salida');
select is((select analyst from public.transactions where id = 'test-t1'), 'Analista Uno', 'el movimiento queda con su nombre real, no el que mandó la app');
select is((select usuario_id from public.transactions where id = 'test-t1'), '00000000-0000-0000-0000-0000000000c1'::uuid, 'el movimiento queda firmado con su cuenta');
select throws_ok($$
  insert into public.transactions (id, reagent_id, reagent_name, type, quantity, display_quantity, display_unit, analyst)
  values ('test-t2', 'test-r1', 'Metanol', 'ADJUSTMENT', 5, 5, 'mL', 'x') $$, '42501', null, 'el analista no hace ajustes');
select throws_ok($$ update public.transactions set quantity = 1 where id = 'test-t1' $$, '42501', null, 'el analista no modifica movimientos');
select throws_ok($$ delete from public.reagents where id = 'test-r1' $$, '42501', null, 'el analista no borra reactivos');
select throws_ok($$ insert into public.config (key, value) values ('manager_email', 'x@x.com') $$, '42501', null, 'el analista no escribe config');
select is_empty($$ select key from public.config where key = 'manager_password' $$, 'nadie ve manager_password');
select throws_ok($$ select * from public.listar_usuarios() $$, '42501', null, 'el analista no lista usuarios');
select is((select count(*)::int from public.perfiles), 1, 'el analista solo ve su propio perfil');
select throws_ok($$ select public.registrar_restablecer('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000c1') $$, '42501', null, 'las funciones de servicio no se llaman con sesión de usuario');
reset role;

-- Ni siquiera postgres modifica o borra un movimiento.
select throws_ok($$ delete from public.transactions where id = 'test-t1' $$, '42501', null, 'un movimiento no se borra ni como postgres');
select throws_ok($$ update public.transactions set quantity = 1 where id = 'test-t1' $$, '42501', null, 'un movimiento no se modifica ni como postgres');
select throws_ok($$ delete from public.perfiles where usuario = 'TESTANB' $$, '42501', null, 'un perfil no se borra');

-- ---------------------------------------------------------------------------
-- Sesión de 24 h
-- ---------------------------------------------------------------------------
select pg_temp.entrar('00000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-0000000000c1', 25);
select is(public.rol_actual(), null, 'pasadas 24 h desde el ingreso no hay rol');
select is_empty($$ select id from public.reagents $$, 'con la sesión vencida no se ve ningún reactivo');
reset role;

-- ---------------------------------------------------------------------------
-- Gerente y Admin
-- ---------------------------------------------------------------------------
select pg_temp.entrar('00000000-0000-0000-0000-0000000000b1', '10000000-0000-0000-0000-0000000000b1');
select lives_ok($$
  insert into public.transactions (id, reagent_id, reagent_name, type, quantity, display_quantity, display_unit, analyst)
  values ('test-t3', 'test-r1', 'Metanol', 'ADJUSTMENT', 800, 800, 'mL', 'GERENTE (Ajuste)') $$, 'la gerente hace ajustes');
select is((select analyst from public.transactions where id = 'test-t3'), 'Gerente Prueba (Ajuste)', 'el ajuste queda a nombre de la gerente');
select lives_ok($$ insert into public.config (key, value) values ('manager_email', 'clara@ejemplo.com')
                   on conflict (key) do update set value = excluded.value $$, 'la gerente escribe config');
select is((select count(*)::int from public.listar_usuarios() where gestionable and usuario like 'TEST%'), 2, 'la gerente solo puede gestionar a los dos analistas');
reset role;

select pg_temp.entrar('00000000-0000-0000-0000-0000000000a1', '10000000-0000-0000-0000-0000000000a1');
select is((select count(*)::int from public.listar_usuarios() where gestionable and usuario like 'TEST%'), 3, 'el admin gestiona a todos menos a sí mismo');
reset role;

-- ---------------------------------------------------------------------------
-- Escala de gestión y contraseña temporal (funciones de servicio)
-- ---------------------------------------------------------------------------
select throws_ok($$ select public.registrar_restablecer('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b1') $$,
  '42501', null, 'la gerente no restablece al admin');
select lives_ok($$ select public.registrar_restablecer('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1') $$,
  'la gerente restablece a un analista');

select pg_temp.entrar('00000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-0000000000c1');
select is(public.rol_actual(), null, 'con la contraseña temporal pendiente no hay rol');
select is((select debe_cambiar from public.mi_perfil()), true, 'mi_perfil avisa que tiene que cambiarla');
reset role;

select is(public.verificar_alta('NUEVOX', 'analista', null), 'SIN_PERMISO', 'con cuentas creadas, nadie se da de alta solo');

select * from finish();
rollback;
