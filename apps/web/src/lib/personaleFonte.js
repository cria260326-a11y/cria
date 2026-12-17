import { supabase } from '@/lib/supabase';

// Personale e paghe — db/schema/79. Solo registrazioni nel CRM: nessun bonifico parte da qui.
const chiama = async (nome, args = {}) => {
    const { data, error } = await supabase.rpc(nome, args);
    if (error) throw error;
    return data;
};
const esito = (error, messaggio) => (error ? { ok: false, messaggio: error.message && error.code === 'P0001' ? error.message : messaggio } : { ok: true });
const num = (v) => Number(String(v ?? '').replace(',', '.'));

export const euro = (n) => Number(n || 0).toLocaleString('it-IT', { style: 'currency', currency: 'EUR' });
export const dataIt = (d) => (d ? new Date(d).toLocaleDateString('it-IT') : '');
export const primoDelMese = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-01`;

export const CONTRATTI = { indeterminato: 'Indeterminato', determinato: 'Determinato', apprendistato: 'Apprendistato', collaborazione: 'Collaborazione', stage: 'Stage' };
export const ASSENZE = { ferie: 'Ferie', permesso: 'Permesso', malattia: 'Malattia' };
export const STATI_STIPENDIO = { da_approvare: 'Da approvare', approvato: 'Approvato', pagato: 'Pagato' };
export const TIPI_USCITA = { stipendio: 'Stipendio', fornitore: 'Fornitore', provvigione: 'Provvigione', compenso_avvocato: 'Compenso avvocato', altro: 'Altro' };
export const STATI_USCITA = { da_approvare: 'Da approvare', approvato: 'Approvato', pagato: 'Pagato', rifiutato: 'Rifiutato' };

export const dipendenti = async () => (await chiama('dipendenti_elenco')) || [];
export const salvaDipendente = async (d) => {
    if (!d.nome?.trim() || !d.cognome?.trim()) return { ok: false, messaggio: 'Scrivi nome e cognome.' };
    const lordo = num(d.lordo); const tratt = num(d.trattenutePerc || 0);
    if (!(lordo >= 0) || !(tratt >= 0 && tratt < 100)) return { ok: false, messaggio: 'Controlla stipendio lordo e percentuale di trattenute.' };
    const { error } = await supabase.rpc('dipendente_salva', {
        l_id: d.id || null, il_nome: d.nome, il_cognome: d.cognome, il_ruolo: d.ruolo || null, il_contratto: d.contratto || 'indeterminato',
        l_assunto: d.assuntoIl || null, il_lordo: lordo, le_trattenute: tratt, le_note: d.note || null,
    });
    return esito(error, 'Non salvato: riprova.');
};
export const cessaDipendente = async (id, data) => esito((await supabase.rpc('dipendente_cessa', { l_id: id, la_data: data })).error, 'Non registrato.');

export const turni = async (dal, al) => (await chiama('turni_elenco', { dal, al })) || [];
export const aggiungiTurno = async (t) =>
    esito((await supabase.rpc('turno_aggiungi', { il_dipendente: t.dipendenteId, il_giorno: t.giorno, l_inizio: t.inizio, la_fine: t.fine, la_nota: t.nota || null })).error, 'Controlla giorno e orari.');
export const eliminaTurno = async (id) => esito((await supabase.rpc('turno_elimina', { l_id: id })).error, 'Non eliminato.');
export const assenze = async () => (await chiama('assenze_elenco')) || [];
export const registraAssenza = async (a) =>
    esito((await supabase.rpc('assenza_registra', { il_dipendente: a.dipendenteId, il_tipo: a.tipo, il_dal: a.dal, l_al: a.al, la_nota: a.nota || null })).error, 'Controlla le date.');
export const decidiAssenza = async (id, l_esito) => esito((await supabase.rpc('assenza_decidi', { l_id: id, l_esito })).error, 'Non registrato.');
export const oreMese = async (mese) => (await chiama('ore_mese', { il_mese: mese })) || [];

export const stipendi = async (mese) => (await chiama('stipendi_elenco', { il_mese: mese })) || [];
export const generaStipendi = async (mese) => chiama('stipendi_genera', { il_mese: mese });
export const modificaStipendio = async (id, lordo, trattenute) =>
    esito((await supabase.rpc('stipendio_modifica', { l_id: id, il_lordo: num(lordo), le_trattenute: num(trattenute) })).error, 'Controlla gli importi.');
export const approvaStipendio = async (id) => esito((await supabase.rpc('stipendio_approva', { l_id: id })).error, 'Non approvato.');

export const pagamentiUscita = async () => (await chiama('pagamenti_uscita_elenco')) || [];
export const creaPagamentoUscita = async (p) =>
    esito((await supabase.rpc('pagamento_uscita_crea', { il_tipo: p.tipo, la_descrizione: p.descrizione, il_beneficiario: p.beneficiario, l_importo: num(p.importo), la_scadenza: p.scadenza || null })).error, 'Controlla descrizione, beneficiario e importo.');
export const approvaPagamentoUscita = async (id) => {
    const { error } = await supabase.rpc('pagamento_uscita_approva', { l_id: id });
    return esito(error, /altra persona/i.test(error?.message || '') ? 'Lo deve approvare un’altra persona.' : 'Non approvato.');
};
export const rifiutaPagamentoUscita = async (id, motivo) => esito((await supabase.rpc('pagamento_uscita_rifiuta', { l_id: id, il_motivo: motivo })).error, 'Scrivi il motivo.');
export const pagaPagamentoUscita = async (id) => esito((await supabase.rpc('pagamento_uscita_paga', { l_id: id })).error, 'Non registrato.');

// Allegati del dipendente — db/schema/80. Magazzino privato «personale».
const nomeSicuro = (n) => String(n || 'file').replace(/[^A-Za-z0-9._-]+/g, '_').slice(-80);
export const documentiDipendente = async (id) => (await chiama('dipendente_documenti_elenco', { il_dipendente: id })) || [];
export const caricaDocumentoDipendente = async (id, file, titolo) => {
    if (!file || !titolo?.trim()) return { ok: false, messaggio: 'Scrivi il titolo e scegli il file.' };
    const percorso = `${id}/${crypto.randomUUID()}-${nomeSicuro(file.name)}`;
    const su = await supabase.storage.from('personale').upload(percorso, file, { contentType: file.type || 'application/octet-stream', upsert: false });
    if (su.error) return { ok: false, messaggio: 'Il file non è stato caricato (PDF, JPG o PNG fino a 15 MB).' };
    const { error } = await supabase.rpc('dipendente_documento_aggiungi', { il_dipendente: id, il_titolo: titolo, il_percorso: percorso, il_nome: file.name });
    if (error) { await supabase.storage.from('personale').remove([percorso]); return { ok: false, messaggio: 'Il documento non è stato registrato: riprova.' }; }
    return { ok: true };
};
export const urlDocumentoDipendente = async (percorso) => {
    const { data, error } = await supabase.storage.from('personale').createSignedUrl(percorso, 300);
    return error ? null : data.signedUrl;
};
export const togliDocumentoDipendente = async (id) => {
    const { data: percorso, error } = await supabase.rpc('dipendente_documento_togli', { l_id: id });
    if (error) return esito(error, 'Non tolto.');
    if (percorso) await supabase.storage.from('personale').remove([percorso]);
    return esito(null, 'Non tolto.');
};
