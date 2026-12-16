import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { compensiAvvocati, impostaCompensoAvvocato, registraCompensoAvvocato } from '@/lib/avvocatoFonte';

const CompensiAvvocatiPage = () => {
    const [d, setD] = useState(null);
    const [importo, setImporto] = useState('');
    const ricarica = () => compensiAvvocati().then(x => { setD(x); setImporto(String(x.importo ?? '')); }).catch(() => setD({ casi: [] }));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const salva = async () => { const e = await impostaCompensoAvvocato(importo); e.ok ? (toast.success('Importo salvato.'), ricarica()) : toast.error(e.messaggio); };
    const registra = async (id) => { const e = await registraCompensoAvvocato(id, ''); e.ok ? (toast.success('Compenso registrato.'), ricarica()) : toast.error(e.messaggio); };
    return (
        <div className="space-y-4">
            <Helmet><title>Compensi avvocati - CRIA</title></Helmet>
            <IntestazionePagina titolo="Compensi avvocati" sottotitolo="L’importo per caso si imposta qui. La regola di maturazione è ancora da decidere: per ora il compenso si registra a mano." />
            {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Funziona nel sistema reale.</CardContent></Card> : (
                <>
                    <Card><CardContent className="py-4 flex flex-wrap gap-2 items-center text-sm">
                        <span>Importo per caso €</span><Input className="w-32" value={importo} onChange={e => setImporto(e.target.value)} />
                        <Button size="sm" onClick={salva}>Salva</Button>
                    </CardContent></Card>
                    {d && d.casi.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun caso affidato a un avvocato.</CardContent></Card>}
                    {(d?.casi || []).map(c => (
                        <div key={c.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap items-center gap-x-4 gap-y-1">
                            <span className="font-medium">{c.codice}</span><span>{c.avvocato || '—'}</span><span className="text-muted-foreground">{c.stato}</span>
                            {c.compenso ? <span className="text-green-700">€ {Number(c.compenso.importo).toLocaleString('it-IT')} · {c.compenso.stato}</span>
                                : <Button size="sm" variant="outline" onClick={() => registra(c.id)}>Registra compenso</Button>}
                        </div>
                    ))}
                </>
            )}
        </div>
    );
};

export default CompensiAvvocatiPage;
