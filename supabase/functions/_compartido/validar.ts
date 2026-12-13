// Validaciones puras de la Edge Function `usuarios` (sin Deno ni Supabase).

export const DOMINIO_INTERNO = 'pl125.local'
export const ROLES = ['admin', 'gerente', 'analista'] as const
export const DEPARTAMENTOS = ['Fisicoquímico', 'Microbiología', 'Molecular'] as const

export type Rol = (typeof ROLES)[number]
export type Resultado<T> = { ok: true; datos: T } | { ok: false; error: string }

const texto = (v: unknown) => (typeof v === 'string' ? v : '')

/** D11: el correo de Supabase es interno y nadie lo ve. */
export const correoInterno = (usuario: string) => `${usuario.toLowerCase()}@${DOMINIO_INTERNO}`

/** D11: NOMBRE + inicial del apellido, en mayúsculas, sin espacios ni tildes. */
export function normalizarUsuario(v: unknown): string {
  return texto(v)
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
}

export type Alta = { usuario: string; nombre: string; departamento: string | null; rol: Rol }

export function validarAlta(c: Record<string, unknown>): Resultado<Alta> {
  const usuario = normalizarUsuario(c.usuario)
  if (!/^[A-Z][A-Z0-9]{1,29}$/.test(usuario)) {
    return { ok: false, error: 'El usuario tiene que ser el nombre más la inicial del apellido (ej.: GERARDOR).' }
  }
  const nombre = texto(c.nombre).trim().replace(/\s+/g, ' ')
  if (nombre.length < 2 || nombre.length > 80) return { ok: false, error: 'Escriba el nombre completo.' }
  const rol = texto(c.rol) as Rol
  if (!ROLES.includes(rol)) return { ok: false, error: 'Rol no válido.' }
  const depto = texto(c.departamento)
  if (rol === 'analista' && !DEPARTAMENTOS.includes(depto as (typeof DEPARTAMENTOS)[number])) {
    return { ok: false, error: 'Elija el departamento del analista.' }
  }
  return { ok: true, datos: { usuario, nombre, departamento: rol === 'analista' ? depto : null, rol } }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function validarUsuarioId(c: Record<string, unknown>): Resultado<string> {
  const id = texto(c.usuario_id)
  return UUID.test(id) ? { ok: true, datos: id } : { ok: false, error: 'Usuario no válido.' }
}

/** Reglas de la contraseña nueva: las de Auth (10, letras y números) más las propias. */
export function validarClaveNueva(nueva: unknown, actual: unknown, base: string): Resultado<string> {
  const clave = texto(nueva)
  if (clave.length < 10) return { ok: false, error: 'La contraseña tiene que tener al menos 10 caracteres.' }
  // bcrypt solo mira los primeros 72 bytes.
  if (new TextEncoder().encode(clave).length > 72) return { ok: false, error: 'La contraseña es demasiado larga.' }
  if (!/[A-Za-z]/.test(clave) || !/[0-9]/.test(clave)) {
    return { ok: false, error: 'La contraseña tiene que tener letras y números.' }
  }
  if (clave === base) return { ok: false, error: 'Elija una contraseña propia, distinta de la contraseña base.' }
  if (clave === texto(actual)) return { ok: false, error: 'La contraseña nueva tiene que ser distinta de la actual.' }
  return { ok: true, datos: clave }
}
