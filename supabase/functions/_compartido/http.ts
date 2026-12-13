// Piezas comunes de las Edge Functions: CORS, respuestas y los dos clientes de
// Supabase. Adaptado de Inspecciones Eléctricas.
//
// Dos clientes, a propósito:
//   · clienteDeQuienLlama: usa el JWT de la persona. El chequeo de permiso va
//     por acá, así la base aplica rol_actual() con su sesión de 24 h.
//   · clienteAdmin: usa la clave secreta que Supabase inyecta en el entorno de
//     la función (nunca pasa por GitHub ni por la app). Solo se usa DESPUÉS de
//     que la base dijo que sí, y solo para lo que la API común no permite.
import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2'

const URL_SUPABASE = Deno.env.get('SUPABASE_URL') ?? ''

// Proyectos nuevos: SUPABASE_PUBLISHABLE_KEYS / SUPABASE_SECRET_KEYS (JSON con
// la clave «default»). Proyectos y stack local con claves legadas:
// SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY. Se aceptan las dos.
function claveDelEntorno(nueva: string, legada: string): string {
  const json = Deno.env.get(nueva)
  if (json) {
    try {
      const claves = JSON.parse(json) as Record<string, string>
      if (claves.default) return claves.default
    } catch {
      // cae a la legada
    }
  }
  const valor = Deno.env.get(legada)
  if (!valor) throw new Error(`Falta ${nueva} o ${legada} en el entorno de la función.`)
  return valor
}

const SIN_SESION = { persistSession: false, autoRefreshToken: false }

export function clientePublico(): SupabaseClient {
  return createClient(URL_SUPABASE, claveDelEntorno('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY'), {
    auth: SIN_SESION,
  })
}

export function clienteDeQuienLlama(autorizacion: string): SupabaseClient {
  return createClient(URL_SUPABASE, claveDelEntorno('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY'), {
    global: { headers: { Authorization: autorizacion } },
    auth: SIN_SESION,
  })
}

export function clienteAdmin(): SupabaseClient {
  return createClient(URL_SUPABASE, claveDelEntorno('SUPABASE_SECRET_KEYS', 'SUPABASE_SERVICE_ROLE_KEY'), {
    auth: SIN_SESION,
  })
}

// La autorización real es el JWT, no el origen; CORS solo evita que otra
// página use la sesión de alguien desde su navegador. Otros orígenes, si hace
// falta, en el secret opcional ORIGENES (separados por coma).
const ORIGENES = new Set([
  'https://pl125-control-reactivos.netlify.app',
  'http://localhost:3100',
  'http://127.0.0.1:3100',
  ...(Deno.env.get('ORIGENES') ?? '').split(',').map((o) => o.trim()).filter(Boolean),
])

export function cabecerasCors(origen: string | null): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': origen && ORIGENES.has(origen) ? origen : 'null',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    Vary: 'Origin',
  }
}

export function responder(req: Request, estado: number, cuerpo: Record<string, unknown>): Response {
  return new Response(JSON.stringify(cuerpo), {
    status: estado,
    headers: { ...cabecerasCors(req.headers.get('Origin')), 'Content-Type': 'application/json' },
  })
}

// Verifica el JWT contra Auth (no solo su firma: también que el usuario exista)
// y devuelve su id y su correo. Sin sesión válida devuelve null.
export async function usuarioQueLlama(
  req: Request,
): Promise<{ id: string; correo: string; autorizacion: string } | null> {
  const autorizacion = req.headers.get('Authorization') ?? ''
  const token = autorizacion.replace(/^Bearer\s+/i, '')
  if (!token) return null
  const { data, error } = await clienteAdmin().auth.getUser(token)
  if (error || !data.user) return null
  return { id: data.user.id, correo: data.user.email ?? '', autorizacion }
}
