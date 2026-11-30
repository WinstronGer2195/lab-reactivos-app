# PRD — PL125 Control de Reactivos

**Versión:** 0.1 · **Fecha:** 2026-11-29
**Qué es:** el documento **funcional**: qué hace la app y con qué reglas. Cómo se construye está en `ESTRUCTURA-Y-SEGURIDAD.md`; las decisiones, en `DECISIONES-Y-DUDAS.md` (se citan por número).
**Base:** se escribió **leyendo el código** en `ab26777` (21/07/2026). Describe lo que la app hace hoy, no lo que debería hacer. Lo que hay que cambiar va en `MEJORAS.md`.

> Nombre en pantalla hoy: «ReagentFlow». Nombre decidido: **«PL125 Control de Reactivos V01»** (D5, pendiente de aplicar).

---

## 1. Propósito

Llevar el stock y los movimientos de los reactivos del laboratorio de **Control Union Paraguay (CUPY)** de forma digital y a la par del registro en papel **PL-125**. El objetivo es saber en todo momento cuánto hay de cada reactivo, de qué lote, cuándo vence y quién lo usó, y recibir un aviso cuando hay que pedir más.

## 2. Usuarios y roles

| Rol | Cómo entra hoy | Qué puede hacer |
|---|---|---|
| **Analista** | Elige su nombre de una lista, sin clave | Registrar ingresos y salidas de su departamento y consultar inventario e historial |
| **Gerente** | Clave única compartida | Todo lo del analista, más editar y archivar reactivos, ver alertas de stock, configurar la conexión a la nube, la IA y el personal |

Departamentos: **Fisicoquímico**, **Microbiología** y **Molecular** (`types.ts:2`).

> ⚠️ Hoy el rol se decide solo en la pantalla: la base no lo controla (revisión de seguridad S-02 y S-03). Pasar a usuarios reales con Supabase Auth es prioridad (MEJORAS §1).

## 3. Módulos (rutas)

| Ruta | Módulo | Rol |
|---|---|---|
| `/` | **Inventario**: stock por reactivo, agrupado por nombre y con filtro por departamento | ambos (editar y archivar: Gerente) |
| `/ingreso` | **Ingreso**: alta de un reactivo nuevo o suma de stock a uno existente | ambos |
| `/salida` | **Salida**: descuenta stock con criterio FIFO | ambos |
| `/historial` | **Historial**: movimientos con búsqueda en la base (más allá de los últimos 100) | ambos |
| `/alertas` | **Alertas**: reactivos bajo el stock mínimo y aviso por correo | Gerente |
| `/nube` | **Nube**: conexión a Supabase y al Cuaderno Electrónico (Google Sheets) | Gerente |
| `/config` | **Ajustes**: clave y correo del gerente, claves de IA y personal | Gerente |
| (modal) | **Vencimientos**: reactivos vencidos, críticos, en aviso, OK y sin fecha | ambos |

## 4. Datos de un reactivo

Nombre, marca, presentación (Líquido, Sólido o Paquete), departamento, unidad base (mL, L, g, kg o unidades), tipo de envase y cantidad por envase, stock actual y mínimo (en unidad base), vencimiento (o «N/A»), lote, número **CAS**, si ya está «pedido» y si está archivado (`types.ts:11-28`).

## 5. Reglas de negocio

1. **Unidades:** el stock se guarda en unidad base. Lo que se carga en envases (por ejemplo, 2 frascos de 500 mL) se convierte (`utils.ts`, `normalizeToUnit`).
2. **Mismo reactivo, distintas marcas o lotes:** son filas separadas, pero se agrupan por nombre en el Inventario y en las Alertas. El stock mínimo del grupo es el **mayor** de sus filas (`AlertsView.tsx:49-50`).
3. **Salidas FIFO:** se propone primero el lote que **ingresó** antes, salvo que otro venza antes. En ese caso se avisa al analista con un popup (commits `2c698a6`, `ab26777`).
4. **Verificación de Microbiología:** cada movimiento puede llevar «Conforme» o «No Conforme» (`types.ts:43`).
5. **Ajustes:** cuando el gerente edita un reactivo, queda un movimiento de tipo `ADJUSTMENT` (`App.tsx:488-499`).
6. **Archivar, no borrar:** un reactivo se marca `is_deleted` y deja de mostrarse. Su historial queda (`App.tsx:454`).
7. **Aviso de stock bajo:** cuando un movimiento deja el grupo en el mínimo o por debajo, y nadie lo marcó como pedido, se manda un correo al gerente por **EmailJS** (`App.tsx:375-385`, `620`). El gerente puede marcarlo como «pedido».
8. **Vencimientos:** clasifica en vencido, crítico, aviso, OK y sin fecha, con filtro por departamento (`ExpiryModal.tsx`).

## 6. Lectura de etiquetas por cámara

- Se saca una foto de la etiqueta; la app la reduce a 800 px y la manda a la IA, que devuelve nombre, marca, presentación, lote, vencimiento y CAS (`services/aiService.ts`).
- **Proveedores:** Gemini (principal), Anthropic y OpenAI. Si uno no tiene crédito, pasa al siguiente.
- **Antes de llamar a la IA:**
  - en las salidas se intenta reconocer el reactivo en el propio teléfono con **Tesseract** (OCR) y el CAS (`services/ocrService.ts`);
  - además hay una caché por hash de la imagen en la tabla `image_cache` (`services/cacheService.ts`).
- Si la IA falla, se muestra un banner ámbar con «Reintentar».

> ⚠️ Las claves de IA se guardan hoy en la tabla `config` y se usan desde el navegador (S-01). Se van a mover a una Edge Function (MEJORAS §1).

## 7. Cuaderno Electrónico (Google Sheets)

Cada movimiento y una foto del inventario se envían a un **Apps Script** (`cloud_url`), que los escribe en una planilla como respaldo y auditoría. Los envíos que fallan quedan en una **cola local** y se reintentan solos (`App.tsx:283-329`). El código del Apps Script está dentro de la app, en `components/CloudSyncView.tsx`.

## 8. Relación con la PL-125 en papel

La app tiene que estar **a la par** del registro físico PL-125. Hoy la app guarda columnas que el formato en papel puede no tener: CAS, marca en el movimiento, verificación «Conforme» o «No Conforme» y lote en la salida. **Falta pedir el formato nuevo de la PL-125** para alinear las dos columnas a columna (E-01).

## 9. Fuera de alcance (por ahora)

- Usuarios individuales con clave. Hoy no existen, pero es la mejora prioritaria (MEJORAS §1).
- Trabajo sin conexión completo: hoy solo la cola del Cuaderno Electrónico funciona offline.
- Compras y proveedores: la app solo marca «pedido».
