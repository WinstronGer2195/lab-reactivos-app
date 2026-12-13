# Lecciones de ACCURION ERP para la PWA de electricidad

> Documento de traspaso. Lo escribió Claude el 2026-09-24 desde el repo de
> ACCURION (`C:\Users\fabia\Desarrollo_PWA\ACCURION_ERP`), para dárselo a Claude
> al abrir el proyecto nuevo.
>
> **Para Claude, al leer esto:**
>
> 1. Las reglas globales de Fabia (no borrar sin permiso, español, `dev`/`main`
>    solo por PR, secretos, migraciones solo desde CI) ya se cargan solas desde
>    `~/.claude-personal/CLAUDE.md`. Este documento **no las reemplaza**: agrega
>    lo que se aprendió construyendo ACCURION.
> 2. Todo lo que dice "ver en ACCURION" es una ruta real. **Leé el archivo del
>    disco antes de copiarlo**: este resumen puede quedar viejo, el código no.
> 3. Nada de esto se copia a ciegas. ACCURION es un ERP contable; la PWA de
>    electricidad es otra cosa. Lo que sí se traslada son los errores que ya se
>    pagaron.
> 4. Pasá lo que corresponda al `CLAUDE.md` del repo nuevo apenas exista, así no
>    depende de que te vuelvan a pasar este archivo.

---

## 0. Cómo trabaja Fabia

- **Fabia es hombre**: usar concordancia masculina ("tranquilo", "listo").
- **Trabaja por puntos.** Ante una lista, se hace un punto, se reporta corto y
  se espera su OK antes de pasar al siguiente.
- **Respuestas cortas y directas.** Lee código: no hace falta explicarle lo obvio.
- **Las decisiones son suyas y la implementación es de Claude.** Si una duda
  cambia el resultado, se pregunta. El resto se avanza.
- **Él abre y mergea los PR `dev` → `main`.** Claude commitea y pushea a `dev`
  solo cuando se lo piden.
- **Créditos de Netlify**: solo los deploys a *production* consumen. Pushear a
  `dev` o a un PR es gratis, y cada merge a `main` es un build pago. Si ya hay un
  PR abierto, sumarle el trabajo en vez de abrir otro.
- Versionado en bumps menores `0.x.0`. **No** subir a `1.0.0` por iniciativa propia.

---

## 1. Arrancar bien: checklist del día 1

Todo esto en ACCURION llegó tarde y costó más arreglarlo después. En el proyecto
nuevo va **antes** de la primera pantalla de negocio:

- [ ] `.gitignore` con `.env*`, `.claude/settings.local.json`, `supabase/.temp`,
      `.next`, `node_modules`. **Antes del primer commit.** (Ver §3.1: un PAT
      terminó en el historial de Git por este archivo.)
- [ ] **Next.js en la versión actual** (ACCURION arrancó en 14, quedó sin parches
      con dos RCE críticos y hubo que migrar a 16 con todo andando). Leer
      `node_modules/next/dist/docs/` antes de escribir código: en Next 16
      `middleware.ts` pasó a llamarse `proxy.ts`, entre otros cambios.
- [ ] Proyecto Supabase **propio** (no compartir el de ACCURION) y un entorno
      local en Docker (`npx supabase init` + `npx supabase start`).
- [ ] Workflow de migraciones en CI desde la primera migración (§4.2).
- [ ] Esquema multiusuario con `empresa_id` (o `organizacion_id`) + RLS desde la
      migración 001 (§2.1).
- [ ] Política de roles escrita **antes** de la primera server action (§2.2).
- [ ] Vitest configurado y el primer test escrito el mismo día (§6).
- [ ] Sentry activado de verdad: con proyecto creado y DSN cargado, no solo el
      código (§6). En ACCURION el código estuvo 2 meses sin reportar nada.
- [ ] Headers de seguridad + CSP en `netlify.toml` (§3.5).
- [ ] `CLAUDE.md` del repo + `docs/sesiones/INDEX.md` (§7).
- [ ] Ramas `dev` (trabajo) y `main` (producción) desde el inicio.

---

## 2. Arquitectura

### 2.1 Multiusuario y multi-tenant: decidirlo en la migración 001

El modelo que funcionó en ACCURION (ver migraciones 001, 019-021):

