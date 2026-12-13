// Edge Function `usuarios`: todo lo que toca cuentas de Auth (D10–D12).
//
// POST { accion, ... }
//   crear          { usuario, nombre, departamento, rol }   Admin o Gerente (o el alta inicial de ADMINLAB)
//   restablecer    { usuario_id }                           Admin o Gerente según la escala
//   desactivar     { usuario_id }                           idem
//   reactivar      { usuario_id }                           idem
//   cambiar_clave  { clave_actual, clave_nueva }            la propia persona
//
// Siempre: primero decide la base (rol_actual y las funciones de servicio de
// 0002); recién después se usa la clave secreta para tocar Auth.
//
// La contraseña base (D12) vive solo en el secret CLAVE_BASE de las Edge
// Functions. Nunca viaja a la app ni se guarda en la base.
import {
  clienteAdmin,
  clienteDeQuienLlama,
  clientePublico,
  cabecerasCors,
  responder,
  usuarioQueLlama,
} from '../_compartido/http.ts'
import { correoInterno, validarAlta, validarClaveNueva, validarUsuarioId } from '../_compartido/validar.ts'

// ~100 años: Auth no tiene «para siempre». Se revierte con ban_duration 'none'.
const BLOQUEO = '876000h'

const MENSAJES: Record<string, string> = {
  SIN_PERMISO: 'Su usuario no puede hacer esto.',
  USUARIO_EXISTE: 'Ese usuario ya existe. Use la segunda letra del apellido (ej.: GERARDORI).',
  DESACTIVADO: 'El usuario está desactivado: reactívelo primero.',
}

