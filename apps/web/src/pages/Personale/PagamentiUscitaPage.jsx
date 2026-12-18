import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { classeSelect } from '@/components/admin/garanzia/stati';
import { MODO_DEMO } from '@/lib/supabase';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import {
    pagamentiUscita, creaPagamentoUscita, approvaPagamentoUscita, rifiutaPagamentoUscita, pagaPagamentoUscita,
    TIPI_USCITA, STATI_USCITA, euro, dataIt,
} from '@/lib/personaleFonte';
import { haFunzione } from '@/data/operatori';

const Nuovo = ({ fatto }) => {
    const [p, setP] = useState({ tipo: 'fornitore', descrizione: '', beneficiario: '', importo: '', scadenza: '' });
    const set = (k) => (e) => setP(x => ({ ...x, [k]: e.target.value }));
    const invia = async () => {
        const e = await creaPagamentoUscita(p);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Messo in coda: lo deve approvare un’altra persona.');
        setP({ tipo: 'fornitore', descrizione: '', beneficiario: '', importo: '', scadenza: '' }); fatto();
    };
    return (
        <Card><CardContent className="py-4 space-y-3 text-sm">
            <p className="font-medium">Nuovo pagamento in uscita</p>
            <div className="grid sm:grid-cols-3 gap-2">
                <select className={classeSelect} value={p.tipo} onChange={set('tipo')} aria-label="Tipo">
                    {Object.entries(TIPI_USCITA).filter(([k]) => k !== 'stipendio').map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                </select>
                <Input value={p.beneficiario} onChange={set('beneficiario')} placeholder="A chi" aria-label="Beneficiario" />
                <Input value={p.descrizione} onChange={set('descrizione')} placeholder="Per che cosa" aria-label="Descrizione" />
                <Input inputMode="decimal" value={p.importo} onChange={set('importo')} placeholder="Importo €" aria-label="Importo" />
                <Input type="date" value={p.scadenza} onChange={set('scadenza')} aria-label="Scadenza" />
            </div>
            <Button size="sm" onClick={invia} disabled={!p.beneficiario.trim() || !p.descrizione.trim() || !p.importo}>Metti in coda</Button>
        </CardContent></Card>
    );
};

const Voce = ({ x, fatto, approva, paga }) => {
    const [motivo, setMotivo] = useState('');
    const [rifiuta, setRifiuta] = useState(false);
    const agisci = async (fn, ok) => { const e = await fn(); if (!e.ok) return toast.error(e.messaggio); toast.success(ok); fatto(); };
    return (
        <Card><CardContent className="py-3 text-sm space-y-2">
            <div className="flex flex-wrap items-baseline gap-x-3 gap-y-1">
                <span className="font-medium">{x.beneficiario}</span>
                <span>{TIPI_USCITA[x.tipo]} · {x.descrizione}</span>
                <span className="font-medium">{euro(x.importo)}</span>
                {x.scadenza && <span className="text-muted-foreground">entro il {dataIt(x.scadenza)}</span>}
                <span className="text-muted-foreground">{STATI_USCITA[x.stato]}</span>
            </div>
            <p className="text-muted-foreground">
                {x.creatoDa ? `messo in coda da ${x.creatoDa}` : ''}{x.approvatoDa ? ` · ${x.stato === 'rifiutato' ? 'rifiutato' : 'approvato'} da ${x.approvatoDa} il ${dataIt(x.approvatoIl)}` : ''}
                {x.pagatoDa ? ` · pagato da ${x.pagatoDa} il ${dataIt(x.pagatoIl)}` : ''}
            </p>
            {x.motivoRifiuto && <p>Motivo: {x.motivoRifiuto}</p>}
            {approva && x.stato === 'da_approvare' && (
                <div className="space-y-2">
                    <div className="flex gap-2">
                        <Button size="sm" onClick={() => agisci(() => approvaPagamentoUscita(x.id), 'Approvato.')}>Approva</Button>
                        <Button size="sm" variant="outline" onClick={() => setRifiuta(!rifiuta)}>Rifiuta</Button>
                    </div>
                    {rifiuta && (
                        <div className="flex gap-2">
                            <Input value={motivo} onChange={e => setMotivo(e.target.value)} placeholder="Perché" aria-label="Motivo del rifiuto" />
                            <Button size="sm" variant="outline" disabled={motivo.trim().length < 5} onClick={() => agisci(() => rifiutaPagamentoUscita(x.id, motivo), 'Rifiutato.')}>Conferma</Button>
                        </div>
                    )}
                </div>
            )}
            {paga && x.stato === 'approvato' && <Button size="sm" onClick={() => agisci(() => pagaPagamentoUscita(x.id), 'Segnato come pagato.')}>Segna come pagato (bonifico fatto)</Button>}
        </CardContent></Card>
    );
};

// Gestisce (crea, approva): Responsabile amministrativo e admin. Segna pagato: Tesoreria e admin.
const PagamentiUscitaPage = () => {
    const { operatore } = useOperatoreAttivo();
    const puoGestire = haFunzione(operatore, 'admin', 'resp_amministrativo');
    const puoPagare = haFunzione(operatore, 'admin', 'tesoreria');
    const [el, setEl] = useState(null);
    const ricarica = () => pagamentiUscita().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const gruppi = [['da_approvare', 'Da approvare'], ['approvato', 'Approvati: da pagare'], ['pagato', 'Pagati'], ['rifiutato', 'Rifiutati']];
    return (
        <div className="space-y-4 max-w-4xl">
            <Helmet><title>Pagamenti in uscita - CRIA</title></Helmet>
            <IntestazionePagina titolo="Pagamenti in uscita" sottotitolo="Stipendi, fornitori, provvigioni e compensi in un’unica coda. Chi approva non è chi ha messo in coda; li segna pagati la Tesoreria dopo il bonifico in banca." />
            {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I pagamenti appaiono nel sistema reale.</CardContent></Card> : (<>
                {puoGestire && <Nuovo fatto={ricarica} />}
                {el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun pagamento in coda.</CardContent></Card>}
                {gruppi.map(([stato, titolo]) => {
                    const v = (el || []).filter(x => x.stato === stato);
                    return v.length ? (
                        <div key={stato} className="space-y-2">
                            <p className="text-xs uppercase tracking-wide text-muted-foreground pt-2">{titolo} · {v.length}</p>
                            {v.map(x => <Voce key={x.id} x={x} fatto={ricarica} approva={puoGestire} paga={puoPagare} />)}
                        </div>
                    ) : null;
                })}
            </>)}
        </div>
    );
};
export default PagamentiUscitaPage;
