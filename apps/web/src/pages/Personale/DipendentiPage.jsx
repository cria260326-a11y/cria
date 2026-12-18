import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { classeSelect } from '@/components/admin/garanzia/stati';
import { MODO_DEMO } from '@/lib/supabase';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { dipendenti, salvaDipendente, cessaDipendente, documentiDipendente, caricaDocumentoDipendente, urlDocumentoDipendente, togliDocumentoDipendente, CONTRATTI, euro, dataIt } from '@/lib/personaleFonte';
import { haFunzione } from '@/data/operatori';

const VUOTO = { id: null, nome: '', cognome: '', ruolo: '', contratto: 'indeterminato', assuntoIl: '', lordo: '', trattenutePerc: '', note: '' };

const Modulo = ({ iniziale, fatto, annulla }) => {
    const [d, setD] = useState(iniziale);
    const set = (k) => (e) => setD(x => ({ ...x, [k]: e.target.value }));
    const salva = async () => {
        const e = await salvaDipendente(d);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Dipendente salvato.'); fatto();
    };
    return (
        <Card><CardContent className="py-4 space-y-3 text-sm">
            <p className="font-medium">{d.id ? 'Modifica la scheda' : 'Nuovo dipendente'}</p>
            <div className="grid sm:grid-cols-2 gap-2">
                <Input value={d.nome} onChange={set('nome')} placeholder="Nome" aria-label="Nome" />
                <Input value={d.cognome} onChange={set('cognome')} placeholder="Cognome" aria-label="Cognome" />
                <Input value={d.ruolo} onChange={set('ruolo')} placeholder="Ruolo in azienda" aria-label="Ruolo in azienda" />
                <select className={classeSelect} value={d.contratto} onChange={set('contratto')} aria-label="Tipo di contratto">
                    {Object.entries(CONTRATTI).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                </select>
                <label className="space-y-1"><span className="text-xs text-muted-foreground">Data di assunzione</span>
                    <Input type="date" value={d.assuntoIl || ''} onChange={set('assuntoIl')} /></label>
                <div className="grid grid-cols-2 gap-2">
                    <label className="space-y-1"><span className="text-xs text-muted-foreground">Lordo mensile €</span>
                        <Input inputMode="decimal" value={d.lordo} onChange={set('lordo')} /></label>
                    <label className="space-y-1"><span className="text-xs text-muted-foreground">Trattenute %</span>
                        <Input inputMode="decimal" value={d.trattenutePerc} onChange={set('trattenutePerc')} /></label>
                </div>
            </div>
            <Textarea rows={2} value={d.note || ''} onChange={set('note')} placeholder="Note" aria-label="Note" />
            <div className="flex gap-2">
                <Button size="sm" onClick={salva} disabled={!d.nome.trim() || !d.cognome.trim()}>Salva</Button>
                <Button size="sm" variant="outline" onClick={annulla}>Annulla</Button>
            </div>
        </CardContent></Card>
    );
};

const Allegati = ({ d, puoAgire }) => {
    const [el, setEl] = useState(null);
    const [titolo, setTitolo] = useState('');
    const [file, setFile] = useState(null);
    const ricarica = () => documentiDipendente(d.id).then(setEl).catch(() => setEl([]));
    useEffect(() => { ricarica(); }, [d.id]);
    const carica = async () => {
        const e = await caricaDocumentoDipendente(d.id, file, titolo);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Documento caricato.'); setTitolo(''); setFile(null); ricarica();
    };
    const apri = async (x) => { const u = await urlDocumentoDipendente(x.percorso); if (u) window.open(u, '_blank', 'noopener'); else toast.error('Non riesco ad aprirlo.'); };
    const togli = async (x) => { const e = await togliDocumentoDipendente(x.id); if (!e.ok) return toast.error(e.messaggio); ricarica(); };
    return (
        <div className="border-t pt-3 space-y-2">
            <p className="font-medium">Documenti</p>
            {el && el.length === 0 && <p className="text-muted-foreground">Nessun documento.</p>}
            {(el || []).map(x => (
                <div key={x.id} className="flex flex-wrap gap-x-3 items-baseline">
                    <button className="underline" onClick={() => apri(x)}>{x.titolo}</button>
                    <span className="text-muted-foreground">{x.nomeFile} · {dataIt(x.il)}</span>
                    {puoAgire && <button className="text-xs text-muted-foreground underline" onClick={() => togli(x)}>togli</button>}
                </div>
            ))}
            {puoAgire && (
                <div className="flex flex-wrap gap-2 items-center">
                    <Input className="max-w-[16rem]" value={titolo} onChange={e => setTitolo(e.target.value)} placeholder="Titolo (es. Contratto firmato)" aria-label="Titolo del documento" />
                    <input type="file" accept="application/pdf,image/jpeg,image/png" onChange={e => setFile(e.target.files?.[0] || null)} aria-label="File" />
                    <Button size="sm" onClick={carica} disabled={!titolo.trim() || !file}>Carica</Button>
                </div>
            )}
        </div>
    );
};

const DipendentiPage = () => {
    const { operatore } = useOperatoreAttivo();
    const puoAgire = haFunzione(operatore, 'admin', 'resp_amministrativo');
    const [el, setEl] = useState(null);
    const [modulo, setModulo] = useState(null);
    const ricarica = () => dipendenti().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const cessa = async (d) => {
        const e = await cessaDipendente(d.id, new Date().toISOString().slice(0, 10));
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Rapporto concluso da oggi.'); ricarica();
    };
    const costo = (el || []).filter(d => !d.cessatoIl).reduce((s, d) => s + Number(d.lordo || 0), 0);
    return (
        <div className="space-y-4 max-w-4xl">
            <Helmet><title>Dipendenti - CRIA</title></Helmet>
            <IntestazionePagina titolo="Dipendenti" sottotitolo="Chi lavora in CRIA: ruolo, contratto e stipendio mensile. Gli importi li vedono solo Responsabile amministrativo e Tesoreria." />
            {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I dipendenti appaiono nel sistema reale.</CardContent></Card> : (<>
                {!puoAgire ? null : modulo ? <Modulo iniziale={modulo} fatto={() => { setModulo(null); ricarica(); }} annulla={() => setModulo(null)} />
                    : <div><Button size="sm" onClick={() => setModulo(VUOTO)}>Nuovo dipendente</Button></div>}
                {el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun dipendente registrato.</CardContent></Card>}
                {el && el.length > 0 && <p className="text-sm text-muted-foreground">Costo lordo mensile di chi è in forza: <span className="font-medium text-foreground">{euro(costo)}</span></p>}
                {(el || []).map(d => (
                    <Card key={d.id}><CardContent className="py-4 space-y-1 text-sm">
                        <div className="flex flex-wrap gap-x-3 gap-y-1 items-baseline">
                            <span className="font-medium">{d.cognome} {d.nome}</span>
                            {d.ruolo && <span>{d.ruolo}</span>}
                            <span className="text-muted-foreground">{CONTRATTI[d.contratto]}{d.assuntoIl ? ` · dal ${dataIt(d.assuntoIl)}` : ''}</span>
                            {d.cessatoIl && <span className="font-medium">Concluso il {dataIt(d.cessatoIl)}</span>}
                        </div>
                        <p>Lordo {euro(d.lordo)} · trattenute {Number(d.trattenutePerc)}% · netto {euro(d.lordo * (1 - d.trattenutePerc / 100))}</p>
                        {d.note && <p className="text-muted-foreground">{d.note}</p>}
                        <Allegati d={d} puoAgire={puoAgire} />
                        {puoAgire && !d.cessatoIl && (
                            <div className="flex gap-2 pt-2">
                                <Button size="sm" variant="outline" onClick={() => setModulo({ ...VUOTO, ...d, lordo: String(d.lordo), trattenutePerc: String(d.trattenutePerc), ruolo: d.ruolo || '' })}>Modifica</Button>
                                <Button size="sm" variant="outline" onClick={() => cessa(d)}>Concludi il rapporto</Button>
                            </div>
                        )}
                    </CardContent></Card>
                ))}
            </>)}
        </div>
    );
};
export default DipendentiPage;
