import React, { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { Route } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import AzioneGaranzia from './AzioneGaranzia';
import { nomeOperatore, operatoriConFunzione } from '@/data/operatori';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { impostaAssegnazione, useAssegnazioneCreditManager, useGaranzia } from '@/lib/garanziaDemo';

// Come il sistema sceglie il gestore pratiche quando apre una pratica alla chiusura del mese.
// Si imposta qui, non nel codice: chi ha meno pratiche aperte (default) oppure sempre una persona.
const AssegnazioneCreditManager = () => {
    const { operatoreId } = useOperatoreAttivo();
    const { pratiche } = useGaranzia();
    const attuale = useAssegnazioneCreditManager();
    const credit = operatoriConFunzione('istruttoria');
    const [modo, setModo] = useState(attuale.modo);
    const [gestore, setGestore] = useState(attuale.gestore || credit[0]?.id || '');
    useEffect(() => { setModo(attuale.modo); if (attuale.gestore) setGestore(attuale.gestore); }, [attuale.modo, attuale.gestore]);
    const carico = (id) => pratiche.filter(p => p.gestoreId === id && p.stato !== 'chiusa').length;
    const cambiato = modo !== attuale.modo || (modo === 'fisso' && gestore !== attuale.gestore);

    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="flex items-center gap-2 text-base"><Route className="w-5 h-5" /> A chi va la pratica che si apre da sola</CardTitle>
                <p className="text-xs text-muted-foreground">Alla chiusura del mese il sistema apre la pratica e la assegna al gestore pratiche. La regola la imposta il Responsabile Clienti.</p>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
                <label className={`flex items-start gap-2 rounded-md border px-3 py-2 cursor-pointer ${modo === 'meno_pratiche' ? 'border-primary' : 'border-border'}`}>
                    <input type="radio" name="assegna-cm" className="mt-1" checked={modo === 'meno_pratiche'} onChange={() => setModo('meno_pratiche')} />
                    <span>A chi ha meno pratiche aperte<span className="block text-xs text-muted-foreground">{credit.map(o => `${nomeOperatore(o.id)}: ${carico(o.id)}`).join(' · ') || 'Nessun gestore pratiche'}</span></span>
                </label>
                <label className={`flex items-start gap-2 rounded-md border px-3 py-2 cursor-pointer ${modo === 'fisso' ? 'border-primary' : 'border-border'}`}>
                    <input type="radio" name="assegna-cm" className="mt-1" checked={modo === 'fisso'} onChange={() => setModo('fisso')} />
                    <span className="flex-1">Sempre a una persona
                        <select className="mt-1 block w-full rounded-md border border-input bg-background px-2 py-1.5 text-sm" value={gestore} onChange={e => { setGestore(e.target.value); setModo('fisso'); }} aria-label="Credit manager titolare">
                            {credit.map(o => <option key={o.id} value={o.id}>{nomeOperatore(o.id)}</option>)}
                        </select>
                    </span>
                </label>
                {cambiato && (
                    <AzioneGaranzia azione="imposta_assegnazione" record={{}} variant="outline" onEsegui={() => {
                        const r = impostaAssegnazione(operatoreId, modo, gestore);
                        if (r.ok) toast.success('Regola di assegnazione salvata'); else toast.error(r.motivo);
                    }}>Salva la regola</AzioneGaranzia>
                )}
            </CardContent>
        </Card>
    );
};

export default AssegnazioneCreditManager;
