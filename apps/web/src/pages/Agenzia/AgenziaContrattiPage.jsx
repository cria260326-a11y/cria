import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { contrattiAgenzia, catenaContratto, clientiAgenzia, registraCliente } from '@/lib/agenzieFonte';

const VUOTO = { tipo: 'fisica', nome: '', cognome: '', ragione: '', piva: '', email: '', telefono: '' };
const EVENTO = { inserito: 'Contratto nato dall’acquisto del cliente', controfirmato: 'Controfirmato dall’agenzia', preso_in_carico: 'Preso in carico da CRIA', incassato: 'Incasso registrato da CRIA' };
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
    const [clienti, setClienti] = useState(null);
    const [f, setF] = useState(VUOTO);
    const [invio, setInvio] = useState(false);
    const ricarica = () => {
        contrattiAgenzia().then(setElenco).catch(() => setElenco([]));
        clientiAgenzia().then(setClienti).catch(() => setClienti([]));
    };
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const imposta = (k) => (e) => setF({ ...f, [k]: e.target.value });
    const invia = async () => {
        setInvio(true);
        const e = await registraCliente(f);
        setInvio(false);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Cliente inserito. Digli di iscriversi a CRIA con questa email.');
        setF(VUOTO); ricarica();
    };
    return (
        <div className="space-y-6">
            <Helmet><title>Clienti e contratti - CRIA</title></Helmet>
            <IntestazionePagina titolo="Clienti e contratti" sottotitolo="Inserisci i dati del cliente come all’iscrizione. Quando lui si iscrive con la stessa email e acquista il prodotto, il contratto è tuo e riceve un token che ne segue il percorso." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">L’inserimento funziona nel sistema reale, con la convenzione attiva.</CardContent></Card>
            ) : (
                <>
                    <Card>
                        <CardHeader className="pb-3"><CardTitle className="text-base">Nuovo cliente</CardTitle></CardHeader>
                        <CardContent className="space-y-3">
                            <div className="flex gap-4 text-sm">
                                {[['fisica', 'Privato'], ['giuridica', 'Società']].map(([v, t]) => (
                                    <label key={v} className="flex items-center gap-2"><input type="radio" checked={f.tipo === v} onChange={() => setF({ ...f, tipo: v })} />{t}</label>
                                ))}
                            </div>
                            <div className="grid gap-3 sm:grid-cols-2">
                                {f.tipo === 'giuridica' ? (
                                    <>
                                        <Input placeholder="Ragione sociale" value={f.ragione} onChange={imposta('ragione')} />
                                        <Input placeholder="Partita IVA" inputMode="numeric" value={f.piva} onChange={imposta('piva')} />
                                    </>
                                ) : (
                                    <>
                                        <Input placeholder="Nome" value={f.nome} onChange={imposta('nome')} />
                                        <Input placeholder="Cognome" value={f.cognome} onChange={imposta('cognome')} />
                                    </>
                                )}
                                <Input placeholder="Email" type="email" value={f.email} onChange={imposta('email')} />
                                <Input placeholder="Telefono" value={f.telefono} onChange={imposta('telefono')} />
                            </div>
                            <Button size="sm" disabled={invio} onClick={invia}>Inserisci cliente</Button>
                        </CardContent>
                    </Card>
                    {clienti && clienti.length > 0 && (
                        <Card>
                            <CardHeader className="pb-3"><CardTitle className="text-base">I tuoi clienti</CardTitle></CardHeader>
                            <CardContent className="space-y-1 text-sm">
                                {clienti.map(c => <div key={c.id} className="flex flex-wrap gap-x-4"><span>{c.nome}</span><span className="text-muted-foreground">{c.email}</span><span className="text-muted-foreground">{c.contratti} contratti</span></div>)}
                            </CardContent>
                        </Card>
                    )}
                    {elenco && elenco.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun contratto ancora: nascono quando i tuoi clienti acquistano un prodotto.</CardContent></Card>}
                    <div className="space-y-2">{(elenco || []).map(c => <Riga key={c.id} c={c} />)}</div>
                </>
            )}
        </div>
    );
};

export default AgenziaContrattiPage;
