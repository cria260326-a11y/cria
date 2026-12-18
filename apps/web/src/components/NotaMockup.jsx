import React from 'react';
import { MODO_DEMO } from '@/lib/supabase';

// Riquadro per ciò che esiste solo nei mockup — profili demo, simulazioni di
// esiti. Tutto quello che sta qui dentro sparisce nella fase 4.
// Fase I3 (decisione di Antonio): il riquadro, con i bottoni «Simula…» e gli
// account di prova che contiene, compare SOLO in demo (VITE_ACCESSO_DEMO=1,
// lo stesso criterio della data fissa). Fuori demo non si disegna, in nessuna pagina.
const NotaMockup = ({ children, className = '' }) => {
    if (!MODO_DEMO) return null;
    return (
        <div className={`rounded-xl border border-dashed border-amber-300 bg-amber-50/70 p-4 text-sm text-amber-950 ${className}`} data-nota-mockup="">
            <p className="text-[10px] font-semibold uppercase tracking-[0.18em] text-amber-700 mb-2">Solo nei mockup</p>
            {children}
        </div>
    );
};

export default NotaMockup;
