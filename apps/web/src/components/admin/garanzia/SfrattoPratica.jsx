import React from 'react';
import { Gavel } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { ESITI_SFRATTO, TAPPE_SFRATTO } from '@/data/garanzia';
import { fmtData } from '@/lib/formato';

// Dove è arrivato lo sfratto. Lo scrive l'avvocato nella sua area; qui lo leggono Legale e credit manager.
const SfrattoPratica = ({ pratica }) => {
    if (pratica.legale?.decisione !== 'passata') return null;
    const s = pratica.sfratto;
    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="flex items-center gap-2 text-base"><Gavel className="w-5 h-5" /> Sfratto</CardTitle>
                <p className="text-xs text-muted-foreground">Lo aggiorna l’avvocato, tappa per tappa. L’esito chiude la pratica.</p>
            </CardHeader>
            <CardContent className="space-y-2 text-sm">
                {!s?.tappe?.length && !s?.esito && <p className="text-muted-foreground">L’avvocato non ha ancora inserito tappe.</p>}
                <ol className="space-y-1.5">
                    {(s?.tappe || []).map((t, i) => (
                        <li key={i} className="flex gap-2">
                            <span className="text-muted-foreground w-28 flex-shrink-0">{fmtData(t.il)}</span>
                            <span><span className="font-medium text-foreground">{TAPPE_SFRATTO[t.tappa]}</span>{t.nota ? <span className="text-muted-foreground"> · {t.nota}</span> : null}</span>
                        </li>
                    ))}
                </ol>
                {s?.esito && (
                    <p className="rounded-md bg-green-50 text-green-800 px-3 py-2">
                        {ESITI_SFRATTO[s.esito]} il {fmtData(s.chiusoIl)}. Pratica chiusa{s.nota ? `: ${s.nota}` : '.'}
                    </p>
                )}
            </CardContent>
        </Card>
    );
};

export default SfrattoPratica;
