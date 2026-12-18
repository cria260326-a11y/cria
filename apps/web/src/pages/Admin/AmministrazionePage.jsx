import React, { useState } from 'react';
import { Helmet } from 'react-helmet';
import { useParams, Navigate } from 'react-router-dom';
import { toast } from 'sonner';
import { Plus, ArrowRight, Download } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { useVistaDoppia } from '@/lib/vistaDoppia';
import SelettoreVista from '@/components/aree/SelettoreVista';
import { useAmministrazione, righeDel, prossimoPasso, avanza, aggiungi, puoScrivere } from '@/lib/amministrazioneDemo';
import { REGISTRI } from '@/data/amministrazione';
import { fmtData } from '@/lib/formato';
import { OGGI } from '@/data/datiDemo';
import { funzioniDi } from '@/data/operatori';

const selettore = 'text-sm border border-border rounded-lg px-3 py-2 bg-background max-w-full';

const valoreCella = (campo, riga) => {
    const v = riga[campo.k];
    if (v == null || v === '') return '—';
    if (campo.scelte) return campo.scelte.find(([k]) => k === v)?.[1] || v;
    if (campo.data) return fmtData(v);
    if (campo.numero) return Number(v).toLocaleString('it-IT', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    return v;
};

const AmministrazionePage = () => {
    const { registro } = useParams();
    const def = REGISTRI[registro];
    const vd = useVistaDoppia();
    const { operatore } = vd;
    const stato = useAmministrazione();
    const [nuovo, setNuovo] = useState({});
    const [aperto, setAperto] = useState(false);
    if (!def) return <Navigate to="/dashboard/admin/amministrazione/fatture" replace />;
    const righe = righeDel(stato, registro);
    const scrive = funzioniDi(operatore).some(puoScrivere);

    const salva = () => {
        const vuoto = def.campi.find(c => !nuovo[c.k] && !c.data);
        if (vuoto) return toast.error(`Manca: ${vuoto.etichetta.toLowerCase()}`);
        const valori = { ...nuovo };
        def.campi.forEach(c => { if (c.scelte && !valori[c.k]) valori[c.k] = c.scelte[0][0]; if (c.numero) valori[c.k] = Number(String(valori[c.k]).replace(',', '.')); });
        const esito = aggiungi(registro, valori, operatore);
        (esito.ok ? toast.success : toast.error)(esito.messaggio);
        if (esito.ok) { setNuovo({}); setAperto(false); }
    };

    const esporta = () => {
        const testa = def.campi.map(c => c.etichetta).concat('Stato');
        const corpo = righe.map(r => def.campi.map(c => valoreCella(c, r)).concat(def.flusso(r).find(([k]) => k === r.stato)?.[1] || r.stato));
        const csv = [testa, ...corpo].map(l => l.map(x => `"${String(x).replace(/"/g, '""')}"`).join(';')).join('\n');
        const a = document.createElement('a');
        a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' }));
        a.download = `${registro}.csv`;
        a.click();
    };

    return (
        <div className="space-y-6">
            <Helmet><title>{def.titolo} · Amministrazione</title></Helmet>
            <IntestazionePagina
                titolo={def.titolo}
                sottotitolo={def.sottotitolo}
                azioni={<>
                    <Button variant="outline" size="sm" onClick={esporta}><Download className="w-4 h-4 mr-1.5" /> Esporta</Button>
                    {scrive && <Button size="sm" onClick={() => setAperto(a => !a)}><Plus className="w-4 h-4 mr-1.5" /> Aggiungi</Button>}
                </>}
            />
            <SelettoreVista v={vd} />
            <p className="text-xs text-muted-foreground">Compiti del mansionario: {def.compiti}.</p>

            {aperto && (
                <Card>
                    <CardHeader className="pb-3"><CardTitle className="text-base">Nuovo</CardTitle></CardHeader>
                    <CardContent className="space-y-3">
                        <div className="grid gap-3 sm:grid-cols-2">
                            {def.campi.map(c => (
                                <label key={c.k} className="text-sm space-y-1 block">
                                    <span className="text-muted-foreground">{c.etichetta}</span>
                                    {c.scelte ? (
                                        <select className={`${selettore} w-full`} value={nuovo[c.k] || c.scelte[0][0]} onChange={e => setNuovo(n => ({ ...n, [c.k]: e.target.value }))}>
                                            {c.scelte.map(([k, e]) => <option key={k} value={k}>{e}</option>)}
                                        </select>
                                    ) : (
                                        <Input type={c.data ? 'date' : 'text'} inputMode={c.numero ? 'decimal' : undefined} value={nuovo[c.k] || ''} onChange={e => setNuovo(n => ({ ...n, [c.k]: e.target.value }))} />
                                    )}
                                </label>
                            ))}
                        </div>
                        <Button size="sm" onClick={salva}>Salva</Button>
                    </CardContent>
                </Card>
            )}

            <Card>
                <CardContent className="p-0 overflow-x-auto">
                    <table className="w-full text-sm">
                        <thead>
                            <tr className="border-b border-border text-left text-xs text-muted-foreground">
                                {def.campi.map(c => <th key={c.k} className="px-4 py-3 font-medium">{c.etichetta}</th>)}
                                <th className="px-4 py-3 font-medium">Stato</th>
                                <th className="px-4 py-3" />
                            </tr>
                        </thead>
                        <tbody>
                            {righe.map(r => {
                                const passo = prossimoPasso(registro, r, operatore);
                                const nome = def.flusso(r).find(([k]) => k === r.stato)?.[1] || r.stato;
                                const inScadenza = r.scadenza && r.scadenza <= OGGI.slice(0, 8) + '31' && r.scadenza >= OGGI && r.stato !== 'chiuso' && r.stato !== 'disdetto';
                                return (
                                    <tr key={r.id} className="border-b border-border last:border-0">
                                        {def.campi.map(c => <td key={c.k} className="px-4 py-3">{valoreCella(c, r)}</td>)}
                                        <td className="px-4 py-3">
                                            <span className="inline-flex rounded-full bg-muted px-2.5 py-0.5 text-xs font-medium">{nome}</span>
                                            {inScadenza && <span className="ml-2 text-xs text-amber-700">scade presto</span>}
                                        </td>
                                        <td className="px-4 py-3 text-right whitespace-nowrap">
                                            {passo && (passo.puo
                                                ? <Button variant="outline" size="sm" onClick={() => { const e = avanza(registro, r, operatore); (e.ok ? toast.success : toast.error)(e.messaggio); }}>{passo.etichetta} <ArrowRight className="w-3.5 h-3.5 ml-1.5" /></Button>
                                                : <span className="text-xs text-muted-foreground">{passo.perche}</span>)}
                                        </td>
                                    </tr>
                                );
                            })}
                        </tbody>
                    </table>
                </CardContent>
            </Card>
        </div>
    );
};

export default AmministrazionePage;
