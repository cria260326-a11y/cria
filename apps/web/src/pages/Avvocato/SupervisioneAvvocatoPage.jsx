import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { supervisioniAvvocato, darePareri } from '@/lib/avvocatoFonte';

const Riga = ({ s, fatto }) => {
    const [parere, setParere] = useState('');
    const invia = async () => { const e = await darePareri(s.id, parere); if (!e.ok) return toast.error(e.messaggio); toast.success('Parere inviato.'); fatto(); };
    return (
        <Card><CardContent className="py-4 space-y-2 text-sm">
            <div className="flex flex-wrap gap-x-4 gap-y-1">
                <span className="font-medium">{s.pratica}</span><span>{s.mesi} mesi · € {Number(s.importo || 0).toLocaleString('it-IT')}</span>
                <span className="text-muted-foreground">richiesta da {s.richiestaDa || 'credit manager'} il {new Date(s.richiesta).toLocaleDateString('it-IT')}</span>
            </div>
            {s.nota && <div className="text-muted-foreground">{s.nota}</div>}
            {s.parereIl ? <div><span className="font-medium">Parere:</span> {s.parere}</div> : (
                <div className="flex gap-2"><Input placeholder="Il tuo parere" value={parere} onChange={e => setParere(e.target.value)} /><Button size="sm" onClick={invia}>Invia parere</Button></div>
            )}
        </CardContent></Card>
    );
};

const SupervisioneAvvocatoPage = () => {
    const [el, setEl] = useState(null);
    const ricarica = () => supervisioniAvvocato().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    return (
        <div className="space-y-4">
            <Helmet><title>Supervisione - CRIA</title></Helmet>
            <IntestazionePagina titolo="Supervisione" sottotitolo="Le pratiche in morosità per cui il credit manager chiede il tuo parere." />
            {MODO_DEMO && <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Le richieste appaiono nel sistema reale.</CardContent></Card>}
            {!MODO_DEMO && el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuna richiesta.</CardContent></Card>}
            {(el || []).map(s => <Riga key={s.id} s={s} fatto={ricarica} />)}
        </div>
    );
};

export default SupervisioneAvvocatoPage;
