import { useEffect, useState } from 'react';
import { supabase, MODO_DEMO } from '@/lib/supabase';
import { scordaNomiAvvocati } from '@/lib/avvocatoFonte';
import { scordaPersonale } from '@/lib/colleghiFonte';

// ═════════════════════════════════════════════════════════════════════════════
// LA GARANZIA, DAL DATABASE
// Le pratiche di morosità con i loro contatti, i piani con le rate e gli
// indennizzi con le tre firme (db/schema/45_garanzia_letture.sql). Chi lavora
// dentro CRIA le vede tutte; il proprietario e l'inquilino quelle dei loro
// contratti.
//
// Qui arrivano solo i fatti. Quello che si calcola — le fasi, i termini, lo
// stato delle rate, gli indicatori — resta nel codice: è una regola di
// business, non un modo di conservare i dati.
// ═════════════════════════════════════════════════════════════════════════════

export const EVENTO_GARANZIA = 'cria-garanzia';
const annuncia = () => window.dispatchEvent(new Event(EVENTO_GARANZIA));

let caricata = null;
let inCorso = null;

/** { pratiche, indennizzi } se sono arrivati dal database, altrimenti null. */
export const garanziaDalDatabase = () => caricata;

export const caricaGaranzia = async () => {
    if (MODO_DEMO) return null;
    const { data, error } = await supabase.rpc('garanzia_visibile');
    if (error) throw error;
    caricata = data && Array.isArray(data.pratiche) ? data : null;
    // I bonifici dei canoni e delle provvigioni: se non si leggono, restano quelli di prima.
    if (caricata) {
        const { data: bonifici, error: erroreBonifici } = await supabase.rpc('bonifici_da_pagare');
        if (!erroreBonifici && Array.isArray(bonifici)) caricata = { ...caricata, bonifici };
    }
    annuncia();
    return caricata;
};

export const scordaGaranzia = () => {
    scordaNomiAvvocati();
    scordaPersonale();
    caricata = null;
    inCorso = null;
    annuncia();
};

const chiedi = () => {
    if (MODO_DEMO) return Promise.resolve(null);
    if (!inCorso) {
        inCorso = caricaGaranzia().catch(() => {
            inCorso = null;
            return null;
        });
    }
    return inCorso;
};

export const useGaranziaDalDatabase = () => {
    const [dati, setDati] = useState(garanziaDalDatabase);
    useEffect(() => {
        let vivo = true;
        const aggiorna = () => { if (vivo) setDati(garanziaDalDatabase()); };
        const rileggi = () => chiedi().then(aggiorna);
        rileggi();
        window.addEventListener(EVENTO_GARANZIA, rileggi);
        return () => {
            vivo = false;
            window.removeEventListener(EVENTO_GARANZIA, rileggi);
        };
    }, []);
    return dati;
};

// ─── Le azioni con due firme ─────────────────────────────────────────────────
const esitoErrore = (error, ripiego) => {
    const t = String(error?.message || '');
    if (t.includes('persona diversa') || t.includes('due_persone')) return 'Chi dispone non autorizza: serve un’altra persona.';
    if (t.includes('propone')) return 'Chi propone non approva: serve un’altra persona.';
    return ripiego;
};

export const disponiIndennizzoDb = async (indennizzoId, nota) => {
    const { error } = await supabase.rpc('disponi_indennizzo', { l_indennizzo: indennizzoId, la_nota: nota });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Non riuscito: riprova.') };
    await caricaGaranzia();
    return { ok: true };
};

export const autorizzaIndennizzoDb = async (indennizzoId) => {
    const { error } = await supabase.rpc('autorizza_indennizzo', { l_indennizzo: indennizzoId });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Non riuscito: riprova.') };
    await caricaGaranzia();
    return { ok: true };
};

export const eseguiIndennizzoDb = async (indennizzoId, riferimento) => {
    const { error } = await supabase.rpc('esegui_indennizzo', { l_indennizzo: indennizzoId, il_riferimento: riferimento });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Non riuscito: riprova.') };
    await caricaGaranzia();
    return { ok: true };
};

export const proponiPianoDb = async (morositaId, { nRate, primaScadenza, nota, importo }) => {
    const { data, error } = await supabase.rpc('proponi_piano', {
        la_morosita: morositaId, le_rate: nRate, la_prima_scadenza: primaScadenza, la_nota: nota, l_importo: importo,
    });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Il piano non è partito: riprova.') };
    await caricaGaranzia();
    return { ok: true, id: data };
};

