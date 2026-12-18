// ═════════════════════════════════════════════════════════════════════════════
// OPERATORI INTERNI — SOLO PER I MOCKUP (lotto 5)
// Chi lavora dentro CRIA, per funzione. Il documento di stato ne descrive una
// quindicina (§13.4); qui ci sono quelle che servono all'operatività, con
// persone diverse dove il documento vuole che siano diverse: chi dispone non
// autorizza, chi propone non approva (§13.4, matrice delle incompatibilità).
//
// Ogni collega ha il suo account e la funzione
// sta nella tabella dei ruoli del database. L'account admin@cri-affitti.it è
// l'Amministratore: ha accesso completo, ma le regole «due persone diverse»
// valgono anche per lui (non autorizza quello che ha disposto lui).
// Chi crea le utenze e con quali permessi è il lotto 6.
// ═════════════════════════════════════════════════════════════════════════════

// livello: operatore · responsabile · direzione · controllo
// I reparti (Flussi della pratica v3, §1). Il commerciale e le agenzie hanno il
// loro ruolo a parte, non sono una funzione interna.
import { MODO_DEMO } from '@/lib/supabase';

export const REPARTI = {
    prodotti: 'Prodotti',
    marketing: 'Marketing',
    commerciale: 'Commerciale',
    clienti: 'Clienti',
    amministrazione: 'Amministrazione',
    contabilita: 'Contabilità e finanza',
    legale: 'Legale',
    it: 'IT',
    direzione: 'Direzione',
};

