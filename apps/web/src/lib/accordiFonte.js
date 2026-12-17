import { supabase } from '@/lib/supabase';

// Accordi di rientro caricati sulla pratica — db/schema/77.
const nomeSicuro = (n) => String(n || 'accordo').replace(/[^A-Za-z0-9._-]+/g, '_').slice(-80);

export const elencoAccordi = async (morositaId) => {
    const { data, error } = await supabase.rpc('accordi_pratica_elenco', { la_morosita: morositaId });
    if (error) throw error;
    return data || [];
};

export const caricaAccordo = async (file, morositaId, personaDb, descrizione) => {
    if (!file || !morositaId) return { ok: false, messaggio: 'Scegli il file.' };
    if (!personaDb) return { ok: false, messaggio: 'Serve l’accesso.' };
    const percorso = `${personaDb}/accordi/${crypto.randomUUID()}-${nomeSicuro(file.name)}`;
    const su = await supabase.storage.from('documenti').upload(percorso, file, { contentType: file.type || 'application/octet-stream', upsert: false });
    if (su.error) return { ok: false, messaggio: 'Il file non è stato caricato: riprova.' };
    const { error } = await supabase.rpc('carica_accordo_pratica', { la_morosita: morositaId, il_percorso: percorso, il_nome: file.name, la_descrizione: descrizione || null });
    if (error) {
        await supabase.storage.from('documenti').remove([percorso]);
        return { ok: false, messaggio: 'L’accordo non è stato registrato: riprova.' };
    }
    return { ok: true };
};

export const urlAccordo = async (percorso) => {
    const { data, error } = await supabase.storage.from('documenti').createSignedUrl(percorso, 300);
    return error ? null : data.signedUrl;
};
