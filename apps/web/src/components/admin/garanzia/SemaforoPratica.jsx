import React from 'react';
import { COLORI_PRATICA } from '@/lib/statoPratica';

// Il colore della pratica: un punto e la parola, mai solo il colore.
const SemaforoPratica = ({ colore, className = '' }) => {
    const c = COLORI_PRATICA[colore];
    if (!c) return null;
    return (
        <span className={`inline-flex items-center gap-1.5 rounded-full border px-2 py-0.5 text-[11px] font-medium ${c.chip} ${className}`}>
            <span className={`w-2 h-2 rounded-full ${c.punto}`} aria-hidden="true" />
            {c.etichetta}
        </span>
    );
};

export default SemaforoPratica;
