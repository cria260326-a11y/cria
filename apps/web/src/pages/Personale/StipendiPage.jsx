import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { MODO_DEMO } from '@/lib/supabase';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { stipendi, generaStipendi, modificaStipendio, approvaStipendio, STATI_STIPENDIO, euro, primoDelMese } from '@/lib/personaleFonte';
import { haFunzione } from '@/data/operatori';

const Riga = ({ s, fatto, puoAgire }) => {
    const [mod, setMod] = useState(false);
    const [lordo, setLordo] = useState(String(s.lordo));
    const [tratt, setTratt] = useState(String(s.trattenute));
    const salva = async () => {
        const e = await modificaStipendio(s.id, lordo, tratt);
        if (!e.ok) return toast.error(e.messaggio);
        setMod(false); fatto();
    };
    const approva = async () => {
        const e = await approvaStipendio(s.id);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Approvato: è in coda ai pagamenti in uscita.'); fatto();
    };
    return (
        <Card><CardContent className="py-3 text-sm space-y-2">
            <div className="flex flex-wrap items-baseline gap-x-4 gap-y-1">
                <span className="font-medium">{s.dipendente}</span>
                <span>Lordo {euro(s.lordo)}</span><span>Trattenute {euro(s.trattenute)}</span>
                <span className="font-medium">Netto {euro(s.netto)}</span>
                <span className="text-muted-foreground">{STATI_STIPENDIO[s.stato]}</span>
            </div>
            {mod && (
                <div className="flex flex-wrap gap-2 items-center">
                    <Input className="w-32" inputMode="decimal" value={lordo} onChange={e => setLordo(e.target.value)} aria-label="Lordo" />
                    <Input className="w-32" inputMode="decimal" value={tratt} onChange={e => setTratt(e.target.value)} aria-label="Trattenute" />
                    <Button size="sm" onClick={salva}>Salva</Button><Button size="sm" variant="outline" onClick={() => setMod(false)}>Annulla</Button>
                </div>
            )}
            {puoAgire && s.stato === 'da_approvare' && !mod && (
                <div className="flex gap-2"><Button size="sm" onClick={approva}>Approva</Button><Button size="sm" variant="outline" onClick={() => setMod(true)}>Correggi gli importi</Button></div>
            )}
        </CardContent></Card>
    );
};

const StipendiPage = () => {
    const { operatore } = useOperatoreAttivo();
    const puoAgire = haFunzione(operatore, 'admin', 'resp_amministrativo');
    const [mese, setMese] = useState(primoDelMese());
    const [el, setEl] = useState(null);
    const ricarica = () => stipendi(mese).then(setEl).catch(() => setEl([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, [mese]);
    const sposta = (n) => { const d = new Date(`${mese}T12:00:00`); d.setMonth(d.getMonth() + n); setMese(primoDelMese(d)); };
    const genera = async () => {
        try { const n = await generaStipendi(mese); toast.success(n ? `${n} stipendi creati.` : 'Erano già tutti creati.'); ricarica(); }
        catch { toast.error('Non creati: riprova.'); }
    };
    const totale = (el || []).reduce((t, s) => t + Number(s.netto || 0), 0);
    const etichetta = new Date(`${mese}T12:00:00`).toLocaleDateString('it-IT', { month: 'long', year: 'numeric' });
    return (
        <div className="space-y-4 max-w-4xl">
            <Helmet><title>Stipendi - CRIA</title></Helmet>
            <IntestazionePagina titolo="Stipendi" sottotitolo="Un cedolino al mese per ogni dipendente in forza. Approvato, va in coda ai pagamenti in uscita." />
            {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Gli stipendi appaiono nel sistema reale.</CardContent></Card> : (<>
                <div className="flex flex-wrap items-center gap-2 text-sm">
                    <Button size="sm" variant="outline" onClick={() => sposta(-1)}>← Prima</Button>
                    <span className="font-medium capitalize">{etichetta}</span>
                    <Button size="sm" variant="outline" onClick={() => sposta(1)}>Dopo →</Button>
                    {puoAgire && <Button size="sm" onClick={genera}>Crea gli stipendi del mese</Button>}
                </div>
                {el && el.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuno stipendio per questo mese.</CardContent></Card>}
                {el && el.length > 0 && <p className="text-sm text-muted-foreground">Netto totale del mese: <span className="font-medium text-foreground">{euro(totale)}</span></p>}
                {(el || []).map(s => <Riga key={s.id} s={s} fatto={ricarica} puoAgire={puoAgire} />)}
            </>)}
        </div>
    );
};
export default StipendiPage;
