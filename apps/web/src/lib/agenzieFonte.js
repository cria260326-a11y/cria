import { supabase } from '@/lib/supabase';

// Agenzie convenzionate (P6) — db/schema/67.
export const leggiAgenzie = async () => {
    const { data, error } = await supabase.rpc('agenzie_elenco');
    if (error) throw error;
    return data || [];
};

const esito = (error, ok = 'Fatto.') => (error ? { ok: false, messaggio: /nome/i.test(error.message) ? 'Scrivi il nome dell’agenzia.' : 'Non salvato: riprova.' } : { ok: true, messaggio: ok });

export const proponiAgenzia = async ({ nome, email, citta, note }) => {
    const { error } = await supabase.rpc('agenzia_proponi', { il_nome: nome, la_email: email || '', la_citta: citta || '', le_note: note || '' });
    return esito(error);
};
export const decidiAgenzia = async (id, decisione) => esito((await supabase.rpc('agenzia_decidi', { l_agenzia: id, la_decisione: decisione })).error);
export const impostaAgenzia = async (id, regole, commerciale, fino) =>
    esito((await supabase.rpc('imposta_agenzia', { l_agenzia: id, le_regole: regole, il_commerciale: commerciale || '', l_abbonamento_fino: fino || null })).error);

// Area dell'agenzia — db/schema/68.
export const riepilogoAgenzia = async () => {
    const { data, error } = await supabase.rpc('agenzia_riepilogo');
    if (error) throw error;
    return data;
};
export const contrattiAgenzia = async () => {
    const { data, error } = await supabase.rpc('agenzia_contratti_elenco');
    if (error) throw error;
    return data || [];
};
export const catenaContratto = async (token) => {
    const { data, error } = await supabase.rpc('agenzia_catena', { il_token: token });
    if (error) throw error;
    return data || [];
};
export const registraContratto = async ({ nome, cognome, email, telefono, prodotto, valore, controfirma }) => {
    const { data, error } = await supabase.rpc('agenzia_registra', {
        il_nome: nome, il_cognome: cognome, la_email: email || '', il_telefono: telefono || '',
        il_prodotto: prodotto, il_valore: valore === '' || valore == null ? null : Number(String(valore).replace(',', '.')), controfirma: !!controfirma,
    });
    if (error) return { ok: false, messaggio: /nome e cognome/i.test(error.message) ? 'Scrivi nome e cognome del cliente.' : /controfirma/i.test(error.message) ? 'Serve la controfirma.' : /telefono|email|unique|duplicate/i.test(error.message) ? 'Email o telefono già usati da un’altra persona.' : 'Non registrato: riprova.' };
    return { ok: true, token: data };
};

// Interrogazione del database — db/schema/69. Il consenso firmato si carica nella cartella dell'agenzia.
export const interrogazioniAgenzia = async () => {
    const { data, error } = await supabase.rpc('agenzia_interrogazioni_elenco');
    if (error) throw error;
    return data || [];
};
export const interrogaDatabase = async (cartella, cf, file) => {
    if (!cartella) return { ok: false, messaggio: 'Serve l’accesso.' };
    if (!file) return { ok: false, messaggio: 'Carica il consenso firmato.' };
    const percorso = `${cartella}/consensi/${crypto.randomUUID()}-${file.name.replace(/[^A-Za-z0-9._-]/g, '_')}`;
    const { error: e1 } = await supabase.storage.from('documenti').upload(percorso, file, { contentType: file.type || 'application/octet-stream', upsert: false });
    if (e1) return { ok: false, messaggio: 'Il consenso non è stato caricato: riprova.' };
    const { data, error } = await supabase.rpc('agenzia_interroga', { il_cf: cf, il_consenso: percorso });
    if (error) {
        await supabase.storage.from('documenti').remove([percorso]);
        return { ok: false, messaggio: /abbonamento/i.test(error.message) ? 'L’abbonamento non è attivo: contatta CRIA.' : /fiscale/i.test(error.message) ? 'Codice fiscale non valido.' : 'Ricerca non riuscita: riprova.' };
    }
    return { ok: true, esito: data };
};