export const approvaPianoDb = async (pianoId) => {
    const { error } = await supabase.rpc('approva_piano', { il_piano: pianoId });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Non riuscito: riprova.') };
    await caricaGaranzia();
    return { ok: true };
};

/** Una nota interna: la scrive chi lavora dentro CRIA, il cliente non la vede. */
export const scriviNotaDb = async (entita, id, testo) => {
    const { error } = await supabase.rpc('scrivi_nota_interna', { l_entita: entita, l_id: id, il_testo: testo });
    if (error) return { ok: false, messaggio: 'La nota non è stata salvata: riprova.' };
    await caricaGaranzia();
    return { ok: true };
};

export const registraContattoDb = async (morositaId, { canale, esito, nota, il }) => {
    const { error } = await supabase.rpc('registra_contatto', {
        la_morosita: morositaId, il_canale: canale, l_esito: esito, la_nota: nota, il_quando: il,
    });
    if (error) return { ok: false, messaggio: 'Il contatto non è stato registrato: riprova.' };
    await caricaGaranzia();
    return { ok: true };
};

// Come si assegna il credit manager alle pratiche: sta in `impostazioni`, la cambia il Responsabile Clienti.
export const EVENTO_ASSEGNAZIONE = 'cria-assegnazione-cm';
export const leggiAssegnazioneDb = async () => {
    const { data, error } = await supabase.from('impostazioni').select('valore').eq('chiave', 'assegnazione_credit_manager').maybeSingle();
    if (error || !data) return null;
    return { modo: data.valore?.modo || 'meno_pratiche', gestore: data.valore?.gestore || null };
};

export const impostaAssegnazioneDb = async (modo, gestore) => {
    const { error } = await supabase.rpc('imposta_assegnazione_credit_manager', { il_modo: modo, il_gestore: gestore || null });
    if (error) return { ok: false, messaggio: 'L’impostazione non è stata salvata: riprova.' };
    window.dispatchEvent(new Event(EVENTO_ASSEGNAZIONE));
    return { ok: true };
};

// Le regole dei colori della pratica: stanno in `impostazioni`, le cambia l'Amministrazione.
export const EVENTO_REGOLE_STATO = 'cria-regole-stato';
export const leggiRegoleStatoDb = async () => {
    const { data, error } = await supabase.from('impostazioni').select('valore').eq('chiave', 'regole_stato_pratica').maybeSingle();
    if (error || !data) return null;
    return { toleranzaRata: Number(data.valore?.toleranzaRata), rateSaltatePerRosso: Number(data.valore?.rateSaltatePerRosso) };
};

export const impostaRegoleStatoDb = async (toleranzaRata, rateSaltatePerRosso) => {
    const { error } = await supabase.rpc('imposta_regole_stato_pratica', { la_tolleranza: toleranzaRata, le_rate: rateSaltatePerRosso });
    if (error) return { ok: false, messaggio: 'Le regole non sono state salvate: riprova.' };
    window.dispatchEvent(new Event(EVENTO_REGOLE_STATO));
    return { ok: true };
};

// Le correzioni al colore della pratica: l'ultima di ogni pratica la leggono tutti gli interni (serve a calcolare il colore),
// il registro completo con i motivi Amministrazione e Responsabile Clienti.
export const EVENTO_CORREZIONI_COLORE = 'cria-correzioni-colore';
export const leggiCorrezioniAttiveDb = async () => {
    const { data, error } = await supabase.rpc('correzioni_colore_attive');
    return error ? null : (data || {});
};

export const leggiRegistroCorrezioniDb = async () => {
    const { data, error } = await supabase.rpc('registro_correzioni_colore');
    return error ? null : (data || []);
};

export const correggiColoreDb = async (morositaId, colore, motivo, coloreAttuale, automatico) => {
    const { error } = await supabase.rpc('correggi_colore_pratica', {
        la_morosita: morositaId, il_colore: colore, il_motivo: motivo, il_colore_attuale: coloreAttuale, l_automatico: automatico,
    });
    if (error) return { ok: false, messaggio: 'La correzione non è stata registrata: riprova.' };
    window.dispatchEvent(new Event(EVENTO_CORREZIONI_COLORE));
    return { ok: true };
};

