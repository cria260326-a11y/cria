import { supabase } from '@/lib/supabase';

// Dashboard avvocato — db/schema/72.
const chiama = async (nome, args = {}) => {
    const { data, error } = await supabase.rpc(nome, args);
    if (error) throw error;
    return data;
};
const esito = (error, messaggio) => (error ? { ok: false, messaggio } : { ok: true });

export const riepilogoAvvocato = () => chiama('avvocato_riepilogo');
export const compensiAvvocato = async () => (await chiama('avvocato_compensi')) || [];
export const accordiAvvocato = async () => (await chiama('avvocato_accordi')) || [];
export const supervisioniAvvocato = async () => (await chiama('avvocato_supervisioni')) || [];
export const darePareri = async (id, parere) =>
    esito((await supabase.rpc('avvocato_parere', { la_supervisione: id, il_parere: parere })).error, 'Scrivi il parere e riprova.');

export const chiediSupervisione = async (morosita, nota) => {
    const { error } = await supabase.rpc('chiedi_supervisione_avvocato', { la_morosita: morosita, la_nota: nota || null });
    return esito(error, /già richiesta/i.test(error?.message || '') ? 'Supervisione già richiesta.' : 'Non inviata: riprova.');
};
export const praticheAperte = async () => {
    const { data, error } = await supabase.from('pratiche_morosita').select('id, codice, stato, importo').is('chiusa_il', null).order('aperta_il', { ascending: false });
    if (error) throw error;
    return data || [];
};

// Amministrazione
export const compensiAvvocati = () => chiama('compensi_avvocati_elenco');
export const impostaCompensoAvvocato = async (importo) =>
    esito((await supabase.rpc('imposta_compenso_avvocato', { l_importo: Number(String(importo).replace(',', '.')) })).error, 'Importo non valido.');
export const registraCompensoAvvocato = async (morosita, importo) => {
    const { error } = await supabase.rpc('registra_compenso_avvocato', { la_morosita: morosita, l_importo: importo === '' || importo == null ? null : Number(String(importo).replace(',', '.')) });
    return esito(error, /già registrato/i.test(error?.message || '') ? 'Compenso già registrato.' : 'Non registrato: riprova.');
};
