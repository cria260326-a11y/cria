import { useEffect, useState } from 'react';
import { supabase, MODO_DEMO } from '@/lib/supabase';
import { impostaPersonaleReale } from '@/data/operatori';

// ═════════════════════════════════════════════════════════════════════════════
// I COLLEGHI VERI — db/schema/88 (fase I2)
// Fuori dalla demo i nomi del personale interno (gestore titolare, responsabile
// legale, chi ha deciso…) vengono dal database: personale_nomi() dà solo nome,
// cognome, identificativi e funzioni. In demo restano i colleghi dei dati di prova.
// ═════════════════════════════════════════════════════════════════════════════

const EVENTO = 'cria:personale';
let inArrivo = null;

export const caricaPersonale = () => {
    if (MODO_DEMO || !supabase) return Promise.resolve([]);
    if (!inArrivo) {
        inArrivo = supabase.rpc('personale_nomi')
            .then(({ data, error }) => { if (!error) impostaPersonaleReale(data || []); return data || []; })
            .catch(() => [])
            .then((x) => {
                try { window.dispatchEvent(new Event(EVENTO)); } catch { /* fuori dal browser */ }
                return x;
            });
    }
    return inArrivo;
};

// All'uscita o al cambio di persona si rilegge (chi c'era resta noto: i nomi non cambiano).
export const scordaPersonale = () => { inArrivo = null; };

// Fa ridisegnare la pagina quando i nomi arrivano.
export const usePersonale = () => {
    const [giro, setGiro] = useState(0);
    useEffect(() => {
        const ridisegna = () => setGiro(g => g + 1);
        window.addEventListener(EVENTO, ridisegna);
        caricaPersonale();
        return () => window.removeEventListener(EVENTO, ridisegna);
    }, []);
    return giro;
};
