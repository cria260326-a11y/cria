import { supabase } from '@/lib/supabase';

// P7 — ricevute mensili, db/schema/71.
const nomeSicuro = (n) => String(n || 'ricevuta').replace(/[^A-Za-z0-9._-]+/g, '_').slice(-80);

export const mieRicevute = async () => {
    const { data, error } = await supabase.rpc('p7_mie_ricevute');
    if (error) throw error;
    return data || [];
};

export const caricaRicevuta = async (file, mese, personaDb) => {
    if (!file || !mese) return { ok: false, messaggio: 'Scegli il mese e il file.' };
    if (!personaDb) return { ok: false, messaggio: 'Serve l’accesso.' };
    const percorso = `${personaDb}/p7/${crypto.randomUUID()}-${nomeSicuro(file.name)}`;
    const su = await supabase.storage.from('documenti').upload(percorso, file, { contentType: file.type || 'application/octet-stream', upsert: false });
    if (su.error) return { ok: false, messaggio: 'Il file non è stato caricato: riprova.' };
    const { data, error } = await supabase.rpc('p7_carica_ricevuta', { il_mese: mese, il_percorso: percorso, il_nome: file.name });
    if (error) {
        await supabase.storage.from('documenti').remove([percorso]);
        return { ok: false, messaggio: /già caricato/i.test(error.message) ? 'Hai già caricato questo mese.' : /autocandidatura/i.test(error.message) ? 'Serve un’autocandidatura attiva.' : 'Non caricata: riprova.' };
    }
    // La lettura parte da sola; se non riesce, il caso passa al gestore.
    supabase.functions.invoke('p7-leggi-ricevuta', { body: { id: data } }).catch(() => {});
    return { ok: true, id: data };
};

export const codaP7 = async () => {
    const { data, error } = await supabase.rpc('p7_coda');
    if (error) throw error;
    return data || [];
};

export const decidiP7 = async (id, decisione, { importo = null, data = null, motivo = null } = {}) => {
    const { error } = await supabase.rpc('p7_decidi', { la_ricevuta: id, la_decisione: decisione, l_importo: importo, la_data: data, il_motivo: motivo });
    return error ? { ok: false, messaggio: /motivo/i.test(error.message) ? 'Scrivi il motivo.' : /importo e data/i.test(error.message) ? 'Servono importo e data.' : 'Non registrato: riprova.' } : { ok: true };
};

export const urlRicevuta = async (percorso) => {
    const { data, error } = await supabase.storage.from('documenti').createSignedUrl(percorso, 300);
    return error ? null : data.signedUrl;
};
