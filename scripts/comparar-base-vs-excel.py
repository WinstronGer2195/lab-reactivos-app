# Compara transactions (datos.sql) contra la hoja "Auditoría (Historial)" del xlsx. Solo lee.
import re, sys, zipfile, xml.etree.ElementTree as ET
from collections import Counter

sql_path, xlsx_path = sys.argv[1], sys.argv[2]
NS = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
      'r': 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'}

# --- base: filas de transactions (id, reagent_id, reagent_name, type, ..., timestamp) ---
txt = open(sql_path, encoding='utf-8').read()
bloque = txt.split('INSERT INTO "public"."transactions"', 1)[1].split(';\n', 1)[0]
db = {}
for linea in bloque.splitlines():
    m = re.match(r"\s*\('((?:[^']|'')*)', (?:'(?:[^']|'')*'|NULL), '((?:[^']|'')*)', '(\w+)', [^,]+, ([^,]+), '((?:[^']|'')*)', '((?:[^']|'')*)', '([^']*)'", linea)
    if m:
        db[m.group(1)] = dict(nombre=m.group(2), tipo=m.group(3), cant=m.group(4), unidad=m.group(5), analista=m.group(6), fecha=m.group(7))

# --- excel ---
z = zipfile.ZipFile(xlsx_path)
wb = ET.fromstring(z.read('xl/workbook.xml'))
rels = ET.fromstring(z.read('xl/_rels/workbook.xml.rels'))
destinos = {r.get('Id'): r.get('Target') for r in rels}
shared = []
if 'xl/sharedStrings.xml' in z.namelist():
    for si in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si', NS):
        shared.append(''.join(t.text or '' for t in si.iter('{%s}t' % NS['m'])))
hojas = {}
for s in wb.find('m:sheets', NS):
    rid = s.get('{%s}id' % NS['r'])
    hojas[s.get('name')] = 'xl/' + destinos[rid].lstrip('/').replace('xl/', '')

def leer(path):
    filas = []
    for row in ET.fromstring(z.read(path)).iter('{%s}row' % NS['m']):
        fila = {}
        for c in row.findall('m:c', NS):
            col = re.match(r'[A-Z]+', c.get('r')).group(0)
            v = c.find('m:v', NS); is_ = c.find('m:is', NS)
            if c.get('t') == 's' and v is not None: val = shared[int(v.text)]
            elif is_ is not None: val = ''.join(t.text or '' for t in is_.iter('{%s}t' % NS['m']))
            else: val = v.text if v is not None else ''
            fila[col] = val
        filas.append(fila)
    return filas

print('Hojas del Excel:', ', '.join(f'{n} ({len(leer(p))} filas)' for n, p in hojas.items()))
nombre = next((n for n in hojas if n.lower().startswith('auditor')), None)
if not nombre:
    sys.exit('No encontré la hoja de Auditoría.')
filas = leer(hojas[nombre])
print('Encabezado auditoría:', filas[0] if filas else '-')
ids_xl = [f.get('B', '') for f in filas[1:] if f.get('B')]
cuenta = Counter(ids_xl)

print(f'\nBase (transactions): {len(db)} movimientos')
print(f'Excel ({nombre}): {len(ids_xl)} filas con ID, {len(cuenta)} IDs distintos')
dup = {k: v for k, v in cuenta.items() if v > 1}
print(f'IDs repetidos en el Excel: {len(dup)} (filas de más: {sum(v-1 for v in dup.values())})')

faltan_xl = sorted((v['fecha'], k) for k, v in db.items() if k not in cuenta)
solo_xl = [k for k in cuenta if k not in db]
print(f'\nEstán en la base y FALTAN en el Excel: {len(faltan_xl)}')
for fecha, k in faltan_xl:
    v = db[k]; print(f"  {fecha[:16]}  {v['tipo']:<10} {v['nombre'][:40]:<40} {v['cant']} {v['unidad']}  ({v['analista']})")
print(f'\nEstán en el Excel y NO en la base: {len(solo_xl)}')
for k in solo_xl[:50]:
    f = next(f for f in filas if f.get('B') == k); print('  ', f.get('A','')[:16], f.get('C',''), f.get('D','')[:40], f.get('F',''), f.get('G',''))

tipos = Counter(v['tipo'] for v in db.values())
print('\nTipos en la base:', dict(tipos))
if faltan_xl:
    meses = Counter(f[:7] for f, _ in faltan_xl); print('Faltantes por mes:', dict(sorted(meses.items())))

print('\nDuplicados en el Excel:')
for k in dup:
    fs = [(i+1, f) for i, f in enumerate(filas) if f.get('B') == k]
    print('  ', ' | '.join(f"fila {n}: {f.get('A','')[:16]} {f.get('C','')} {f.get('D','')[:30]} {f.get('F','')} {f.get('G','')}" for n, f in fs))
