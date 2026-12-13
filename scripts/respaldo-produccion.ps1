# ============================================================================
# Respaldo de la base de producción de PL125 (solo LECTURA de producción)
# ============================================================================
# Lo corre Fabia en una ventana de PowerShell propia (no dentro de Claude):
#   powershell -ExecutionPolicy Bypass -File scripts\respaldo-produccion.ps1
#
# - Pide la cadena del SESSION pooler (puerto 5432) y la contraseña por teclado.
#   No se guardan en disco ni quedan en el historial de comandos.
# - Usa --db-url (nunca `supabase link`) y siempre --schema public (regla global §7).
# - Deja esquema.sql + datos.sql + huellas SHA-256 en una carpeta FUERA del repo.
# - datos.sql incluye la tabla config (clave del gerente y claves de IA):
#   la carpeta es privada, no se sube a ningún lado ni se comparte.
# - Requiere Docker Desktop abierto (la CLI corre pg_dump en un contenedor).
# ============================================================================

$ErrorActionPreference = 'Stop'

$raiz    = Split-Path -Parent $PSScriptRoot                     # carpeta del repo
$destino = Join-Path (Split-Path -Parent $raiz) ('_respaldos\PL125\' + (Get-Date -Format 'yyyy-MM-dd_HHmm'))

docker info *> $null
if ($LASTEXITCODE -ne 0) { Write-Host 'Docker Desktop no está corriendo. Abrilo y volvé a intentar.' -ForegroundColor Red; exit 1 }

Write-Host ''
Write-Host 'Panel de Supabase -> Connect -> Session pooler -> URI.' -ForegroundColor Cyan
Write-Host 'Pegala tal cual, con [YOUR-PASSWORD] o [YOUR-DATABASE-PASSWORD] adentro (la contraseña se pide aparte).' -ForegroundColor Cyan
$plantilla = (Read-Host 'URI del session pooler').Trim()
$marca = @('[YOUR-DATABASE-PASSWORD]', '[YOUR-PASSWORD]') | Where-Object { $plantilla.Contains($_) } | Select-Object -First 1
if (-not $marca -or $plantilla -notmatch ':5432/') {
  Write-Host 'La URI tiene que ser la del SESSION pooler (puerto 5432) y traer [YOUR-PASSWORD] o [YOUR-DATABASE-PASSWORD], sin cambiarle nada.' -ForegroundColor Red; exit 1
}
$seguro = Read-Host 'Contraseña de la base' -AsSecureString
$bstr   = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro)
$clave  = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
$url    = $plantilla.Replace($marca, [uri]::EscapeDataString($clave))
$clave  = $null

New-Item -ItemType Directory -Force $destino | Out-Null

try {
  Write-Host "`n1/2 Esquema (tablas, políticas, permisos, funciones)..." -ForegroundColor Yellow
  npx supabase db dump --db-url $url --schema public -f (Join-Path $destino 'esquema.sql')
  if ($LASTEXITCODE -ne 0) { throw 'Falló el dump del esquema.' }

  Write-Host "`n2/2 Datos de public (reagents, transactions, config, image_cache...)..." -ForegroundColor Yellow
  npx supabase db dump --db-url $url --data-only --schema public -f (Join-Path $destino 'datos.sql')
  if ($LASTEXITCODE -ne 0) { throw 'Falló el dump de los datos.' }
}
finally {
  $url = $null; $plantilla = $null
}

$huellas = Get-ChildItem $destino -Filter *.sql | ForEach-Object {
  $h = Get-FileHash $_.FullName -Algorithm SHA256
  '{0}  {1}  {2:N0} bytes' -f $h.Hash, $_.Name, $_.Length
}
$huellas | Out-File (Join-Path $destino 'SHA256.txt') -Encoding utf8

@"
Respaldo PL125 — $(Get-Date -Format 'yyyy-MM-dd HH:mm')
Origen: producción (Supabase), esquema public. Solo lectura.
esquema.sql : estructura (tablas, políticas RLS, grants, funciones)
datos.sql   : todas las filas de public. CONTIENE CLAVES (tabla config): no compartir.
Agregar a mano en esta carpeta: la planilla del Cuaderno Electrónico (.xlsx) y el código del Apps Script (.gs).
"@ | Out-File (Join-Path $destino 'LEEME.txt') -Encoding utf8

Write-Host "`nListo. Respaldo en: $destino" -ForegroundColor Green
$huellas | ForEach-Object { Write-Host "  $_" }
