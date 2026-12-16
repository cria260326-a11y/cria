import React, { useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { MODO_DEMO } from '@/lib/supabase';
import { useAuth } from '@/contexts/AuthContext';
import { SEMAFORO } from '@/lib/semaforo';
import { interrogaDatabase, interrogazioniAgenzia } from '@/lib/agenzieFonte';

const ESITO = { ...SEMAFORO, nessun_dato: { etichetta: 'Nessun dato in CRIA', spiegazione: 'Questa persona non ha uno storico in CRIA', tenue: 'bg-gray-50 text-gray-700 border-gray-200' } };

const Esito = ({ e }) => {
    const s = ESITO[e];
    return s ? <span className={`inline-block rounded-md border px-2 py-0.5 text-sm ${s.tenue}`} title={s.spiegazione}>{s.etichetta}</span> : null;
};

const AgenziaInterrogaPage = () => {
    const { persona } = useAuth();
    const [cf, setCf] = useState('');
    const [file, setFile] = useState(null);
    const [esito, setEsito] = useState(null);
    const [invio, setInvio] = useState(false);
    const [storico, setStorico] = useState(null);
    const ricarica = () => interrogazioniAgenzia().then(setStorico).catch(() => setStorico([]));
    useEffect(() => { if (!MODO_DEMO) ricarica(); }, []);
    const cerca = async () => {
        setInvio(true); setEsito(null);
        const r = await interrogaDatabase(persona?.personaDb, cf, file);
        setInvio(false);
        if (!r.ok) return toast.error(r.messaggio);
        setEsito(r.esito); setCf(''); setFile(null); ricarica();
    };
    return (
        <div className="space-y-6">
            <Helmet><title>Interroga il database - CRIA</title></Helmet>
            <IntestazionePagina titolo="Interroga il database" sottotitolo="Inserisci il codice fiscale dell’inquilino e carica il consenso firmato: vedi solo il semaforo. Ogni ricerca resta registrata." />
            {MODO_DEMO ? (
                <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">La ricerca funziona nel sistema reale, con la convenzione e l’abbonamento attivi.</CardContent></Card>
            ) : (
                <>
                    <Card>
                        <CardHeader className="pb-3"><CardTitle className="text-base">Nuova ricerca</CardTitle></CardHeader>
                        <CardContent className="space-y-3">
                            <Input placeholder="Codice fiscale dell’inquilino" value={cf} onChange={e => setCf(e.target.value)} />
                            <label className="block text-sm space-y-1">
                                <span className="text-muted-foreground">Consenso firmato dall’inquilino (PDF o foto)</span>
                                <input type="file" accept="application/pdf,image/*" onChange={e => setFile(e.target.files?.[0] || null)} />
                            </label>
                            <Button size="sm" disabled={invio || !cf || !file} onClick={cerca}>Cerca</Button>
                            {esito && <p className="text-sm">Esito: <Esito e={esito} /></p>}
                        </CardContent>
                    </Card>
                    <div className="space-y-2">
                        {(storico || []).map(i => (
                            <div key={i.id} className="border border-border rounded-lg p-3 text-sm flex flex-wrap gap-x-4 gap-y-1 items-center">
                                <span className="font-mono text-xs">{i.cf}</span>
                                <Esito e={i.esito} />
                                <span className="text-muted-foreground ml-auto">{new Date(i.il).toLocaleString('it-IT')}</span>
                            </div>
                        ))}
                    </div>
                </>
            )}
        </div>
    );
};

export default AgenziaInterrogaPage;
