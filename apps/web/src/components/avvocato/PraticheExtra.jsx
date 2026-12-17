import React, { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { classeSelect } from '@/components/admin/garanzia/stati';
import { MODO_DEMO } from '@/lib/supabase';
import { praticheExtra, apriPraticaExtra, aggiornaPraticaExtra, elencoAvvocati } from '@/lib/avvocatoFonte';

export const CONTROPARTI = { cliente: 'Cliente', fornitore: 'Fornitore', dipendente: 'Dipendente', commerciale: 'Commerciale', agenzia: 'Agenzia' };
export const ESITI_EXTRA = { risolta: 'Risolta', transazione: 'Accordo transattivo', archiviata: 'Archiviata' };
const dataIt = (d) => (d ? new Date(d).toLocaleDateString('it-IT') : '');

const Apri = ({ fatto }) => {
    const [c, setC] = useState({ titolo: '', tipo: 'cliente', nome: '', descrizione: '', avvocato: '' });
    const [avvocati, setAvvocati] = useState([]);
    useEffect(() => { elencoAvvocati().then(setAvvocati).catch(() => setAvvocati([])); }, []);
    const set = (k) => (e) => setC(x => ({ ...x, [k]: e.target.value }));
    const invia = async () => {
        const e = await apriPraticaExtra(c);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Pratica aperta.'); setC({ titolo: '', tipo: 'cliente', nome: '', descrizione: '', avvocato: '' }); fatto();
    };
    return (
        <Card><CardContent className="py-4 space-y-3 text-sm">
            <p className="font-medium">Apri una pratica extra</p>
            <div className="grid sm:grid-cols-2 gap-2">
                <Input value={c.titolo} onChange={set('titolo')} placeholder="Titolo (es. Contestazione fattura)" aria-label="Titolo" />
                <Input value={c.nome} onChange={set('nome')} placeholder="Nome della controparte" aria-label="Controparte" />
                <select className={classeSelect} value={c.tipo} onChange={set('tipo')} aria-label="Tipo di controparte">
                    {Object.entries(CONTROPARTI).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                </select>
                <select className={classeSelect} value={c.avvocato} onChange={set('avvocato')} aria-label="Avvocato">
                    <option value="">Da assegnare</option>
                    {avvocati.map(a => <option key={a.id} value={a.id}>{a.nome}</option>)}
                </select>
            </div>
            <Textarea rows={2} value={c.descrizione} onChange={set('descrizione')} placeholder="Di che cosa si tratta" aria-label="Descrizione" />
            <Button size="sm" onClick={invia} disabled={!c.titolo.trim() || !c.nome.trim()}>Apri la pratica</Button>
        </CardContent></Card>
    );
};

const Scheda = ({ x, fatto, puoAgire }) => {
    const [nota, setNota] = useState('');
    const [esito, setEsito] = useState('');
    const salva = async (chiudi) => {
        const e = await aggiornaPraticaExtra(x.id, nota, chiudi ? (esito || 'risolta') : null);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success(chiudi ? 'Pratica chiusa.' : 'Nota registrata.'); setNota(''); fatto();
    };
    return (
        <Card><CardContent className="py-4 space-y-2 text-sm">
            <div className="flex flex-wrap gap-x-3 gap-y-1">
                <span className="font-medium">{x.titolo}</span>
                <span>{CONTROPARTI[x.controparteTipo]}: {x.controparte}</span>
                <span className="text-muted-foreground">aperta da {x.apertaDa} il {dataIt(x.apertaIl)} · {x.avvocato ? `avvocato ${x.avvocato}` : 'da assegnare'}</span>
            </div>
            {x.descrizione && <p className="text-muted-foreground">{x.descrizione}</p>}
            {(x.note || []).map((n, i) => <p key={i}><span className="text-muted-foreground">{dataIt(n.il)} · {n.da}:</span> {n.testo}</p>)}
            {x.chiusaIl && <p className="font-medium">Chiusa il {dataIt(x.chiusaIl)}: {ESITI_EXTRA[x.esito]}</p>}
            {puoAgire && !x.chiusaIl && (
                <div className="space-y-2 border-t pt-3">
                    <Textarea rows={2} value={nota} onChange={e => setNota(e.target.value)} placeholder="Nota" aria-label="Nota" />
                    <div className="flex flex-wrap gap-2 items-center">
                        <Button size="sm" onClick={() => salva(false)} disabled={!nota.trim()}>Aggiungi la nota</Button>
                        <select className={classeSelect + ' max-w-[14rem]'} value={esito} onChange={e => setEsito(e.target.value)} aria-label="Esito">
                            <option value="">Come finisce…</option>
                            {Object.entries(ESITI_EXTRA).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                        </select>
                        <Button size="sm" variant="outline" onClick={() => salva(true)} disabled={!esito}>Chiudi</Button>
                    </div>
                </div>
            )}
        </CardContent></Card>
    );
};

// Controversie con clienti, fornitori, dipendenti, commerciali, agenzie. Le apre l'ufficio; le gestisce l'avvocato.
const PraticheExtra = ({ ufficio = false }) => {
    const [el, setEl] = useState(null);
    const ricarica = () => praticheExtra().then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    if (MODO_DEMO) return <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Le pratiche appaiono nel sistema reale.</CardContent></Card>;
    const aperte = (el || []).filter(x => !x.chiusaIl);
    const chiuse = (el || []).filter(x => x.chiusaIl);
    return (
        <div className="space-y-3">
            {ufficio && <Apri fatto={ricarica} />}
            {el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuna pratica extra.</CardContent></Card>}
            {aperte.map(x => <Scheda key={x.id} x={x} fatto={ricarica} puoAgire={!ufficio} />)}
            {chiuse.length > 0 && <p className="text-xs uppercase tracking-wide text-muted-foreground pt-2">Chiuse</p>}
            {chiuse.map(x => <Scheda key={x.id} x={x} fatto={ricarica} puoAgire={false} />)}
        </div>
    );
};

export default PraticheExtra;
