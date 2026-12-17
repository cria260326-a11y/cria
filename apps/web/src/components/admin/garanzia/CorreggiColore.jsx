import React, { useState } from 'react';
import { toast } from 'sonner';
import { Palette } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import AzioneGaranzia from '@/components/admin/garanzia/AzioneGaranzia';
import SemaforoPratica from '@/components/admin/garanzia/SemaforoPratica';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { correggiColore } from '@/lib/garanziaDemo';
import { COLORI_PRATICA, ORDINE_COLORI } from '@/lib/statoPratica';
import { fmtData } from '@/lib/formato';

// Il colore si calcola da solo. Se il sistema ha letto male, il gestore pratiche o il credit manager
// lo correggono qui: serve un motivo, e ogni correzione resta nel registro con nome e cognome.
const CorreggiColore = ({ pratica }) => {
    const { operatoreId } = useOperatoreAttivo();
    const [aperto, setAperto] = useState(false);
    const [colore, setColore] = useState('');
    const [motivo, setMotivo] = useState('');
    const z = pratica.correzioneColore;
    const altri = ORDINE_COLORI.filter(c => c !== pratica.colore);

    const salva = () => {
        const r = correggiColore(operatoreId, pratica, colore, motivo);
        if (!r.ok) { toast.error(r.motivo); return; }
        toast.success('Correzione registrata');
        setAperto(false); setColore(''); setMotivo('');
    };

    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="flex items-center gap-2 text-base"><Palette className="w-5 h-5" /> Colore della pratica</CardTitle>
                <p className="text-xs text-muted-foreground">Si calcola da solo. Se il sistema ha letto male puoi correggerlo: serve un motivo e resta nel registro.</p>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
                <div className="flex flex-wrap items-center gap-2">
                    <SemaforoPratica colore={pratica.colore} className="text-sm px-3 py-1" />
                    {z && <span className="text-xs text-muted-foreground">corretto a mano ({z.da || 'registro'}{z.il ? `, ${fmtData(String(z.il).slice(0, 10))}` : ''}); il sistema lo avrebbe messo {COLORI_PRATICA[pratica.coloreAutomatico].etichetta.toLowerCase()}</span>}
                </div>
                {!aperto && pratica.stato !== 'chiusa' && (
                    <AzioneGaranzia azione="correggi_colore" record={{}} variant="outline" onEsegui={() => setAperto(true)}>Correggi il colore</AzioneGaranzia>
                )}
                {aperto && (
                    <div className="space-y-3 rounded-md border border-border p-3">
                        <div className="flex flex-wrap gap-2" role="radiogroup" aria-label="Nuovo colore">
                            {altri.map(c => (
                                <button key={c} type="button" role="radio" aria-checked={colore === c} onClick={() => setColore(c)}
                                    className={`rounded-full ${colore === c ? 'ring-2 ring-primary ring-offset-2' : ''}`}>
                                    <SemaforoPratica colore={c} className="text-sm px-3 py-1" />
                                </button>
                            ))}
                        </div>
                        <label className="block text-xs text-muted-foreground">
                            Perché lo correggi (obbligatorio)
                            <textarea className="mt-1 block w-full rounded-md border border-input bg-background px-2 py-1.5 text-sm text-foreground" rows={3}
                                value={motivo} onChange={e => setMotivo(e.target.value)} placeholder="Per esempio: bonifico arrivato ma letto sul conto sbagliato" />
                        </label>
                        <div className="flex gap-2">
                            <Button size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]" disabled={!colore || motivo.trim().length < 5} onClick={salva}>Registra la correzione</Button>
                            <Button size="sm" variant="outline" onClick={() => setAperto(false)}>Annulla</Button>
                        </div>
                    </div>
                )}
            </CardContent>
        </Card>
    );
};

export default CorreggiColore;
