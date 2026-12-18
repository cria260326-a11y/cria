import { useEffect, useState } from 'react';
import { supabase, MODO_DEMO } from '@/lib/supabase';

// ═════════════════════════════════════════════════════════════════════════════
// REPARTO INFORMATICO — db/schema/84_reparto_informatico.sql
//   stato_blocchi        i riquadri del cruscotto (la sentinella li aggiorna ogni 15 minuti)
//   registro_interventi  guasti, interventi, ripristini, blocchi generali, backup, prove
//   registro_accessi     entrata e uscita di ogni operatore (registra_accesso)
//   registro_operazioni  tutte le scritture su tutte le tabelle di dati
//   stato_backup         l'esito di ogni copia (cloud e PC del reparto tecnico)
// Leggono solo il tecnico (funzione 'it') e l'admin: per gli altri le tabelle
// tornano vuote. Nel modo demo i dati sono di esempio e lo dice la pagina.
// ═════════════════════════════════════════════════════════════════════════════

export const TIPI_INTERVENTO = {
    guasto_rilevato: { etichetta: 'Guasto rilevato', classe: 'bg-red-100 text-red-800' },
    intervento: { etichetta: 'Intervento', classe: 'bg-sky-100 text-sky-800' },
    ripristino: { etichetta: 'Ripristino', classe: 'bg-green-100 text-green-800' },
    blocco_generale: { etichetta: 'Blocco generale', classe: 'bg-gray-800 text-white' },
    backup: { etichetta: 'Backup', classe: 'bg-violet-100 text-violet-800' },
    prova_ripristino: { etichetta: 'Prova di ripristino', classe: 'bg-amber-100 text-amber-800' },
};

// ─── Modo demo ────────────────────────────────────────────────────────────────
const adesso = () => new Date();
const fa = (minuti) => new Date(Date.now() - minuti * 60000).toISOString();
const REPARTI_DEMO = [
    ['anagrafiche', 'Anagrafiche'], ['contratti', 'Contratti e immobili'], ['ciclo_mensile', 'Ciclo mensile e segnalazioni'],
    ['garanzia', 'Garanzia e morosità'], ['pagamenti', 'Pagamenti e bonifici'], ['documenti', 'Documenti'],
    ['certificati', 'Certificati e verifiche'], ['commerciale', 'Agenzie e commerciale'], ['comunicazioni', 'Comunicazioni'],
    ['lavori_automatici', 'Lavori automatici (cron)'], ['backup', 'Backup'],
];
const statoDemo = () => REPARTI_DEMO.map(([codice, nome], i) => ({
    reparto: codice, nome, ordine: (i + 1) * 10,
    stato: codice === 'backup' ? 'giallo' : 'verde',
    dettaglio: codice === 'backup' ? 'nessun backup mai registrato: da attivare (server cloud e PC del reparto tecnico)' : null,
    controllatoIl: fa(4),
}));
const CHIAVE_DEMO = 'criaItInterventiDemo';
const interventiDemo = () => {
    try { return JSON.parse(localStorage.getItem(CHIAVE_DEMO)) || []; } catch { return []; }
};

// ─── Lettura ──────────────────────────────────────────────────────────────────
export const caricaStatoReparti = async () => {
    if (MODO_DEMO) return { ok: true, demo: true, righe: statoDemo() };
    const [r, s] = await Promise.all([
        supabase.from('blocchi_controllo').select('codice, nome, descrizione, ordine').order('ordine'),
        supabase.from('stato_blocchi').select('blocco, stato, dettaglio, controllato_il'),
    ]);
    if (r.error || s.error) return { ok: false, messaggio: 'Lo stato dei blocchi non è disponibile per il tuo ruolo.' };
    const per = Object.fromEntries((s.data || []).map(x => [x.blocco, x]));
    return {
        ok: true,
        righe: (r.data || []).map(x => ({
            reparto: x.codice, nome: x.nome, descrizione: x.descrizione, ordine: x.ordine,
            stato: per[x.codice]?.stato || null,
            dettaglio: per[x.codice]?.dettaglio || null,
            controllatoIl: per[x.codice]?.controllato_il || null,
        })),
    };
};

export const caricaInterventi = async ({ reparto = '', tipo = '' } = {}) => {
    if (MODO_DEMO) {
        return { ok: true, demo: true, righe: interventiDemo().filter(x => (!reparto || x.reparto === reparto) && (!tipo || x.tipo === tipo)) };
    }
    let q = supabase.from('registro_interventi').select('id, reparto, tipo, descrizione, operatore_nome, il').order('il', { ascending: false }).limit(300);
    if (reparto) q = q.eq('reparto', reparto);
    if (tipo) q = q.eq('tipo', tipo);
    const { data, error } = await q;
    if (error) return { ok: false, messaggio: 'Il registro degli interventi non è disponibile per il tuo ruolo.' };
    return { ok: true, righe: (data || []).map(x => ({ ...x, operatore: x.operatore_nome })) };
};

export const nuovoIntervento = async ({ reparto, tipo, descrizione }, chi = 'tu') => {
    if (!reparto || !tipo) return { ok: false, messaggio: 'Scegli il reparto e il tipo.' };
    if (!descrizione || descrizione.trim().length < 5) return { ok: false, messaggio: 'Scrivi cosa è successo e cosa è stato fatto.' };
    if (MODO_DEMO) {
        const righe = [{ id: String(Date.now()), reparto, tipo, descrizione: descrizione.trim(), operatore: chi, il: adesso().toISOString() }, ...interventiDemo()];
        try { localStorage.setItem(CHIAVE_DEMO, JSON.stringify(righe)); } catch { /* storage non disponibile */ }
        return { ok: true, simulato: true };
    }
    const { error } = await supabase.rpc('registra_intervento', { il_reparto: reparto, il_tipo: tipo, la_descrizione: descrizione.trim() });
    if (error) return { ok: false, messaggio: error.message || 'L’intervento non è stato registrato: riprova.' };
    return { ok: true };
};

