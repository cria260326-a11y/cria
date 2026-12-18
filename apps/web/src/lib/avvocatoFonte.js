import { useEffect, useState } from 'react';
import { supabase, MODO_DEMO } from '@/lib/supabase';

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

// La supervisione: la chiede il credit manager (avvocato «da assegnare») o il
// responsabile legale, che sceglie subito l'avvocato (fase H, db/schema/86).
export const chiediSupervisione = async (morosita, nota, avvocato = null) => {
    const { error } = await supabase.rpc('chiedi_supervisione_avvocato', { la_morosita: morosita, la_nota: nota || null, l_avvocato: avvocato || null });
    const t = error?.message || '';
    return esito(error, /già richiesta/i.test(t) ? 'Supervisione già richiesta.' : /responsabile legale|non è un avvocato/i.test(t) ? t : 'Non inviata: riprova.');
};
export const assegnaSupervisione = async (id, avvocato) => {
    const { error } = await supabase.rpc('assegna_supervisione_avvocato', { la_supervisione: id, l_avvocato: avvocato });
    return esito(error, error?.message || 'Scegli un avvocato e riprova.');
};

// Gli avvocati tra cui il responsabile legale sceglie. «codice» è l'identificativo
// usato nei passaggi al legale (codice demo o uuid), «id» l'uuid della persona.
const AVVOCATI_DEMO = [{ id: 'paolo', codice: 'paolo', nome: 'Paolo Galli' }];
let avvocatiNoti = null;
export const avvocatiCaricati = () => avvocatiNoti || (MODO_DEMO ? AVVOCATI_DEMO : []);
export const caricaAvvocati = async () => {
    if (MODO_DEMO || !supabase) { avvocatiNoti = AVVOCATI_DEMO; return avvocatiNoti; }
    try { avvocatiNoti = (await chiama('avvocati_elenco')) || []; } catch { avvocatiNoti = avvocatiNoti || []; }
    return avvocatiNoti;
};
export const useAvvocati = () => {
    const [elenco, setElenco] = useState(avvocatiCaricati);
    useEffect(() => {
        let vivo = true;
        caricaAvvocati().then(x => { if (vivo) setElenco(x); });
        return () => { vivo = false; };
    }, []);
    return elenco;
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

// Sezioni dell'avvocato — db/schema/78.
const nomeSicuro = (n) => String(n || 'file').replace(/[^A-Za-z0-9._-]+/g, '_').slice(-80);
export const evaseAvvocato = async () => (await chiama('avvocato_evase')) || [];
export const elencoAvvocati = async () => (await chiama('avvocati_elenco')) || [];
export const documentiLegali = async () => (await chiama('documenti_legali_elenco')) || [];
export const caricaDocumentoLegale = async (file, { titolo, tipo, avvocato }) => {
    if (!file || !titolo?.trim()) return { ok: false, messaggio: 'Scrivi il titolo e scegli il file.' };
    const percorso = `legali/${crypto.randomUUID()}-${nomeSicuro(file.name)}`;
    const su = await supabase.storage.from('documenti').upload(percorso, file, { contentType: file.type || 'application/octet-stream', upsert: false });
    if (su.error) return { ok: false, messaggio: 'Il file non è stato caricato: riprova.' };
    const { error } = await supabase.rpc('documento_legale_carica', { il_titolo: titolo, il_tipo: tipo, il_percorso: percorso, il_nome: file.name, l_avvocato: avvocato || null });
    if (error) { await supabase.storage.from('documenti').remove([percorso]); return { ok: false, messaggio: 'Il documento non è stato registrato: riprova.' }; }
    return { ok: true };
};
export const urlDocumentoLegale = async (percorso) => {
    const { data, error } = await supabase.storage.from('documenti').createSignedUrl(percorso, 300);
    return error ? null : data.signedUrl;
};
export const parereDocumento = async (id, parere, motivo) =>
    esito((await supabase.rpc('documento_legale_parere', { il_documento: id, il_parere: parere, il_motivo: motivo || null })).error, 'Se il documento va modificato, scrivi che cosa.');
export const praticheExtra = async () => (await chiama('pratiche_extra_elenco')) || [];
export const apriPraticaExtra = async (c) =>
    esito((await supabase.rpc('pratica_extra_apri', { il_titolo: c.titolo, la_controparte_tipo: c.tipo, la_controparte_nome: c.nome, la_descrizione: c.descrizione || null, l_avvocato: c.avvocato || null })).error, 'Non aperta: controlla titolo e controparte.');
export const aggiornaPraticaExtra = async (id, nota, esitoScelto) =>
    esito((await supabase.rpc('pratica_extra_aggiorna', { la_pratica: id, la_nota: nota || null, l_esito: esitoScelto || null })).error, 'Scrivi una nota o scegli l’esito.');
