import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import SemaforoPratica from '@/components/admin/garanzia/SemaforoPratica';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { impostaRegoleStato, useRegoleStato, verificaGaranzia } from '@/lib/garanziaDemo';
import { COLORI_PRATICA, ORDINE_COLORI } from '@/lib/statoPratica';

// ═════════════════════════════════════════════════════════════════════════════
// REGOLE DEI COLORI DELLA PRATICA
// Il colore si calcola da solo; qui l'Amministrazione ne imposta le regole.
// Non è il semaforo dell'inquilino, che nessuno cambia a mano.
// ═════════════════════════════════════════════════════════════════════════════

const QUANDO = {
    verde: 'La pratica è chiusa, oppure l’inquilino paga in regola.',
    giallo: 'Il mese si è chiuso senza incasso: la pratica si apre e la valuta il credit manager insieme al gestore.',
    rosso: 'Una rata del piano di rientro non è arrivata: entra l’avvocato, e il gestore pratiche resta l’interlocutore del cliente.',
};

const RegoleStatoPage = () => {
    const { operatore, operatoreId } = useOperatoreAttivo();
    const regole = useRegoleStato();
    const [tolleranza, setTolleranza] = useState(String(regole.toleranzaRata));
    const [rate, setRate] = useState(String(regole.rateSaltatePerRosso));
    useEffect(() => { setTolleranza(String(regole.toleranzaRata)); setRate(String(regole.rateSaltatePerRosso)); }, [regole.toleranzaRata, regole.rateSaltatePerRosso]);

    const permesso = verificaGaranzia('imposta_regole_stato', { operatoreId });
    const cambiato = Number(tolleranza) !== regole.toleranzaRata || Number(rate) !== regole.rateSaltatePerRosso;

    const salva = () => {
        const r = impostaRegoleStato(operatoreId, { toleranzaRata: Number(tolleranza), rateSaltatePerRosso: Number(rate) });
        if (r.ok) toast.success('Regole salvate: i colori si ricalcolano da soli');
        else toast.error(r.motivo);
    };

    return (
        <>
            <Helmet><title>Regole dei colori - CRIA</title></Helmet>
            <div className="space-y-6">
                <IntestazionePagina
                    titolo="Regole dei colori delle pratiche"
                    sottotitolo="Ogni pratica di morosità ha un colore che dice a chi tocca. Si calcola da solo; qui l’Amministrazione ne imposta le regole."
                />

                <Card>
                    <CardHeader className="pb-3"><CardTitle className="text-base">I tre colori</CardTitle></CardHeader>
                    <CardContent className="space-y-3">
                        {ORDINE_COLORI.slice().reverse().map(c => (
                            <div key={c} className="flex flex-wrap items-start gap-x-4 gap-y-1">
                                <span className="w-24 flex-shrink-0"><SemaforoPratica colore={c} /></span>
                                <div className="flex-1 min-w-[16rem]">
                                    <p className="text-sm text-foreground">{QUANDO[c]}</p>
                                    <p className="text-xs text-muted-foreground">Se ne occupa: {COLORI_PRATICA[c].chi}</p>
                                </div>
                            </div>
                        ))}
                        <p className="text-xs text-muted-foreground border-t border-border pt-3">
                            Non è il semaforo dell’inquilino: quello nessuno lo cambia a mano, lo corregge solo una contestazione istruita.
                            Il colore della pratica lo possono correggere il gestore pratiche e il credit manager, sempre con un motivo che resta nel registro.
                        </p>
                    </CardContent>
                </Card>

                <Card>
                    <CardHeader className="pb-3"><CardTitle className="text-base">Le regole</CardTitle></CardHeader>
                    <CardContent className="space-y-4">
                        <label className="block text-sm">
                            <span className="font-medium text-foreground">Giorni di tolleranza di una rata</span>
                            <span className="block text-xs text-muted-foreground">Dopo quanti giorni dalla scadenza una rata non pagata conta come saltata (da 0 a 30).</span>
                            <Input className="mt-1 w-28" type="number" min={0} max={30} value={tolleranza} onChange={e => setTolleranza(e.target.value)} disabled={!permesso.consentito} />
                        </label>
                        <label className="block text-sm">
                            <span className="font-medium text-foreground">Rate saltate per passare a rosso</span>
                            <span className="block text-xs text-muted-foreground">Quante rate del piano devono saltare prima che la pratica diventi rossa (da 1 a 6).</span>
                            <Input className="mt-1 w-28" type="number" min={1} max={6} value={rate} onChange={e => setRate(e.target.value)} disabled={!permesso.consentito} />
                        </label>
                        {permesso.consentito
                            ? <Button size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]" disabled={!cambiato} onClick={salva}>Salva le regole</Button>
                            : <p className="text-xs text-amber-700">{permesso.motivo}</p>}
                    </CardContent>
                </Card>
            </div>
        </>
    );
};

export default RegoleStatoPage;