// giorno: 'AAAA-MM-GG' (ora italiana del browser)
const intervalloGiorno = (giorno) => {
    const dal = new Date(`${giorno}T00:00:00`);
    const al = new Date(dal.getTime() + 24 * 3600 * 1000);
    return [dal.toISOString(), al.toISOString()];
};

// Gruppi del registro accessi (stessi valori della funzione registro_accessi_leggi).
// Un gruppo per ogni categoria di persona (dai ruoli dello schema); «Altri» solo per chi non ha ruoli.
export const GRUPPI_ACCESSI = {
    interni: 'Interni',
    proprietari: 'Proprietari',
    inquilini: 'Inquilini',
    clienti_verifiche: 'Clienti delle verifiche',
    agenzie: 'Agenzie',
    commerciali: 'Commerciali',
    avvocati: 'Avvocati',
    altri: 'Altri (senza ruolo)',
};
export const RUOLI_ACCESSI = {
    admin: 'Admin', interno: 'Personale interno (tutte le funzioni)', proprietario: 'Proprietario', inquilino: 'Inquilino',
    cliente: 'Cliente verifiche', agenzia: 'Agenzia', commerciale: 'Commerciale', avvocato: 'Avvocato',
};

// I filtri si applicano nel database (registro_accessi_leggi): giorno in ora italiana,
// gruppo, ruolo (anche una funzione interna, es. 'istruttoria'), parte del nome.
export const caricaAccessi = async ({ giorno = '', persona = '', gruppo = '', ruolo = '' } = {}) => {
    if (MODO_DEMO) return { ok: true, demo: true, righe: [] };
    const { data, error } = await supabase.rpc('registro_accessi_leggi', {
        il_giorno: giorno || null, il_gruppo: gruppo || null, il_ruolo: ruolo || null, il_nome: persona || null, quanti: 500,
    });
    if (error) return { ok: false, messaggio: 'Il registro degli accessi non è tra quelli che puoi leggere.' };
    return {
        ok: true,
        righe: (data || []).map(r => ({
            id: r.id, persona_id: r.personaId, persona_nome: r.persona, evento: r.evento, dettaglio: r.dettaglio,
            gruppi: r.gruppi || [], ruoli: r.ruoli || [], funzione: r.funzione, il: r.il,
        })),
    };
};

// Quali sezioni dell'area IT può aprire chi guarda: lo decide l'amministrazione
// (regole di visibilità). L'admin le vede tutte.
export const VOCI_IT = ['cruscotto_it', 'registro_interventi', 'registro_accessi', 'registro_operazioni'];
export const caricaPermessiIt = async (funzione) => {
    if (MODO_DEMO || !supabase) {
        // Più funzioni (fase H3): basta che una delle funzioni apra la sezione.
        const sue = String(funzione || '').split(',');
        const si = (v) => sue.includes('admin') || sue.includes('it') || (sue.includes('dpo') && v !== 'cruscotto_it');
        return Object.fromEntries(VOCI_IT.map(v => [v, si(v)]));
    }
    const esiti = await Promise.all(VOCI_IT.map(v => supabase.rpc('puo_leggere_registro', { il_dato: v })));
    return Object.fromEntries(VOCI_IT.map((v, i) => [v, esiti[i].data === true]));
};

export const caricaOperazioni = async ({ giorno = '', operatore = '', tabella = '' } = {}) => {
    if (MODO_DEMO) return { ok: true, demo: true, righe: [] };
    let q = supabase.from('registro_operazioni').select('id, tabella, operazione, chiave, operatore, colonne, il').order('il', { ascending: false }).limit(500);
    if (giorno) { const [dal, al] = intervalloGiorno(giorno); q = q.gte('il', dal).lt('il', al); }
    if (operatore) q = q.ilike('operatore', `%${operatore}%`);
    if (tabella) q = q.eq('tabella', tabella);
    const { data, error } = await q;
    if (error) return { ok: false, messaggio: 'Il registro delle operazioni non è disponibile per il tuo ruolo.' };
    return { ok: true, righe: data || [] };
};

export const caricaBackup = async () => {
    if (MODO_DEMO) return { ok: true, demo: true, righe: [] };
    const { data, error } = await supabase.from('stato_backup')
        .select('id, eseguito_il, destinazione, archivio, dimensione_byte, esito, note').order('eseguito_il', { ascending: false }).limit(200);
    if (error) return { ok: false, messaggio: 'Lo stato dei backup non è disponibile per il tuo ruolo.' };
    return { ok: true, righe: data || [] };
};

// ─── Entrata e uscita ─────────────────────────────────────────────────────────
// Chiamata dal login e dal logout. Non deve mai bloccare l'accesso: se non
// riesce, si va avanti lo stesso.
export const registraAccesso = async (evento, dettaglio = 'pannello') => {
    if (MODO_DEMO || !supabase) return;
    try {
        await supabase.rpc('registra_accesso', { l_evento: evento, il_dettaglio: dettaglio });
    } catch {
        /* il registro non deve bloccare l'accesso */
    }
};

// Lo stesso, come hook: null finché non si sa.
export const usePermessiIt = (funzione) => {
    const [permessi, setPermessi] = useState(null);
    useEffect(() => {
        if (!funzione) return undefined;
        let vivo = true;
        caricaPermessiIt(funzione).then(x => { if (vivo) setPermessi(x); }).catch(() => { if (vivo) setPermessi({}); });
        return () => { vivo = false; };
    }, [funzione]);
    return funzione ? permessi : null;
};