// Le chiavi interne delle funzioni (responsabile_operativo, istruttoria,
// gestore_pratica…) sono quelle del database e restano com'erano: qui cambiano
// i nomi che si leggono. Responsabile operativo = Responsabile Clienti;
// istruttoria = Gestore pratiche (segue la pratica dall'apertura alla chiusura); gestore_pratica = Credit manager (lo specialista del credito).
export const FUNZIONI = {
    admin: {
        etichetta: 'Super admin',
        reparto: null,
        livello: 'admin',
        cosaFa: 'Ha accesso completo: vede e fa quello che fa ogni funzione, e cambia i dati di tutti',
    },
    responsabile_operativo: {
        etichetta: 'Responsabile Clienti',
        reparto: 'clienti',
        livello: 'responsabile',
        cosaFa: 'Coordina le code, assegna le pratiche, concede le proroghe fuori lista e mette la seconda firma sulle rettifiche',
    },
    istruttoria: {
        etichetta: 'Gestore pratiche',
        reparto: 'clienti',
        livello: 'operatore',
        cosaFa: 'Segue la pratica dall’apertura alla chiusura: verifica i documenti e delibera, tiene i contatti con l’inquilino e vede importi e accordo di rientro delle pratiche affidate a lui',
    },
    incassi: {
        etichetta: 'Incassi',
        reparto: 'amministrazione',
        livello: 'operatore',
        cosaFa: 'Segue le segnalazioni del mese, riconcilia i bonifici in arrivo col codice del contratto e verifica il rientro dei canoni; se in ritardo li passa al gestore pratiche',
    },
    assistenza: {
        etichetta: 'Assistenza e contestazioni',
        reparto: 'clienti',
        livello: 'operatore',
        cosaFa: 'Istruisce le contestazioni degli inquilini e risponde alle richieste',
    },
    archivio: {
        etichetta: 'Addetto contratti e archivio',
        reparto: 'legale',
        livello: 'operatore',
        cosaFa: 'Ritira i contratti firmati in originale, li archivia e chiude la scadenza del ritiro',
    },
    gestore_pratica: {
        etichetta: 'Credit manager',
        reparto: 'legale',
        livello: 'operatore',
        cosaFa: 'Specialista del credito: valuta il caso insieme al gestore pratiche e propone il piano di rientro, con il mandato dell’Amministrazione e senza approvazioni',
    },
    indennizzi: {
        etichetta: 'Indennizzi',
        reparto: 'contabilita',
        livello: 'operatore',
        cosaFa: 'Istruisce gli indennizzi dovuti ai proprietari e li dispone',
    },
    tesoreria: {
        etichetta: 'Tesoreria',
        reparto: 'contabilita',
        livello: 'operatore',
        cosaFa: 'Dispone i bonifici in uscita: canoni girati, indennizzi, provvigioni',
    },
    resp_amministrativo: {
        etichetta: 'Responsabile amministrativa (CFO / AFC)',
        reparto: 'amministrazione',
        livello: 'responsabile',
        cosaFa: 'Guida la direzione amministrativa: amministrazione e incassi da una parte, tesoreria e indennizzi (le uscite) dall’altra. Autorizza i pagamenti disposti da altri, approva le note spese e tiene il rendiconto al riassicuratore',
    },
    amministrazione: {
        etichetta: 'Addetto amministrazione',
        reparto: 'amministrazione',
        livello: 'operatore',
        cosaFa: 'Fatture, fornitori e contratti, note spese, scadenze amministrative e documenti societari. Prepara, verifica e registra: approvare e chiudere spetta alla responsabile',
    },
    commercialista: {
        etichetta: 'Commercialista esterno',
        reparto: null,
        livello: 'controllo',
        cosaFa: 'Legge ed estrae i movimenti contabili e i documenti fiscali per contabilità, IVA e bilancio. Non vede i dati degli inquilini né i fascicoli di istruttoria e non modifica niente',
    },
    resp_legale: {
        etichetta: 'Responsabile legale',
        reparto: 'legale',
        livello: 'responsabile',
        cosaFa: 'Decide il passaggio al legale quando una dilazione non viene rispettata',
    },
    resp_prodotto: {
        etichetta: 'Responsabile Prodotti',
        reparto: 'prodotti',
        livello: 'responsabile',
        cosaFa: 'Tiene il listino e i parametri del ciclo mensile',
    },
    resp_commerciale: {
        etichetta: 'Responsabile Commerciale',
        reparto: 'commerciale',
        livello: 'responsabile',
        cosaFa: 'Imposta stipendio e provvigioni dei commerciali, assegna o corregge i loro clienti (con motivo) e vede tutto il team in sola lettura',
    },
    marketing: {
        etichetta: 'Marketing',
        reparto: 'marketing',
        livello: 'operatore',
        cosaFa: 'Legge solo dati aggregati e coordina con il reparto Prodotti le campagne pubblicitarie',
    },
    it: {
        etichetta: 'IT',
        reparto: 'it',
        livello: 'controllo',
        cosaFa: 'Vede tutto il software e tutti i dati, con sessioni tracciate. Non modifica le pratiche: segnala dove correggere',
    },
    direzione: {
        etichetta: 'Direzione',
        reparto: 'direzione',
        livello: 'direzione',
        cosaFa: 'Legge solo dati aggregati, senza nomi. Il caso singolo lo apre su richiesta, come chiunque',
    },
    dpo: {
        etichetta: 'DPO',
        reparto: 'legale',
        livello: 'controllo',
        cosaFa: 'Controlla chi accede a cosa: vede il registro degli accessi, non i dati',
    },
};

