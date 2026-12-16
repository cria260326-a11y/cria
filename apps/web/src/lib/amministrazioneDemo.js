import { creaStoreDemo, nuovoIdDemo } from '@/lib/storeDemo';
import { REGISTRI, AUTORI_RESP, SOLA_LETTURA } from '@/data/amministrazione';

// I registri dell'amministrazione, nel browser come gli altri store dei mockup.
const store = creaStoreDemo('criaAmministrazioneDemo', () => ({ aggiunte: {}, stati: {}, verificatori: {} }));
export const useAmministrazione = store.useStore;
export const ripristinaAmministrazioneDemo = store.ripristina;

export const righeDel = (stato, registro) => [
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
    if (!puoScrivere(operatore?.funzione)) return { chiave, etichetta, puo: false, perche: 'Sola lettura' };
    const soloResp = def.soloResp.includes(chiave) || def.soloResp.includes(`${chiave}:${riga.tipo}`);
    if (soloResp && !AUTORI_RESP.includes(operatore.funzione)) return { chiave, etichetta, puo: false, perche: 'Lo fa la responsabile amministrativa' };
    if (registro === 'noteSpese' && chiave === 'approvata' && riga.verificataDa === operatore.id) return { chiave, etichetta, puo: false, perche: 'Chi ha verificato non approva' };
    return { chiave, etichetta, puo: true };
};

export const avanza = (registro, riga, operatore) => {
    const p = prossimoPasso(registro, riga, operatore);
    if (!p || !p.puo) return { ok: false, messaggio: p?.perche || 'Non c’è un passo successivo.' };
    store.aggiorna(s => ({
        ...s,
        stati: { ...s.stati, [riga.id]: p.chiave },
        verificatori: p.chiave === 'verificata' ? { ...s.verificatori, [riga.id]: operatore.id } : s.verificatori,
    }));
    return { ok: true, messaggio: `${p.etichetta}.` };
};

export const aggiungi = (registro, valori, operatore) => {
    if (!puoScrivere(operatore?.funzione)) return { ok: false, messaggio: 'Questa funzione legge soltanto.' };
    const def = REGISTRI[registro];
    const riga = { id: nuovoIdDemo('amm'), ...valori };
    riga.stato = def.flusso(riga)[0][0];
    store.aggiorna(s => ({ ...s, aggiunte: { ...s.aggiunte, [registro]: [...(s.aggiunte[registro] || []), riga] } }));
    return { ok: true, messaggio: 'Aggiunto.' };
};
