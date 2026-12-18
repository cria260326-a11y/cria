import { supabase, MODO_DEMO } from '@/lib/supabase';

// ═════════════════════════════════════════════════════════════════════════════
// RUOLI E FUNZIONI — db/schema/87_ruoli_e_notifiche.sql
// Solo l'admin assegna e toglie ruoli e funzioni interne, con motivo. Una
// persona interna può avere più funzioni (fase H3): si aggiungono e si tolgono una per una.
// Ogni cambio resta nello storico (ruoli_storico) e nei registri del reparto IT.
// Il ruolo «admin» non si gestisce da qui: dipende dall'account di accesso.
// ═════════════════════════════════════════════════════════════════════════════

const messaggio = (error, ripiego) => (error?.message && !/^(JWT|Failed|TypeError)/.test(error.message) ? error.message : ripiego);

export const ruoliDisponibili = async () => {
    if (MODO_DEMO) return { ok: false, messaggio: 'Funziona nel sistema reale.' };
    const { data, error } = await supabase.rpc('ruoli_disponibili');
    if (error) return { ok: false, messaggio: messaggio(error, 'Elenco dei ruoli non disponibile.') };
    return { ok: true, ruoli: data?.ruoli || [], funzioni: data?.funzioni || [] };
};

export const cercaPersone = async (testo) => {
    if (MODO_DEMO) return { ok: true, persone: [] };
    const { data, error } = await supabase.rpc('cerca_persone_ruoli', { il_testo: testo });
    if (error) return { ok: false, messaggio: messaggio(error, 'Ricerca non riuscita: riprova.') };
    return { ok: true, persone: data || [] };
};

export const assegnaRuolo = async ({ persona, ruolo, funzione, motivo, dal }) => {
    const { data, error } = await supabase.rpc('assegna_ruolo', {
        la_persona: persona, il_ruolo: ruolo, il_motivo: motivo, la_funzione: ruolo === 'interno' ? funzione || null : null, il_dal: dal || null,
    });
    if (error) return { ok: false, messaggio: messaggio(error, 'Ruolo non assegnato: riprova.') };
    return { ok: true, esito: data };
};

export const togliRuolo = async ({ persona, ruolo, funzione, motivo }) => {
    const { error } = await supabase.rpc('togli_ruolo', { la_persona: persona, il_ruolo: ruolo, il_motivo: motivo, la_funzione: ruolo === 'interno' ? funzione || null : null });
    if (error) return { ok: false, messaggio: messaggio(error, 'Ruolo non tolto: riprova.') };
    return { ok: true };
};

export const storicoRuoli = async (persona = null) => {
    if (MODO_DEMO) return { ok: true, righe: [] };
    const { data, error } = await supabase.rpc('storico_ruoli', { la_persona: persona });
    if (error) return { ok: false, messaggio: messaggio(error, 'Storico non disponibile.') };
    return { ok: true, righe: data || [] };
};