export const OPERATORI = [
    { id: 'luca', nome: 'Luca', cognome: 'Moretti', email: 'luca.moretti@cri-affitti.it', funzione: 'responsabile_operativo', responsabile: 'federica' },
    { id: 'valeria', nome: 'Valeria', cognome: 'Monti', email: 'valeria.monti@cri-affitti.it', funzione: 'istruttoria', responsabile: 'luca', lingue: ['italiano', 'inglese'] },
    { id: 'ettore', nome: 'Ettore', cognome: 'Marini', email: 'ettore.marini@cri-affitti.it', funzione: 'istruttoria', responsabile: 'luca', lingue: ['italiano', 'spagnolo'] },
    { id: 'irene', nome: 'Irene', cognome: 'Caputo', email: 'irene.caputo@cri-affitti.it', funzione: 'incassi', responsabile: 'silvia' },
    { id: 'nicola', nome: 'Nicola', cognome: 'Pace', email: 'nicola.pace@cri-affitti.it', funzione: 'assistenza', responsabile: 'luca' },
    { id: 'paola', nome: 'Paola', cognome: 'Gallo', email: 'paola.gallo@cri-affitti.it', funzione: 'archivio', responsabile: 'laura' },
    { id: 'giorgio', nome: 'Giorgio', cognome: 'Fontana', email: 'giorgio.fontana@cri-affitti.it', funzione: 'gestore_pratica', responsabile: 'laura' },
    { id: 'beatrice', nome: 'Beatrice', cognome: 'Mancini', email: 'beatrice.mancini@cri-affitti.it', funzione: 'indennizzi', responsabile: 'silvia' },
    { id: 'alberto', nome: 'Alberto', cognome: 'Longo', email: 'alberto.longo@cri-affitti.it', funzione: 'tesoreria', responsabile: 'silvia' },
    { id: 'silvia', nome: 'Silvia', cognome: 'Barbieri', email: 'silvia.barbieri@cri-affitti.it', funzione: 'resp_amministrativo', responsabile: 'federica' },
    { id: 'monica', nome: 'Monica', cognome: 'Greco', email: 'monica.greco@cri-affitti.it', funzione: 'amministrazione', responsabile: 'silvia' },
    { id: 'enrico', nome: 'Enrico', cognome: 'Conti', email: 'enrico.conti@studioconti.example', funzione: 'commercialista', responsabile: 'silvia' },
    { id: 'laura', nome: 'Laura', cognome: 'Testa', titolo: 'Avv.', email: 'laura.testa@cri-affitti.it', funzione: 'resp_legale', responsabile: 'federica' },
    { id: 'matteo', nome: 'Matteo', cognome: 'Sala', email: 'matteo.sala@cri-affitti.it', funzione: 'resp_prodotto', responsabile: 'federica' },
    { id: 'federica', nome: 'Federica', cognome: 'Villa', email: 'federica.villa@cri-affitti.it', funzione: 'direzione', responsabile: null },
    { id: 'ginevra', nome: 'Ginevra', cognome: 'Rossetti', email: 'ginevra.rossetti@cri-affitti.it', funzione: 'resp_commerciale', responsabile: 'federica' },
    { id: 'chiara', nome: 'Chiara', cognome: 'Bellini', email: 'chiara.bellini@cri-affitti.it', funzione: 'marketing', responsabile: 'federica' },
    { id: 'davide', nome: 'Davide', cognome: 'Riva', email: 'davide.riva@cri-affitti.it', funzione: 'it', responsabile: 'federica' },
    { id: 'tommaso', nome: 'Tommaso', cognome: 'Pellegrini', email: 'tommaso.pellegrini@cri-affitti.it', funzione: 'dpo', responsabile: null },
];

// L'admin non è un collega fra gli altri: non compare negli elenchi per
// funzione, ma firma le sue azioni come chiunque.
export const AMMINISTRATORE = { id: 'admin', nome: 'Amministratore', cognome: 'CRIA', email: 'admin@cri-affitti.it', funzione: 'admin', responsabile: null };

// Un collega creato nel database (ruolo interno) non è nell'elenco qui sopra: lo si aggiunge quando entra.
// Le funzioni che contano sono quelle del database: se è già nell'elenco, si aggiornano.
export const registraOperatore = (o) => {
    const esiste = OPERATORI.find(x => x.id === o.id);
    if (!esiste) OPERATORI.push(o);
    else if (o.funzioni?.length) Object.assign(esiste, { funzione: o.funzioni[0], funzioni: o.funzioni });
    if (!MODO_DEMO_OPERATORI) confermati.add(o.id);
    return o.id;
};

