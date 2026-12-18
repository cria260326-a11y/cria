import React, { useState } from 'react';
import { toast } from 'sonner';
import { MessageSquareReply } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import AzioneGaranzia from './AzioneGaranzia';
import { nomeOperatore, haFunzione } from '@/data/operatori';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { chiediCreditManager, ilGiorno, rispondiCreditManager, useGaranzia } from '@/lib/garanziaDemo';

// Il gestore pratiche che segue il cliente scrive al credit manager cosa è successo e cosa gli serve;
// il credit manager risponde con un'indicazione libera, pratica per pratica.
const RichiestaCreditManager = ({ pratica }) => {
    const { operatoreId, operatore } = useOperatoreAttivo();
    const { richieste } = useGaranzia();
    const lista = (richieste || []).filter(r => r.praticaId === pratica.id);
    const inAttesa = lista.find(r => !r.risposta);
    const [aperta, setAperta] = useState(false);
    const [testo, setTesto] = useState('');
    const [risposta, setRisposta] = useState('');
    const èCreditManager = haFunzione(operatore, 'gestore_pratica');

    const esito = (r, ok) => {
        if (!r.ok) { toast.error(r.motivo); return false; }
        toast.success(ok);
        return true;
    };

    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="flex items-center gap-2 text-base"><MessageSquareReply className="w-5 h-5" /> Credit manager</CardTitle>
                <p className="text-xs text-muted-foreground">Il gestore pratiche segue il cliente e chiede come affrontare il caso; il credit manager risponde con un’indicazione libera.</p>
            </CardHeader>
            <CardContent className="space-y-4">
                {lista.length === 0 && !aperta && <p className="text-sm text-muted-foreground">Nessuna richiesta su questa pratica.</p>}

                {lista.map(r => (
                    <div key={r.id} className="rounded-lg border border-border p-3 space-y-2">
                        <p className="text-xs text-muted-foreground">{nomeOperatore(r.da)} · {ilGiorno(r.il)}</p>
                        <p className="text-sm text-foreground whitespace-pre-line">{r.domanda}</p>
                        {r.risposta ? (
                            <div className="rounded-md bg-amber-50 border border-amber-200 p-3">
                                <p className="text-xs text-muted-foreground">Indicazione di {nomeOperatore(r.rispostaDa)} · {ilGiorno(r.rispostaIl)}</p>
                                <p className="text-sm text-foreground whitespace-pre-line">{r.risposta}</p>
                            </div>
                        ) : èCreditManager ? (
                            <div className="space-y-2">
                                <Label htmlFor={`ris-${r.id}`}>La tua indicazione</Label>
                                <Textarea id={`ris-${r.id}`} rows={3} value={risposta} onChange={e => setRisposta(e.target.value)} placeholder="Come affrontare il caso: concedere tempo, proporre una dilazione, passare al legale…" />
                                <Button size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]" onClick={() => { if (esito(rispondiCreditManager(pratica, r, operatoreId, risposta), 'Indicazione mandata all’operatore')) setRisposta(''); }}>Rispondi</Button>
                            </div>
                        ) : <p className="text-xs text-amber-700">In attesa dell’indicazione del credit manager.</p>}
                    </div>
                ))}

                {!inAttesa && !aperta && pratica.stato !== 'chiusa' && pratica.stato !== 'al_legale' && (
                    <AzioneGaranzia azione="chiedi_credit_manager" record={{}} variant="outline" onEsegui={() => setAperta(true)}>Chiedi al credit manager</AzioneGaranzia>
                )}
                {aperta && (
                    <div className="space-y-2">
                        <Label htmlFor="rq-testo">Cosa hai concordato col cliente e cosa ti serve</Label>
                        <Textarea id="rq-testo" rows={3} value={testo} onChange={e => setTesto(e.target.value)} placeholder="Es.: dice che paga entro fine mese, chiede di dividere in 3 rate. Come procedo?" />
                        <div className="flex flex-wrap gap-2">
                            <Button size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]" onClick={() => { if (esito(chiediCreditManager(pratica, operatoreId, testo), 'Richiesta mandata al credit manager')) { setAperta(false); setTesto(''); } }}>Manda la richiesta</Button>
                            <Button size="sm" variant="ghost" onClick={() => setAperta(false)}>Annulla</Button>
                        </div>
                    </div>
                )}
            </CardContent>
        </Card>
    );
};

export default RichiestaCreditManager;
