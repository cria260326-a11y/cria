import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { classeSelect } from '@/components/admin/garanzia/stati';
import { MODO_DEMO } from '@/lib/supabase';
import { evaseAvvocato } from '@/lib/avvocatoFonte';
import { ESITI_SFRATTO } from '@/data/garanzia';
import { ESITI_EXTRA, CONTROPARTI } from '@/components/avvocato/PraticheExtra';

const ETICHETTE = { ...ESITI_SFRATTO, ...ESITI_EXTRA };
const dataIt = (d) => (d ? new Date(d).toLocaleDateString('it-IT') : '');

const PraticheEvasePage = () => {
    const [el, setEl] = useState(null);
    const [filtro, setFiltro] = useState('');
    useEffect(() => { if (!MODO_DEMO) evaseAvvocato().then(setEl).catch(() => setEl([])); }, []);
    const lista = (el || []).filter(r => !filtro || r.esito === filtro);
    return (
        <div className="space-y-4 max-w-3xl">
            <Helmet><title>Pratiche evase - CRIA</title></Helmet>
            <IntestazionePagina titolo="Pratiche evase" sottotitolo="Le pratiche chiuse, con come sono finite." />
            {MODO_DEMO && <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Le pratiche appaiono nel sistema reale.</CardContent></Card>}
            {!MODO_DEMO && (
                <select className={classeSelect + ' max-w-xs'} value={filtro} onChange={e => setFiltro(e.target.value)} aria-label="Filtra per esito">
                    <option value="">Tutti gli esiti</option>
                    {Object.entries(ETICHETTE).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                </select>
            )}
            {!MODO_DEMO && el && lista.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuna pratica evasa.</CardContent></Card>}
            {lista.map(r => (
                <div key={`${r.tipo}-${r.id}`} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1">
                    <span className="font-medium">{r.titolo}</span>
                    <span>{r.tipo === 'extra' ? `Extra · ${CONTROPARTI[r.controparteTipo]} ${r.controparte}` : `Morosità · € ${Number(r.importo || 0).toLocaleString('it-IT')}`}</span>
                    <span>{ETICHETTE[r.esito] || r.esito}</span>
                    <span className="text-muted-foreground">chiusa il {dataIt(r.chiusaIl)}</span>
                </div>
            ))}
        </div>
    );
};
export default PraticheEvasePage;