- **Toda tabla lleva `empresa_id`**, **incluidas las tablas hijas**. En ACCURION
  `pedido_items` quedó colgando solo de `pedido_id` y es una excepción que hoy
  complica backup, RLS y restauración. Sin excepciones.
- **RLS en todas las tablas** con una función `current_empresa_id()` que las
  policies usan. Si cambia cómo se resuelve la empresa, cambia la función y no
  las 40 policies.
- **Membresías en su propia tabla**: `usuarios_empresas (usuario_id, empresa_id, rol)`.
  El rol vive en la membresía, no en el usuario: una persona puede ser admin
  en una empresa y operador en otra.
- **⚠️ Riesgo que ACCURION todavía tiene abierto: la "empresa activa" es global
  por usuario.** Vive en `usuarios.empresa_id` y es una sola para todas las
  pestañas y dispositivos. El 2026-09-13 se grabaron datos en la empresa
  equivocada por cambiarla en otra pestaña. **En el proyecto nuevo, decidir
  desde el principio** una de estas dos:
  - que la empresa viaje en la URL (`/e/<slug>/...`) y cada server action reciba
    el `empresa_id` que muestra la pantalla y verifique la membresía, o
  - si hay una sola empresa por usuario (un electricista con su equipo), no
    modelar multi-empresa todavía, pero **sí** dejar `empresa_id` en todas las
    tablas para no migrar después.
  Preguntarle a Fabia cuál aplica **antes** de escribir la migración 001.

### 2.2 Autorización: autenticar ≠ autorizar

El error más repetido de ACCURION, encontrado en el barrido del 2026-09-22:

- `requireDashboardUser()` **autenticaba pero no autorizaba**: devolvía el rol y
  nadie lo miraba. El chequeo estaba copiado a mano en 15 lugares.
- **8 acciones de "deshacer" no tenían control de rol**, y 3 ni siquiera
  autenticaban.
- **12 server actions mutaban la base sin verificar la sesión.** El patrón era
  siempre el mismo: las de *crear* autenticaban porque necesitaban el
  `empresa_id`; las de *actualizar, cambiar estado, eliminar o enlazar* no lo
  necesitaban y quedaban confiando solo en RLS.

Qué hacer en el proyecto nuevo:

1. **Escribir la política de roles en un archivo puro y testeable** antes de la
   primera acción. La de ACCURION (`lib/auth/roles.ts`) quedó así:
   - crear y editar: cualquier rol, incluido `operador`;
   - **deshacer** (anular, desactivar, eliminar, revertir, restaurar): solo
     `admin`/`contador`;
   - administrar la empresa: solo `admin`/`contador`;
   - perfil propio (nombre y contraseña): cualquiera, porque quien pierde la
     clave tiene que poder rotarla solo.
   Para la PWA de electricidad los roles van a ser otros (¿dueño / técnico /
   administrativo?). **Preguntarle a Fabia.**
2. **Un solo helper `requireRol(accion, permitidos)`**, llamado en la **primera
   línea de TODA server action que escriba**, sin excepciones. Copiar el patrón
   de `lib/auth/require-rol.ts` y `lib/auth/roles.ts` de ACCURION: devuelve
   `{ ok: false, error }`, que es la misma forma del `ActionResult`, así que
   `if (!auth.ok) return auth;` alcanza.
3. `requireDashboardUser` memoizado con `React.cache`, para que llamarlo varias
   veces en el mismo request no cueste consultas.
4. **RLS es la última barrera, no la única.** Cada server action revalida y
   rellena en el server; nunca confía en lo que mandó el cliente.
5. Para probar los bloqueos hace falta **un usuario de cada rol en la base
   local**. Con un solo usuario admin no se ve ninguna barrera, y en ACCURION
   eso hizo que los huecos pasaran meses sin notarse.

### 2.3 Server actions

- **Siempre devuelven `{ ok: true, ... } | { ok: false, error: string }`.** Nunca
  lanzan hacia el cliente y nunca resuelven `undefined`.
- **Un server action puede resolver `undefined` sin lanzar** cuando la plataforma
  rechaza el pedido (por ejemplo, un body demasiado grande). En pantalla eso se
  ve como `Cannot read properties of undefined (reading 'ok')`. En el cliente,
  envolver la llamada y normalizar `undefined` a un error con mensaje
  accionable. Ver `lib/facturacion/ocr/leer-factura-cliente.ts` en ACCURION.