// ─── Il personale vero (fase I2) ──────────────────────────────────────────────
// Fuori dalla demo gli elenchi per funzione (chi è responsabile legale, i
// gestori pratiche fra cui scegliere…) contengono SOLO le persone che il
// database conferma (personale_nomi, db/schema/88), non i colleghi dei dati di
// prova. Le persone vere si trovano anche per id della persona e dell'account.
const MODO_DEMO_OPERATORI = MODO_DEMO;
const confermati = new Set();
const alias = new Map();                  // id persona / id account → codice
export const impostaPersonaleReale = (lista = []) => {
    lista.forEach(x => {
        const codice = x.codice || x.id;
        [x.id, x.utente].filter(Boolean).forEach(k => { if (k !== codice) alias.set(String(k), codice); });
        const funzioni = Array.isArray(x.funzioni) ? x.funzioni : [];
        const esiste = OPERATORI.find(o => o.id === codice);
        const dati = { nome: x.nome || '', cognome: x.cognome || '', funzione: funzioni[0] || null, funzioni };
        if (codice === 'admin') return;
        if (esiste) Object.assign(esiste, dati);
        else OPERATORI.push({ id: codice, email: null, responsabile: null, ...dati });
        confermati.add(codice);
    });
};

export const trovaOperatore = (id) => {
    if (id === 'admin') return AMMINISTRATORE;
    const chiave = alias.get(String(id)) || id;
    if (chiave === 'admin') return AMMINISTRATORE;
    return OPERATORI.find(o => o.id === chiave) || null;
};

export const nomeOperatore = (id) => {
    const o = trovaOperatore(id);
    return o ? `${o.titolo ? `${o.titolo} ` : ''}${o.nome} ${o.cognome}` : '—';
};

export const funzioneDi = (id) => FUNZIONI[trovaOperatore(id)?.funzione] || null;

// ─── Più funzioni per persona (fase H3) ───────────────────────────────────────
// Una persona interna può avere più funzioni (es. istruttoria e resp_legale):
// `funzioni` le elenca tutte, `funzione` è la prima. Chi ha più funzioni vede
// menu e aree di tutte: un permesso vale se lo dà ALMENO UNA funzione; una
// vista ridotta (solo aggregati, solo registro) vale solo se TUTTE la danno.
export const funzioniDi = (o) => (!o ? [] : o.funzioni?.length ? o.funzioni : o.funzione ? [o.funzione] : []);
export const haFunzione = (o, ...lista) => {
    const cercate = lista.flat();
    return funzioniDi(o).some(f => cercate.includes(f));
};
export const soloFunzioni = (o, ...lista) => {
    const cercate = lista.flat();
    const sue = funzioniDi(o);
    return sue.length > 0 && sue.every(f => cercate.includes(f));
};
// Il risultato migliore fra quelli delle sue funzioni, in un ordine dal più ampio al più stretto.
export const ilPiuAmpio = (o, calcola, ordine) => {
    const valori = funzioniDi(o).map(calcola);
    return ordine.find(v => valori.includes(v)) ?? valori[0];
};
export const nomeFunzioni = (o) => funzioniDi(o).map(f => FUNZIONI[f]?.etichetta || f).join(' + ');

export const operatoriConFunzione = (...funzioni) => OPERATORI.filter(o => haFunzione(o, funzioni));
// Fase I2: lo stesso, ma fuori dalla demo SOLO con le persone che il database
// conferma (personale_nomi, lib/colleghiFonte): niente colleghi dei dati di prova.
// Usato nelle pagine della garanzia e della morosità.
export const colleghiConFunzione = (...funzioni) => OPERATORI
    .filter(o => MODO_DEMO_OPERATORI || confermati.has(o.id))
    .filter(o => haFunzione(o, funzioni));