// Le richieste al credit manager stanno nella pratica (dati.richieste): la scrittura rilegge tutto.
export const chiediCreditManagerDb = async (morositaId, testo) => {
    const { error } = await supabase.rpc('chiedi_credit_manager', { la_morosita: morositaId, il_testo: testo });
    if (error) return { ok: false, messaggio: 'La richiesta non è stata salvata: riprova.' };
    await caricaGaranzia();
    return { ok: true };
};

export const rispondiCreditManagerDb = async (morositaId, richiestaId, testo) => {
    const { error } = await supabase.rpc('rispondi_credit_manager', { la_morosita: morositaId, la_richiesta: richiestaId, il_testo: testo });
    if (error) return { ok: false, messaggio: 'La risposta non è stata salvata: riprova.' };
    await caricaGaranzia();
    return { ok: true };
};

// Il rimborso dell'istruttoria sta nella pratica: le tre firme si scrivono lì.
export const passoRimborsoDb = async (praticaId, passo, { riferimento = null, motivo = null } = {}) => {
    const { error } = await supabase.rpc('passo_rimborso', {
        la_pratica: praticaId, il_passo: passo, il_riferimento: riferimento, il_motivo: motivo,
    });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Non riuscito: riprova.') };
    const { caricaPratiche } = await import('@/lib/praticheDemo');
    await caricaPratiche();
    return { ok: true };
};

// I bonifici dei canoni e delle provvigioni stanno in bonifici_uscita: le tre firme si scrivono lì.
export const passoBonificoDb = async (bonificoId, passo, { riferimento = null, motivo = null } = {}) => {
    const { error } = await supabase.rpc('passo_bonifico', {
        il_bonifico: bonificoId, il_passo: passo, il_riferimento: riferimento, il_motivo: motivo,
    });
    if (error) return { ok: false, messaggio: esitoErrore(error, 'Non riuscito: riprova.') };
    await caricaGaranzia();
    return { ok: true };
};

// Passaggio al legale e sfratto: stanno nella pratica (dati.passaggiLegale, dati.sfratto); la scrittura rilegge tutto.
const scriviPratica = async (funzione, argomenti, ripiego) => {
    const { error } = await supabase.rpc(funzione, argomenti);
    if (error) return { ok: false, messaggio: ripiego };
    await caricaGaranzia();
    return { ok: true };
};

export const chiediPassaggioLegaleDb = (morositaId, motivo, nota) =>
    scriviPratica('chiedi_passaggio_legale', { la_morosita: morositaId, il_motivo: motivo, la_nota: nota || null }, 'La richiesta non è stata salvata: riprova.');

export const decidiPassaggioLegaleDb = (morositaId, decisione, nota, motivo, avvocato) =>
    scriviPratica('decidi_passaggio_legale', { la_morosita: morositaId, la_decisione: decisione, la_nota: nota || null, il_motivo: motivo || null, l_avvocato: avvocato || null }, 'La decisione non è stata salvata: riprova.');

// Fase H: il responsabile legale riassegna la pratica a un altro avvocato o la ritira (torna al gestore).
export const riassegnaAvvocatoDb = (morositaId, avvocato, motivo) =>
    scriviPratica('riassegna_pratica_avvocato', { la_morosita: morositaId, l_avvocato: avvocato, il_motivo: motivo }, 'La riassegnazione non è stata salvata: riprova.');

export const ritiraAvvocatoDb = (morositaId, motivo) =>
    scriviPratica('ritira_pratica_avvocato', { la_morosita: morositaId, il_motivo: motivo }, 'Il ritiro non è stato salvato: riprova.');

export const tappaSfrattoDb = (morositaId, tappa, il, nota) =>
    scriviPratica('sfratto_pratica', { la_morosita: morositaId, l_azione: 'tappa', la_tappa: tappa, la_data: il, la_nota: nota || null }, 'La tappa non è stata salvata: riprova.');

export const chiudiSfrattoDb = (morositaId, esito, nota) =>
    scriviPratica('sfratto_pratica', { la_morosita: morositaId, l_azione: 'chiudi', l_esito: esito, la_nota: nota || null }, 'L’esito non è stato salvato: riprova.');
