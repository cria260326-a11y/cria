import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { Link } from 'react-router-dom';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { riepilogoAvvocato } from '@/lib/avvocatoFonte';

const eur = (n) => `€ ${Number(n || 0).toLocaleString('it-IT')}`;
const Voce = ({ titolo, valore, a }) => (
    <Link to={a}><Card className="hover:border-primary/40 transition-colors"><CardContent className="py-5">
        <div className="text-2xl font-semibold">{valore}</div><div className="text-sm text-muted-foreground">{titolo}</div>
    </CardContent></Card></Link>
);

const AvvocatoDashboard = () => {
    const [r, setR] = useState(null);
    useEffect(() => { if (!MODO_DEMO) riepilogoAvvocato().then(setR).catch(() => setR({})); }, []);
    return (
        <div className="space-y-6">
            <Helmet><title>Panoramica avvocato - CRIA</title></Helmet>
            <IntestazionePagina titolo="Panoramica" sottotitolo="I tuoi sfratti, i compensi e le pratiche da supervisionare." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I dati appaiono nel sistema reale.</CardContent></Card>
            ) : (
                <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
                    <Voce titolo="Sfratti aperti" valore={r ? (r.sfrattiAperti ?? 0) : '…'} a="/dashboard/avvocato/sfratti" />
                    <Voce titolo="Sfratti chiusi" valore={r ? (r.sfrattiChiusi ?? 0) : '…'} a="/dashboard/avvocato/sfratti" />
                    <Voce titolo="Da supervisionare" valore={r ? (r.supervisioniAperte ?? 0) : '…'} a="/dashboard/avvocato/supervisione" />
                    <Voce titolo="Compensi da incassare" valore={r ? eur(r.compensiMaturati) : '…'} a="/dashboard/avvocato/compensi" />
                    <Voce titolo="Compensi pagati" valore={r ? eur(r.compensiPagati) : '…'} a="/dashboard/avvocato/compensi" />
                </div>
            )}
        </div>
    );
};

export default AvvocatoDashboard;
