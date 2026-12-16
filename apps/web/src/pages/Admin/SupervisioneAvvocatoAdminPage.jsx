import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { praticheAperte, chiediSupervisione, supervisioniAvvocato } from '@/lib/avvocatoFonte';

const SupervisioneAvvocatoAdminPage = () => {
    const [pratiche, setPratiche] = useState([]);
    const [el, setEl] = useState(null);
    const [scelta, setScelta] = useState('');
    const [nota, setNota] = useState('');
    const ricarica = () => supervisioniAvvocato().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) { praticheAperte().then(setPratiche).catch(() => {}); ricarica(); } }, []);
    const invia = async () => {
        const e = await chiediSupervisione(scelta, nota);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Richiesta inviata all’avvocato.'); setScelta(''); setNota(''); ricarica();
    };
    return (
        <div className="space-y-4">
            <Helmet><title>Supervisione dell’avvocato - CRIA</title></Helmet>
            <IntestazionePagina titolo="Supervisione dell’avvocato" sottotitolo="Chiedi all’avvocato di supervisionare una pratica in morosità e leggi il suo parere." />
            {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Funziona nel sistema reale.</CardContent></Card> : (
                <>
                    <Card><CardContent className="py-4 flex flex-wrap gap-2 items-center">
                        <select className="text-sm border border-border rounded-lg px-3 py-2 bg-background" value={scelta} onChange={e => setScelta(e.target.value)}>
                            <option value="">Scegli la pratica</option>
                            {pratiche.map(p => <option key={p.id} value={p.id}>{p.codice} · € {Number(p.importo || 0).toLocaleString('it-IT')}</option>)}
                        </select>
                        <Input className="w-72" placeholder="Nota per l’avvocato (facoltativa)" value={nota} onChange={e => setNota(e.target.value)} />
                        <Button size="sm" disabled={!scelta} onClick={invia}>Chiedi supervisione</Button>
                    </CardContent></Card>
                    {(el || []).map(s => (
                        <div key={s.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1">
                            <span className="font-medium">{s.pratica}</span>
                            <span className={s.parereIl ? 'text-green-700' : 'text-muted-foreground'}>{s.parereIl ? 'Parere ricevuto' : 'In attesa del parere'}</span>
                            {s.parere && <span>{s.parere}</span>}
                        </div>
                    ))}
                </>
            )}
        </div>
    );
};

export default SupervisioneAvvocatoAdminPage;
