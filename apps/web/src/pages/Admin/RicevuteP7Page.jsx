import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { codaP7, decidiP7, urlRicevuta } from '@/lib/p7Fonte';

const Caso = ({ c, fatto }) => {
    const l = c.lettura || {};
    const [importo, setImporto] = useState(l.importo ?? '');
    const [data, setData] = useState(l.data_pagamento || '');
    const [motivo, setMotivo] = useState('');
    const apri = async () => { const u = await urlRicevuta(c.percorso); u ? window.open(u, '_blank', 'noopener') : toast.error('Il file non si apre.'); };
    const decidi = async (d) => {
        const e = await decidiP7(c.id, d, { importo: importo === '' ? null : Number(String(importo).replace(',', '.')), data: data || null, motivo });
        if (!e.ok) return toast.error(e.messaggio);
        toast.success(d === 'conferma' ? 'Mese segnato pagato.' : 'Ricevuta respinta.'); fatto();
    };
    return (
        <Card><CardContent className="py-4 space-y-3 text-sm">
            <div className="flex flex-wrap gap-x-4 gap-y-1">
                <span className="font-medium">{c.cliente}</span><span>Mese {c.mese}</span>
                <span className="text-amber-700">{c.motivo}</span>
                <button type="button" className="ml-auto text-primary underline" onClick={apri}>Apri la ricevuta</button>
            </div>
            <div className="text-muted-foreground">Letto dal sistema: importo {l.importo ?? '—'}, data {l.data_pagamento || '—'}, intestatario {l.intestatario || '—'}</div>
            <div className="flex flex-wrap gap-2 items-center">
                <Input className="w-32" placeholder="Importo €" value={importo} onChange={e => setImporto(e.target.value)} />
                <Input className="w-40" type="date" value={data} onChange={e => setData(e.target.value)} />
                <Button size="sm" onClick={() => decidi('conferma')}>Conferma pagato</Button>
                <Input className="w-56" placeholder="Motivo del rifiuto" value={motivo} onChange={e => setMotivo(e.target.value)} />
                <Button size="sm" variant="outline" onClick={() => decidi('respingi')}>Respingi</Button>
            </div>
        </CardContent></Card>
    );
};

const RicevuteP7Page = () => {
    const [coda, setCoda] = useState(null);
    const ricarica = () => codaP7().then(setCoda).catch(() => setCoda([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    return (
        <div className="space-y-4">
            <Helmet><title>Ricevute da controllare - CRIA</title></Helmet>
            <IntestazionePagina titolo="Ricevute da controllare" sottotitolo="Le ricevute P7 che il sistema non ha letto con certezza. Conferma o correggi." />
            {MODO_DEMO && <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">La coda funziona nel sistema reale.</CardContent></Card>}
            {!MODO_DEMO && coda && coda.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuna ricevuta da controllare.</CardContent></Card>}
            {!MODO_DEMO && (coda || []).map(c => <Caso key={c.id} c={c} fatto={ricarica} />)}
        </div>
    );
};

export default RicevuteP7Page;
