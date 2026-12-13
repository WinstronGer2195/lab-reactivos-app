// Cuentas de usuario con Supabase Auth (D10–D12).
// La base decide el rol (rol_actual / mi_perfil); acá solo se arma el pedido.
import type { Session, SupabaseClient } from '@supabase/supabase-js';
import type { Department } from '../types';

export type RolCuenta = 'admin' | 'gerente' | 'analista';

export interface MiPerfil {
  usuario: string;
  nombre: string;
  departamento: Department | null;
  rol: RolCuenta;
  activo: boolean;
  debe_cambiar: boolean;
  clave_vencida: boolean;
  sesion_vigente: boolean;
}

export interface CuentaListada {
  id: string;
  usuario: string;
  nombre: string;
  departamento: Department | null;
  rol: RolCuenta;
  activo: boolean;
  debe_cambiar: boolean;
  creado_at: string;
  gestionable: boolean;
}

export const DURACION_SESION_MS = 24 * 60 * 60 * 1000; // D12

const DOMINIO_INTERNO = 'pl125.local';

/** D11: NOMBRE + inicial del apellido, en mayúsculas, sin espacios ni tildes. */
export const normalizarUsuario = (v: string) =>
  v.normalize('NFD').replace(/[̀-ͯ]/g, '').toUpperCase().replace(/[^A-Z0-9]/g, '');

/** Sugerencia de usuario a partir del nombre completo: «Gerardo Riquelme» → GERARDOR. */
export const sugerirUsuario = (nombre: string) => {
  const partes = nombre.trim().split(/\s+/).filter(Boolean);
  if (partes.length === 0) return '';
  const inicial = partes.length > 1 ? partes[partes.length - 1].charAt(0) : '';
  return normalizarUsuario(partes[0] + inicial);
};

const correoInterno = (usuario: string) => `${normalizarUsuario(usuario).toLowerCase()}@${DOMINIO_INTERNO}`;

export async function entrar(supabase: SupabaseClient, usuario: string, clave: string): Promise<string | null> {
  const { error } = await supabase.auth.signInWithPassword({ email: correoInterno(usuario), password: clave });
  if (!error) return null;
  if (error.message.toLowerCase().includes('banned')) return 'Su usuario está desactivado. Consulte al Gerente.';
  if (error.status === 400 || error.message.toLowerCase().includes('invalid')) return 'Usuario o contraseña incorrectos.';
  return 'No se pudo ingresar. Verifique la conexión.';
}

export async function leerMiPerfil(supabase: SupabaseClient): Promise<MiPerfil | null> {
  const { data, error } = await supabase.rpc('mi_perfil');
  if (error || !Array.isArray(data) || data.length === 0) return null;
  return data[0] as MiPerfil;
}

/** Hora del ingreso (el primer «amr» del token): la sesión dura 24 h desde ahí. */
export function horaDeIngreso(sesion: Session | null): number | null {
  try {
    const carga = sesion?.access_token.split('.')[1];
    if (!carga) return null;
    const json = JSON.parse(atob(carga.replace(/-/g, '+').replace(/_/g, '/')));
    const marcas = (json.amr ?? []).map((m: { timestamp?: number }) => m.timestamp).filter((t: unknown) => typeof t === 'number');
    return marcas.length ? Math.min(...marcas) * 1000 : null;
  } catch {
    return null;
  }
}

type Respuesta = { ok: boolean; error?: string; codigo?: string; usuario?: string };

async function llamarFuncion(supabase: SupabaseClient, cuerpo: Record<string, unknown>): Promise<Respuesta> {
  const { data, error } = await supabase.functions.invoke('usuarios', { body: cuerpo });
  if (!error) return { ok: true, ...(data ?? {}) };
  // Las respuestas con error traen { error, codigo } en el cuerpo.
  try {
    const cuerpoError = await (error as { context?: Response }).context?.json();
    if (cuerpoError?.error) return { ok: false, error: cuerpoError.error, codigo: cuerpoError.codigo };
  } catch { /* sin cuerpo */ }
  return { ok: false, error: 'No se pudo completar la operación. Verifique la conexión.' };
}

export const cambiarClave = (supabase: SupabaseClient, claveActual: string, claveNueva: string) =>
  llamarFuncion(supabase, { accion: 'cambiar_clave', clave_actual: claveActual, clave_nueva: claveNueva });

export const crearCuenta = (
  supabase: SupabaseClient,
  datos: { usuario: string; nombre: string; rol: RolCuenta; departamento: Department | null },
) => llamarFuncion(supabase, { accion: 'crear', ...datos });

export const gestionarCuenta = (
  supabase: SupabaseClient,
  accion: 'restablecer' | 'desactivar' | 'reactivar',
  usuarioId: string,
) => llamarFuncion(supabase, { accion, usuario_id: usuarioId });

export async function listarCuentas(supabase: SupabaseClient): Promise<CuentaListada[]> {
  const { data, error } = await supabase.rpc('listar_usuarios');
  if (error) throw new Error(error.message);
  return (data ?? []) as CuentaListada[];
}

/** Reglas de la contraseña nueva (las mismas que valida la Edge Function). */
export function problemaConClave(nueva: string, repetida: string, actual: string): string | null {
  if (nueva.length < 10) return 'Al menos 10 caracteres.';
  if (!/[A-Za-z]/.test(nueva) || !/[0-9]/.test(nueva)) return 'Tiene que tener letras y números.';
  if (nueva === actual) return 'Tiene que ser distinta de la actual.';
  if (nueva !== repetida) return 'Las dos contraseñas no coinciden.';
  return null;
}
