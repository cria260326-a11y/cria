// ═════════════════════════════════════════════════════════════════════════════
// AMMINISTRAZIONE — il reparto che gestisce l'operazione (mansionario 01).
// La contabilità ne registra gli effetti: quella generale, l'IVA e il bilancio
// stanno col commercialista esterno, che qui ha solo lettura ed estrazione.
// Cinque registri, uno per gruppo di compiti del mansionario. Solo nei mockup:
// i dati vivono nel browser (storeDemo), come gli altri lotti.
// ═════════════════════════════════════════════════════════════════════════════

export const AUTORI_RESP = ['admin', 'resp_amministrativo'];
export const SOLA_LETTURA = ['commercialista', 'it', 'direzione', 'dpo'];

// Ogni registro: i campi da compilare, il percorso degli stati e quali passi
// sono solo della responsabile (chi inserisce o verifica non approva).
export const REGISTRI = {
    fatture: {
        titolo: 'Fatture e note di credito',
        sottotitolo: 'Fatturazione attiva e passiva: CRIA emette, riceve e verifica. La registrazione contabile la fa il commercialista.',
        compiti: 'Fatturazione attiva · Fatturazione passiva · Note di credito',
        campi: [
            { k: 'tipo', etichetta: 'Tipo', scelte: [['attiva', 'Fattura emessa'], ['passiva', 'Fattura ricevuta'], ['nota_credito', 'Nota di credito']] },
            { k: 'numero', etichetta: 'Numero' },
            { k: 'controparte', etichetta: 'Cliente o fornitore' },
            { k: 'importo', etichetta: 'Importo €', numero: true },
            { k: 'data', etichetta: 'Data', data: true },
        ],
        flusso: (r) => (r.tipo === 'passiva'
            ? [['ricevuta', 'Ricevuta'], ['verificata', 'Verificata'], ['da_pagare', 'Passata alla tesoreria']]
            : r.tipo === 'nota_credito'
                ? [['bozza', 'Bozza'], ['emessa', 'Emessa']]
                : [['da_emettere', 'Da emettere'], ['emessa', 'Emessa'], ['incassata', 'Incassata']]),
        soloResp: ['da_pagare', 'emessa:nota_credito'],
        righe: [
            { id: 'f1', tipo: 'attiva', numero: '2026/041', controparte: 'Agenzia Rossi Immobiliare', importo: 1200, data: '2026-09-02', stato: 'emessa' },
            { id: 'f2', tipo: 'passiva', numero: 'A-7731', controparte: 'Studio Notarile Bianchi', importo: 480, data: '2026-09-08', stato: 'ricevuta' },
            { id: 'f3', tipo: 'nota_credito', numero: 'NC 2026/003', controparte: 'Agenzia Rossi Immobiliare', importo: 120, data: '2026-09-10', stato: 'bozza' },
        ],
    },
    fornitori: {
        titolo: 'Fornitori e contratti',
        sottotitolo: 'Anagrafica dei fornitori, ordini e contratti con rinnovi e scadenze.',
        compiti: 'Anagrafiche · Preventivi · Ordini · Contratti fornitori e clienti',
        campi: [
            { k: 'nome', etichetta: 'Fornitore' },
            { k: 'servizio', etichetta: 'Cosa fornisce' },
            { k: 'importo', etichetta: 'Importo annuo €', numero: true },
            { k: 'scadenza', etichetta: 'Scadenza del contratto', data: true },
        ],
        flusso: () => [['preventivo', 'Preventivo'], ['ordinato', 'Ordinato'], ['attivo', 'Contratto attivo'], ['disdetto', 'Disdetto']],
        soloResp: ['ordinato', 'disdetto'],
        righe: [
            { id: 'p1', nome: 'Corriere Veloce Srl', servizio: 'Ritiro dei contratti originali', importo: 6000, scadenza: '2027-03-31', stato: 'attivo' },
            { id: 'p2', nome: 'Cloud Italia', servizio: 'Archiviazione e conservazione', importo: 3600, scadenza: '2026-10-15', stato: 'attivo' },
            { id: 'p3', nome: 'Copisteria Lugano', servizio: 'Stampa dei moduli', importo: 900, scadenza: null, stato: 'preventivo' },
        ],
    },
    noteSpese: {
        titolo: 'Note spese e rimborsi',
        sottotitolo: 'Ricezione, verifica e approvazione. Chi ha verificato non approva.',
        compiti: 'Note spese · Rimborsi',
        campi: [
            { k: 'persona', etichetta: 'Di chi' },
            { k: 'descrizione', etichetta: 'Spesa' },
            { k: 'importo', etichetta: 'Importo €', numero: true },
            { k: 'data', etichetta: 'Data', data: true },
        ],
        flusso: () => [['da_verificare', 'Da verificare'], ['verificata', 'Verificata'], ['approvata', 'Approvata'], ['rimborsata', 'Rimborsata']],
        soloResp: ['approvata'],
        righe: [
            { id: 'n1', persona: 'Nicola Pace', descrizione: 'Treno per incontro con agenzia', importo: 64.5, data: '2026-09-09', stato: 'verificata' },
            { id: 'n2', persona: 'Luca Moretti', descrizione: 'Cancelleria ufficio', importo: 38, data: '2026-09-11', stato: 'da_verificare' },
        ],
    },
    documenti: {
        titolo: 'Documenti e scadenze amministrative',
        sottotitolo: 'Documenti societari, licenze, assicurazioni e abbonamenti, con le scadenze da non perdere.',
        compiti: 'Documenti societari · Licenze e autorizzazioni · Assicurazioni · Abbonamenti · Scadenze amministrative',
        campi: [
            { k: 'genere', etichetta: 'Genere', scelte: [['societario', 'Documento societario'], ['licenza', 'Licenza o autorizzazione'], ['assicurazione', 'Assicurazione'], ['abbonamento', 'Abbonamento']] },
            { k: 'titolo', etichetta: 'Titolo' },
            { k: 'scadenza', etichetta: 'Scadenza', data: true },
        ],
        flusso: () => [['valido', 'In vigore'], ['rinnovo', 'In rinnovo'], ['chiuso', 'Chiuso']],
        soloResp: ['chiuso'],
        righe: [
            { id: 'd1', genere: 'assicurazione', titolo: 'Polizza responsabilità civile', scadenza: '2026-10-01', stato: 'valido' },
            { id: 'd2', genere: 'societario', titolo: 'Visura camerale', scadenza: '2027-01-31', stato: 'valido' },
            { id: 'd3', genere: 'abbonamento', titolo: 'Software di posta e calendario', scadenza: '2026-12-31', stato: 'valido' },
        ],
    },
    professionisti: {
        titolo: 'Professionisti esterni',
        sottotitolo: 'Commercialista, consulente del lavoro, fiduciari e consulenti: chi sono, di cosa si occupano e che accesso hanno.',
        compiti: 'Professionisti esterni · Corrispondenza amministrativa',
        campi: [
            { k: 'nome', etichetta: 'Nome o studio' },
            { k: 'ruolo', etichetta: 'Ruolo', scelte: [['commercialista', 'Commercialista'], ['consulente_lavoro', 'Consulente del lavoro'], ['fiduciario', 'Fiduciario'], ['consulente', 'Altro consulente']] },
            { k: 'ambito', etichetta: 'Di cosa si occupa' },
            { k: 'accesso', etichetta: 'Accesso al gestionale', scelte: [['nessuno', 'Nessuno'], ['lettura', 'Sola lettura e estrazione']] },
        ],
        flusso: () => [['attivo', 'Incarico attivo'], ['concluso', 'Incarico concluso']],
        soloResp: ['concluso'],
        righe: [
            { id: 'x1', nome: 'Studio Conti e Associati', ruolo: 'commercialista', ambito: 'Contabilità generale, IVA, F24, bilancio', accesso: 'lettura', stato: 'attivo' },
            { id: 'x2', nome: 'Studio Paghe Milano', ruolo: 'consulente_lavoro', ambito: 'Paghe e adempimenti sul personale', accesso: 'nessuno', stato: 'attivo' },
        ],
    },
};
export const ORDINE_REGISTRI = ['fatture', 'fornitori', 'noteSpese', 'documenti', 'professionisti'];
