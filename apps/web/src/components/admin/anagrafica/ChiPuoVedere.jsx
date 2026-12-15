import React, { useEffect, useState } from 'react';
import { ShieldCheck } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Link } from 'react-router-dom';
import { FUNZIONI } from '@/data/operatori';
import { DATI, LIVELLI, chiPuoVedere } from '@/lib/visibilitaFonte';

// «Chi può vedere questo cliente»: le regole di visibilità attive adesso, con i nomi.
// Lo vedono il super admin, il DPO e il Responsabile Clienti. Il super admin vede sempre tutto.
const nomeDato = (k) => DATI.find(d => d.chiave === k)?.etichetta || k;

const ChiPuoVedere = ({ personaId }) => {
    const [righe, setRighe] = useState(null);
    const [errore, setErrore] = useState(false);

    useEffect(() => {
        let vivo = true;
        setRighe(null); setErrore(false);
        chiPuoVedere(personaId).then(r => vivo && setRighe(r)).catch(() => vivo && setErrore(true));
        return () => { vivo = false; };
    }, [personaId]);

    return (
        <Card>
            <CardHeader className="pb-2">
                <CardTitle className="text-base flex items-center gap-2"><ShieldCheck className="w-4 h-4" /> Chi può vedere questo cliente</CardTitle>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
                <p className="text-xs text-muted-foreground">Il super admin vede sempre tutto. Le regole le decide il super admin con l’approvazione del DPO (<Link to="/dashboard/admin/visibilita" className="underline">Visibilità e accessi</Link>).</p>
                {errore && <p className="text-muted-foreground">Non riesco a leggere le regole.</p>}
                {righe === null && !errore && <p className="text-muted-foreground">Leggo le regole…</p>}
                {righe && righe.length === 0 && <p className="text-muted-foreground">Oltre al super admin, nessuno.</p>}
                {righe && DATI.map(d => {
                    const di = righe.filter(r => r.dato === d.chiave);
                    if (di.length === 0) return null;
                    return (
                        <div key={d.chiave} className="space-y-1.5">
                            <p className="font-medium">{nomeDato(d.chiave)}</p>
                            <ul className="space-y-1">
                                {di.map(r => (
                                    <li key={r.funzione} className="flex flex-wrap gap-x-2 text-muted-foreground">
                                        <span className="text-foreground">{FUNZIONI[r.funzione]?.etichetta || r.funzione}</span>
                                        <span>· {LIVELLI[r.livello]?.etichetta.toLowerCase()}</span>
                                        <span>{r.nomi ? `· ${r.nomi}` : r.livello.startsWith('tutto') ? '' : '· nessuna assegnata'}</span>
                                    </li>
                                ))}
                            </ul>
                        </div>
                    );
                })}
            </CardContent>
        </Card>
    );
};

export default ChiPuoVedere;
