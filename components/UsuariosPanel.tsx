import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { UsersIcon, UserPlusIcon, ArrowPathIcon, KeyIcon, NoSymbolIcon, CheckCircleIcon } from '@heroicons/react/24/outline';
import type { SupabaseClient } from '@supabase/supabase-js';
import type { AnalystUser, Department } from '../types';
import {
  CuentaListada, RolCuenta, crearCuenta, gestionarCuenta, listarCuentas, normalizarUsuario, sugerirUsuario,
} from '../services/authService';

interface Props {
  supabase: SupabaseClient;
  esAdmin: boolean;
  /** Lista de analistas de antes de las cuentas (config.analysts): se ofrecen como «sin cuenta». */
  analistasAnteriores: AnalystUser[];
}

const ROL_TEXTO: Record<RolCuenta, string> = { admin: 'Admin', gerente: 'Gerente', analista: 'Analista' };
const DEPARTAMENTOS: Department[] = ['Fisicoquímico', 'Microbiología', 'Molecular'];
const campo = 'w-full px-4 py-3 bg-slate-50 border-2 border-slate-200 rounded-2xl focus:border-indigo-500 outline-none transition-all';
const sinTildes = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().trim();

type Pendiente = { cuenta: CuentaListada; accion: 'restablecer' | 'desactivar' | 'reactivar' } | null;