- **Validar con zod en el server**, aunque el form ya haya validado.
- **Validar todo ANTES del primer insert.** En Compras, si el control de saldo
  saltaba recién en el segundo asiento, la factura y el primer asiento ya
  estaban grabados. Operaciones de varias tablas → una RPC atómica en Postgres,
  o todas las validaciones primero.
- **`redirect()` de Next funciona lanzando una excepción.** Un `try/catch`
  alrededor de algo que llama a `redirect()` se traga el redirect. En ACCURION
  eso abría el guard de módulos (`obtenerContextoModulos`, commit `3c1abb3`).
  No envolver en `try/catch` las llamadas de auth.
- **Nunca tragarse errores de consultas.** El backup de ACCURION devolvía un
  archivo con 21 de 37 tablas y parecía completo. Si falla, se aborta diciendo
  qué falló.

### 2.4 Base de datos

- **Borrado lógico definido por tabla desde el inicio**: `estado='anulado'`,
  `activo=false` o `deleted_at`, pero **uno por tabla y documentado**. En
  ACCURION conviven los tres sin criterio y hay columnas `deleted_at` que nunca
  se setean.
- **Trigger `BEFORE DELETE` en las tablas críticas** (ver migraciones 033 y 044
  de ACCURION): que borrar sea imposible incluso desde el dashboard de Supabase,
  salvo en borrador.
- **Auditoría con trigger** (`audit_log`, migración 030). ⚠️ **Trampa**: si
  `audit_log.empresa_id` tiene FK y se borra la empresa en cascada, el trigger
  intenta insertar con un `empresa_id` que ya no existe y **ninguna empresa se
  puede eliminar**. Pasó desde la 030 hasta la 046.
- **Convenciones fijas**: `created_at` / `updated_at` en todas las tablas (en
  ACCURION dos tablas usan `creado_at` y eso rompió el backup), prefijo
  `public.` y minúsculas en todo el DDL.
- **Numeración por empresa** con una tabla `secuencias` + una función UPSERT
  atómica, no con `SEQUENCE` de Postgres (no respeta el multi-tenant). Si el
  número reinicia por día o por año, la clave de la secuencia lleva ese scope
  (ver `secuencias_scoped`, migración 043).