const mensajeDe = (e: { message?: string } | null) => {
  const clave = Object.keys(MENSAJES).find((k) => e?.message?.includes(k))
  return clave ? { estado: clave === 'SIN_PERMISO' ? 403 : 409, error: MENSAJES[clave] } : null
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cabecerasCors(req.headers.get('Origin')) })
  if (req.method !== 'POST') return responder(req, 405, { error: 'Método no permitido.' })

  const base = Deno.env.get('CLAVE_BASE') ?? ''
  if (base.length < 10) {
    console.error('usuarios: falta el secret CLAVE_BASE (o tiene menos de 10 caracteres).')
    return responder(req, 500, { error: 'Falta configurar la contraseña base. Avise al Administrador.' })
  }

  let cuerpo: Record<string, unknown>
  try {
    const c = await req.json()
    if (typeof c !== 'object' || c === null) throw new Error()
    cuerpo = c as Record<string, unknown>
  } catch {
    return responder(req, 400, { error: 'Pedido mal formado.' })
  }

  const admin = clienteAdmin()
  const quien = await usuarioQueLlama(req)

  // -------------------------------------------------------------------------
  // cambiar_clave: la propia persona (con la temporal o con la suya)
  // -------------------------------------------------------------------------
  if (cuerpo.accion === 'cambiar_clave') {
    if (!quien) return responder(req, 401, { error: 'Sesión no válida. Vuelva a ingresar.' })
    const v = validarClaveNueva(cuerpo.clave_nueva, cuerpo.clave_actual, base)
    if (!v.ok) return responder(req, 400, { error: v.error })

    const { data: perfil } = await admin.from('perfiles').select('activo').eq('id', quien.id).maybeSingle()
    if (!perfil?.activo) return responder(req, 403, { error: 'Su usuario está desactivado.' })

    const { data: filas, error: errPend } = await admin.rpc('clave_temporal_pendiente', { p_usuario: quien.id })
    if (errPend) return responder(req, 500, { error: 'No se pudo verificar la contraseña temporal.' })
    const pendiente = (filas as Array<{ vencida: boolean }> | null)?.[0]
    if (pendiente?.vencida) {
      return responder(req, 410, {
        error: 'La contraseña base venció (dura 15 minutos). Pídale al Gerente o al Admin que la restablezca.',
        codigo: 'VENCIDA',
      })
    }

    // La contraseña actual se comprueba de verdad: con una sesión robada no
    // alcanza para cambiarla.
    const { error: errActual } = await clientePublico().auth.signInWithPassword({
      email: quien.correo,
      password: typeof cuerpo.clave_actual === 'string' ? cuerpo.clave_actual : '',
    })
    if (errActual) return responder(req, 400, { error: 'La contraseña actual no es correcta.' })

    const { error: errClave } = await admin.auth.admin.updateUserById(quien.id, { password: v.datos })
    if (errClave) return responder(req, 400, { error: 'No se pudo guardar la contraseña nueva. Pruebe con otra.' })

    if (pendiente) {
      const { error: errConf } = await admin.rpc('confirmar_cambio_de_clave', { p_usuario: quien.id })
      if (errConf) {
        return responder(req, 500, { error: 'La contraseña se guardó, pero falta confirmarla. Vuelva a intentar.' })
      }
    }
    return responder(req, 200, { ok: true })
  }

  // -------------------------------------------------------------------------
  // crear: Admin o Gerente; o el alta inicial de ADMINLAB (sin cuentas todavía)
  // -------------------------------------------------------------------------
  if (cuerpo.accion === 'crear') {
    const v = validarAlta(cuerpo)
    if (!v.ok) return responder(req, 400, { error: v.error })
    const alta = v.datos

    let por: string | null = null
    if (quien) {
      const { data: rol } = await clienteDeQuienLlama(quien.autorizacion).rpc('rol_actual')
      if (rol === 'admin' || rol === 'gerente') por = quien.id
    }

    const { data: veredicto, error: errVer } = await admin.rpc('verificar_alta', {
      p_usuario: alta.usuario,
      p_rol: alta.rol,
      p_por: por,
    })
    if (errVer) return responder(req, 500, { error: 'No se pudo verificar el alta.' })
    if (veredicto !== 'ok') {
      const m = mensajeDe({ message: String(veredicto) })
      return responder(req, m?.estado ?? 403, { error: m?.error ?? MENSAJES.SIN_PERMISO })
    }

    const correo = correoInterno(alta.usuario)
    let id: string | null = null
    const { data: creada, error: errCrear } = await admin.auth.admin.createUser({
      email: correo,
      password: base,
      email_confirm: true,
      app_metadata: { usuario: alta.usuario },
    })
    if (creada?.user) {
      id = creada.user.id
    } else {
      // ¿Quedó a medias un alta anterior? Se reutiliza esa cuenta.
      const { data: huerfana } = await admin.rpc('cuenta_sin_perfil', { p_correo: correo })
      if (!huerfana) {
        console.error(`usuarios: no se pudo crear ${alta.usuario}: ${errCrear?.message}`)
        return responder(req, 400, { error: 'No se pudo crear la cuenta.' })
      }
      id = String(huerfana)
      const { error: errReset } = await admin.auth.admin.updateUserById(id, { password: base, ban_duration: 'none' })
      if (errReset) return responder(req, 500, { error: 'No se pudo preparar la cuenta.' })
    }

    const { error: errAlta } = await admin.rpc('registrar_alta', {
      p_id: id,
      p_usuario: alta.usuario,
      p_nombre: alta.nombre,
      p_departamento: alta.departamento ?? '',
      p_rol: alta.rol,
      p_por: por,
    })
    if (errAlta) {
      const m = mensajeDe(errAlta)
      return responder(req, m?.estado ?? 500, { error: m?.error ?? 'No se pudo registrar el alta.' })
    }
    return responder(req, 200, { ok: true, usuario: alta.usuario })
  }

  // -------------------------------------------------------------------------
  // restablecer / desactivar / reactivar: solo Admin o Gerente con sesión vigente
  // -------------------------------------------------------------------------
  if (cuerpo.accion === 'restablecer' || cuerpo.accion === 'desactivar' || cuerpo.accion === 'reactivar') {
    if (!quien) return responder(req, 401, { error: 'Sesión no válida. Vuelva a ingresar.' })
    const v = validarUsuarioId(cuerpo)
    if (!v.ok) return responder(req, 400, { error: v.error })
    const { data: rol, error: errRol } = await clienteDeQuienLlama(quien.autorizacion).rpc('rol_actual')
    if (errRol || (rol !== 'admin' && rol !== 'gerente')) {
      return responder(req, 403, { error: MENSAJES.SIN_PERMISO })
    }
    const objetivo = v.datos

    if (cuerpo.accion === 'restablecer') {
      const { error } = await admin.rpc('registrar_restablecer', { p_objetivo: objetivo, p_por: quien.id })
      if (error) {
        const m = mensajeDe(error)
        return responder(req, m?.estado ?? 500, { error: m?.error ?? 'No se pudo restablecer.' })
      }
      const { error: errAuth } = await admin.auth.admin.updateUserById(objetivo, { password: base })
      if (errAuth) return responder(req, 500, { error: 'No se pudo poner la contraseña base. Vuelva a intentar.' })
      return responder(req, 200, { ok: true })
    }

    const activar = cuerpo.accion === 'reactivar'
    const { error } = await admin.rpc('registrar_estado', { p_objetivo: objetivo, p_por: quien.id, p_activo: activar })
    if (error) {
      const m = mensajeDe(error)
      return responder(req, m?.estado ?? 500, { error: m?.error ?? 'No se pudo cambiar el estado.' })
    }
    const { error: errAuth } = await admin.auth.admin.updateUserById(
      objetivo,
      activar ? { ban_duration: 'none', password: base } : { ban_duration: BLOQUEO },
    )
    if (errAuth) {
      return responder(req, 502, {
        error: activar
          ? 'Quedó reactivado, pero no se pudo habilitar su ingreso. Vuelva a intentar.'
          : 'Quedó desactivado, pero no se pudo bloquear su ingreso. Vuelva a intentar.',
      })
    }
    return responder(req, 200, { ok: true })
  }

  return responder(req, 400, { error: 'Acción desconocida.' })
})
