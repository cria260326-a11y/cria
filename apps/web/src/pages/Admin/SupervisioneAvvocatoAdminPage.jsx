import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { praticheAperte, chiediSupervisione, assegnaSupervisione, supervisioniAvvocato, useAvvocati } from '@/lib/avvocatoFonte';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { haFunzione } from '@/data/operatori';

const SupervisioneAvvocatoAdminPage = () => {
    const [pratiche, setPratiche] = useState([]);
    const [el, setEl] = useState(null);
    const [scelta, setScelta] = useState('');
    const [nota, setNota] = useState('');
    // Fase H: l'avvocato lo sceglie il responsabile legale (o l'admin). Chi chiede senza sceglierlo lascia la richiesta «da assegnare».
    const { operatore } = useOperatoreAttivo();
    const sceglie = haFunzione(operatore, 'admin', 'resp_legale');
    const avvocati = useAvvocati();
    const [avvocato, setAvvocato] = useState('');
    const [assegna, setAssegna] = useState({});
    const ricarica = () => supervisioniAvvocato().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) { praticheAperte().then(setPratiche).catch(() => {}); ricarica(); } }, []);
    const invia = async () => {
        const e = await chiediSupervisione(scelta, nota, sceglie ? avvocato : null);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success(avvocato ? 'Richiesta inviata all’avvocato.' : 'Richiesta inviata: l’avvocato lo sceglie il responsabile legale.'); setScelta(''); setNota(''); setAvvocato(''); ricarica();
    };
    const assegnaA = async (id) => {
        const e = await assegnaSupervisione(id, assegna[id]);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Supervisione assegnata.'); ricarica();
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
                        {sceglie && (
                            <select aria-label="Avvocato" className="text-sm border border-border rounded-lg px-3 py-2 bg-background" value={avvocato} onChange={e => setAvvocato(e.target.value)}>
                                <option value="">Avvocato: da assegnare</option>
                                {avvocati.map(a => <option key={a.codice} value={a.codice}>Avv. {a.nome}</option>)}
                            </select>
                        )}
                        <Input className="w-72" placeholder="Nota per l’avvocato (facoltativa)" value={nota} onChange={e => setNota(e.target.value)} />
                        <Button size="sm" disabled={!scelta} onClick={invia}>Chiedi supervisione</Button>
                    </CardContent></Card>
                    {(el || []).map(s => (
                        <div key={s.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1">
                            <span className="font-medium">{s.pratica}</span>
                            <span>{s.avvocato ? `Avv. ${s.avvocato}` : <span className="text-amber-700">Avvocato da assegnare</span>}</span>
                            <span className={s.parereIl ? 'text-green-700' : 'text-muted-foreground'}>{s.parereIl ? 'Parere ricevuto' : 'In attesa del parere'}</span>
                            {sceglie && !s.avvocatoId && !s.parereIl && (
                                <span className="flex items-center gap-2">
                                    <select aria-label="Assegna a" className="text-sm border border-border rounded-lg px-2 py-1 bg-background" value={assegna[s.id] || ''} onChange={e => setAssegna(a => ({ ...a, [s.id]: e.target.value }))}>
                                        <option value="">Scegli l’avvocato…</option>
                                        {avvocati.map(a => <option key={a.codice} value={a.codice}>Avv. {a.nome}</option>)}
                                    </select>
                                    <Button size="sm" variant="outline" disabled={!assegna[s.id]} onClick={() => assegnaA(s.id)}>Assegna</Button>
                                </span>
                            )}
                            {s.parere && <span>{s.parere}</span>}
                        </div>
                    ))}
                </>
            )}
        </div>
    );
};

export default SupervisioneAvvocatoAdminPage;
