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
