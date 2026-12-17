import React, { useEffect, useMemo, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { classeSelect } from '@/components/admin/garanzia/stati';
import { MODO_DEMO } from '@/lib/supabase';
import {
    dipendenti, turni, aggiungiTurno, eliminaTurno, assenze, registraAssenza, decidiAssenza, oreMese,
    ASSENZE, dataIt, primoDelMese,
} from '@/lib/personaleFonte';

const iso = (d) => d.toISOString().slice(0, 10);
const lunedi = (d) => { const x = new Date(d); x.setHours(12, 0, 0, 0); x.setDate(x.getDate() - ((x.getDay() + 6) % 7)); return x; };
const GIORNI = ['Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab', 'Dom'];

const TurniPage = () => {
    const [lun, setLun] = useState(() => lunedi(new Date()));
    const [dip, setDip] = useState([]);
    const [tr, setTr] = useState([]);
    const [as, setAs] = useState([]);
    const [ore, setOre] = useState([]);
    const [t, setT] = useState({ dipendenteId: '', giorno: iso(new Date()), inizio: '09:00', fine: '18:00' });
    const [a, setA] = useState({ dipendenteId: '', tipo: 'ferie', dal: iso(new Date()), al: iso(new Date()) });
    const dal = iso(lun); const al = iso(new Date(lun.getTime() + 6 * 86400000));
    const mese = primoDelMese(lun);
    const carica = () => {
        dipendenti().then(setDip).catch(() => setDip([]));
        turni(dal, al).then(setTr).catch(() => setTr([]));
        assenze().then(setAs).catch(() => setAs([]));
        oreMese(mese).then(setOre).catch(() => setOre([]));
    };
    useEffect(() => { if (!MODO_DEMO) carica(); }, [dal]);
    const inForza = useMemo(() => dip.filter(d => !d.cessatoIl), [dip]);
    const nome = (id) => { const d = dip.find(x => x.id === id); return d ? `${d.cognome} ${d.nome}` : '—'; };
    const giorni = GIORNI.map((g, i) => { const d = new Date(lun.getTime() + i * 86400000); return { g, iso: iso(d), n: d.getDate() }; });
    const aggiungi = async () => {
        const e = await aggiungiTurno(t);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Turno aggiunto.'); carica();
    };
    const registra = async () => {
        const e = await registraAssenza(a);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Richiesta registrata.'); carica();
    };
    const decidi = async (id, esito) => {
        const e = await decidiAssenza(id, esito);
        if (!e.ok) return toast.error(e.messaggio);
        carica();
    };
    return (
        <div className="space-y-4 max-w-5xl">
            <Helmet><title>Turni e presenze - CRIA</title></Helmet>
            <IntestazionePagina titolo="Turni e presenze" sottotitolo="Il calendario della settimana, ferie, permessi e malattie con approvazione, e le ore del mese." />
            {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I turni appaiono nel sistema reale.</CardContent></Card> : (<>
                <div className="flex items-center gap-2 text-sm">
                    <Button size="sm" variant="outline" onClick={() => setLun(new Date(lun.getTime() - 7 * 86400000))}>← Prima</Button>
                    <span className="font-medium">Settimana dal {dataIt(dal)} al {dataIt(al)}</span>
                    <Button size="sm" variant="outline" onClick={() => setLun(new Date(lun.getTime() + 7 * 86400000))}>Dopo →</Button>
                </div>
                <Card><CardContent className="py-4 overflow-x-auto">
                    <table className="w-full text-sm min-w-[40rem]">
                        <thead><tr className="text-left text-muted-foreground">
                            <th className="py-1 pr-2 font-normal">Dipendente</th>
                            {giorni.map(g => <th key={g.iso} className="py-1 px-1 font-normal">{g.g} {g.n}</th>)}
                        </tr></thead>
                        <tbody>
                            {inForza.map(d => (
                                <tr key={d.id} className="border-t align-top">
                                    <td className="py-2 pr-2 font-medium whitespace-nowrap">{d.cognome} {d.nome}</td>
                                    {giorni.map(g => {
                                        const ass = as.find(x => x.dipendenteId === d.id && x.stato === 'approvata' && g.iso >= x.dal && g.iso <= x.al);
                                        return (
                                            <td key={g.iso} className="py-2 px-1">
                                                {ass ? <span className="text-muted-foreground">{ASSENZE[ass.tipo]}</span>
                                                    : tr.filter(x => x.dipendenteId === d.id && x.giorno === g.iso).map(x => (
                                                        <div key={x.id} className="whitespace-nowrap">{x.inizio}–{x.fine}{' '}
                                                            <button className="text-xs text-muted-foreground underline" onClick={async () => { const e = await eliminaTurno(x.id); if (!e.ok) toast.error(e.messaggio); carica(); }} aria-label="Togli il turno">togli</button>
                                                        </div>))}
                                            </td>
                                        );
                                    })}
                                </tr>
                            ))}
                            {inForza.length === 0 && <tr><td colSpan={8} className="py-6 text-center text-muted-foreground">Prima registra i dipendenti.</td></tr>}
                        </tbody>
                    </table>
                </CardContent></Card>
                <Card><CardContent className="py-4 space-y-3 text-sm">
                    <p className="font-medium">Aggiungi un turno</p>
                    <div className="grid sm:grid-cols-4 gap-2">
                        <select className={classeSelect} value={t.dipendenteId} onChange={e => setT({ ...t, dipendenteId: e.target.value })} aria-label="Dipendente">
                            <option value="">Dipendente…</option>
                            {inForza.map(d => <option key={d.id} value={d.id}>{d.cognome} {d.nome}</option>)}
                        </select>
                        <Input type="date" value={t.giorno} onChange={e => setT({ ...t, giorno: e.target.value })} aria-label="Giorno" />
                        <Input type="time" value={t.inizio} onChange={e => setT({ ...t, inizio: e.target.value })} aria-label="Inizio" />
                        <Input type="time" value={t.fine} onChange={e => setT({ ...t, fine: e.target.value })} aria-label="Fine" />
                    </div>
                    <Button size="sm" onClick={aggiungi} disabled={!t.dipendenteId}>Aggiungi il turno</Button>
                </CardContent></Card>
                <Card><CardContent className="py-4 space-y-3 text-sm">
                    <p className="font-medium">Ferie, permessi, malattia</p>
                    <div className="grid sm:grid-cols-4 gap-2">
                        <select className={classeSelect} value={a.dipendenteId} onChange={e => setA({ ...a, dipendenteId: e.target.value })} aria-label="Dipendente">
                            <option value="">Dipendente…</option>
                            {inForza.map(d => <option key={d.id} value={d.id}>{d.cognome} {d.nome}</option>)}
                        </select>
                        <select className={classeSelect} value={a.tipo} onChange={e => setA({ ...a, tipo: e.target.value })} aria-label="Tipo">
                            {Object.entries(ASSENZE).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                        </select>
                        <Input type="date" value={a.dal} onChange={e => setA({ ...a, dal: e.target.value })} aria-label="Dal" />
                        <Input type="date" value={a.al} onChange={e => setA({ ...a, al: e.target.value })} aria-label="Al" />
                    </div>
                    <Button size="sm" onClick={registra} disabled={!a.dipendenteId}>Registra la richiesta</Button>
                    {as.map(x => (
                        <div key={x.id} className="flex flex-wrap items-center gap-x-3 gap-y-1 border-t pt-2">
                            <span className="font-medium">{nome(x.dipendenteId)}</span>
                            <span>{ASSENZE[x.tipo]} dal {dataIt(x.dal)} al {dataIt(x.al)}</span>
                            {x.stato === 'richiesta' ? (<>
                                <Button size="sm" onClick={() => decidi(x.id, 'approvata')}>Approva</Button>
                                <Button size="sm" variant="outline" onClick={() => decidi(x.id, 'rifiutata')}>Rifiuta</Button>
                            </>) : <span className="text-muted-foreground">{x.stato === 'approvata' ? 'Approvata' : 'Rifiutata'}</span>}
                        </div>
                    ))}
                </CardContent></Card>
                <Card><CardContent className="py-4 text-sm space-y-1">
                    <p className="font-medium">Ore del mese ({dataIt(mese).slice(3)})</p>
                    {ore.length === 0 && <p className="text-muted-foreground">Nessun turno registrato.</p>}
                    {ore.map(o => <p key={o.dipendenteId}>{nome(o.dipendenteId)}: <span className="font-medium">{Number(o.ore).toLocaleString('it-IT')} ore</span></p>)}
                </CardContent></Card>
            </>)}
        </div>
    );
};
export default TurniPage;