- **RPCs `SECURITY DEFINER`**: poner `set search_path = public`, chequear la
  membresía **adentro** y usar `#variable_conflict use_column` cuando hay
  `RETURNS TABLE` con nombres como `id` (si no, falla con "column reference is
  ambiguous").
- **Evitar los ciclos de FK** (`asientos.factura_id ↔ facturas.asiento_id`).
  Obligan a insertar en NULL y completar con un UPDATE al restaurar. Si hacen
  falta, documentarlos.
- **Guardar rutas relativas de Storage** (`<empresa_id>/<archivo>`), nunca URLs
  absolutas: `empresas.logo_url` guardaba la URL con el ref del proyecto viejo y
  hubo que reescribirla al migrar.
- **Tipos generados** con `npx supabase gen types typescript --project-id <ref> --schema public`,
  regenerados después de cada migración.
- **Las listas de columnas de `.select()` son opacas para TypeScript.** Si se
  agrega un campo al tipo y no al select, el form lo recibe `undefined` y al
  guardar **lo pisa con null**. Pasó con `actividad_dnit_codigo` en 5
  pantallas. La lista va en una constante única por entidad (ver
  `COLUMNAS_PRODUCTO`).
- En RPCs con parámetros `default null`, el generador los tipa como
  `T | undefined`. Para "nulo" se pasa `undefined`: `valor ?? undefined`.

### 2.5 Dominio Paraguay: plata, IVA, fechas

Todo esto aplica tal cual a presupuestos y facturas de un electricista:

- **Guaraníes sin decimales**: `numeric(18,0)` en la base y enteros en el código.
  Las cantidades sí llevan decimales (`numeric(18,4)`).
- **El IVA se desglosa hacia atrás desde el total impreso**:
  `neto = round(total / divisor)` e `iva = total - neto`. Así `neto + iva === total`
  exacto.
- **El IVA se calcula una sola vez por tasa sobre el total, nunca línea por
  línea.** Con 3 líneas o más, los redondeos se acumulan y el IVA se desvía
  ±1 ₲ (con 2 líneas nunca pasa, por eso tarda en aparecer). Ver
  `desglosarLineasPorTasa()` en `lib/facturacion/factura-compra-schema.ts`.
  - Decisión todavía abierta en ACCURION: en **compras** quizás corresponda
    **copiar** el IVA del comprobante (el XML de SIFEN liquida ítem por ítem) en
    vez de calcularlo. Si la PWA registra compras, preguntarle a Fabia.
- **Una sola convención de precio por tabla, y en el nombre.** En ACCURION
  `presupuesto_items.precio_unitario` es NETO y `hoja_trabajo_items.precio_unitario`
  es CON IVA, y eso generó un bug al convertir uno en otro. Nombrar
  `precio_unitario_con_iva` / `precio_unitario_neto`.
- **Números impresos en Paraguay: el punto separa miles.** `18.000` son
  dieciocho mil. Para importes usar `parsearMontoPy()`; para cantidades,
  `parsearCantidadPy()` (ahí `2,5` sí es decimal). Ver
  `lib/facturacion/ocr/parsear-monto-py.ts`.
- **Zona horaria `America/Asuncion`** (UTC-3 fijo, sin horario de verano desde
  la Ley 7143/2023). **Nunca `toISOString().slice(0,10)`**: en la madrugada da el
  día equivocado. Usar un helper tipo `isoHoyLocal()` con
  `Intl.DateTimeFormat("sv", { timeZone: "America/Asuncion" })`. En ACCURION
  hubo que corregir 13 archivos.
- **Parser de fechas abreviadas** (`dd`, `dd/mm`, `dd/mm/yy`): ver
  `parseFechaAbreviada()` en `lib/contabilidad/fecha-helpers.ts`. Los usuarios
  lo agradecen.
- RUC con el dígito verificador **en una columna separada**.

### 2.6 Lo que ACCURION ya resolvió para un prestador de servicios

El perfil "Servicios / Unipersonal" de ACCURION se diseñó pensando justamente
en un electricista. Antes de reinventar, leer en ACCURION:

- **Presupuestos + hojas de trabajo** (migraciones 042 y 043,
  `components/trabajos/grilla-trabajo.tsx`, `lib/trabajos/`): líneas tipadas
  `material` / `mano_obra` con subtotales separados; el cliente es opcional (un
  presupuesto se pide antes de que quien lo pide sea cliente); aprobar el
  presupuesto genera la hoja de trabajo; PDF con espacio para la firma del
  cliente.
- **Sugerencias aprendidas** (`<DescripcionCombobox />`,
  `lib/trabajos/sugerencias-actions.ts`): texto libre con sugerencias, no un
  combobox cerrado.
- **Unidades de trabajo** (u, m, m2, rollo, caja, hora, día, gl) como etiquetas
  impresas, separadas del catálogo SI de inventario.
- **Materiales sin stock** (`tipo_producto='material'`, migración 041): compra e
  instalación el mismo día, sin inventario.

**Decisión para Fabia al arrancar**: ¿la PWA de electricidad es independiente, o
se integra con ACCURION (por ejemplo, factura desde ACCURION)? Cambia el
esquema.

---

## 3. Seguridad

### 3.1 Secretos: el incidente que originó todo

El 2026-08-15, `.claude/settings.local.json` guardó un **PAT de Supabase
(`sbp_`)** y quedó en el historial de Git. Hubo que migrar a cuentas y proyectos
nuevos (fases 0 a 7, más de un mes).

- `.claude/settings.local.json` va en `.gitignore` **desde el primer commit**.
- Nunca claves, tokens ni `.env` en el repo. Antes de cada commit, revisar el
  diff buscando `sbp_`, `sb_secret_`, `service_role`, `eyJhbGciOi`,
  `AIza` (Google) y `$2a$`/`$2b$` (bcrypt).
- **`supabase db dump` SIEMPRE con `--schema public`**: sin eso se lleva
  `auth.users` y los **refresh tokens reales**, que son credenciales vivas.
- Cada API key externa (por ejemplo Gemini) va en **dos lugares y solo dos**: las
  variables de Netlify y el `.env.local`. No en GitHub Secrets ni en Supabase
  si no las usan.

### 3.2 La `service_role` key

Ignora todo el RLS: con ella, el aislamiento entre empresas depende de que cada
`.eq("empresa_id", ...)` esté bien escrito.

- **Evitarla.** El importador de backups de ACCURION se construyó **sin
  `service_role`**: crea la empresa, cambia a ella e inserta con el cliente
  normal, así RLS garantiza el aislamiento (verificado: insertar en una empresa
  ajena da `new row violates row-level security policy`).
- Si hace falta, solo en archivos con `import "server-only"`, **nunca con
  `as any`** (en ACCURION, `backup-actions.ts` todavía tiene un `as any` justo
  ahí) y **nunca en GitHub Actions**.

### 3.3 Autenticación

- En el proxy (antes middleware), usar **`supabase.auth.getUser()`**, que valida
  el JWT contra Auth. `getSession()` solo lee la cookie sin verificarla.
- Defensa en profundidad: el proxy redirige a `/login` y además cada server
  component y server action vuelve a verificar.
- Si faltan las variables de Supabase en producción, **responder 503**, no dejar
  la app abierta sin gate (ver `proxy.ts` en ACCURION).
- **Parámetro `?redirect=` del login**: aceptar solo rutas relativas que
  empiecen con `/` y no con `//`. Si no, queda un open redirect.
- **Supabase Auth → URL Configuration**: `Site URL` **con `https://`**. Sin el
  protocolo, Supabase lo toma como ruta relativa y el mail de reset abre
  `<ref>.supabase.co/midominio.netlify.app` → `requested path is invalid`.
  Redirect URLs: `https://<sitio>/**` y `http://localhost:3000/**`.
- 2FA y rotación de claves: pendientes en ACCURION. En un proyecto nuevo es más
  barato prenderlos desde el principio.

### 3.4 Storage

- Buckets **privados** con RLS por carpeta: el primer segmento del path es el
  `empresa_id`, y la policy compara contra `current_empresa_id()`. Ver las
  migraciones 035 y 037 de ACCURION.
- Límite de tamaño y de MIME types en el bucket, no solo en la UI.

### 3.5 Headers y superficie

- `netlify.toml` de ACCURION: `X-Frame-Options DENY`, `nosniff`,
  `Referrer-Policy`, `Permissions-Policy`. **La CSP quedó pendiente**: en el
  proyecto nuevo, hacerla desde el día 1 (Supabase, fuentes y Sentry en la
  whitelist), que es cuando es barata.
- ⚠️ ACCURION tiene `Permissions-Policy: camera=(), geolocation=()`. **Si la PWA
  de electricidad usa la cámara (`getUserMedia`) o la ubicación de la obra, hay
  que habilitarlas con `camera=(self)` y `geolocation=(self)`.** Si no, fallan
  sin un error claro.
- **Rate limiting**: el de ACCURION (`lib/rate-limit.ts`) vive en memoria y **no
  sobrevive un cold start** de Netlify. Para algo real, usar un almacén
  persistente (Upstash) o las restricciones de Supabase.

### 3.6 Dependencias

- **No usar `xlsx` de npm**: el paquete está abandonado y tiene vulnerabilidades
  sin fix. Alternativas: `exceljs`, o SheetJS desde su propio CDN.
- `npm audit` al arrancar y en cada upgrade. **No usar `npm audit fix --force`**
  sin correr tests y build después.
- ⛔ **`@radix-ui/react-dialog` quedó pinneado en `1.1.15` exacto.** La `1.1.16`
  rompió los popovers dentro de Dialogs en iOS y Android (los toques no
  llegaban), y entró sola con un `npx shadcn add`. **Después de cualquier
  `shadcn add`, revisar `git diff package.json`** y probar en un teléfono real.

---

## 4. Infraestructura y flujo

### 4.1 Ramas y deploy

- `dev` es la rama diaria y `main` es producción. **A `main` solo por PR**, con
  merge commit (ni squash ni rebase). En el plan Free de GitHub no hay branch
  protection para repos privados: es disciplina, no candado.
- Netlify: la *Production branch* es `main`. No cambiarla.

### 4.2 Migraciones: solo desde CI

Copiar `.github/workflows/migraciones.yml` de ACCURION y adaptarlo:

- Job **`verificar`**: levanta Supabase limpio en el runner y aplica **todas** las
  migraciones más el seed desde cero. Si algo choca, falla ahí y no en
  producción.
- Job **`aplicar`**: solo desde `main`; muestra `migration list` y
  `db push --dry-run` antes de escribir.
- **Con `--db-url`, nunca con `supabase link`**: `link` necesita un PAT con
  permiso para leer las API keys, y eso incluye la `service_role`.
- La cadena al **session pooler (puerto 5432)**, con la contraseña
  **percent-encodeada**, como **un solo secret** `SUPABASE_DB_URL`:
  - la conexión directa es IPv6-only y los runners de GitHub no tienen IPv6;
  - el transaction pooler (`:6543`) no sirve para DDL.
- `concurrency` con `cancel-in-progress: false`: cancelar un `db push` a mitad
  de camino deja el esquema en un estado indeterminado.
- Instalar el CLI de Supabase **antes** de `npm ci`, así el paso de limpieza
  sigue andando aunque npm se caiga por la red.
- El environment `produccion` restringe la rama pero **no pide aprobación** en el
  plan Free. El único freno humano es cancelar el run durante el dry run.
- `supabase db push` desde la notebook contra la nube **está prohibido**.

### 4.3 Entorno local

- `.env.local` apuntando al Supabase de Docker (`http://127.0.0.1:54321`), no a
  producción. Mailpit en `:54324` para los mails de auth y Studio en `:54323`.
- **Si el login local falla con "Failed to fetch"**, primero `docker info`: en
  ACCURION casi siempre era Docker Desktop apagado, y el dev server no deja
  ningún rastro de eso.
- **Seed**: generarlo con `--schema public` y excluir con `-x` las tablas de
  catálogo que ya siembran las migraciones (si no, `duplicate key` y el seed
  aborta).
- **Nunca `npm run build` con `npm run dev` corriendo**: comparten `.next/` y el
  dev server queda con el CSS roto.
- **Probar desde el celular** en Next 16: agregar la IP de la notebook a
  `allowedDevOrigins` en `next.config`. Si no, la página se ve pero **no
  hidrata** (los botones no responden) y el único aviso está en la consola del
  dev server. Si aparece `ERR_ADDRESS_UNREACHABLE`, reconectar el Wi-Fi en los
  dos dispositivos antes de sospechar de la configuración.
- No crear keep-alives de Supabase sin que Fabia lo pida.

---

## 5. La PWA en sí

ACCURION **no es una PWA completa**: tiene `manifest.json` pero **no tiene
service worker**, así que no funciona offline. Para la app de electricidad, que
se va a usar en obra (sótanos, obras sin señal), esto hay que diseñarlo.

### 5.1 Decisiones para Fabia antes de construir

1. **¿Qué tiene que funcionar sin señal?** Lo típico: cargar una hoja de trabajo
   o tomar fotos en la obra y sincronizar después. Consultar precios o clientes
   puede requerir red.
2. **¿Varios técnicos pueden editar el mismo trabajo a la vez?** Define si alcanza
   con "gana el último" o si hace falta resolver conflictos.

### 5.2 Reglas si hay modo offline

- **Borradores offline en IndexedDB**, en una cola de envíos, cada uno con una
  **clave de idempotencia** (UUID generado en el cliente): si el envío se
  reintenta, el server no duplica el registro.
- **El service worker no cachea respuestas autenticadas** (HTML con datos,
  llamadas a la API). Cachea solo la cáscara de la app y los assets estáticos.
  Un teléfono compartido entre técnicos no puede mostrarle a uno los datos de
  otro.
- **Al cerrar sesión se borran los caches y el IndexedDB del usuario.**
- Todo lo que se sincroniza **pasa por las mismas server actions** con
  `requireRol` y validación zod. La cola offline no es un camino alternativo.
- Versionar el service worker y tener un camino claro de actualización ("hay una
  versión nueva, recargar"). Un SW viejo cacheado es de los bugs más difíciles
  de diagnosticar.

### 5.3 Móvil y fotos

- **Altura táctil**: en ACCURION, Input/Select/Button llevan `h-11` debajo de
  `lg` y `h-9` en escritorio; los Dialogs, margen de 1rem y `p-4 sm:p-6`.
- **Fotos**: redimensionar en el cliente (~2000 px) antes de subir. Límites que
  ya mordieron:
  - body de server actions: **1 MB por defecto** → en ACCURION se subió a
    `serverActions.bodySizeLimit: "5mb"`;
  - payload máximo de una Function de Netlify: **6 MB**;
  - timeout de una Function de Netlify: **10 s**.
  Para fotos de obra, **subir directo a Supabase Storage desde el cliente** (con
  RLS por carpeta) en vez de pasarlas por un server action.
- **Probar en un teléfono real**, iOS y Android. Lo del pin de Radix (§3.6) no
  se ve en escritorio.

### 5.4 Cold start

En Netlify, el primer request después de un rato tarda **2,5–2,9 s**; en
caliente, 21–400 ms. Para mitigarlo: `prefetch={false}` en menús con muchos
links (el prefetch dispara instancias nuevas en paralelo), imports pesados
(pdf-lib, xlsx, SDKs de IA) solo donde se usan y consultas del layout en
paralelo con `Promise.all`. Nada de keep-alive.

---

## 6. Calidad y resolución de fallos

### 6.1 Lo que funcionó

- **Vitest desde el día 1** (`npm test`). En ACCURION el primer test llegó en
  julio, meses después del primer módulo. Primero se testea el cálculo puro
  (plata, IVA, fechas, parsers).
- **Tests de propiedad para redondeos**: verificar `neto + iva === total` sobre
  miles de montos, no con 3 ejemplos. El bug del IVA solo aparecía con 3 líneas
  o más.
- **Alias de `server-only` a un stub en `vitest.config`**: si no, cualquier
  módulo del server explota al testearlo (Next lo resuelve por webpack y Node
  no).
- **Un test que compara el inventario del backup contra las migraciones**: si se
  crea una tabla con `empresa_id` y no se agrega al backup, falla
  (`backup-tablas.test.ts`).
- **Harness de preview de PDFs** (`npm run preview:reportes`): genera cada PDF
  con datos sintéticos (descripciones largas, varias páginas) sin levantar la
  app.
- **Un solo `Painter` para todos los PDFs** (`lib/reportes/painter.ts`), con una
  convención de coordenadas única (`y` = borde superior de la fila). Estaba
  copiado en 4 generadores con convenciones distintas y el texto salía corrido.

### 6.2 Patrones de fallo que ya se vivieron

| Síntoma | Causa real | Lección |
|---|---|---|
| El bug de `18.000` leído como `18` volvió dos meses después de arreglado | El fix vivía dentro del parser que se reemplazó por Gemini | **Las reglas del dominio van en módulos propios con tests**, fuera del adaptador de turno (OCR, proveedor, API) |
| Factura dividida por mil pasaba como "confianza alta" | Las validaciones eran de proporción (suma de líneas, IVA = total/11) | Agregar chequeos de **magnitud**, no solo de coherencia |
| OCR "no leía nada" y el log estaba vacío | Los únicos caminos sin `console.error` eran cuota y saturación | Cada motivo de error tiene **un nombre y un mensaje propios**; un mensaje compartido por dos causas es un diagnóstico perdido |
| Gemini fallaba con 503 | Se reintentaba siempre contra el mismo modelo saturado | Cadena de modelos: 503 → siguiente modelo; 404 → descartar y seguir; 401/403 → cortar. Ver `gemini-cliente.ts` |
| Backup "completo" con 21 de 37 tablas | Consultas que se tragaban el error + sin paginación | Nunca tragar errores; paginar todo lo que crece |
| Notas de una empresa aparecían en otra | Widget cliente con state que sobrevivía al cambio de empresa | `key={empresa_id}` en todo componente cliente con state atado a la empresa |
| Editar un producto le borraba un campo | La lista del `.select()` no lo incluía | Constante única de columnas por entidad |
| El guard de módulos no redirigía al login | `try/catch` alrededor de `redirect()` | No envolver auth en `try/catch` |
| Un documento afirmaba un revisor en producción que no existía | Se escribió sin verificarlo por API | **Verificar contra el disco o la API** antes de documentar algo como hecho |
| La pantalla decía que el backup no incluía 5 tablas que sí incluía | Texto de UI escrito aparte del código | El texto que describe datos se genera desde el mismo inventario o se testea |
| Eliminar empresa fallaba siempre | Trigger de auditoría + FK + cascade (§2.4) | Probar el borrado en cascada con los triggers puestos |
| El link de reset de contraseña abría una ruta inválida | `Site URL` sin `https://` | Protocolo siempre incluido |

### 6.3 Diagnóstico

- **Reproducir primero y arreglar después.** En ACCURION, pegarle a la API
  externa con la misma llamada que hace el código resolvió en minutos lo que
  horas de leer código no resolvían.
- **Buscar qué caminos NO loguean**: cuando no hay error en el log, eso acota la
  causa.
- **Sentry activo desde el primer deploy.** Sin él, en producción solo se sabe
  del error cuando el usuario avisa.

---

## 7. Organización y documentación

Lo que sostuvo a ACCURION a lo largo de meses y de varios cambios de cuenta:

- **`CLAUDE.md` del repo** con: identidad del producto, stack, reglas de negocio
  numeradas, **decisiones técnicas transversales** ("vigentes, no re-decidir sin
  avisar") con el *porqué* de cada una y la fecha, estructura de carpetas y
  progreso.
- **Bitácora por sesión** en `docs/sesiones/AAAA-MM-DD_tema.md` + `INDEX.md`.
- **Spec funcional por módulo** en `docs/modulos/`.
- **Backlog priorizado** en `docs/analisis/` (P0/P1/P2), con lo "parqueado por
  decisión de Fabia" separado de lo pendiente.
- **Cada fix documenta el bug real con la fecha**: el ejemplo concreto (una compra
  de 88.000 que daba 8.001 de IVA) vale más que la regla abstracta.
- **Comentarios que explican el porqué**, no el qué, sobre todo en config
  (`next.config`, workflows, `netlify.toml`): en ACCURION salvaron varias veces
  de revertir algo que parecía de más.
- La memoria de Claude Code es **local por carpeta**: lo importante del proyecto
  va al `CLAUDE.md` del repo, no solo a la memoria.

---

## 8. Archivos de ACCURION para leer antes de reescribir

Ruta base: `C:\Users\fabia\Desarrollo_PWA\ACCURION_ERP\`

| Tema | Archivo |
|---|---|
| Política de roles + helper | `lib/auth/roles.ts`, `lib/auth/require-rol.ts` |
| Usuario actual memoizado | `lib/dashboard/current-user.ts` |
| Clientes Supabase + gate de auth | `lib/supabase/{server,browser,middleware,env}.ts`, `proxy.ts` |
| Workflow de migraciones | `.github/workflows/migraciones.yml`, `supabase/migrations/README.md` |
| Headers y build | `netlify.toml`, `next.config.mjs` |
| Multiusuario / membresías | `supabase/migrations/019_*.sql` a `021_*.sql` |
| Anti-DELETE y auditoría | migraciones `030`, `033`, `044`, `046` |
| Secuencias con scope | migración `043` |
| Plata e IVA | `lib/facturacion/factura-compra-schema.ts` (`desglosarLineasPorTasa`) |
| Números PY | `lib/facturacion/ocr/parsear-monto-py.ts` |
| Fechas | `lib/contabilidad/fecha-helpers.ts`, `isoHoyLocal()` en `lib/configuracion/timbrado-schema.ts` |
| IA con fallback de modelos | `lib/facturacion/ocr/gemini-cliente.ts` (+ `.test.ts`) |
| Server action segura en cliente | `lib/facturacion/ocr/leer-factura-cliente.ts` |
| Presupuestos / hojas de trabajo | `lib/trabajos/`, `components/trabajos/`, migraciones `042`, `043` |
| PDFs | `lib/reportes/painter.ts`, `lib/reportes/hoja-trabajo-pdf.ts`, `scripts/preview-reportes/` |
| Backup cifrado + restauración | `lib/configuracion/backup-*.ts` |
| Rate limit (con su limitación) | `lib/rate-limit.ts` |
| Ctrl+S en forms | `lib/forms/use-ctrl-s-submit.ts` |
| Módulos por perfil | `lib/empresas/modulos.ts` |
| Tests | `vitest.config.mts` (alias `server-only`) |

---

## 9. Preguntas para Fabia antes de la migración 001

1. ¿Quiénes usan la app y con qué roles? (¿dueño, técnicos, administrativo?)
   ¿Qué puede hacer cada uno y qué **no**?
2. ¿Una sola empresa por usuario o varias? Si son varias, ¿la empresa va en la
   URL?
3. ¿Qué tiene que funcionar sin señal?
4. ¿Se integra con ACCURION (facturación, clientes compartidos) o es
   independiente?
5. ¿Fotos, firma del cliente o ubicación de la obra? (Afecta `Permissions-Policy`,
   Storage y el tamaño de los uploads.)
6. ¿Proyecto Supabase nuevo en qué cuenta? (El plan gratuito limita la cantidad
   de proyectos activos por organización: revisarlo antes de crear.)
7. ¿Nombre comercial, dominio y repo? (Privado en plan Free = sin branch
   protection.)
