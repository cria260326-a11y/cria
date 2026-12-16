import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { Link } from 'react-router-dom';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { riepilogoAgenzia } from '@/lib/agenzieFonte';

const eur = (n) => `€ ${Number(n || 0).toLocaleString('it-IT')}`;

const Dato = ({ titolo, valore }) => (
    <Card><CardContent className="py-5"><p className="text-sm text-muted-foreground">{titolo}</p><p className="text-2xl font-semibold mt-1">{valore}</p></CardContent></Card>
);

const AgenziaDashboard = () => {
    const [r, setR] = useState(null);
    useEffect(() => { if (!MODO_DEMO) riepilogoAgenzia().then(setR).catch(() => setR(null)); }, []);
    return (
        <div className="space-y-6">
            <Helmet><title>Area agenzia - CRIA</title></Helmet>
            <IntestazionePagina titolo={r?.nome || 'Area agenzia'} sottotitolo="I tuoi clienti, i contratti conclusi e i compensi." />
            {MODO_DEMO || !r ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I dati dell’agenzia si vedono nel sistema reale, con la convenzione attiva.</CardContent></Card>
            ) : (
                <>
                    <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
                        <Dato titolo="Clienti" valore={r.clienti} />
                        <Dato titolo="Contratti inseriti" valore={r.contratti} />
                        <Dato titolo="Contratti conclusi" valore={r.conclusi} />
                        <Dato titolo="Compensi maturati" valore={eur(r.maturati)} />
                        <Dato titolo="Compensi pagati" valore={eur(r.pagati)} />
                        <Dato titolo="Abbonamento fino al" valore={r.abbonamentoFino ? new Date(r.abbonamentoFino).toLocaleDateString('it-IT') : '—'} />
                    </div>
                    <Button asChild><Link to="/dashboard/agenzia/contratti">Inserisci cliente e contratto</Link></Button>
                </>
            )}
        </div>
    );
};

export default AgenziaDashboard;
