import React, { useState } from 'react';
import { KeyIcon, EyeIcon, EyeSlashIcon } from '@heroicons/react/24/outline';
import type { SupabaseClient } from '@supabase/supabase-js';
import { cambiarClave, problemaConClave } from '../services/authService';

interface Props {
  supabase: SupabaseClient;
  /** La contraseña con la que acaba de ingresar (cambio obligatorio). Si no está, se pide. */
  claveActualConocida?: string;
  obligatorio?: boolean;
  onListo: (claveNueva: string) => void;
  onCancelar?: () => void;
  onVencida?: (mensaje: string) => void;
}

const campo =
  'w-full px-4 py-3 bg-slate-50 border-2 border-slate-200 rounded-xl outline-none focus:border-indigo-500 transition-all';

const CambiarClaveForm: React.FC<Props> = ({ supabase, claveActualConocida, obligatorio, onListo, onCancelar, onVencida }) => {
  const [actual, setActual] = useState(claveActualConocida ?? '');
  const [nueva, setNueva] = useState('');
  const [repetida, setRepetida] = useState('');
  const [ver, setVer] = useState(false);
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);

  const enviar = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    const problema = problemaConClave(nueva, repetida, actual);
    if (problema) { setError(problema); return; }
    setEnviando(true);
    const r = await cambiarClave(supabase, actual, nueva);
    setEnviando(false);
    if (r.ok) { onListo(nueva); return; }
    if (r.codigo === 'VENCIDA' && onVencida) { onVencida(r.error ?? 'La contraseña base venció.'); return; }
    setError(r.error ?? 'No se pudo guardar la contraseña.');
  };

  return (
    <form onSubmit={enviar} className="space-y-4 text-left">
      {obligatorio && (
        <p className="text-sm text-slate-600 bg-amber-50 border border-amber-200 rounded-xl p-3">
          Ingresó con la <strong>contraseña base</strong>. Elija una contraseña propia para continuar. La base dura 15 minutos.
        </p>
      )}
      {!claveActualConocida && (
        <div className="space-y-1">
          <label className="text-xs font-bold text-slate-600">Contraseña actual</label>
          <input type={ver ? 'text' : 'password'} className={campo} value={actual} onChange={e => setActual(e.target.value)} autoComplete="current-password" required />
        </div>
      )}
      <div className="space-y-1">
        <label className="text-xs font-bold text-slate-600">Contraseña nueva</label>
        <div className="relative">
          <input type={ver ? 'text' : 'password'} className={`${campo} pr-12`} value={nueva} onChange={e => setNueva(e.target.value)} autoComplete="new-password" autoFocus={!!claveActualConocida} required />
          <button type="button" onClick={() => setVer(!ver)} className="absolute right-3 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600" aria-label={ver ? 'Ocultar' : 'Mostrar'}>
            {ver ? <EyeSlashIcon className="w-5 h-5" /> : <EyeIcon className="w-5 h-5" />}
          </button>
        </div>
        <p className="text-[11px] text-slate-400">Al menos 10 caracteres, con letras y números.</p>
      </div>
      <div className="space-y-1">
        <label className="text-xs font-bold text-slate-600">Repetir la contraseña nueva</label>
        <input type={ver ? 'text' : 'password'} className={campo} value={repetida} onChange={e => setRepetida(e.target.value)} autoComplete="new-password" required />
      </div>
      {error && <p className="text-red-600 text-xs font-bold">{error}</p>}
      <div className="flex gap-3 pt-1">
        {onCancelar && (
          <button type="button" onClick={onCancelar} className="flex-1 py-3 text-slate-500 font-bold hover:bg-slate-100 rounded-xl">
            {obligatorio ? 'Salir' : 'Cancelar'}
          </button>
        )}
        <button type="submit" disabled={enviando} className="flex-[2] bg-indigo-600 hover:bg-indigo-700 disabled:opacity-50 text-white font-bold py-3 rounded-xl shadow-lg flex items-center justify-center gap-2">
          <KeyIcon className="w-5 h-5" /> {enviando ? 'Guardando…' : 'Guardar contraseña'}
        </button>
      </div>
    </form>
  );
};

export default CambiarClaveForm;
