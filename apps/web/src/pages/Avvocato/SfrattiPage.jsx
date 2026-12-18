import React, { useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Gavel } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { useAuth } from '@/contexts/AuthContext.jsx';
import { ESITI_SFRATTO, TAPPE_SFRATTO } from '@/data/garanzia';
import { OGGI } from '@/data/datiDemo';
import { fmtData } from '@/lib/formato';
import { chiudiSfratto, registraTappaSfratto, usePraticheAvvocato } from '@/lib/garanziaDemo';
import { classeSelect } from '@/components/admin/garanzia/stati';
import SfrattoPratica from '@/components/admin/garanzia/SfrattoPratica';
import ContattoAvvocato from '@/components/admin/garanzia/ContattoAvvocato';
import AccordiPratica from '@/components/admin/garanzia/AccordiPratica';
import PartiPratica from '@/components/admin/garanzia/PartiPratica';

// Le pratiche che la responsabile legale ha affidato all'avvocato: inserisce le tappe dello sfratto e, alla fine, l'esito.
const Scheda = ({ pratica, personaId }) => {
    const [tappa, setTappa] = useState('intimazione');
    const [il, setIl] = useState(OGGI);
    const [nota, setNota] = useState('');
    const [esito, setEsito] = useState('rilascio');
    const [notaEsito, setNotaEsito] = useState('');
    const ok = (r, testo) => { if (!r.ok) return toast.error(r.motivo); toast.success(testo); setNota(''); setNotaEsito(''); return null; };
    const c = pratica.contratto;
    return (
        <div className="space-y-3">
            <p className="font-medium text-foreground">{c.immobile?.indirizzo || pratica.id} · {pratica.importo} € da recuperare</p>
            <PartiPratica contratto={c} />
            <SfrattoPratica pratica={pratica} />
            <ContattoAvvocato pratica={pratica} personaId={personaId} />
            <AccordiPratica pratica={pratica} />
            {!pratica.chiusaIl && (
                <Card>
                    <CardContent className="pt-4 space-y-3 text-sm">
                        <div className="grid sm:grid-cols-2 gap-3">
                            <div className="space-y-1.5">
                                <Label htmlFor={`t-${pratica.id}`}>Tappa</Label>
                                <select id={`t-${pratica.id}`} className={classeSelect} value={tappa} onChange={e => setTappa(e.target.value)}>
                                    {Object.entries(TAPPE_SFRATTO).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                                </select>
                            </div>
                            <div className="space-y-1.5">
                                <Label htmlFor={`d-${pratica.id}`}>Data</Label>
                                <input id={`d-${pratica.id}`} type="date" max={OGGI} className={classeSelect} value={il} onChange={e => setIl(e.target.value)} />
                            </div>
                        </div>
                        <Textarea rows={2} value={nota} onChange={e => setNota(e.target.value)} placeholder="Nota (facoltativa)" aria-label="Nota della tappa" />
                        <Button size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]" onClick={() => ok(registraTappaSfratto(pratica, personaId, { tappa, il, nota }), 'Tappa registrata')}>Registra la tappa</Button>
                        <div className="border-t pt-3 space-y-2">
                            <Label htmlFor={`e-${pratica.id}`}>Come è finita</Label>
                            <select id={`e-${pratica.id}`} className={classeSelect} value={esito} onChange={e => setEsito(e.target.value)}>
                                {Object.entries(ESITI_SFRATTO).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                            </select>
                            <Textarea rows={2} value={notaEsito} onChange={e => setNotaEsito(e.target.value)} placeholder="Nota (facoltativa)" aria-label="Nota dell’esito" />
                            <Button size="sm" variant="outline" onClick={() => ok(chiudiSfratto(pratica, personaId, { esito, nota: notaEsito }), 'Pratica chiusa')}>Segna l’esito e chiudi</Button>
                        </div>
                    </CardContent>
                </Card>
            )}
        </div>
    );
};

const SfrattiPage = () => {
    const { persona } = useAuth();
    const personaId = persona?.id;
    const pratiche = usePraticheAvvocato(personaId);
    return (
        <>
            <Helmet><title>Pratiche rosse - CRIA</title></Helmet>
            <div className="space-y-4 max-w-3xl">
                <Card>
                    <CardHeader className="pb-2">
                        <CardTitle className="flex items-center gap-2 text-base"><Gavel className="w-5 h-5" /> Pratiche rosse</CardTitle>
                        <p className="text-xs text-muted-foreground">Sfratti e accordi violati affidati a te dalla responsabile legale. Inserisci le tappe man mano; l’esito chiude la pratica.</p>
                    </CardHeader>
                </Card>
                {pratiche.length === 0 && <p className="text-sm text-muted-foreground">Nessuna pratica affidata al momento.</p>}
                {pratiche.map(p => <Scheda key={p.id} pratica={p} personaId={personaId} />)}
            </div>
        </>
    );
};

export default SfrattiPage;
