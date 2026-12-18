// ═════════════════════════════════════════════════════════════════════════════
// CATALOGO PRODOTTI E PARAMETRI — SOLO PER I MOCKUP
// In piattaforma prezzi e parametri li decide l'admin dal pannello prodotti
// (decisione del 14 settembre 2026) e arrivano dal database. Qui c'è il listino
// del documento di stato (§1.1 e §9.2) in un posto solo: vetrina e aree lo
// leggono da qui, così un prezzo o un termine non può cambiare da una pagina
// all'altra.
// ═════════════════════════════════════════════════════════════════════════════

export const PRODOTTI = {
    P0: {
        codice: 'P0',
        nome: 'Istruttoria',
        perChi: 'proprietario',
        prezzo: 49,             // come nel database: si cambia dalla scheda prodotto
        scalaDalProdotto: true,
        sintesi: 'Si paga sempre. Se è accettata, si scala dal prodotto che scegli (Gestione finanziaria del proprietario o di CRIA). Se è respinta, il contratto parte con la sola segnalazione.',
    },
    P1: {
        codice: 'P1',
        nome: 'Gestione finanziaria del proprietario',
        perChi: 'proprietario',
        percentuale: 8,
        quotaAppAnnua: 0,
        garanzia: true,
        franchigiaMesi: 1,
        incassa: 'proprietario',
        sintesi: 'Incassi tu il canone e ogni mese segnali se è arrivato. Se l’inquilino non paga, interviene la garanzia.',
    },
    P2: {
        codice: 'P2',
        nome: 'Gestione finanziaria di CRIA',
        perChi: 'proprietario',
        percentuale: 10,
        quotaAppAnnua: 0,
        garanzia: true,
        franchigiaMesi: 1,
        incassa: 'cria',
        sintesi: 'Incassa CRIA dall’inquilino e ti bonifica il canone. Non devi segnalare nulla. Se l’inquilino non paga, interviene la garanzia.',
    },
    P3: {
        codice: 'P3',
        nome: 'Segnalazione da istruttoria respinta',
        perChi: 'proprietario',
        garanzia: false,
        incassa: 'proprietario',
        mesiSuRifiuto: 12,      // impostabile dalla scheda prodotto
        sintesi: 'Mesi di sola segnalazione, pagati con l’istruttoria respinta. Segnali l’inquilino se non paga, senza garanzia.',
    },
    P4: {
        codice: 'P4',
        nome: 'Interrogazione del database',
        perChi: 'chi sta per affittare',
        prezzo: 49,             // come nel database
        oreEsito: 48,
        scalabileEntroGiorni: 30,
        sintesi: 'Un’interrogazione sul candidato: semaforo e sintesi, oppure «non abbiamo informazioni».',
    },
    P5: {
        codice: 'P5',
        nome: 'Segnalazione diretta',
        perChi: 'proprietario',
        prezzoAnnuo: 49,        // come nel database
        garanzia: false,
        incassa: 'proprietario',
        sintesi: 'Segnali i pagamenti e costruisci lo storico dell’inquilino. Senza garanzia, senza istruttoria.',
    },
    P6: {
        codice: 'P6',
        nome: 'Abbonamento agenzie',
        perChi: 'agenzia immobiliare',
        prezzoMensile: 100,
        sintesi: 'Abbonamento per interrogare il database mentre selezioni i candidati dei tuoi annunci.',
    },
    P7: {
        codice: 'P7',
        nome: 'Autocandidatura',
        perChi: 'inquilino senza storico CRIA',
        prezzoMensile: 49,
        sintesi: 'Abbonamento: carichi ogni mese la ricevuta dell’affitto e il sistema la legge da solo.',
    },
};

// I prodotti che un proprietario può mettere su un contratto.
export const PRODOTTI_PROPRIETARIO = ['P1', 'P2', 'P5'];

// Le schede del listino per i proprietari: l'istruttoria si paga sempre, quindi
// sta in testa; non è un prodotto che si sceglie sul contratto.
export const LISTINO_PROPRIETARI = ['P0', ...PRODOTTI_PROPRIETARIO];

export const PARAMETRI = {
    giornoScadenzaCanone: 1,
    giorniFinestraCopertura: 5,      // segnalazione del mancato pagamento: copertura attiva
    giornoChiusuraMese: 11,          // dopo, il mese si marca non rilevato
    giorniContestazione: 5,          // l'inquilino può contestare entro 5 giorni (uguale al DB: parametri.giorni_contestazione)
    giorniRispostaContestazione: 5,  // CRIA risponde entro 5 giorni
    mesiValiditaCertificato: 6,
    // La riassicurazione vale il 42% della commissione (§9.2): è la quota di
    // premio ceduta per i contratti con garanzia. Una fonte sola per garanzia,
    // contabilità e indicatori.
    quotaRiassicurazione: 42,
    solleciti: ['il giorno dopo la scadenza', 'il terzo giorno', 'la mattina dell’ultimo giorno utile'],
};

export const nomeProdotto = (codice) => {
    const p = PRODOTTI[codice];
    if (!p) return codice;
    return p.variante ? `${p.nome} · ${p.variante}` : p.nome;
};

