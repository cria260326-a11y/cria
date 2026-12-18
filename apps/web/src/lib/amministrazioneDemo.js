import { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { supabase, MODO_DEMO } from '@/lib/supabase';
import { creaStoreDemo, nuovoIdDemo } from '@/lib/storeDemo';
import { REGISTRI, AUTORI_RESP, SOLA_LETTURA } from '@/data/amministrazione';
import { funzioniDi, haFunzione } from '@/data/operatori';

// I registri dell'amministrazione, nel browser come gli altri store dei mockup.
const store = creaStoreDemo('criaAmministrazioneDemo', () => ({ aggiunte: {}, stati: {}, verificatori: {} }));

// ─── Dal database ─────────────────────────────────────────────────────────────
// Nel sistema vero i registri stanno in registro_amministrativo (db/schema/62); nel modo demo, nel browser.
const EVENTO_REGISTRI = 'cria-registri-amministrazione';
let righeDb = null;
export const caricaRegistri = async () => {
    if (MODO_DEMO) return null;
    const { data, error } = await supabase.rpc('registro_amministrativo_righe');
    if (error) throw error;
    righeDb = data || [];
    window.dispatchEvent(new Event(EVENTO_REGISTRI));
    return righeDb;
};
export const useAmministrazione = () => {
    const stato = store.useStore();
    const [, ridisegna] = useState(0);
    useEffect(() => {
        if (MODO_DEMO) return undefined;
        const aggiorna = () => ridisegna(n => n + 1);
        window.addEventListener(EVENTO_REGISTRI, aggiorna);
        if (righeDb === null) caricaRegistri().catch(() => {});
        return () => window.removeEventListener(EVENTO_REGISTRI, aggiorna);
    }, []);
    return righeDb === null ? stato : { ...stato, db: righeDb };
};
const scrivi = async (funzione, argomenti) => {
    const { error } = await supabase.rpc(funzione, argomenti);
    if (error) toast.error(error.message?.includes('responsabile') || error.message?.includes('approva') ? error.message : 'Non salvato: riprova.');
    await caricaRegistri().catch(() => {});
};
export const ripristinaAmministrazioneDemo = store.ripristina;

export const righeDel = (stato, registro) => stato.db ? stato.db.filter(r => r.registro === registro) : [
    ...REGISTRI[registro].righe.map(r => ({ ...r, stato: stato.stati[r.id] || r.stato, verificataDa: stato.verificatori[r.id] || null })),
    ...(stato.aggiunte[registro] || []).map(r => ({ ...r, stato: stato.stati[r.id] || r.stato, verificataDa: stato.verificatori[r.id] || null })),
];

export const puoScrivere = (funzione) => !SOLA_LETTURA.includes(funzione) && ['admin', 'resp_amministrativo', 'amministrazione'].includes(funzione);

/** Il passo successivo di una riga, e se questo operatore lo può fare. */
export const prossimoPasso = (registro, riga, operatore) => {
    const def = REGISTRI[registro];
    const flusso = def.flusso(riga);
    const i = flusso.findIndex(([k]) => k === riga.stato);
    if (i < 0 || i === flusso.length - 1) return null;
    const [chiave, etichetta] = flusso[i + 1];
    if (!funzioniDi(operatore).some(puoScrivere)) return { chiave, etichetta, puo: false, perche: 'Sola lettura' };
    const soloResp = def.soloResp.includes(chiave) || def.soloResp.includes(`${chiave}:${riga.tipo}`);
    if (soloResp && !haFunzione(operatore, AUTORI_RESP)) return { chiave, etichetta, puo: false, perche: 'Lo fa la responsabile amministrativa' };
    if (registro === 'noteSpese' && chiave === 'approvata' && riga.verificataDa === operatore.id) return { chiave, etichetta, puo: false, perche: 'Chi ha verificato non approva' };
    return { chiave, etichetta, puo: true };
};

export const avanza = (registro, riga, operatore) => {
    const p = prossimoPasso(registro, riga, operatore);
    if (!p || !p.puo) return { ok: false, messaggio: p?.perche || 'Non c’è un passo successivo.' };
    if (righeDb !== null) {
        scrivi('registro_amministrativo_avanza', { la_riga: riga.id, il_stato: p.chiave });
        return { ok: true, messaggio: `${p.etichetta}.` };
    }
    store.aggiorna(s => ({
        ...s,
        stati: { ...s.stati, [riga.id]: p.chiave },
        verificatori: p.chiave === 'verificata' ? { ...s.verificatori, [riga.id]: operatore.id } : s.verificatori,
    }));
    return { ok: true, messaggio: `${p.etichetta}.` };
};

export const aggiungi = (registro, valori, operatore) => {
    if (!funzioniDi(operatore).some(puoScrivere)) return { ok: false, messaggio: 'Questa funzione legge soltanto.' };
    const def = REGISTRI[registro];
    const riga = { id: nuovoIdDemo('amm'), ...valori };
    riga.stato = def.flusso(riga)[0][0];
    if (righeDb !== null) {
        const { id, stato, ...dati } = riga;
        scrivi('registro_amministrativo_aggiungi', { il_registro: registro, i_dati: dati, lo_stato: stato });
        return { ok: true, messaggio: 'Aggiunto.' };
    }
    store.aggiorna(s => ({ ...s, aggiunte: { ...s.aggiunte, [registro]: [...(s.aggiunte[registro] || []), riga] } }));
    return { ok: true, messaggio: 'Aggiunto.' };
};
