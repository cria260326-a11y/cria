// ═════════════════════════════════════════════════════════════════════════════
// CRIA — invia-coda: svuota la coda degli invii (tabella coda_invii).
//
// La chiama ogni minuto il lavoro «cria-invia-coda» del database (acceso con
// attiva_invio_coda), con l'intestazione  Authorization: Bearer <CRIA_CODA_SEGRETO>.
// Per ogni messaggio: lo prende (prendi_coda_invii), lo spedisce con
// l'adattatore del suo canale, scrive l'esito (esito_invio). Il database
// cancella il testo dei codici OTP dopo l'invio.
//
// Nessun fornitore è scelto. Tutto si configura con i segreti della funzione:
//   CRIA_CODA_SEGRETO        obbligatorio: lo stesso passato ad attiva_invio_coda
//   CRIA_EMAIL_ADATTATORE    'http' | 'finto' | vuoto (= email non si spediscono, restano in coda)
//   CRIA_SMS_ADATTATORE      'http' | 'finto' | vuoto
//   adattatore 'http' (generico: un indirizzo che riceve JSON e risponde 2xx):
//     CRIA_EMAIL_HTTP_URL, CRIA_EMAIL_HTTP_TOKEN, CRIA_EMAIL_MITTENTE
//     CRIA_SMS_HTTP_URL,   CRIA_SMS_HTTP_TOKEN,   CRIA_SMS_MITTENTE
//     corpo inviato: { a, da, oggetto?, testo, riferimento }   (riferimento = id del messaggio)
//     se la risposta JSON ha «id», diventa id_fornitore
//   adattatore 'finto': non spedisce niente, segna come inviato (o fallito se la
//     destinazione contiene «fallisci»). Solo per le prove: funziona SOLO se
//     CRIA_CODA_PROVA=1, altrimenti la funzione si rifiuta di partire.
//   CRIA_CODA_LOTTO          quanti messaggi per giro (predefinito 20)
// SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY li mette Supabase da solo.
// ═════════════════════════════════════════════════════════════════════════════

type Messaggio = { id: string; canale: 'email' | 'sms'; destinazione: string; tipo: string; oggetto: string | null; testo: string; tentativi: number };
type Esito = { ok: boolean; idFornitore?: string; errore?: string };
type Adattatore = { nome: string; invia: (m: Messaggio) => Promise<Esito> };

const env = (k: string) => (Deno.env.get(k) || '').trim();
const json = (corpo: unknown, stato = 200) =>
    new Response(JSON.stringify(corpo), { status: stato, headers: { 'Content-Type': 'application/json' } });

// Confronto a tempo costante del segreto.
const uguali = (a: string, b: string) => {
    const x = new TextEncoder().encode(a), y = new TextEncoder().encode(b);
    let d = x.length ^ y.length;
    for (let i = 0; i < Math.max(x.length, y.length); i++) d |= (x[i] ?? 0) ^ (y[i] ?? 0);
    return d === 0;
};

// ─── Adattatori ──────────────────────────────────────────────────────────────
const adattatoreHttp = (canale: 'EMAIL' | 'SMS'): Adattatore | string => {
    const url = env(`CRIA_${canale}_HTTP_URL`), token = env(`CRIA_${canale}_HTTP_TOKEN`), da = env(`CRIA_${canale}_MITTENTE`);
    if (!/^https:\/\//.test(url)) return `CRIA_${canale}_HTTP_URL mancante o non https`;
    return {
        nome: 'http',
        invia: async (m) => {
            try {
                const r = await fetch(url, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
                    body: JSON.stringify({ a: m.destinazione, da: da || undefined, oggetto: m.oggetto || undefined, testo: m.testo, riferimento: m.id }),
                });
                if (!r.ok) return { ok: false, errore: `fornitore: risposta ${r.status}` };
                let id: string | undefined;
                try { const j = await r.json(); id = j?.id ? String(j.id) : undefined; } catch { /* risposta senza JSON */ }
                return { ok: true, idFornitore: id };
            } catch {
                return { ok: false, errore: 'fornitore non raggiungibile' };
            }
        },
    };
};

export const inviatiFinti: Messaggio[] = [];
const adattatoreFinto: Adattatore = {
    nome: 'finto',
    invia: async (m) => {
        if (m.destinazione.includes('fallisci')) return { ok: false, errore: 'finto: invio fallito (prova)' };
        inviatiFinti.push(m);
        return { ok: true, idFornitore: `finto-${inviatiFinti.length}` };
    },
};

const scegli = (canale: 'EMAIL' | 'SMS'): Adattatore | string | null => {
    const tipo = env(`CRIA_${canale}_ADATTATORE`).toLowerCase();
    if (!tipo) return null;
    if (tipo === 'http') return adattatoreHttp(canale);
    if (tipo === 'finto') return env('CRIA_CODA_PROVA') === '1' ? adattatoreFinto : 'adattatore finto senza CRIA_CODA_PROVA=1';
    return `adattatore sconosciuto: ${tipo}`;
};

// ─── Database (PostgREST, chiave di servizio) ───────────────────────────────
const rpc = async (nome: string, argomenti: Record<string, unknown>) => {
    const r = await fetch(`${env('SUPABASE_URL')}/rest/v1/rpc/${nome}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', apikey: env('SUPABASE_SERVICE_ROLE_KEY'), Authorization: `Bearer ${env('SUPABASE_SERVICE_ROLE_KEY')}` },
        body: JSON.stringify(argomenti),
    });
    if (!r.ok) throw new Error(`rpc ${nome}: ${r.status}`);
    return r.json();
};

// ─── La funzione ─────────────────────────────────────────────────────────────
Deno.serve(async (req) => {
    if (req.method !== 'POST') return json({ errore: 'Metodo non ammesso' }, 405);
    const segreto = env('CRIA_CODA_SEGRETO');
    const arrivato = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');
    if (segreto.length < 24 || !uguali(arrivato, segreto)) return json({ errore: 'Non autorizzato' }, 401);

    const adattatori: Record<string, Adattatore> = {};
    const problemi: string[] = [];
    for (const [canale, chiave] of [['email', 'EMAIL'], ['sms', 'SMS']] as const) {
        const a = scegli(chiave);
        if (typeof a === 'string') problemi.push(`${canale}: ${a}`);
        else if (a) adattatori[canale] = a;
    }
    // Una configurazione sbagliata non deve far partire niente (né segnare messaggi come inviati).
    if (problemi.length) return json({ ok: false, errore: 'Configurazione non valida', problemi }, 500);
    const canali = Object.keys(adattatori);
    if (!canali.length) return json({ ok: true, stato: 'nessun canale configurato', presi: 0 });

    let presi: Messaggio[];
    try {
        presi = await rpc('prendi_coda_invii', { quanti: Number(env('CRIA_CODA_LOTTO')) || 20, i_canali: canali });
    } catch {
        return json({ ok: false, errore: 'Coda non raggiungibile' }, 502);
    }
    let inviati = 0, falliti = 0, esitiNonScritti = 0;
    for (const m of presi) {
        const e = await adattatori[m.canale].invia(m).catch(() => ({ ok: false, errore: 'adattatore in errore' } as Esito));
        e.ok ? inviati++ : falliti++;
        try {
            await rpc('esito_invio', { il_messaggio: m.id, riuscito: e.ok, l_errore: e.errore ?? null, l_id_fornitore: e.idFornitore ?? null });
        } catch {
            // Resta «in_invio»: il database lo rimette in coda dopo 10 minuti.
            esitiNonScritti++;
        }
    }
    return json({ ok: true, presi: presi.length, inviati, falliti, esitiNonScritti, canali });
});
