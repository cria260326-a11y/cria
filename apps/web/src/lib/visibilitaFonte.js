import { supabase, MODO_DEMO } from '@/lib/supabase';
import { OPERATORI, haFunzione } from '@/data/operatori';

// ═════════════════════════════════════════════════════════════════════════════
// CHI VEDE COSA — le regole di visibilità
// In piattaforma: tabelle visibilita_regole e visibilita_proposte (db/schema/50).
//   - il super admin PROPONE (funzione proponi_visibilita), con un motivo
//   - il DPO APPROVA o RESPINGE (funzione decidi_visibilita), mai una sua proposta
//   - solo dopo l'approvazione la regola cambia; ogni passaggio resta nello storico
// Nei mockup locali (modo demo) la stessa cosa sta nel browser.
// ═════════════════════════════════════════════════════════════════════════════

export const EVENTO_VISIBILITA = 'cria-visibilita';
const annuncia = () => window.dispatchEvent(new Event(EVENTO_VISIBILITA));

export const DATI = [
    { chiave: 'pratiche', etichetta: 'Pratiche e istruttoria' },
    { chiave: 'documenti', etichetta: 'Documenti (identità, estratti conto, contratti)' },
    // Reparto informatico (fase F): chi legge i registri lo decide l'amministrazione.
    // Contano «Tutto, in sola lettura» (legge) e «Tutto, anche modifica» (per gli interventi: anche scrive).
    { chiave: 'registro_operazioni', etichetta: 'Registro operazioni (chi ha scritto cosa)' },
    { chiave: 'registro_accessi', etichetta: 'Registro accessi (entrate e uscite)' },
    { chiave: 'registro_interventi', etichetta: 'Registro interventi IT' },
    { chiave: 'cruscotto_it', etichetta: 'Cruscotto IT e backup' },
];
// Per queste voci la regola la decide l'admin da solo, senza il DPO (decisione del titolare).
export const VOCI_SOLO_ADMIN = ['registro_operazioni', 'registro_accessi', 'registro_interventi', 'cruscotto_it'];

export const LIVELLI = {
    nessuno: { etichetta: 'Nessuno', spiega: 'Non vede nulla.', classe: 'bg-gray-100 text-gray-600' },
    aggregati: { etichetta: 'Solo numeri aggregati', spiega: 'Vede totali e statistiche, mai le singole pratiche.', classe: 'bg-sky-100 text-sky-800' },
    assegnati: { etichetta: 'Solo le sue assegnate', spiega: 'Vede le pratiche che gli sono state assegnate.', classe: 'bg-amber-100 text-amber-800' },
    sotto_di_lui: { etichetta: 'Ciò che sta sotto di lui', spiega: 'Le sue assegnate e quelle dei collaboratori che rispondono a lui.', classe: 'bg-orange-100 text-orange-800' },
    tutto_lettura: { etichetta: 'Tutto, in sola lettura', spiega: 'Vede ogni pratica ma non può modificarla.', classe: 'bg-green-100 text-green-800' },
    tutto_modifica: { etichetta: 'Tutto, anche modifica', spiega: 'Vede e può modificare ogni pratica.', classe: 'bg-emerald-200 text-emerald-900' },
};

export const ORDINE_FUNZIONI = [
    'responsabile_operativo', 'istruttoria', 'gestore_pratica', 'resp_legale', 'indennizzi', 'assistenza', 'archivio',
    'incassi', 'tesoreria', 'resp_amministrativo', 'resp_prodotto', 'resp_commerciale', 'direzione', 'marketing', 'dpo', 'it',
];

// ─── Modo demo ────────────────────────────────────────────────────────────────
const CHIAVE_DEMO = 'criaVisibilitaDemo';
const PARTENZA = {
    responsabile_operativo: ['tutto_modifica', 'tutto_lettura'], istruttoria: ['assegnati', 'assegnati'],
    gestore_pratica: ['assegnati', 'assegnati'], resp_legale: ['assegnati', 'assegnati'],
    indennizzi: ['assegnati', 'nessuno'], assistenza: ['assegnati', 'nessuno'], archivio: ['assegnati', 'assegnati'],
    incassi: ['tutto_lettura', 'nessuno'], tesoreria: ['tutto_lettura', 'nessuno'],
    resp_amministrativo: ['tutto_lettura', 'nessuno'], resp_prodotto: ['aggregati', 'nessuno'], resp_commerciale: ['nessuno', 'nessuno'],
    direzione: ['aggregati', 'nessuno'], marketing: ['aggregati', 'nessuno'],
    dpo: ['tutto_lettura', 'tutto_lettura'], it: ['tutto_lettura', 'nessuno'],
};
// Registri IT, valori di partenza: IT e DPO leggono i registri, IT scrive gli interventi e vede il cruscotto.
const registriDemo = (funzione) => [
    { dato: 'registro_operazioni', funzione, livello: ['it', 'dpo'].includes(funzione) ? 'tutto_lettura' : 'nessuno' },
    { dato: 'registro_accessi', funzione, livello: ['it', 'dpo'].includes(funzione) ? 'tutto_lettura' : 'nessuno' },
    { dato: 'registro_interventi', funzione, livello: funzione === 'it' ? 'tutto_modifica' : funzione === 'dpo' ? 'tutto_lettura' : 'nessuno' },
    { dato: 'cruscotto_it', funzione, livello: funzione === 'it' ? 'tutto_lettura' : 'nessuno' },
];
const regoleDemo = () => Object.entries(PARTENZA).flatMap(([funzione, [p, d]]) => [
    { dato: 'pratiche', funzione, livello: p }, { dato: 'documenti', funzione, livello: d }, ...registriDemo(funzione),
]);
const leggiDemo = () => {
    try {
        const s = JSON.parse(localStorage.getItem(CHIAVE_DEMO)) || {};
        // Regole salvate prima dei registri IT: si completano con i valori di partenza.
        const regole = s.regole || regoleDemo();
        const mancanti = regoleDemo().filter(r => !regole.some(x => x.dato === r.dato && x.funzione === r.funzione));
        return { regole: [...regole, ...mancanti], proposte: s.proposte || [] };
    } catch {
        return { regole: regoleDemo(), proposte: [] };
    }
};
const scriviDemo = (s) => { try { localStorage.setItem(CHIAVE_DEMO, JSON.stringify(s)); } catch { /* storage non disponibile */ } };

