import React from 'react';
import { toast } from 'sonner';
import { FileSignature } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { useTutteLePratiche, aggiornaPratica } from '@/lib/praticheDemo';
import { FASI } from '@/data/scadenze';
import { OGGI } from '@/data/datiDemo';
import { fmtData } from '@/lib/formato';
import { aggiungiGiorniSolari } from '@/lib/calendario';

// I contratti firmati a penna: la pratica è già attiva con la scansione, ma
// l'originale va ritirato (corriere o agenzia) entro la scadenza della fase.
const OriginaliDaRitirare = () => {
    const pratiche = useTutteLePratiche().filter(p => p.firma?.originale?.stato === 'da_ritirare');
    if (!pratiche.length) return null;
    const conferma = async (p) => {
        await aggiornaPratica(p.id, { firma: { ...p.firma, originale: { ...p.firma.originale, stato: 'ritirato', ricevutoIl: OGGI } } });
        toast.success('Originale registrato');
    };
    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="text-base flex items-center gap-2"><FileSignature className="w-4 h-4" /> Originali da ritirare ({pratiche.length})</CardTitle>
            </CardHeader>
            <CardContent className="space-y-3">
                {pratiche.map(p => (
                    <div key={p.id} className="flex flex-wrap items-center justify-between gap-3 text-sm">
                        <div>
                            <p className="font-medium text-foreground">{p.immobile.indirizzo}, {p.immobile.citta}</p>
                            <p className="text-xs text-muted-foreground">
                                Scansione del {fmtData(p.firma.scansioneIl)} · {p.firma.originale.come === 'agenzia' ? 'in agenzia' : 'con corriere'} · da ritirare entro il {fmtData(aggiungiGiorniSolari(p.firma.scansioneIl, FASI.ritiro_originale.durata))}
                            </p>
                        </div>
                        <Button size="sm" variant="outline" onClick={() => conferma(p)}>Originale ricevuto</Button>
                    </div>
                ))}
            </CardContent>
        </Card>
    );
};

export default OriginaliDaRitirare;
