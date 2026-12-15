// Testi della pagina Chi siamo (/chi-siamo) — pages/Vetrina/ChiSiamoPage.jsx.
// L'admin li cambia da Testi. Versione generica: i dati della società e del team si aggiungono più avanti.
export default {
    id: 'chiSiamo',
    nome: 'Chi siamo',
    percorso: '/chi-siamo',
    ordine: 95,
    testi: [
        { chiave: 'chiSiamo.meta.titolo', sezione: 'Scheda del browser', etichetta: 'Titolo della scheda', testo: 'Chi siamo — CRIA' },
        { chiave: 'chiSiamo.hero.occhiello', sezione: 'In alto', etichetta: 'Occhiello', testo: '● Chi siamo' },
        { chiave: 'chiSiamo.hero.titolo', sezione: 'In alto', etichetta: 'Titolo', testo: 'Chi c’è dietro CRIA' },
        { chiave: 'chiSiamo.hero.sottotitolo', sezione: 'In alto', etichetta: 'Sottotitolo', testo: 'CRIA — Centrale Rischi Immobiliare Affitti è un servizio di Mosaico Experiences SA, con sede a Lugano (Svizzera).', lungo: true },

        { chiave: 'chiSiamo.paragrafo1.titolo', sezione: 'Paragrafo 1', etichetta: 'Titolo', testo: 'Cosa facciamo' },
        { chiave: 'chiSiamo.paragrafo1.testo', sezione: 'Paragrafo 1', etichetta: 'Testo', testo: 'CRIA registra mese per mese se il canone d’affitto è stato pagato, e in che giorno. Da lì nasce un semaforo sulla persona: il proprietario lo consulta, l’inquilino lo vede sempre.', lungo: true },

        { chiave: 'chiSiamo.paragrafo2.titolo', sezione: 'Paragrafo 2', etichetta: 'Titolo', testo: 'Come lavoriamo' },
        { chiave: 'chiSiamo.paragrafo2.testo', sezione: 'Paragrafo 2', etichetta: 'Testo', testo: 'Nessuno in CRIA può cambiare un semaforo a mano: lo corregge solo una contestazione istruita con le prove. Un mese che nessuno ha segnalato non conta, né a favore né contro. L’identità di chi si iscrive la verifica una persona, dal documento caricato.', lungo: true },

        { chiave: 'chiSiamo.paragrafo3.titolo', sezione: 'Paragrafo 3', etichetta: 'Titolo', testo: 'Come contattarci' },
        { chiave: 'chiSiamo.paragrafo3.testo', sezione: 'Paragrafo 3', etichetta: 'Testo', testo: 'Per domande generali scrivi a info@cri-affitti.it. Per i tuoi dati personali scrivi a privacy@cri-affitti.it. Le risposte più frequenti sono nella pagina Supporto.', lungo: true },
    ],
};
