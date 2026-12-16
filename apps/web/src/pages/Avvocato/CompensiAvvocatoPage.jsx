import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { compensiAvvocato } from '@/lib/avvocatoFonte';

const STATO = { maturato: 'Maturato', in_pagamento: 'In pagamento', pagato: 'Pagato' };
const eur = (n) => `€ ${Number(n || 0).toLocaleString('it-IT')}`;

const CompensiAvvocatoPage = () => {
    const [el, setEl] = useState(null);
    useEffect(() => { if (!MODO_DEMO) compensiAvvocato().then(setEl).catch(() => setEl([])); }, []);
    return (
        <div className="space-y-4">
            <Helmet><title>Compensi - CRIA</title></Helmet>
            <IntestazionePagina titolo="Compensi" sottotitolo="I compensi dei casi che ti sono stati affidati." />
            {MODO_DEMO && <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I compensi appaiono nel sistema reale.</CardContent></Card>}
            {!MODO_DEMO && el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun compenso registrato.</CardContent></Card>}
            {(el || []).map(c => (
                <div key={c.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1">
                    <span className="font-medium">{c.riferimento || 'Caso'}</span><span>{eur(c.importo)}</span>
                    <span className={c.stato === 'pagato' ? 'text-green-700' : 'text-muted-foreground'}>{STATO[c.stato]}</span>
                    <span className="text-muted-foreground">{new Date(c.pagato || c.maturato).toLocaleDateString('it-IT')}</span>
                </div>
            ))}
        </div>
    );
};

export default CompensiAvvocatoPage;
