import React, { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { FileText, Upload } from 'lucide-react';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { useAuth } from '@/contexts/AuthContext.jsx';
import { MODO_DEMO } from '@/lib/supabase';
import { caricaAccordo, elencoAccordi, urlAccordo } from '@/lib/accordiFonte';
import { fmtData } from '@/lib/formato';

// Gli accordi firmati con il cliente si caricano qui, così il gestore pratiche può controllare
// che vengano rispettati. Li caricano chi segue la pratica e l'avvocato; li leggono gli interni e l'avvocato.
const AccordiPratica = ({ pratica, puoCaricare = true }) => {
    const { persona } = useAuth();
    const [elenco, setElenco] = useState(null);
    const [file, setFile] = useState(null);
    const [descrizione, setDescrizione] = useState('');
    const [invio, setInvio] = useState(false);
    const id = pratica.morositaDb;

    const ricarica = () => (id ? elencoAccordi(id).then(setElenco).catch(() => setElenco([])) : undefined);
    useEffect(() => { if (!MODO_DEMO && id) ricarica(); }, [id]); // eslint-disable-line react-hooks/exhaustive-deps

    const apri = async (percorso) => {
        const u = await urlAccordo(percorso);
        if (u) window.open(u, '_blank', 'noopener'); else toast.error('Il file non si apre.');
    };
    const carica = async () => {
        setInvio(true);
        const r = await caricaAccordo(file, id, persona?.personaDb, descrizione.trim());
        setInvio(false);
        if (!r.ok) { toast.error(r.messaggio); return; }
        toast.success('Accordo caricato');
        setFile(null); setDescrizione('');
        ricarica();
    };

    return (
        <Card>
            <CardHeader className="pb-3">
                <CardTitle className="flex items-center gap-2 text-base"><FileText className="w-5 h-5" /> Accordi con il cliente</CardTitle>
                <p className="text-xs text-muted-foreground">L’accordo firmato si carica qui: il gestore pratiche lo controlla e verifica che il cliente lo rispetti.</p>
            </CardHeader>
            <CardContent className="space-y-3 text-sm">
                {MODO_DEMO && <p className="text-muted-foreground">Gli accordi si caricano nel sistema reale.</p>}
                {!MODO_DEMO && elenco && elenco.length === 0 && <p className="text-muted-foreground">Nessun accordo caricato.</p>}
                {!MODO_DEMO && (elenco || []).length > 0 && (
                    <ul className="divide-y divide-border">
                        {elenco.map(a => (
                            <li key={a.id} className="py-2 flex flex-wrap items-center gap-x-3 gap-y-1">
                                <button type="button" className="text-primary underline text-left" onClick={() => apri(a.percorso)}>{a.nomeFile}</button>
                                {a.descrizione && <span className="text-muted-foreground">{a.descrizione}</span>}
                                <span className="text-xs text-muted-foreground ml-auto">{a.chi || '—'} · {fmtData(String(a.il).slice(0, 10))}</span>
                            </li>
                        ))}
                    </ul>
                )}
                {!MODO_DEMO && puoCaricare && !pratica.chiusaIl && (
                    <div className="flex flex-wrap items-center gap-2 border-t border-border pt-3">
                        <Input className="w-64" type="file" accept="application/pdf,image/jpeg,image/png" onChange={e => setFile(e.target.files?.[0] || null)} aria-label="File dell’accordo" />
                        <Input className="w-56" placeholder="Descrizione (facoltativa)" value={descrizione} onChange={e => setDescrizione(e.target.value)} />
                        <Button size="sm" className="bg-[#1A2D52] hover:bg-[#0F1B33]" disabled={!file || invio} onClick={carica}><Upload className="w-3.5 h-3.5 mr-1.5" /> Carica l’accordo</Button>
                    </div>
                )}
            </CardContent>
        </Card>
    );
};

export default AccordiPratica;
