// P7 — lettura automatica della ricevuta mensile. La chiave ANTHROPIC_API_KEY sta nei segreti di Supabase.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type' };
const ISTRUZIONI = 'Leggi questa ricevuta di pagamento di un canone di affitto (bonifico, bollettino o ricevuta). ' +
    'Rispondi SOLO con un oggetto JSON: {"leggibile": true|false, "importo": numero in euro, "data_pagamento": "AAAA-MM-GG", ' +
    '"intestatario": "nome di chi ha pagato", "causale": "testo", "certezza": numero da 0 a 1}. ' +
    'Se un campo non si legge metti null. Non inventare valori: se il documento non è una ricevuta di pagamento, leggibile=false.';

const risposta = (corpo: unknown, stato = 200) => new Response(JSON.stringify(corpo), { status: stato, headers: { ...CORS, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
    if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
    try {
        const { id } = await req.json();
        const url = Deno.env.get('SUPABASE_URL')!;
        const servizio = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
        const utente = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: req.headers.get('Authorization') || '' } } });
        const { data: u } = await utente.auth.getUser();
        if (!u?.user) return risposta({ errore: 'Accesso richiesto' }, 401);

        const { data: r } = await servizio.from('ricevute_p7').select('id, percorso, persona_id, stato').eq('id', id).maybeSingle();
        const { data: p } = r ? await servizio.from('persone').select('utente_id').eq('id', r.persona_id).maybeSingle() : { data: null };
        if (!r || !p || p.utente_id !== u.user.id) return risposta({ errore: 'Non trovata' }, 404);

        // Una ricevuta già letta non si rilegge: ogni lettura costa, e riprovare finché esce «pagato» non va bene.
        if (!['in_lettura', 'da_verificare'].includes(r.stato)) return risposta({ esito: 'ignorata' });

        const { data: file, error: e1 } = await servizio.storage.from('documenti').download(r.percorso);
        if (e1 || !file) return risposta({ errore: 'File non trovato' }, 404);
        if (file.size > 10 * 1024 * 1024) return risposta({ errore: 'File troppo grande' }, 413);
        const byte = new Uint8Array(await file.arrayBuffer());
        let bin = ''; for (let i = 0; i < byte.length; i += 0x8000) bin += String.fromCharCode(...byte.subarray(i, i + 0x8000));
        const b64 = btoa(bin);
        const tipo = file.type || 'application/pdf';
        const blocco = tipo === 'application/pdf'
            ? { type: 'document', source: { type: 'base64', media_type: 'application/pdf', data: b64 } }
            : { type: 'image', source: { type: 'base64', media_type: tipo, data: b64 } };

        const ai = await fetch('https://api.anthropic.com/v1/messages', {
            method: 'POST',
            headers: { 'x-api-key': Deno.env.get('ANTHROPIC_API_KEY')!, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
            body: JSON.stringify({ model: 'claude-sonnet-5-5', max_tokens: 1000, messages: [{ role: 'user', content: [blocco, { type: 'text', text: ISTRUZIONI }] }] }),
        });
        if (!ai.ok) { console.error('anthropic', ai.status, await ai.text()); return risposta({ errore: 'Lettura non riuscita' }, 502); }
        const corpo = await ai.json();
        const testo = (corpo.content || []).filter((b: any) => b.type === 'text').map((b: any) => b.text).join('\n');
        const m = testo.match(/\{[\s\S]*\}/);
        let lettura: Record<string, unknown> = { leggibile: false, certezza: 0, grezzo: testo.slice(0, 600), stop: corpo.stop_reason };
        try { if (m) lettura = JSON.parse(m[0]); } catch (_) { /* resta non leggibile, con la risposta grezza */ }

        const { data: esito, error: e2 } = await servizio.rpc('p7_esito_lettura', { la_ricevuta: id, la_lettura: lettura });
        if (e2) { console.error('esito', e2); return risposta({ errore: 'Esito non registrato' }, 500); }
        return risposta({ esito });
    } catch (e) {
        console.error('p7-leggi-ricevuta', e);
        return risposta({ errore: 'Errore' }, 500);
    }
});
