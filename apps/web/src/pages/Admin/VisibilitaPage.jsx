import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Check, Eye, History, ShieldCheck, X } from 'lucide-react';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Textarea } from '@/components/ui/textarea';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { FUNZIONI, haFunzione } from '@/data/operatori';
import {
    DATI, VOCI_SOLO_ADMIN, EVENTO_VISIBILITA, LIVELLI, ORDINE_FUNZIONI, caricaLetture, caricaProposte, caricaRegole, decidi, proponi,
} from '@/lib/visibilitaFonte';

// ═════════════════════════════════════════════════════════════════════════════
// VISIBILITÀ E ACCESSI — chi vede cosa, deciso in due.
// Il super admin PROPONE una modifica scrivendo il motivo; il DPO la APPROVA o
// la RESPINGE. Finché non approva, la regola non cambia. Le regole vivono nel
// database: chi non ha il permesso non riceve proprio il dato.
// ═════════════════════════════════════════════════════════════════════════════

const quando = (iso) => (iso ? new Date(iso).toLocaleString('it-IT', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : '');
const nomeFunzione = (k) => FUNZIONI[k]?.etichetta || k;
const nomeDato = (k) => DATI.find(d => d.chiave === k)?.etichetta || k;

const Livello = ({ chiave }) => (
    <span className={`inline-block rounded-full px-2.5 py-0.5 text-xs font-medium ${LIVELLI[chiave]?.classe || ''}`}>{LIVELLI[chiave]?.etichetta || chiave}</span>
);

const STATO_PROPOSTA = {
    in_attesa: { etichetta: 'In attesa del DPO', classe: 'bg-amber-100 text-amber-800' },
    approvata: { etichetta: 'Approvata', classe: 'bg-green-100 text-green-800' },
    respinta: { etichetta: 'Respinta', classe: 'bg-red-100 text-red-800' },
};

const VisibilitaPage = () => {
    const { operatore, operatoreId } = useOperatoreAttivo();
    const eAdmin = operatore?.funzione === 'admin';
    const eDpo = haFunzione(operatore, 'dpo');
    const [regole, setRegole] = useState([]);
    const [proposte, setProposte] = useState([]);
    const [scelta, setScelta] = useState(null); // { dato, funzione }
    const [livello, setLivello] = useState('');
    const [motivo, setMotivo] = useState('');
    const [motivoDecisione, setMotivoDecisione] = useState({});
    const [lavoro, setLavoro] = useState(false);
    const [comeFunzione, setComeFunzione] = useState('');
    const [letture, setLetture] = useState([]);

    const rileggi = useCallback(async () => {
        try {
            const [r, p] = await Promise.all([caricaRegole(), caricaProposte()]);
            setRegole(r); setProposte(p);
            caricaLetture().then(setLetture).catch(() => setLetture([]));
        } catch (e) {
            toast.error('Non riesco a leggere le regole: ' + (e.message || e));
        }
    }, []);

    useEffect(() => {
        rileggi();
        window.addEventListener(EVENTO_VISIBILITA, rileggi);
        return () => window.removeEventListener(EVENTO_VISIBILITA, rileggi);
    }, [rileggi]);

    const livelloDi = (dato, funzione) => regole.find(r => r.dato === dato && r.funzione === funzione)?.livello || 'nessuno';
    const inAttesa = useMemo(() => proposte.filter(p => p.stato === 'in_attesa'), [proposte]);
    const attesaPer = (dato, funzione) => inAttesa.find(p => p.dato === dato && p.funzione === funzione);

    const apri = (dato, funzione) => {
        if (!eAdmin) return;
        setScelta({ dato, funzione });
        setLivello(livelloDi(dato, funzione));
        setMotivo('');
    };

    const invia = async () => {
        setLavoro(true);
        try {
            await proponi({ ...scelta, livello, motivo: motivo.trim(), chi: operatoreId });
            toast.success(VOCI_SOLO_ADMIN.includes(scelta.dato)
                ? 'Regola cambiata: per i registri IT decide l’admin.'
                : 'Proposta inviata al DPO. La regola cambia solo se la approva.');
            setScelta(null);
        } catch (e) {
            toast.error(e.message || 'Proposta non inviata');
        } finally { setLavoro(false); }
    };

    const decide = async (p, approva) => {
        setLavoro(true);
        try {
            await decidi({ id: p.id, approva, motivo: (motivoDecisione[p.id] || '').trim(), chi: operatoreId });
            toast.success(approva ? 'Approvata: la regola è attiva.' : 'Respinta: la regola resta com’era.');
        } catch (e) {
            toast.error(e.message || 'Decisione non registrata');
        } finally { setLavoro(false); }
    };

    if (!eAdmin && !eDpo) {
        return <p className="text-sm text-muted-foreground">Questa pagina è per il super admin e per il DPO.</p>;
    }

    const motivoOk = motivo.trim().length >= 10 && scelta && livello !== livelloDi(scelta.dato, scelta.funzione);

    return (
        <div className="space-y-6">
            <Helmet><title>Visibilità e accessi · CRIA</title></Helmet>
            <IntestazionePagina
                titolo="Visibilità e accessi"
                sottotitolo="Chi vede cosa. Pratiche e documenti: il super admin propone, il DPO approva. Registri IT: decide il super admin da solo."
                badge={inAttesa.length > 0 && <span className="rounded-full bg-amber-100 text-amber-800 text-xs font-medium px-2.5 py-1">{inAttesa.length} in attesa</span>}
            />

            {eDpo && inAttesa.length > 0 && (
                <Card className="border-amber-300">
                    <CardContent className="p-5 space-y-4">
                        <h2 className="font-semibold flex items-center gap-2"><ShieldCheck className="w-4 h-4" /> Da decidere</h2>
                        {inAttesa.map(p => (
                            <div key={p.id} className="rounded-lg border p-4 space-y-3">
                                <div className="text-sm">
                                    <strong>{nomeFunzione(p.funzione)}</strong> · {nomeDato(p.dato)}: <Livello chiave={p.livello_attuale} /> → <Livello chiave={p.livello_proposto} />
                                </div>
                                <p className="text-sm text-muted-foreground">Motivo: {p.motivo}<br />Proposta il {quando(p.proposta_il)}</p>
                                {p.proposta_da === operatoreId ? (
                                    <p className="text-xs text-red-700">Non puoi decidere una proposta fatta da te.</p>
                                ) : (
                                    <>
                                        <Textarea rows={2} placeholder="Nota sulla decisione (facoltativa)" value={motivoDecisione[p.id] || ''} onChange={e => setMotivoDecisione({ ...motivoDecisione, [p.id]: e.target.value })} />
                                        <div className="flex gap-2">
                                            <Button size="sm" disabled={lavoro} onClick={() => decide(p, true)}><Check className="w-4 h-4 mr-1" /> Approva</Button>
                                            <Button size="sm" variant="outline" disabled={lavoro} onClick={() => decide(p, false)}><X className="w-4 h-4 mr-1" /> Respingi</Button>
                                        </div>
                                    </>
                                )}
                            </div>
                        ))}
                    </CardContent>
                </Card>
            )}

            <Card>
                <CardContent className="p-5 space-y-4">
                    <div>
                        <h2 className="font-semibold">Regole attive</h2>
                        <p className="text-sm text-muted-foreground">{eAdmin ? 'Tocca una casella per proporre un cambiamento.' : 'Solo il super admin propone; tu approvi o respingi.'} Un tipo di dato nuovo nasce visibile a nessuno.</p>
                    </div>
                    <div className="overflow-x-auto">
                        <table className="w-full text-sm">
                            <thead>
                                <tr className="text-left text-muted-foreground border-b">
                                    <th className="py-2 pr-4 font-medium">Funzione</th>
                                    {DATI.map(d => <th key={d.chiave} className="py-2 pr-4 font-medium">{d.etichetta}</th>)}
                                </tr>
                            </thead>
                            <tbody>
                                {ORDINE_FUNZIONI.map(f => (
                                    <tr key={f} className="border-b last:border-0">
                                        <td className="py-2 pr-4">{nomeFunzione(f)}</td>
                                        {DATI.map(d => {
                                            const att = attesaPer(d.chiave, f);
                                            return (
                                                <td key={d.chiave} className="py-2 pr-4">
                                                    <button type="button" disabled={!eAdmin || !!att} onClick={() => apri(d.chiave, f)} className={eAdmin && !att ? 'hover:opacity-70' : 'cursor-default'}>
                                                        <Livello chiave={livelloDi(d.chiave, f)} />
                                                    </button>
                                                    {att && <span className="ml-2 text-xs text-amber-700">→ {LIVELLI[att.livello_proposto]?.etichetta} (in attesa)</span>}
                                                </td>
                                            );
                                        })}
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    </div>
                </CardContent>
            </Card>

            {eAdmin && scelta && (
                <Card className="border-primary">
                    <CardContent className="p-5 space-y-3">
                        <h2 className="font-semibold">{VOCI_SOLO_ADMIN.includes(scelta.dato) ? 'Cambia la regola (decide l’admin)' : 'Proponi un cambiamento'}</h2>
                        <p className="text-sm">{nomeFunzione(scelta.funzione)} · {nomeDato(scelta.dato)}</p>
                        <div className="grid gap-2 sm:grid-cols-2">
                            {Object.entries(LIVELLI).map(([k, l]) => (
                                <label key={k} className={`flex items-start gap-2 rounded-lg border p-3 cursor-pointer ${livello === k ? 'border-primary bg-muted' : ''}`}>
                                    <input type="radio" name="livello" className="mt-1" checked={livello === k} onChange={() => setLivello(k)} />
                                    <span><span className="block text-sm font-medium">{l.etichetta}</span><span className="block text-xs text-muted-foreground">{l.spiega}</span></span>
                                </label>
                            ))}
                        </div>
                        <Textarea rows={3} placeholder={VOCI_SOLO_ADMIN.includes(scelta.dato) ? 'Perché? (almeno 10 caratteri: resta nello storico)' : 'Perché? (almeno 10 caratteri: il DPO lo legge)'} value={motivo} onChange={e => setMotivo(e.target.value)} />
                        <div className="flex gap-2">
                            <Button disabled={!motivoOk || lavoro} onClick={invia}>{VOCI_SOLO_ADMIN.includes(scelta.dato) ? 'Applica' : 'Invia al DPO'}</Button>
                            <Button variant="outline" onClick={() => setScelta(null)}>Annulla</Button>
                        </div>
                    </CardContent>
                </Card>
            )}

            <Card>
                <CardContent className="p-5 space-y-3">
                    <h2 className="font-semibold flex items-center gap-2"><Eye className="w-4 h-4" /> Vedi come</h2>
                    <p className="text-sm text-muted-foreground">Scegli una funzione e guarda cosa vedrebbe, con le regole attive adesso.</p>
                    <select className="rounded-md border bg-background px-3 py-2 text-sm" value={comeFunzione} onChange={e => setComeFunzione(e.target.value)}>
                        <option value="">Scegli una funzione…</option>
                        {ORDINE_FUNZIONI.map(f => <option key={f} value={f}>{nomeFunzione(f)}</option>)}
                    </select>
                    {comeFunzione && (
                        <ul className="space-y-2 text-sm">
                            {DATI.map(d => (
                                <li key={d.chiave}><strong>{nomeDato(d.chiave)}:</strong> <Livello chiave={livelloDi(d.chiave, comeFunzione)} /> <span className="text-muted-foreground">— {LIVELLI[livelloDi(d.chiave, comeFunzione)]?.spiega}</span></li>
                            ))}
                        </ul>
                    )}
                </CardContent>
            </Card>

            <Card>
                <CardContent className="p-5 space-y-3">
                    <h2 className="font-semibold flex items-center gap-2"><History className="w-4 h-4" /> Storico</h2>
                    {proposte.length === 0 ? <p className="text-sm text-muted-foreground">Nessuna modifica proposta finora.</p> : (
                        <ul className="space-y-3">
                            {proposte.map(p => (
                                <li key={p.id} className="text-sm border-b last:border-0 pb-3">
                                    <div className="flex flex-wrap items-center gap-2">
                                        <strong>{nomeFunzione(p.funzione)}</strong> · {nomeDato(p.dato)}: <Livello chiave={p.livello_attuale} /> → <Livello chiave={p.livello_proposto} />
                                        <span className={`rounded-full px-2.5 py-0.5 text-xs font-medium ${STATO_PROPOSTA[p.stato]?.classe}`}>{STATO_PROPOSTA[p.stato]?.etichetta}</span>
                                    </div>
                                    <p className="text-muted-foreground">Proposta il {quando(p.proposta_il)} — {p.motivo}</p>
                                    {p.deciso_il && <p className="text-muted-foreground">Deciso il {quando(p.deciso_il)}{p.motivo_decisione ? ` — ${p.motivo_decisione}` : ''}</p>}
                                </li>
                            ))}
                        </ul>
                    )}
                </CardContent>
            </Card>

            <Card>
                <CardContent className="p-5 space-y-3">
                    <h2 className="font-semibold flex items-center gap-2"><Eye className="w-4 h-4" /> Ultime letture</h2>
                    <p className="text-sm text-muted-foreground">Chi ha aperto una scheda cliente. Una riga ogni 10 minuti per la stessa persona e lo stesso fascicolo. Non si cancella.</p>
                    {letture.length === 0 ? <p className="text-sm text-muted-foreground">Nessuna lettura registrata finora.</p> : (
                        <ul className="space-y-1.5 text-sm">
                            {letture.map(l => (
                                <li key={l.id} className="flex flex-wrap gap-x-3 border-b last:border-0 pb-1.5">
                                    <span className="text-muted-foreground">{quando(l.il)}</span>
                                    <span>{[l.attore?.nome, l.attore?.cognome].filter(Boolean).join(' ') || 'Persona non più presente'}</span>
                                    <span className="text-muted-foreground">ha aperto {l.entita_tipo === 'persona' ? 'una scheda cliente' : l.entita_tipo}</span>
                                </li>
                            ))}
                        </ul>
                    )}
                </CardContent>
            </Card>
        </div>
    );
};

export default VisibilitaPage;
