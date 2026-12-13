# Genera supabase/seed.sql a partir de un datos.sql de respaldo (scripts/respaldo-produccion.ps1).
# Uso: python -I scripts/generar-seed.py <ruta a datos.sql>
#
# - Copia reagents y transactions tal cual.
# - NO copia image_cache (es caché de la IA) ni la config real: la tabla config tiene la clave del
#   gerente, la clave de Gemini y la URL del Apps Script. Si cloud_url llegara al local, las pruebas
#   escribirían en el Excel real. En su lugar va una config inventada; solo se conserva la lista
#   de analistas (nombres y departamentos, sin claves).
import re, sys, pathlib

origen = pathlib.Path(sys.argv[1]).read_text(encoding='utf-8')
destino = pathlib.Path(__file__).resolve().parent.parent / 'supabase' / 'seed.sql'

def bloque(tabla):
    m = re.search(r'INSERT INTO "public"\."%s" .*?;\n' % tabla, origen, re.S)
    if not m:
        sys.exit(f'No encontré datos de {tabla}')
    return m.group(0)

cabecera = origen.split('--\n-- Data for Name:', 1)[0]
cabecera = '\n'.join(l for l in cabecera.splitlines() if not l.startswith('-- \\restrict'))

analistas = re.search(r"\('analysts', '((?:[^']|'')*)'\)", bloque('config'))
analistas = analistas.group(1) if analistas else '[]'

sql = f"""-- ============================================================================
-- Seed LOCAL de PL125 — generado con scripts/generar-seed.py
-- ============================================================================
-- reagents y transactions: copia de producción del respaldo 2026-11-29_2307.
-- config: INVENTADA. Sin claves de IA, sin cloud_url (para no escribir en el Excel
-- real desde local) y con clave de gerente de prueba: local1234
-- image_cache: no se copia.
-- ============================================================================
{cabecera.strip()}

INSERT INTO "public"."config" ("key", "value") VALUES
\t('manager_password', 'local1234'),
\t('manager_email', 'gerente@local.test'),
\t('analysts', '{analistas}');

{bloque('reagents')}
{bloque('transactions')}
RESET ALL;
"""
destino.write_text(sql, encoding='utf-8')
print(f'seed.sql escrito: {destino} ({len(sql):,} bytes)')