const UsuariosPanel: React.FC<Props> = ({ supabase, esAdmin, analistasAnteriores }) => {
  const [cuentas, setCuentas] = useState<CuentaListada[]>([]);
  const [cargando, setCargando] = useState(true);
  const [error, setError] = useState('');
  const [aviso, setAviso] = useState('');

  const [nombre, setNombre] = useState('');
  const [usuario, setUsuario] = useState('');
  const [usuarioTocado, setUsuarioTocado] = useState(false);
  const [rol, setRol] = useState<RolCuenta>('analista');
  const [depto, setDepto] = useState<Department>('Fisicoquímico');
  const [enviando, setEnviando] = useState(false);
  const [confirmar, setConfirmar] = useState<Pendiente>(null);

  const cargar = useCallback(async () => {
    setCargando(true);
    try { setCuentas(await listarCuentas(supabase)); setError(''); }
    catch { setError('No se pudo cargar la lista de usuarios.'); }
    finally { setCargando(false); }
  }, [supabase]);

  useEffect(() => { cargar(); }, [cargar]);

  const sinCuenta = useMemo(
    () => analistasAnteriores.filter(a => !cuentas.some(c => sinTildes(c.nombre) === sinTildes(a.name))),
    [analistasAnteriores, cuentas],
  );

  const prepararAlta = (a: AnalystUser) => {
    setNombre(a.name);
    setUsuario(sugerirUsuario(a.name));
    setUsuarioTocado(false);
    setRol('analista');
    setDepto(a.department);
    setAviso('');
    setError('');
  };

  const indicacion = (u: string) =>
    `Dígale a la persona que entre con el usuario ${u} y la contraseña base dentro de los próximos 15 minutos. Al entrar va a elegir su propia contraseña.`;

  const crear = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(''); setAviso('');
    setEnviando(true);
    const r = await crearCuenta(supabase, {
      usuario, nombre, rol, departamento: rol === 'analista' ? depto : null,
    });
    setEnviando(false);
    if (!r.ok) { setError(r.error ?? 'No se pudo completar la operación.'); return; }
    setAviso(`Cuenta creada. ${indicacion(r.usuario ?? usuario)}`);
    setNombre(''); setUsuario(''); setUsuarioTocado(false);
    cargar();
  };

  const ejecutar = async () => {
    if (!confirmar) return;
    const { cuenta, accion } = confirmar;
    setConfirmar(null); setError(''); setAviso('');
    const r = await gestionarCuenta(supabase, accion, cuenta.id);
    if (!r.ok) { setError(r.error ?? 'No se pudo completar la operación.'); return; }
    setAviso(
      accion === 'desactivar'
        ? `${cuenta.usuario} quedó desactivado. Sus movimientos se conservan.`
        : `${accion === 'reactivar' ? 'Reactivado. ' : 'Contraseña restablecida. '}${indicacion(cuenta.usuario)}`,
    );
    cargar();
  };

  const textoConfirmar = (p: NonNullable<Pendiente>) => ({
    restablecer: `¿Restablecer la contraseña de ${p.cuenta.nombre}? Se cierra su sesión y vuelve a la contraseña base por 15 minutos.`,
    desactivar: `¿Desactivar a ${p.cuenta.nombre}? No va a poder ingresar. Sus movimientos se conservan.`,
    reactivar: `¿Reactivar a ${p.cuenta.nombre}? Va a ingresar con la contraseña base (15 minutos).`,
  }[p.accion]);

  return (
    <div className="bg-white rounded-3xl shadow-sm border border-slate-200 overflow-hidden">
      <div className="p-6 border-b border-slate-100 bg-slate-50 flex items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <UsersIcon className="w-6 h-6 text-indigo-600" />
          <div>
            <h2 className="font-bold text-slate-800">Usuarios</h2>
            <p className="text-xs text-slate-500">{esAdmin ? 'Admin: gestiona a todos.' : 'Gerente: gestiona analistas.'}</p>
          </div>
        </div>
        <button onClick={cargar} className="p-2 text-slate-400 hover:text-indigo-600" aria-label="Actualizar lista">
          <ArrowPathIcon className={`w-5 h-5 ${cargando ? 'animate-spin' : ''}`} />
        </button>
      </div>

      <div className="p-6 space-y-6">
        {aviso && <p className="text-sm text-emerald-800 bg-emerald-50 border border-emerald-200 rounded-xl p-3">{aviso}</p>}
        {error && <p className="text-sm font-bold text-red-700 bg-red-50 border border-red-200 rounded-xl p-3">{error}</p>}

        {/* Alta */}
        <form onSubmit={crear} className="space-y-3">
          <p className="text-sm font-bold text-slate-700 flex items-center gap-2"><UserPlusIcon className="w-4 h-4 text-indigo-500" /> Nueva cuenta</p>
          <input
            type="text" placeholder="Nombre y apellido" required className={campo} value={nombre}
            onChange={e => { setNombre(e.target.value); if (!usuarioTocado) setUsuario(sugerirUsuario(e.target.value)); }}
          />
          <div className="space-y-1">
            <input
              type="text" placeholder="USUARIO" required className={`${campo} font-mono font-bold tracking-widest uppercase`}
              value={usuario} autoCapitalize="characters" autoCorrect="off" spellCheck={false}
              onChange={e => { setUsuario(normalizarUsuario(e.target.value)); setUsuarioTocado(true); }}
            />
            <p className="text-[11px] text-slate-400 pl-1">Nombre + inicial del apellido (ej.: GERARDOR). Si ya existe, sume la segunda letra del apellido.</p>
          </div>
          <div className="flex gap-2">
            {esAdmin && (
              <select className={`${campo} font-bold text-slate-600`} value={rol} onChange={e => setRol(e.target.value as RolCuenta)}>
                <option value="analista">Analista</option>
                <option value="gerente">Gerente</option>
              </select>
            )}
            {rol === 'analista' && (
              <select className={`${campo} font-bold text-slate-600`} value={depto} onChange={e => setDepto(e.target.value as Department)}>
                {DEPARTAMENTOS.map(d => <option key={d} value={d}>{d}</option>)}
              </select>
            )}
          </div>
          <button type="submit" disabled={enviando || !usuario || !nombre.trim()} className="w-full bg-indigo-600 hover:bg-indigo-700 disabled:opacity-40 text-white font-bold py-3 rounded-2xl shadow-lg transition-all">
            {enviando ? 'Creando…' : 'Crear cuenta'}
          </button>
        </form>

        {/* Analistas de la lista anterior que todavía no tienen cuenta */}
        {sinCuenta.length > 0 && (
          <div className="space-y-2">
            <p className="text-xs font-black uppercase tracking-widest text-amber-600">Sin cuenta todavía</p>
            {sinCuenta.map(a => (
              <div key={a.name} className="flex justify-between items-center p-3 bg-amber-50 rounded-2xl border border-amber-100">
                <div>
                  <p className="font-bold text-slate-800 text-sm">{a.name}</p>
                  <p className="text-[10px] text-amber-700 font-black uppercase tracking-widest">{a.department}</p>
                </div>
                <button onClick={() => prepararAlta(a)} className="text-xs font-bold text-indigo-700 bg-white border border-indigo-200 rounded-xl px-3 py-2 hover:bg-indigo-50">
                  Preparar alta
                </button>
              </div>
            ))}
          </div>
        )}

        {/* Cuentas */}
        <div className="space-y-2">
          {cuentas.map(c => (
            <div key={c.id} className={`p-4 rounded-2xl border ${c.activo ? 'bg-slate-50 border-slate-100' : 'bg-slate-100 border-slate-200 opacity-70'}`}>
              <div className="flex justify-between items-start gap-2">
                <div className="min-w-0">
                  <p className="font-bold text-slate-800 truncate">{c.nombre}</p>
                  <p className="text-xs font-mono font-bold text-slate-500">{c.usuario}</p>
                  <p className="text-[10px] font-black uppercase tracking-widest text-indigo-500 mt-1">
                    {ROL_TEXTO[c.rol]}{c.departamento ? ` · ${c.departamento}` : ''}
                    {!c.activo && <span className="text-red-600"> · Desactivado</span>}
                    {c.activo && c.debe_cambiar && <span className="text-amber-600"> · Contraseña base pendiente</span>}
                  </p>
                </div>
                {c.gestionable && (
                  <div className="flex gap-1 shrink-0">
                    {c.activo ? (
                      <>
                        <button onClick={() => setConfirmar({ cuenta: c, accion: 'restablecer' })} className="p-2 text-slate-400 hover:text-indigo-600" title="Restablecer contraseña" aria-label={`Restablecer contraseña de ${c.usuario}`}>
                          <KeyIcon className="w-5 h-5" />
                        </button>
                        <button onClick={() => setConfirmar({ cuenta: c, accion: 'desactivar' })} className="p-2 text-slate-400 hover:text-red-600" title="Desactivar" aria-label={`Desactivar a ${c.usuario}`}>
                          <NoSymbolIcon className="w-5 h-5" />
                        </button>
                      </>
                    ) : (
                      <button onClick={() => setConfirmar({ cuenta: c, accion: 'reactivar' })} className="p-2 text-slate-400 hover:text-emerald-600" title="Reactivar" aria-label={`Reactivar a ${c.usuario}`}>
                        <CheckCircleIcon className="w-5 h-5" />
                      </button>
                    )}
                  </div>
                )}
              </div>
              {confirmar?.cuenta.id === c.id && (
                <div className="mt-3 pt-3 border-t border-slate-200 space-y-2">
                  <p className="text-sm text-slate-700">{textoConfirmar(confirmar)}</p>
                  <div className="flex gap-2">
                    <button onClick={() => setConfirmar(null)} className="flex-1 py-2 text-slate-500 font-bold hover:bg-slate-200 rounded-xl text-sm">Cancelar</button>
                    <button onClick={ejecutar} className={`flex-[2] py-2 text-white font-bold rounded-xl text-sm ${confirmar.accion === 'desactivar' ? 'bg-red-600 hover:bg-red-700' : 'bg-indigo-600 hover:bg-indigo-700'}`}>Confirmar</button>
                  </div>
                </div>
              )}
            </div>
          ))}
          {!cargando && cuentas.length === 0 && !error && (
            <p className="py-6 text-center text-slate-400 italic text-sm">Todavía no hay cuentas.</p>
          )}
        </div>
      </div>
    </div>
  );
};

export default UsuariosPanel;
