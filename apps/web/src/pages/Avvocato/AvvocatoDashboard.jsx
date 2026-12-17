import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { Link } from 'react-router-dom';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { riepilogoAvvocato, documentiLegali, praticheExtra } from '@/lib/avvocatoFonte';

const eur = (n) => `€ ${Number(n || 0).toLocaleString('it-IT')}`;
const Voce = ({ titolo, valore, a }) => (
    <Link to={a}><Card className="hover:border-primary/40 transition-colors"><CardContent className="py-5">
        <div className="text-2xl font-semibold">{valore}</div><div className="text-sm text-muted-foreground">{titolo}</div>
    </CardContent></Card></Link>
);

const AvvocatoDashboard = () => {
    const [r, setR] = useState(null);
    const [docs, setDocs] = useState(null);
    const [extra, setExtra] = useState(null);
    useEffect(() => {
        if (MODO_DEMO) return;
        riepilogoAvvocato().then(setR).catch(() => setR({}));
        documentiLegali().then(l => setDocs(l.filter(d => !d.parereIl).length)).catch(() => setDocs(0));
        praticheExtra().then(l => setExtra(l.filter(x => !x.chiusaIl).length)).catch(() => setExtra(0));
    }, []);
    return (
        <div className="space-y-6">
            <Helmet><title>Panoramica avvocato - CRIA</title></Helmet>
            <IntestazionePagina titolo="Panoramica" sottotitolo="Documenti da esaminare, pratiche rosse, gialle ed extra, e i compensi." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I dati appaiono nel sistema reale.</CardContent></Card>
            ) : (
                <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
                    <Voce titolo="Documenti da esaminare" valore={docs ?? '…'} a="/dashboard/avvocato/documenti" />
                    <Voce titolo="Pratiche rosse aperte" valore={r ? (r.sfrattiAperti ?? 0) : '…'} a="/dashboard/avvocato/sfratti" />
                    <Voce titolo="Pratiche gialle da supervisionare" valore={r ? (r.supervisioniAperte ?? 0) : '…'} a="/dashboard/avvocato/gialle" />
                    <Voce titolo="Pratiche evase" valore={r ? (r.sfrattiChiusi ?? 0) : '…'} a="/dashboard/avvocato/evase" />
                    <Voce titolo="Pratiche extra aperte" valore={extra ?? '…'} a="/dashboard/avvocato/extra" />
                    <Voce titolo="Compensi da incassare" valore={r ? eur(r.compensiMaturati) : '…'} a="/dashboard/avvocato/compensi" />
                    <Voce titolo="Compensi pagati" valore={r ? eur(r.compensiPagati) : '…'} a="/dashboard/avvocato/compensi" />
                </div>
            )}
        </div>
    );
};

export default AvvocatoDashboard;
