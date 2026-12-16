import { useEffect, useState } from 'react';
import { supabase, MODO_DEMO } from '@/lib/supabase';

// ═════════════════════════════════════════════════════════════════════════════
// COMMERCIALE — i dati veri (db/schema/65). Nel modo demo le pagine tengono i loro
// dati di prova; nel sistema vero ogni commerciale legge solo i suoi clienti,
// i suoi contratti e le sue provvigioni (commerciale_riepilogo).
// ═════════════════════════════════════════════════════════════════════════════

const EVENTO = 'cria-commerciale';
let caricato = false;
let dati = null;

export const caricaCommerciale = async () => {
    if (MODO_DEMO) return null;
    const { data, error } = await supabase.rpc('commerciale_riepilogo');
    if (error) throw error;
    dati = data || null;
    caricato = true;
    window.dispatchEvent(new Event(EVENTO));
    return dati;
};

/** { pronto, dati }: dati è null se non si è commerciali (l'admin vede le pagine vuote). */
export const useCommercialeDb = () => {
    const [, ridisegna] = useState(0);
    useEffect(() => {
        if (MODO_DEMO) return undefined;
        const aggiorna = () => ridisegna(n => n + 1);
        window.addEventListener(EVENTO, aggiorna);
        if (!caricato) caricaCommerciale().catch(() => { caricato = true; aggiorna(); });
        return () => window.removeEventListener(EVENTO, aggiorna);
    }, []);
    return { pronto: MODO_DEMO || caricato, dati };
};

// ─── Compensi (solo admin) ───────────────────────────────────────────────────
export const leggiCompensi = async () => {
    const { data, error } = await supabase.rpc('compensi_commerciali_elenco');
    if (error) throw error;
    return data || [];
};

export const salvaCompenso = async (commerciale, stipendio, regole) => {
    const { error } = await supabase.rpc('imposta_compenso_commerciale', {
        il_commerciale: commerciale, lo_stipendio: stipendio, le_regole: regole,
    });
    return error ? { ok: false, messaggio: 'Non salvato: riprova.' } : { ok: true };
};

export const assegnaCommerciale = async (cliente, commerciale, motivo) => {
    const { error } = await supabase.rpc('assegna_commerciale', {
        il_cliente: cliente, il_commerciale: commerciale, il_motivo: motivo,
    });
    if (!error) return { ok: true };
    return { ok: false, messaggio: /motivo/i.test(error.message) ? 'Scrivi il motivo.' : /non trovato/i.test(error.message) ? 'Cliente o commerciale non trovato.' : 'Non salvato: riprova.' };
};
