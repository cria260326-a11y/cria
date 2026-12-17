import React, { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { FileText } from 'lucide-react';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { classeSelect } from '@/components/admin/garanzia/stati';
import { MODO_DEMO } from '@/lib/supabase';
import { documentiLegali, caricaDocumentoLegale, urlDocumentoLegale, parereDocumento, elencoAvvocati } from '@/lib/avvocatoFonte';

const TIPI = { contratto: 'Contratto', convenzione: 'Convenzione', altro: 'Altro' };
const dataIt = (d) => (d ? new Date(d).toLocaleDateString('it-IT') : '');

const Parere = ({ d, fatto }) => {
    const [motivo, setMotivo] = useState('');
    const dai = async (parere) => {
        const e = await parereDocumento(d.id, parere, motivo);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Parere registrato.'); fatto();
    };
    return (
        <div className="space-y-2 border-t pt-3">
            <Textarea rows={2} value={motivo} onChange={e => setMotivo(e.target.value)} placeholder="Che cosa va modificato (obbligatorio se non è ok)" aria-label="Motivo del parere" />
            <div className="flex gap-2">
                <Button size="sm" onClick={() => dai('ok')}>Va bene così</Button>
                <Button size="sm" variant="outline" onClick={() => dai('da_modificare')}>Da modificare</Button>
            </div>
        </div>
    );
};

const Carica = ({ fatto }) => {
    const [titolo, setTitolo] = useState('');
    const [tipo, setTipo] = useState('contratto');
    const [avvocato, setAvvocato] = useState('');
    const [avvocati, setAvvocati] = useState([]);
    const [file, setFile] = useState(null);
    useEffect(() => { elencoAvvocati().then(setAvvocati).catch(() => setAvvocati([])); }, []);
    const invia = async () => {
        const e = await caricaDocumentoLegale(file, { titolo, tipo, avvocato });
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Documento caricato: l’avvocato lo vede.'); setTitolo(''); setFile(null); fatto();
    };
    return (
        <Card><CardContent className="py-4 space-y-3 text-sm">
            <p className="font-medium">Carica un documento da far esaminare</p>
            <div className="grid sm:grid-cols-3 gap-2">
                <Input value={titolo} onChange={e => setTitolo(e.target.value)} placeholder="Titolo (es. Convenzione agenzia Rossi)" aria-label="Titolo" />
                <select className={classeSelect} value={tipo} onChange={e => setTipo(e.target.value)} aria-label="Tipo">
                    {Object.entries(TIPI).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                </select>
                <select className={classeSelect} value={avvocato} onChange={e => setAvvocato(e.target.value)} aria-label="Avvocato">
                    <option value="">A tutti gli avvocati</option>
                    {avvocati.map(a => <option key={a.id} value={a.id}>{a.nome}</option>)}
                </select>
            </div>
            <div className="flex flex-wrap items-center gap-2">
                <input type="file" onChange={e => setFile(e.target.files?.[0] || null)} aria-label="File" />
                <Button size="sm" onClick={invia} disabled={!file || !titolo.trim()}>Carica</Button>
            </div>
        </CardContent></Card>
    );
};

// Contratti, convenzioni e altri documenti: li carica l'ufficio, li esamina l'avvocato con un parere.
const DocumentiLegali = ({ ufficio = false }) => {
    const [el, setEl] = useState(null);
    const ricarica = () => documentiLegali().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const apri = async (d) => { const u = await urlDocumentoLegale(d.percorso); if (u) window.open(u, '_blank', 'noopener'); else toast.error('Il file non si apre: riprova.'); };
    if (MODO_DEMO) return <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">I documenti appaiono nel sistema reale.</CardContent></Card>;
    return (
        <div className="space-y-3">
            {ufficio && <Carica fatto={ricarica} />}
            {el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessun documento.</CardContent></Card>}
            {(el || []).map(d => (
                <Card key={d.id}><CardContent className="py-4 space-y-2 text-sm">
                    <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
                        <FileText className="w-4 h-4" />
                        <span className="font-medium">{d.titolo}</span>
                        <span className="text-muted-foreground">{TIPI[d.tipo]} · caricato da {d.caricatoDa || 'Amministrazione'} il {dataIt(d.il)}</span>
                        <button type="button" className="text-primary underline" onClick={() => apri(d)}>Apri {d.nomeFile}</button>
                    </div>
                    {d.parereIl
                        ? <div><span className="font-medium">{d.parere === 'ok' ? 'Parere: va bene così' : 'Parere: da modificare'}</span> · {d.parereDa} il {dataIt(d.parereIl)}{d.motivo ? ` — ${d.motivo}` : ''}</div>
                        : <div className="text-muted-foreground">In attesa del parere dell’avvocato.</div>}
                    {!ufficio && !d.parereIl && <Parere d={d} fatto={ricarica} />}
                </CardContent></Card>
            ))}
        </div>
    );
};

export default DocumentiLegali;
