import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { PRODOTTI } from '@/data/catalogo';
import { leggiCompensi, salvaCompenso, assegnaCommerciale } from '@/lib/commercialeFonte';

// ═════════════════════════════════════════════════════════════════════════════
// COMPENSI DEI COMMERCIALI — lo imposta l'amministratore (db/schema/65).
// Ogni commerciale può avere uno stipendio mensile, delle provvigioni o entrambi.
// Le provvigioni si impostano prodotto per prodotto: una percentuale su quanto CRIA
// incassa con la vendita, oppure un importo fisso per vendita.
// ═════════════════════════════════════════════════════════════════════════════

const selettore = 'text-sm border border-border rounded-lg px-3 py-2 bg-background';
const CODICI = Object.keys(PRODOTTI).filter(c => c !== 'P0');

const Scheda = ({ c, ricarica }) => {
    const [stipendio, setStipendio] = useState(c.stipendio ?? '');
    const [regole, setRegole] = useState(c.regole || {});
    const imposta = (codice, campo, valore) => setRegole(r => {
        const x = { ...(r[codice] || { tipo: '', valore: '' }), [campo]: valore };
        const { [codice]: _tolta, ...resto } = r;
        return x.tipo ? { ...resto, [codice]: x } : resto;
    });
    const salva = async () => {
        const pulite = {};
        for (const [codice, r] of Object.entries(regole)) {
            const v = Number(String(r.valore).replace(',', '.'));
            if (r.tipo && Number.isFinite(v) && v >= 0) pulite[codice] = { tipo: r.tipo, valore: v };
        }
        const s = String(stipendio).trim() === '' ? null : Number(String(stipendio).replace(',', '.'));
        if (s !== null && !(s >= 0)) return toast.error('Lo stipendio non è valido.');
        const esito = await salvaCompenso(c.id, s, pulite);
        if (!esito.ok) return toast.error(esito.messaggio);
        toast.success('Compenso salvato.');
        ricarica();
    };
    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="text-base">{c.nome || 'Commerciale'} <span className="text-xs font-normal text-muted-foreground">· codice {c.codice || '—'} · {c.clienti} clienti · provvigioni da pagare € {Number(c.maturate || 0).toLocaleString('it-IT')} · pagate € {Number(c.pagate || 0).toLocaleString('it-IT')}</span></CardTitle>
            </CardHeader>
            <CardContent className="space-y-4">
                <label className="text-sm space-y-1 block max-w-xs">
                    <span className="text-muted-foreground">Stipendio mensile € (vuoto = nessuno)</span>
                    <Input inputMode="decimal" value={stipendio} onChange={e => setStipendio(e.target.value)} />
                </label>
                <div className="space-y-2">
                    <p className="text-sm text-muted-foreground">Provvigione per prodotto venduto</p>
                    {CODICI.map(codice => {
                        const r = regole[codice] || { tipo: '', valore: '' };
                        return (
                            <div key={codice} className="flex flex-wrap items-center gap-2 text-sm">
                                <span className="w-44 truncate">{codice} · {PRODOTTI[codice].nome}</span>
                                <select className={selettore} value={r.tipo} onChange={e => imposta(codice, 'tipo', e.target.value)}>
                                    <option value="">Nessuna</option>
                                    <option value="percentuale">Percentuale su quanto incassa CRIA</option>
                                    <option value="fisso">Importo fisso per vendita</option>
                                </select>
                                {r.tipo && (
                                    <span className="flex items-center gap-1">
                                        <Input className="w-24" inputMode="decimal" value={r.valore} onChange={e => imposta(codice, 'valore', e.target.value)} />
                                        {r.tipo === 'percentuale' ? '%' : '€'}
                                    </span>
                                )}
                            </div>
                        );
                    })}
                </div>
                <Button size="sm" onClick={salva}>Salva</Button>
            </CardContent>
        </Card>
    );
};

const CompensiCommercialiPage = () => {
    const [elenco, setElenco] = useState(null);
    const [cliente, setCliente] = useState('');
    const [commerciale, setCommerciale] = useState('');
    const [motivo, setMotivo] = useState('');
    const ricarica = () => leggiCompensi().then(setElenco).catch(() => setElenco([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);

    const assegna = async () => {
        if (!cliente.trim() || !commerciale) return toast.error('Indica l’email del cliente e il commerciale.');
        const esito = await assegnaCommerciale(cliente.trim(), commerciale, motivo);
        if (!esito.ok) return toast.error(esito.messaggio);
        toast.success('Cliente assegnato.');
        setCliente(''); setMotivo('');
        ricarica();
    };

    return (
        <div className="space-y-6">
            <Helmet><title>Compensi commerciali - CRIA</title></Helmet>
            <IntestazionePagina titolo="Compensi dei commerciali" sottotitolo="Il team commerciale: stipendio, provvigioni o entrambi, persona per persona. La provvigione matura da sola a ogni vendita. Lo impostano l’amministratore e il Responsabile Commerciale." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Qui si impostano i compensi dei commerciali veri: la pagina lavora sul database, non sulla prova.</CardContent></Card>
            ) : elenco === null ? null : (
                <>
                    {elenco.length === 0 && <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Non ci sono ancora commerciali: si creano dal reparto Commerciale.</CardContent></Card>}
                    {elenco.map(c => <Scheda key={c.id} c={c} ricarica={ricarica} />)}
                    {elenco.length > 0 && (
                        <Card>
                            <CardHeader className="pb-3"><CardTitle className="text-base">Assegna o correggi un cliente</CardTitle></CardHeader>
                            <CardContent className="space-y-3">
                                <p className="text-sm text-muted-foreground">Il cliente di solito arriva da solo con il codice referente. Qui lo si assegna o lo si sposta a mano: il motivo resta registrato.</p>
                                <div className="grid gap-3 sm:grid-cols-3">
                                    <Input placeholder="Email del cliente" value={cliente} onChange={e => setCliente(e.target.value)} />
                                    <select className={selettore} value={commerciale} onChange={e => setCommerciale(e.target.value)}>
                                        <option value="">Commerciale…</option>
                                        {elenco.map(c => <option key={c.id} value={c.id}>{c.nome}</option>)}
                                    </select>
                                    <Input placeholder="Motivo" value={motivo} onChange={e => setMotivo(e.target.value)} />
                                </div>
                                <Button size="sm" onClick={assegna}>Assegna</Button>
                            </CardContent>
                        </Card>
                    )}
                </>
            )}
        </div>
    );
};

export default CompensiCommercialiPage;