export const fmtEuro = (n, decimali = 0) =>
    `${Number(n).toLocaleString('it-IT', { minimumFractionDigits: decimali, maximumFractionDigits: decimali })} €`;

export const prezzoProdotto = (codice) => {
    const p = PRODOTTI[codice];
    if (!p) return '';
    if (p.percentuale != null) {
        return p.quotaAppAnnua
            ? `${p.percentuale}% del canone + ${fmtEuro(p.quotaAppAnnua)}/anno`
            : `${p.percentuale}% del canone, app inclusa`;
    }
    if (p.prezzoAnnuo != null) return `${fmtEuro(p.prezzoAnnuo)}/anno`;
    if (p.prezzoMensile != null) return `${fmtEuro(p.prezzoMensile)} al mese`;
    if (codice === 'P4') return `${fmtEuro(p.prezzo)} a interrogazione`;
    if (codice === 'P6' || codice === 'P7') return 'Abbonamento mensile · prezzo in definizione';
    if (p.prezzo == null && codice === 'P0') return 'Prezzo in definizione';
    if (p.prezzo != null) return fmtEuro(p.prezzo);
    return '';
};

// Il prezzo del P7 dentro una frase («costa …», «({prezzo})»): finché non è deciso dice così.
export const prezzoP7InFrase = () => {
    const p = PRODOTTI.P7;
    return p.prezzoMensile != null ? `${fmtEuro(p.prezzoMensile, 2)} al mese` : 'prezzo in definizione';
};

export const COLORE_PRODOTTO = {
    P0: 'bg-amber-100 text-amber-800',
    P1: 'bg-blue-100 text-blue-800',
    P2: 'bg-purple-100 text-purple-800',
    P3: 'bg-orange-100 text-orange-800',
    P4: 'bg-teal-100 text-teal-800',
    P5: 'bg-slate-100 text-slate-700',
    P6: 'bg-indigo-100 text-indigo-800',
    P7: 'bg-emerald-100 text-emerald-800',
};

// Il prezzo di un prodotto su un contratto, calcolato dal listino e dal canone
// dichiarato. Nessun preventivo: lo stesso calcolo lo rifà il checkout, e al
// pagamento il risultato si congela sulla pratica. I prodotti aggiunti
// dall'admin possono avere anche un prezzo al mese (si paga l'anno, come gli
// altri) o una tantum: quello si paga una volta sola e non è «l'anno».
/**
 * `quotaPagata`: quanto ha già pagato il proprietario per l'istruttoria (P0).
 * Se la scheda del prodotto prevede lo scalo, si toglie da quello che c'è da
 * pagare; quello che non entra si rimborsa.
 */
export const calcolaPrezzo = (codice, canone, { quotaPagata = 0 } = {}) => {
    const p = PRODOTTI[codice];
    const voci = [];
    if (p.percentuale != null) {
        const mensile = Math.round(canone * p.percentuale) / 100;
        voci.push({
            etichetta: `Commissione ${p.percentuale}% del canone`,
            nota: p.incassa === 'cria' ? 'Trattenuta da CRIA sul canone che incassa' : `${fmtEuro(mensile, 2)} al mese`,
            annuo: Math.round(mensile * 12 * 100) / 100,
            trattenuta: p.incassa === 'cria',
        });
    }
    if (p.quotaAppAnnua) voci.push({ etichetta: 'App CRIA', nota: 'Quota annuale', annuo: p.quotaAppAnnua, trattenuta: false });
    if (p.prezzoAnnuo != null) voci.push({ etichetta: nomeProdotto(codice), nota: 'Quota annuale', annuo: p.prezzoAnnuo, trattenuta: false });
    if (p.cliente === 'proprietario' && p.prezzoMensile != null) {
        voci.push({ etichetta: nomeProdotto(codice), nota: `${fmtEuro(p.prezzoMensile, 2)} al mese`, annuo: Math.round(p.prezzoMensile * 12 * 100) / 100, trattenuta: false });
    }
    if (p.cliente === 'proprietario' && p.prezzo != null) {
        voci.push({ etichetta: nomeProdotto(codice), nota: 'Si paga una volta sola', annuo: p.prezzo, trattenuta: false, unaVolta: true });
    }
    let scalo = 0;
    let rimborso = 0;
    if (p.scaloIstruttoria === 'si' && quotaPagata > 0) {
        const dovuto = voci.filter(v => !v.trattenuta).reduce((t, v) => t + v.annuo, 0);
        scalo = Math.round(Math.min(quotaPagata, dovuto) * 100) / 100;
        rimborso = Math.round((quotaPagata - scalo) * 100) / 100;
        if (scalo > 0) voci.push({ etichetta: 'Istruttoria già pagata', nota: 'Si toglie da questo prezzo', annuo: -scalo, trattenuta: false, scalo: true });
    }
    const annuo = voci.reduce((t, v) => t + v.annuo, 0);
    const daPagare = voci.filter(v => !v.trattenuta).reduce((t, v) => t + v.annuo, 0);
    return {
        voci,
        scalo,
        rimborso,
        annuo: Math.round(annuo * 100) / 100,
        daPagare: Math.round(daPagare * 100) / 100,
        // Con una voce una tantum il totale non è «annuo».
        unaVolta: voci.some(v => v.unaVolta),
    };
};