// ─── Lettura ──────────────────────────────────────────────────────────────────
export const caricaRegole = async () => {
    if (MODO_DEMO) return leggiDemo().regole;
    const { data, error } = await supabase.from('visibilita_regole').select('dato, funzione, livello, attiva_dal');
    if (error) throw error;
    return data || [];
};

export const caricaProposte = async () => {
    if (MODO_DEMO) return [...leggiDemo().proposte].sort((a, b) => b.id - a.id);
    const { data, error } = await supabase.from('visibilita_proposte').select('*').order('id', { ascending: false });
    if (error) throw error;
    return data || [];
};

// ─── Scrittura ────────────────────────────────────────────────────────────────
export const proponi = async ({ dato, funzione, livello, motivo, chi }) => {
    if (MODO_DEMO) {
        const s = leggiDemo();
        const attuale = s.regole.find(r => r.dato === dato && r.funzione === funzione)?.livello;
        const subito = VOCI_SOLO_ADMIN.includes(dato);
        s.proposte.push({
            id: Date.now(), dato, funzione, livello_attuale: attuale, livello_proposto: livello, motivo,
            proposta_da: chi, proposta_il: new Date().toISOString(), stato: subito ? 'approvata' : 'in_attesa',
        });
        if (subito) {
            const r = s.regole.find(x => x.dato === dato && x.funzione === funzione);
            if (r) r.livello = livello;
        }
        scriviDemo(s);
    } else {
        const { error } = await supabase.rpc('proponi_visibilita', { il_dato: dato, la_funzione: funzione, il_livello: livello, il_motivo: motivo });
        if (error) throw error;
    }
    annuncia();
};

export const decidi = async ({ id, approva, motivo, chi }) => {
    if (MODO_DEMO) {
        const s = leggiDemo();
        const p = s.proposte.find(x => x.id === id);
        if (!p || p.stato !== 'in_attesa') throw new Error('Proposta non trovata o già decisa');
        if (p.proposta_da === chi) throw new Error('Non puoi decidere una tua proposta');
        p.stato = approva ? 'approvata' : 'respinta';
        p.deciso_da = chi; p.deciso_il = new Date().toISOString(); p.motivo_decisione = motivo;
        if (approva) {
            const r = s.regole.find(x => x.dato === p.dato && x.funzione === p.funzione);
            if (r) r.livello = p.livello_proposto;
        }
        scriviDemo(s);
    } else {
        const { error } = await supabase.rpc('decidi_visibilita', { la_proposta: id, approva, il_motivo: motivo });
        if (error) throw error;
    }
    annuncia();
};

// ─── Registro delle letture e «chi può vedere questo cliente» ─────────────────
const NOMI_DEMO = {
    tutto: (funzione) => {
        const nomi = OPERATORI.filter(o => haFunzione(o, funzione)).map(o => `${o.nome} ${o.cognome}`);
        return nomi.join(', ') || null;
    },
};

/** Una riga ogni 10 minuti per fascicolo: lo decide il database. In demo non si scrive nulla. */
export const registraAccesso = async (entitaTipo, entitaId) => {
    if (MODO_DEMO || !entitaId) return;
    try { await supabase.rpc('registra_accesso', { il_tipo: entitaTipo, l_id: entitaId }); } catch { /* il registro non deve bloccare la scheda */ }
};

/** Per ogni regola che dà accesso: dato, funzione, livello e i nomi di chi ce l'ha per questa persona. */
export const chiPuoVedere = async (personaId) => {
    if (MODO_DEMO) {
        return leggiDemo().regole
            .filter(r => ['assegnati', 'sotto_di_lui', 'tutto_lettura', 'tutto_modifica'].includes(r.livello))
            .map(r => ({ ...r, nomi: r.livello.startsWith('tutto') ? NOMI_DEMO.tutto(r.funzione) : null }));
    }
    const { data, error } = await supabase.rpc('chi_puo_vedere', { la_persona: personaId });
    if (error) throw error;
    return data || [];
};

/** Le ultime letture, per chi controlla (admin e DPO). */
export const caricaLetture = async (quante = 30) => {
    if (MODO_DEMO) return [];
    const { data, error } = await supabase
        .from('accessi_log')
        .select('id, il, tipo, entita_tipo, entita_id, motivo, attore:persone(nome, cognome)')
        .order('il', { ascending: false })
        .limit(quante);
    if (error) throw error;
    return data || [];
};
