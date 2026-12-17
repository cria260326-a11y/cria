import React from 'react';
import { Helmet } from 'react-helmet';
import { Link } from 'react-router-dom';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import SemaforoPratica from '@/components/admin/garanzia/SemaforoPratica';
import { useGaranzia, useRegistroColori } from '@/lib/garanziaDemo';
import { fmtData } from '@/lib/formato';

// Il registro delle correzioni al colore della pratica: chi, quando, prima e dopo, e perché.
const RegistroColoriPage = () => {
    const registro = useRegistroColori();
    const { pratiche } = useGaranzia();
    const dove = (id) => pratiche.find(p => p.id === id);
    const quando = (iso) => {
        const d = new Date(iso);
        return Number.isNaN(d.getTime()) ? '—' : `${fmtData(String(iso).slice(0, 10))} alle ${d.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' })}`;
    };

    return (
        <>
            <Helmet><title>Registro dei colori - CRIA</title></Helmet>
            <div className="space-y-6">
                <IntestazionePagina
                    titolo="Registro delle correzioni ai colori"
                    sottotitolo="Ogni volta che il gestore pratiche o il credit manager corregge il colore di una pratica, resta qui con il nome, il momento e il motivo."
                />
                <Card>
                    <CardContent className="p-0">
                        {registro === null && <p className="py-12 text-center text-sm text-muted-foreground">Il registro non è disponibile per il tuo ruolo.</p>}
                        {registro && registro.length === 0 && <p className="py-12 text-center text-sm text-muted-foreground">Nessuna correzione: i colori si sono calcolati da soli.</p>}
                        {registro && registro.length > 0 && (
                            <ul className="divide-y divide-border">
                                {registro.map(r => {
                                    const p = dove(r.pratica);
                                    return (
                                        <li key={r.id} className="p-4 space-y-1.5">
                                            <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-sm">
                                                <span className="font-semibold text-foreground">{r.chi || '—'}</span>
                                                <span className="text-xs text-muted-foreground">{quando(r.il)}</span>
                                                <span className="inline-flex items-center gap-1.5"><SemaforoPratica colore={r.daColore} /> → <SemaforoPratica colore={r.aColore} /></span>
                                                {p && <Link className="text-xs text-primary underline" to={`/dashboard/admin/morosita/${p.id}`}>{p.contratto.immobile.indirizzo}</Link>}
                                            </div>
                                            <p className="text-sm text-foreground">Motivo: {r.motivo}</p>
                                        </li>
                                    );
                                })}
                            </ul>
                        )}
                    </CardContent>
                </Card>
            </div>
        </>
    );
};

export default RegistroColoriPage;
