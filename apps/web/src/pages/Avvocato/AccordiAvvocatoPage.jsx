import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { accordiAvvocato } from '@/lib/avvocatoFonte';

const eur = (n) => `€ ${Number(n || 0).toLocaleString('it-IT')}`;

const AccordiAvvocatoPage = () => {
    const [el, setEl] = useState(null);
    useEffect(() => { if (!MODO_DEMO) accordiAvvocato().then(setEl).catch(() => setEl([])); }, []);
    return (
        <div className="space-y-4">
            <Helmet><title>Accordi di rientro - CRIA</title></Helmet>
            <IntestazionePagina titolo="Accordi di rientro" sottotitolo="In sola lettura: la gestione resta alla Contabilità." />
            {MODO_DEMO && <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Gli accordi appaiono nel sistema reale.</CardContent></Card>}
            {!MODO_DEMO && el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun accordo.</CardContent></Card>}
            {(el || []).map(a => (
                <div key={a.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1">
                    <span className="font-medium">{a.pratica}</span><span>{a.stato}</span><span>{eur(a.importo)} in {a.rate} rate</span>
                    {a.primaScadenza && <span className="text-muted-foreground">prima scadenza {new Date(a.primaScadenza).toLocaleDateString('it-IT')}</span>}
                </div>
            ))}
        </div>
    );
};

export default AccordiAvvocatoPage;
