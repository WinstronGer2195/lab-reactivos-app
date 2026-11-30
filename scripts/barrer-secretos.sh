#!/usr/bin/env bash
# Barrido de secretos antes de commitear (reglas globales §7). Copiado de Inspecciones Eléctricas.
# Uso: bash scripts/barrer-secretos.sh            → revisa lo que está en stage
#      bash scripts/barrer-secretos.sh --todo     → revisa todos los archivos versionados
#      bash scripts/barrer-secretos.sh --nuevos   → revisa los archivos sin versionar
# Sale con 1 si encuentra algo. Incluye un CONTROL POSITIVO: si la búsqueda no
# encuentra el patrón de control, el barrido está roto y también falla.
set -euo pipefail

# Los patrones exigen la FORMA de un secreto real (no solo el prefijo), para que la
# documentación que los nombra (ESTRUCTURA §6.7) no dé falsos positivos.
PATRONES='sbp_[A-Za-z0-9]{20}|sb_secret_[A-Za-z0-9_-]{10}|eyJhbGciOi[A-Za-z0-9_-]{10}|"encrypted_password"|\$2[ab]\$[0-9]{2}\$|postgres(ql)?://[^ <]*:[^ @<]+@|SMTP_PASS\s*=\s*\S|AIza[0-9A-Za-z_-]{20}'

if [[ "${1:-}" == "--todo" ]]; then
  ARCHIVOS=$(git ls-files)
elif [[ "${1:-}" == "--nuevos" ]]; then
  # Lo que entraría en el próximo `git add -A` (respeta .gitignore).
  ARCHIVOS=$(git ls-files --others --exclude-standard)
else
  ARCHIVOS=$(git diff --cached --name-only --diff-filter=ACM)
fi

# Control positivo: el patrón tiene que encontrar este texto armado en memoria.
if ! printf 'sbp_%s\n' 'CONTROL0123456789ABCDEFGH' | grep -Eq "$PATRONES"; then
  echo "ERROR: el control positivo no encontró nada. El barrido está roto." >&2
  exit 1
fi

[[ -z "$ARCHIVOS" ]] && { echo "Nada para revisar."; exit 0; }

# Este script contiene los patrones a propósito: se excluye a sí mismo.
# migrated_prompt_history/ tiene la clave ANON (pública por diseño, S-13) y sale del repo con E-03.
HALLAZGOS=$(echo "$ARCHIVOS" | grep -vE '^(scripts/barrer-secretos.sh|migrated_prompt_history/.*)$' | tr '\n' '\0' \
  | xargs -0 grep -EnI "$PATRONES" 2>/dev/null || true)

if [[ -n "$HALLAZGOS" ]]; then
  echo "POSIBLES SECRETOS (no se muestran los valores completos):" >&2
  echo "$HALLAZGOS" | cut -c1-80 >&2
  exit 1
fi
echo "Barrido limpio ($(echo "$ARCHIVOS" | wc -l) archivos, control positivo OK)."
