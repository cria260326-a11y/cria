import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { PRODOTTI } from '@/data/catalogo';
import { contrattiAgenzia, catenaContratto, registraContratto } from '@/lib/agenzieFonte';

const CODICI = Object.keys(PRODOTTI).filter(c => !['P0', 'P6', 'P7'].includes(c));
const VUOTO = { nome: '', cognome: '', email: '', telefono: '', prodotto: CODICI[0] || '', valore: '', controfirma: false };
const EVENTO = { inserito: 'Inserito dall’agenzia', controfirmato: 'Controfirmato dall’agenzia', preso_in_carico: 'Preso in carico da CRIA', incassato: 'Incasso registrato da CRIA' };
const eur = (n) => `€ ${Number(n || 0).toLocaleString('it-IT')}`;

const Riga = ({ c }) => {
    const [catena, setCatena] = useState(null);
    const apri = () => (catena ? setCatena(null) : catenaContratto(c.token).then(setCatena).catch(() => setCatena([])));
    return (
        <div className="border border-border rounded-lg p-3 text-sm space-y-2">
            <div className="flex flex-wrap items-center gap-x-4 gap-y-1">
                <span className="font-mono text-xs">{c.token}</span>
                <span>{c.cliente}</span>
                <span className="text-muted-foreground">{c.prodotto} · {new Date(c.data).toLocaleDateString('it-IT')}</span>
                <span className={c.concluso ? 'text-green-700' : 'text-muted-foreground'}>{c.concluso ? 'Concluso' : 'In attesa di incasso'}</span>
                {c.compenso > 0 && <span>Compenso {eur(c.compenso)} ({c.compensoStato})</span>}
                <button type="button" className="ml-auto text-primary underline" onClick={apri}>{catena ? 'Chiudi' : 'Catena'}</button>
            </div>
            {catena && (
                <ul className="space-y-1 text-muted-foreground">
                    {catena.map((e, i) => <li key={i}>{new Date(e.il).toLocaleString('it-IT')} · {EVENTO[e.evento] || e.evento}{e.da ? ` · ${e.da}` : ''}</li>)}
                </ul>
            )}
        </div>
    );
};

const AgenziaContrattiPage = () => {
    const [elenco, setElenco] = useState(null);
    const [f, setF] = useState(VUOTO);
    const [invio, setInvio] = useState(false);
    const ricarica = () => contrattiAgenzia().then(setElenco).catch(() => setElenco([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const imposta = (k) => (e) => setF({ ...f, [k]: e.target.value });
    const invia = async () => {
        setInvio(true);
        const e = await registraContratto(f);
        setInvio(false);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success(`Registrato. Token ${e.token}`);
        setF(VUOTO); ricarica();
    };
    return (
        <div className="space-y-6">
            <Helmet><title>Clienti e contratti - CRIA</title></Helmet>
            <IntestazionePagina titolo="Clienti e contratti" sottotitolo="Inserisci il cliente e il contratto insieme. Ogni contratto riceve un token che ne segue il percorso." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">L’inserimento funziona nel sistema reale, con la convenzione attiva.</CardContent></Card>
            ) : (
                <>
                    <Card>
                        <CardHeader className="pb-3"><CardTitle className="text-base">Nuovo cliente e contratto</CardTitle></CardHeader>
                        <CardContent className="space-y-3">
                            <div className="grid gap-3 sm:grid-cols-2">
                                <Input placeholder="Nome" value={f.nome} onChange={imposta('nome')} />
                                <Input placeholder="Cognome" value={f.cognome} onChange={imposta('cognome')} />
                                <Input placeholder="Email" value={f.email} onChange={imposta('email')} />
                                <Input placeholder="Telefono" value={f.telefono} onChange={imposta('telefono')} />
                                <select className="text-sm border border-border rounded-lg px-3 py-2 bg-background" value={f.prodotto} onChange={imposta('prodotto')}>
                                    {CODICI.map(c => <option key={c} value={c}>{c} · {PRODOTTI[c].nome}</option>)}
                                </select>
                                <Input placeholder="Valore annuo € (facoltativo)" inputMode="decimal" value={f.valore} onChange={imposta('valore')} />
                            </div>
                            <label className="flex items-start gap-2 text-sm">
                                <input type="checkbox" className="mt-1" checked={f.controfirma} onChange={e => setF({ ...f, controfirma: e.target.checked })} />
                                <span>Controfirmo il contratto come agenzia. Data, ora e firmatario vengono registrati.</span>
                            </label>
                            <Button size="sm" disabled={invio} onClick={invia}>Registra</Button>
                        </CardContent>
                    </Card>
                    {elenco && elenco.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun contratto ancora.</CardContent></Card>}
                    <div className="space-y-2">{(elenco || []).map(c => <Riga key={c.id} c={c} />)}</div>
                </>
            )}
        </div>
    );
};

export default AgenziaContrattiPage;
