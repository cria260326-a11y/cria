import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { useAuth } from '@/contexts/AuthContext.jsx';
import { mieRicevute, caricaRicevuta } from '@/lib/p7Fonte';

const STATO = { in_lettura: 'In lettura', pagato: 'Pagato', da_verificare: 'Al controllo del gestore', respinta: 'Respinta' };
const mesePredefinito = () => { const d = new Date(); d.setMonth(d.getMonth() - 1); return d.toISOString().slice(0, 7); };

const RicevutePage = () => {
    const { persona } = useAuth();
    const [elenco, setElenco] = useState(null);
    const [mese, setMese] = useState(mesePredefinito());
    const [file, setFile] = useState(null);
    const [invio, setInvio] = useState(false);
    const ricarica = () => mieRicevute().then(setElenco).catch(() => setElenco([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const invia = async () => {
        setInvio(true);
        const e = await caricaRicevuta(file, mese, persona?.personaDb);
        setInvio(false);
        if (!e.ok) return toast.error(e.messaggio);
        toast.success('Ricevuta caricata: la leggo adesso.');
        setFile(null); ricarica();
        setTimeout(ricarica, 8000);
    };
    return (
        <div className="space-y-6">
            <Helmet><title>Le mie ricevute - CRIA</title></Helmet>
            <IntestazionePagina titolo="Le mie ricevute" sottotitolo="Carica ogni mese la ricevuta dell’affitto: CRIA la legge da sola e aggiorna il tuo semaforo." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Il caricamento funziona nel sistema reale, con l’autocandidatura attiva.</CardContent></Card>
            ) : (
                <>
                    <Card>
                        <CardHeader className="pb-3"><CardTitle className="text-base">Carica una ricevuta</CardTitle></CardHeader>
                        <CardContent className="space-y-3">
                            <div className="flex flex-wrap items-center gap-3">
                                <input type="month" className="text-sm border border-border rounded-lg px-3 py-2 bg-background" value={mese} max={new Date().toISOString().slice(0, 7)} onChange={e => setMese(e.target.value)} />
                                <input type="file" accept="image/*,application/pdf" onChange={e => setFile(e.target.files?.[0] || null)} className="text-sm" />
                                <Button size="sm" disabled={invio || !file} onClick={invia}>Carica</Button>
                            </div>
                        </CardContent>
                    </Card>
                    {elenco && elenco.length === 0 && <Card><CardContent className="py-8 text-center text-sm text-muted-foreground">Nessuna ricevuta ancora.</CardContent></Card>}
                    <div className="space-y-2">
                        {(elenco || []).map(r => (
                            <div key={r.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1">
                                <span className="font-medium">{r.mese}</span>
                                <span className={r.stato === 'pagato' ? 'text-green-700' : r.stato === 'respinta' ? 'text-red-700' : 'text-muted-foreground'}>{STATO[r.stato]}</span>
                                {r.importo != null && <span>€ {Number(r.importo).toLocaleString('it-IT')}</span>}
                                {r.pagatoIl && <span className="text-muted-foreground">{new Date(r.pagatoIl).toLocaleDateString('it-IT')}</span>}
                                {r.stato === 'respinta' && r.motivo && <span className="text-muted-foreground">{r.motivo}. Puoi ricaricarla.</span>}
                            </div>
                        ))}
                    </div>
                </>
            )}
        </div>
    );
};

export default RicevutePage;
