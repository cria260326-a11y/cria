import React, { useState } from 'react';
import { toast } from 'sonner';
import { PhoneCall } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { OGGI } from '@/data/datiDemo';
import { CANALI_CONTATTO, ESITI_CONTATTO } from '@/data/garanzia';
import { registraContattoAvvocato } from '@/lib/garanziaDemo';
import { classeSelect } from './stati';

// L'avvocato può chiamare il cliente quanto il gestore pratiche: il contatto va nella cronologia della pratica,
// dove il gestore lo legge. Il rapporto col cliente resta del gestore.
const nuovo = () => ({ il: OGGI, ora: '', canale: 'telefono', iniziativa: 'cria', esito: 'non_risponde', nota: '' });

const ContattoAvvocato = ({ pratica, personaId }) => {
    const [aperto, setAperto] = useState(false);
    const [dati, setDati] = useState(nuovo);
    const campo = (k) => (e) => setDati(d => ({ ...d, [k]: e.target.value }));
    if (pratica.chiusaIl) return null;

    const salva = (e) => {
        e.preventDefault();
        const r = registraContattoAvvocato(pratica, personaId, dati);
        if (!r.ok) { toast.error(r.motivo); return; }
        toast.success('Contatto registrato');
        setAperto(false); setDati(nuovo());
    };

    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="flex items-center gap-2 text-base"><PhoneCall className="w-5 h-5" /> Contatti con il cliente</CardTitle>
                <p className="text-xs text-muted-foreground">Se chiami il cliente, registralo: il gestore pratiche lo legge nella cronologia della pratica.</p>
            </CardHeader>
            <CardContent className="text-sm space-y-3">
                {!aperto && <Button size="sm" variant="outline" onClick={() => setAperto(true)}>Registra un contatto</Button>}
                {aperto && (
                    <form onSubmit={salva} className="space-y-3">
                        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                            <div className="space-y-1.5"><Label htmlFor={`ca-il-${pratica.id}`}>Data</Label><Input id={`ca-il-${pratica.id}`} type="date" min={pratica.apertaIl} max={OGGI} value={dati.il} onChange={campo('il')} required /></div>
                            <div className="space-y-1.5"><Label htmlFor={`ca-ora-${pratica.id}`}>Ora</Label><Input id={`ca-ora-${pratica.id}`} type="time" value={dati.ora} onChange={campo('ora')} required /></div>
                            <div className="space-y-1.5 col-span-2">
                                <Label htmlFor={`ca-canale-${pratica.id}`}>Canale</Label>
                                <select id={`ca-canale-${pratica.id}`} className={classeSelect} value={dati.canale} onChange={campo('canale')}>
                                    {Object.entries(CANALI_CONTATTO).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                                </select>
                            </div>
                        </div>
                        <div className="space-y-1.5">
                            <Label htmlFor={`ca-esito-${pratica.id}`}>Esito</Label>
                            <select id={`ca-esito-${pratica.id}`} className={classeSelect} value={dati.esito} onChange={campo('esito')}>
                                {Object.entries(ESITI_CONTATTO).map(([k, v]) => <option key={k} value={k}>{v.etichetta}</option>)}
                            </select>
                        </div>
                        <Textarea rows={2} value={dati.nota} onChange={campo('nota')} placeholder="Cosa ha detto, cosa si è concordato" aria-label="Nota del contatto" />
                        <div className="flex gap-2">
                            <Button type="submit" size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]">Salva il contatto</Button>
                            <Button type="button" size="sm" variant="ghost" onClick={() => { setAperto(false); setDati(nuovo()); }}>Annulla</Button>
                        </div>
                    </form>
                )}
            </CardContent>
        </Card>
    );
};

export default ContattoAvvocato;
