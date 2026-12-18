import React from 'react';
import { FUNZIONI } from '@/data/operatori';
import { VISTE_DOPPIE } from '@/lib/vistaDoppia';

// Il selettore «La mia coda» / «Coordinamento» (fase H4). Non compare per chi
// non ha, nello stesso reparto, una funzione operativa e una di coordinamento.
const SelettoreVista = ({ v }) => {
    if (!v?.doppia) return null;
    const nomi = (lista) => lista.map(f => FUNZIONI[f]?.etichetta || f).join(', ');
    return (
        <div className="flex flex-wrap items-center gap-3 rounded-lg border border-border bg-muted/40 px-3 py-2" role="group" aria-label="Vista della pagina">
            <span className="text-sm text-muted-foreground">Vista:</span>
            <div className="inline-flex rounded-md border border-border bg-background p-0.5">
                {Object.entries(VISTE_DOPPIE).map(([id, etichetta]) => (
                    <button key={id} type="button" aria-pressed={v.vista === id} onClick={() => v.scegli(id)}
                        className={`rounded px-3 py-1 text-sm font-medium transition-colors ${v.vista === id ? 'bg-primary text-primary-foreground' : 'text-foreground hover:bg-muted'}`}>
                        {etichetta}
                    </button>
                ))}
            </div>
            <span className="text-xs text-muted-foreground">
                {v.vista === 'coda' ? `Come ${nomi(v.doppie.coda).toLowerCase()}` : `Come ${nomi(v.doppie.coordinamento).toLowerCase()}`}
            </span>
        </div>
    );
};

export default SelettoreVista;
