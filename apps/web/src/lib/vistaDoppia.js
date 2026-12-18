import { useCallback, useEffect, useState } from 'react';
import { FUNZIONI, funzioniDi } from '@/data/operatori';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';

// ═════════════════════════════════════════════════════════════════════════════
// DUE VISTE PER CHI HA FUNZIONE OPERATIVA E DI COORDINAMENTO (fase H4)
// Decisione del titolare: chi ha nello STESSO reparto una funzione operativa
// (livello «operatore», es. istruttoria) e una di coordinamento (livello
// «responsabile», es. responsabile operativo) ha tutte e due le viste, con un
// selettore nella pagina: «La mia coda» / «Coordinamento». L'ultima scelta si
// ricorda nel browser. Chi ha una funzione sola, o funzioni di reparti diversi,
// non vede il selettore e la pagina resta com'era.
// ═════════════════════════════════════════════════════════════════════════════

export const VISTE_DOPPIE = { coda: 'La mia coda', coordinamento: 'Coordinamento' };

/** Le funzioni da tenere separate: per ogni reparto con operativa + coordinamento. */
export const funzioniDoppie = (operatore) => {
    const sue = funzioniDi(operatore);
    if (sue.includes('admin')) return null;
    const reparti = [...new Set(sue.map(f => FUNZIONI[f]?.reparto).filter(Boolean))]
        .filter(r => sue.some(f => FUNZIONI[f]?.reparto === r && FUNZIONI[f]?.livello === 'operatore')
            && sue.some(f => FUNZIONI[f]?.reparto === r && FUNZIONI[f]?.livello === 'responsabile'));
    if (!reparti.length) return null;
    const nel = (livello) => sue.filter(f => reparti.includes(FUNZIONI[f]?.reparto) && FUNZIONI[f]?.livello === livello);
    return { reparti, coda: nel('operatore'), coordinamento: nel('responsabile') };
};

/** L'operatore come lo vede la vista scelta: nella coda senza le funzioni di coordinamento, e viceversa. */
export const operatoreInVista = (operatore, vista) => {
    const doppie = funzioniDoppie(operatore);
    if (!doppie) return operatore;
    const togli = vista === 'coordinamento' ? doppie.coda : doppie.coordinamento;
    const funzioni = funzioniDi(operatore).filter(f => !togli.includes(f));
    return { ...operatore, funzione: funzioni[0], funzioni };
};

const chiave = (id) => `criaVista:${id}`;
const leggi = (id) => {
    try {
        const v = localStorage.getItem(chiave(id));
        return v === 'coordinamento' ? 'coordinamento' : 'coda';
    } catch {
        return 'coda';
    }
};
const scrivi = (id, v) => {
    try {
        localStorage.setItem(chiave(id), v);
    } catch {
        // storage non disponibile: la scelta vale finché la pagina resta aperta
    }
};

/**
 * Come useOperatoreAttivo, ma con la vista scelta applicata.
 * Restituisce anche { doppia, vista, scegli, doppie, completo } per il selettore.
 */
export const useVistaDoppia = () => {
    const { operatore: completo, operatoreId } = useOperatoreAttivo();
    const doppie = funzioniDoppie(completo);
    const [vista, setVista] = useState(() => leggi(operatoreId));
    useEffect(() => { setVista(leggi(operatoreId)); }, [operatoreId]);
    const scegli = useCallback((v) => { setVista(v); scrivi(operatoreId, v); }, [operatoreId]);
    return {
        operatore: doppie ? operatoreInVista(completo, vista) : completo,
        operatoreId,
        completo,
        doppia: Boolean(doppie),
        doppie,
        vista,
        scegli,
    };
};
