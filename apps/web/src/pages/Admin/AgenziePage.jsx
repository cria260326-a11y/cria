import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { PRODOTTI } from '@/data/catalogo';
import { leggiAgenzie, proponiAgenzia, decidiAgenzia, impostaAgenzia } from '@/lib/agenzieFonte';
import { leggiCompensi } from '@/lib/commercialeFonte';

// Agenzie convenzionate (P6): il commerciale propone, il Responsabile Commerciale approva e imposta
// il compenso per contratto concluso e la scadenza dell'abbonamento (db/schema/67).

const selettore = 'text-sm border border-border rounded-lg px-3 py-2 bg-background';
const CODICI = Object.keys(PRODOTTI).filter(c => !['P0', 'P6', 'P7'].includes(c));
const STATO = { proposta: 'In attesa di approvazione', attiva: 'Convenzionata', sospesa: 'Sospesa', respinta: 'Respinta' };

const Scheda = ({ a, gestore, commerciali, ricarica }) => {
    const [regole, setRegole] = useState(a.regole || {});
    const [commerciale, setCommerciale] = useState(a.commerciale || '');
    const [fino, setFino] = useState(a.abbonamentoFino || '');
    const imposta = (codice, campo, valore) => setRegole(r => {
        const x = { ...(r[codice] || { tipo: '', valore: '' }), [campo]: valore };
        const { [codice]: _t, ...resto } = r;
        return x.tipo ? { ...resto, [codice]: x } : resto;
    });
    const decidi = async (d) => {
        const e = await decidiAgenzia(a.id, d);
        e.ok ? (toast.success('Fatto.'), ricarica()) : toast.error(e.messaggio);
    };
    const salva = async () => {
        const pulite = {};
        for (const [c, r] of Object.entries(regole)) {
            const v = Number(String(r.valore).replace(',', '.'));
            if (r.tipo && Number.isFinite(v) && v >= 0) pulite[c] = { tipo: r.tipo, valore: v };
        }
        const e = await impostaAgenzia(a.id, pulite, commerciale, fino);
        e.ok ? (toast.success('Salvato.'), ricarica()) : toast.error(e.messaggio);
    };
    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="text-base">{a.nome} <span className="text-xs font-normal text-muted-foreground">· {a.citta || '—'} · {STATO[a.stato]}{a.contratti ? ` · ${a.contratti} contratti` : ''}</span></CardTitle>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
                {a.email && <p className="text-muted-foreground">{a.email}</p>}
                {a.note && <p>{a.note}</p>}
                {gestore && a.stato === 'proposta' && (
                    <div className="flex gap-2"><Button size="sm" onClick={() => decidi('attiva')}>Approva</Button><Button size="sm" variant="outline" onClick={() => decidi('respinta')}>Respingi</Button></div>
                )}
                {gestore && a.stato !== 'proposta' && a.stato !== 'respinta' && (
                    <>
                        <div className="flex flex-wrap gap-3 items-end">
                            <label className="space-y-1"><span className="text-muted-foreground block">Commerciale che la segue</span>
                                <select className={selettore} value={commerciale} onChange={e => setCommerciale(e.target.value)}>
                                    <option value="">Nessuno</option>
                                    {commerciali.map(c => <option key={c.id} value={c.id}>{c.nome}</option>)}
                                </select></label>
                            <label className="space-y-1"><span className="text-muted-foreground block">Abbonamento fino al</span>
                                <Input type="date" value={fino} onChange={e => setFino(e.target.value)} /></label>
                        </div>
                        <p className="text-muted-foreground">Compenso per contratto concluso</p>
                        {CODICI.map(codice => {
                            const r = regole[codice] || { tipo: '', valore: '' };
                            return (
                                <div key={codice} className="flex flex-wrap items-center gap-2">
                                    <span className="w-44 truncate">{codice} · {PRODOTTI[codice].nome}</span>
                                    <select className={selettore} value={r.tipo} onChange={e => imposta(codice, 'tipo', e.target.value)}>
                                        <option value="">Nessuno</option><option value="percentuale">Percentuale su quanto incassa CRIA</option><option value="fisso">Importo fisso</option>
                                    </select>
                                    {r.tipo && <span className="flex items-center gap-1"><Input className="w-24" inputMode="decimal" value={r.valore} onChange={e => imposta(codice, 'valore', e.target.value)} />{r.tipo === 'percentuale' ? '%' : '€'}</span>}
                                </div>
                            );
                        })}
                        <div className="flex flex-wrap gap-2 items-center">
                            <Button size="sm" onClick={salva}>Salva</Button>
                            {a.stato === 'attiva' ? <Button size="sm" variant="outline" onClick={() => decidi('sospesa')}>Sospendi</Button> : <Button size="sm" variant="outline" onClick={() => decidi('attiva')}>Riattiva</Button>}
                            <span className="text-muted-foreground">Compensi da pagare € {Number(a.maturati).toLocaleString('it-IT')} · pagati € {Number(a.pagati).toLocaleString('it-IT')}</span>
                        </div>
                    </>
                )}
            </CardContent>
        </Card>
    );
};

const AgenziePage = () => {
    const [elenco, setElenco] = useState(null);
    const [commerciali, setCommerciali] = useState([]);
    const [gestore, setGestore] = useState(false);
    const [f, setF] = useState({ nome: '', email: '', citta: '', note: '' });
    const ricarica = () => leggiAgenzie().then(setElenco).catch(() => setElenco([]));
    useEffect(() => {
        if (MODO_DEMO) return;
        ricarica();
        leggiCompensi().then(l => { setCommerciali(l); setGestore(true); }).catch(() => setGestore(false));
    }, []);
    const proponi = async () => {
        const e = await proponiAgenzia(f);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Agenzia proposta.'); setF({ nome: '', email: '', citta: '', note: '' }); ricarica();
    };
    return (
        <div className="space-y-6">
            <Helmet><title>Agenzie convenzionate - CRIA</title></Helmet>
            <IntestazionePagina titolo="Agenzie convenzionate" sottotitolo="Il commerciale propone l’agenzia, il Responsabile Commerciale la approva, imposta il compenso per contratto concluso e l’abbonamento." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Le agenzie vere si gestiscono nel sistema reale: qui in prova non ci sono dati.</CardContent></Card>
            ) : (
                <>
                    <Card>
                        <CardHeader className="pb-3"><CardTitle className="text-base">Proponi una nuova agenzia</CardTitle></CardHeader>
                        <CardContent className="space-y-3">
                            <div className="grid gap-3 sm:grid-cols-3">
                                <Input placeholder="Nome agenzia" value={f.nome} onChange={e => setF({ ...f, nome: e.target.value })} />
                                <Input placeholder="Email" value={f.email} onChange={e => setF({ ...f, email: e.target.value })} />
                                <Input placeholder="Città" value={f.citta} onChange={e => setF({ ...f, citta: e.target.value })} />
                            </div>
                            <Input placeholder="Note" value={f.note} onChange={e => setF({ ...f, note: e.target.value })} />
                            <Button size="sm" onClick={proponi}>Proponi</Button>
                        </CardContent>
                    </Card>
                    {elenco && elenco.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuna agenzia ancora.</CardContent></Card>}
                    {(elenco || []).map(a => <Scheda key={a.id} a={a} gestore={gestore} commerciali={commerciali} ricarica={ricarica} />)}
                </>
            )}
        </div>
    );
};

export default AgenziePage;
