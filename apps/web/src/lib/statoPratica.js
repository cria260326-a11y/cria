import { GIORNI_TOLLERANZA_RATA } from '@/data/garanzia';

// ═════════════════════════════════════════════════════════════════════════════
// STATO DELLA PRATICA — verde, giallo, rosso
// Non è il semaforo dell'inquilino: quello nessuno lo cambia a mano. Lo stato
// della pratica dice a chi tocca la morosità. Si calcola da solo; le regole le
// imposta l'Amministrazione (pagina «Regole dei colori»).
//   verde   la pratica è chiusa, o l'inquilino paga in regola
//   giallo  mancato pagamento a mese chiuso: la valuta il credit manager insieme al gestore
//   rosso   una rata del piano è saltata: entra l'avvocato, il gestore resta l'interlocutore
// ═════════════════════════════════════════════════════════════════════════════

export const REGOLE_STATO_PARTENZA = { toleranzaRata: GIORNI_TOLLERANZA_RATA, rateSaltatePerRosso: 1 };

export const COLORI_PRATICA = {
    verde: { etichetta: 'Verde', chi: 'Nessuno: va avanti da sola', punto: 'bg-green-500', chip: 'bg-green-100 text-green-800 border-green-200' },
    giallo: { etichetta: 'Giallo', chi: 'Credit manager, con il gestore pratiche', punto: 'bg-amber-400', chip: 'bg-amber-100 text-amber-900 border-amber-200' },
    rosso: { etichetta: 'Rosso', chi: 'Avvocato; il rapporto col cliente resta al gestore pratiche', punto: 'bg-red-500', chip: 'bg-red-100 text-red-800 border-red-200' },
};

export const ORDINE_COLORI = ['rosso', 'giallo', 'verde'];

export const regoleStato = (s) => ({ ...REGOLE_STATO_PARTENZA, ...(s?.regoleStato || {}) });

/** Il colore che la pratica ha da sola, senza correzioni a mano. */
export const coloreAutomatico = ({ stato, pianoAttivo }, regole = REGOLE_STATO_PARTENZA) => {
    if (stato === 'chiusa') return 'verde';
    if (stato === 'al_legale') return 'rosso';
    const saltate = (pianoAttivo?.rate || []).filter(r => r.stato === 'saltata').length;
    return saltate >= regole.rateSaltatePerRosso ? 'rosso' : 'giallo';
};
