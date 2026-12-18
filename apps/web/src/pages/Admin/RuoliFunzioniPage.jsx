import React, { useCallback, useEffect, useState } from 'react';
import { Helmet } from 'react-helmet';
import { toast } from 'sonner';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { FUNZIONI } from '@/data/operatori';
import { MODO_DEMO } from '@/lib/supabase';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { assegnaRuolo, cercaPersone, ruoliDisponibili, storicoRuoli, togliRuolo } from '@/lib/ruoliFonte';

// ═════════════════════════════════════════════════════════════════════════════
// RUOLI E FUNZIONI (solo admin). Cerca una persona, vedi ruoli e funzioni,
// aggiungi o togli con un motivo; lo storico resta. Una persona interna può
// avere più funzioni (fase H3): ognuna si aggiunge e si toglie da sola. Il ruolo admin non si
// gestisce da qui (dipende dall'account di accesso) e i propri ruoli li cambia
// un altro admin: lo controlla il database.
// ═════════════════════════════════════════════════════════════════════════════

const NOMI_RUOLI = {
    interno: 'Personale interno', avvocato: 'Avvocato', agenzia: 'Agenzia', commerciale: 'Commerciale',
    cliente: 'Cliente delle verifiche', proprietario: 'Proprietario', inquilino: 'Inquilino', admin: 'Admin',
};
const nomeRuolo = (r) => NOMI_RUOLI[r] || r;
const nomeFunzione = (f) => FUNZIONI[f]?.etichetta || f;
const classeSelect = 'h-10 rounded-md border border-input bg-background px-3 text-sm';
const AZIONI = { assegnato: 'assegnato', tolto: 'tolto', funzione_cambiata: 'funzione cambiata' };
const quando = (iso) => (iso ? new Date(iso).toLocaleString('it-IT', { dateStyle: 'short', timeStyle: 'short' }) : '—');

const RuoliFunzioniPage = () => {
    const { operatore } = useOperatoreAttivo();
    const [ammessi, setAmmessi] = useState({ ruoli: [], funzioni: [] });
    const [testo, setTesto] = useState('');
    const [trovate, setTrovate] = useState([]);
    const [scelta, setScelta] = useState(null);
    const [modulo, setModulo] = useState({ ruolo: 'interno', funzione: '', motivo: '', dal: '' });
    const [togli, setTogli] = useState(null); // { ruolo, funzione, motivo }
    const [storico, setStorico] = useState([]);

    useEffect(() => { ruoliDisponibili().then(r => { if (r.ok) setAmmessi(r); }); }, []);
    const cerca = useCallback(async (t) => {
        const r = await cercaPersone(t);
        if (!r.ok) return toast.error(r.messaggio);
        setTrovate(r.persone);
        return null;
    }, []);
    useEffect(() => {
        if (testo.trim().length < 2) return undefined;
        const t = setTimeout(() => cerca(testo.trim()), 300);
        return () => clearTimeout(t);
    }, [testo, cerca]);
    const ricaricaScelta = useCallback(async (persona) => {
        const r = await cercaPersone(persona.email || persona.nome);
        const aggiornata = r.ok ? r.persone.find(x => x.id === persona.id) : null;
        setScelta(aggiornata || persona);
        const s = await storicoRuoli(persona.id);
        setStorico(s.ok ? s.righe : []);
    }, []);

    if (operatore?.funzione !== 'admin') return <p className="text-sm text-muted-foreground">Questa pagina è solo per l’admin.</p>;

    const aggiungi = async () => {
        const r = await assegnaRuolo({ persona: scelta.id, ...modulo });
        if (!r.ok) return toast.error(r.messaggio);
        toast.success(modulo.ruolo === 'interno' ? 'Funzione aggiunta.' : 'Ruolo assegnato.');
        setModulo(m => ({ ...m, motivo: '' }));
        return ricaricaScelta(scelta);
    };
    const conferma = async () => {
        const r = await togliRuolo({ persona: scelta.id, ruolo: togli.ruolo, funzione: togli.funzione, motivo: togli.motivo });
        if (!r.ok) return toast.error(r.messaggio);
        toast.success(togli.funzione ? 'Funzione tolta.' : 'Ruolo tolto.');
        setTogli(null);
        return ricaricaScelta(scelta);
    };

    return (
        <>
            <Helmet><title>Ruoli e funzioni - CRIA</title></Helmet>
            <div className="space-y-6">
                <IntestazionePagina titolo="Ruoli e funzioni" sottotitolo="Chi è avvocato, agenzia, commerciale, personale interno e con quale funzione (es. responsabile legale). Solo l’admin; ogni cambio con motivo resta nello storico." />
                {MODO_DEMO ? <Card><CardContent className="py-10 text-center text-sm text-muted-foreground">Funziona nel sistema reale.</CardContent></Card> : (
                    <div className="grid lg:grid-cols-[1fr_1.4fr] gap-6 items-start">
                        <Card>
                            <CardContent className="p-4 space-y-3">
                                <Input placeholder="Cerca per nome, cognome o email" value={testo} onChange={e => setTesto(e.target.value)} aria-label="Cerca persona" />
                                {testo.trim().length >= 2 && trovate.length === 0 && <p className="text-sm text-muted-foreground">Nessuna persona trovata.</p>}
                                <ul className="divide-y divide-border">
                                    {trovate.map(p => (
                                        <li key={p.id}>
                                            <button type="button" onClick={() => ricaricaScelta(p)} className={`w-full text-left py-2 px-2 rounded hover:bg-muted ${scelta?.id === p.id ? 'bg-muted' : ''}`}>
                                                <span className="block text-sm font-medium">{p.nome || '—'}</span>
                                                <span className="block text-xs text-muted-foreground">{p.email || 'senza email'} · {p.ruoli.length ? p.ruoli.map(r => r.funzione ? `${nomeRuolo(r.ruolo)} (${nomeFunzione(r.funzione)})` : nomeRuolo(r.ruolo)).join(', ') : 'nessun ruolo'}</span>
                                            </button>
                                        </li>
                                    ))}
                                </ul>
                            </CardContent>
                        </Card>

                        {scelta ? (
                            <div className="space-y-4">
                                <Card>
                                    <CardContent className="p-4 space-y-3">
                                        <h2 className="font-semibold">{scelta.nome}</h2>
                                        <p className="text-xs text-muted-foreground">{scelta.email || 'senza email'}{scelta.conAccount ? '' : ' · senza account di accesso'}</p>
                                        {scelta.ruoli.length === 0 && <p className="text-sm text-muted-foreground">Nessun ruolo.</p>}
                                        <ul className="space-y-2">
                                            {scelta.ruoli.map(r => (
                                                <li key={`${r.ruolo}:${r.funzione || ''}`} className="flex flex-wrap items-center gap-2 text-sm">
                                                    <span className="rounded-full bg-muted px-3 py-1 font-medium">{nomeRuolo(r.ruolo)}{r.funzione ? ` · ${nomeFunzione(r.funzione)}` : ''}</span>
                                                    {r.dal && <span className="text-xs text-muted-foreground">dal {new Date(r.dal).toLocaleDateString('it-IT')}</span>}
                                                    {r.ruolo !== 'admin' && <Button size="sm" variant="ghost" className="text-red-600" onClick={() => setTogli({ ruolo: r.ruolo, funzione: r.funzione || null, motivo: '' })}>Togli</Button>}
                                                </li>
                                            ))}
                                        </ul>
                                        {togli && (
                                            <div className="space-y-2 border-t pt-3">
                                                <p className="text-sm">{togli.funzione ? <>Togliere la funzione <strong>{nomeFunzione(togli.funzione)}</strong>? Le altre restano.</> : <>Togliere il ruolo <strong>{nomeRuolo(togli.ruolo)}</strong>?</>}</p>
                                                <Textarea rows={2} placeholder="Motivo (resta nello storico)" value={togli.motivo} onChange={e => setTogli(t => ({ ...t, motivo: e.target.value }))} />
                                                <div className="flex gap-2">
                                                    <Button size="sm" variant="destructive" disabled={togli.motivo.trim().length < 5} onClick={conferma}>{togli.funzione ? 'Togli la funzione' : 'Togli il ruolo'}</Button>
                                                    <Button size="sm" variant="ghost" onClick={() => setTogli(null)}>Annulla</Button>
                                                </div>
                                            </div>
                                        )}
                                    </CardContent>
                                </Card>
                                <Card>
                                    <CardContent className="p-4 space-y-3">
                                        <h3 className="font-semibold text-sm">Aggiungi un ruolo o una funzione</h3>
                                        <div className="flex flex-wrap gap-2">
                                            <select aria-label="Ruolo" className={classeSelect} value={modulo.ruolo} onChange={e => setModulo(m => ({ ...m, ruolo: e.target.value }))}>
                                                {ammessi.ruoli.map(r => <option key={r} value={r}>{nomeRuolo(r)}</option>)}
                                            </select>
                                            {modulo.ruolo === 'interno' && (
                                                <select aria-label="Funzione" className={classeSelect} value={modulo.funzione} onChange={e => setModulo(m => ({ ...m, funzione: e.target.value }))}>
                                                    <option value="">Scegli la funzione…</option>
                                                    {ammessi.funzioni.filter(f => !scelta.ruoli.some(r => r.ruolo === 'interno' && r.funzione === f)).map(f => <option key={f} value={f}>{nomeFunzione(f)}</option>)}
                                                </select>
                                            )}
                                            <Input type="date" className="w-44" aria-label="Dal" value={modulo.dal} onChange={e => setModulo(m => ({ ...m, dal: e.target.value }))} />
                                        </div>
                                        <Textarea rows={2} placeholder="Motivo (almeno 5 caratteri, resta nello storico)" value={modulo.motivo} onChange={e => setModulo(m => ({ ...m, motivo: e.target.value }))} />
                                        <p className="text-xs text-muted-foreground">Una persona interna può avere più funzioni: quella scelta si aggiunge alle altre, e vede i menu di tutte.</p>
                                        <Button size="sm" disabled={modulo.motivo.trim().length < 5 || (modulo.ruolo === 'interno' && !modulo.funzione)} onClick={aggiungi}>Conferma</Button>
                                    </CardContent>
                                </Card>
                                <Card>
                                    <CardContent className="p-4 space-y-2">
                                        <h3 className="font-semibold text-sm">Storico</h3>
                                        {storico.length === 0 && <p className="text-sm text-muted-foreground">Nessun cambio registrato.</p>}
                                        <ul className="divide-y divide-border">
                                            {storico.map(s => (
                                                <li key={s.id} className="py-2 text-sm">
                                                    <span className="font-medium">{nomeRuolo(s.ruolo)} {AZIONI[s.azione] || s.azione}</span>
                                                    {(s.funzionePrima || s.funzione) && <span className="text-muted-foreground"> · {s.azione === 'tolto' ? nomeFunzione(s.funzionePrima) : `${s.funzionePrima ? `${nomeFunzione(s.funzionePrima)} → ` : ''}${s.funzione ? nomeFunzione(s.funzione) : ''}`}</span>}
                                                    <span className="block text-xs text-muted-foreground">{quando(s.il)} · {s.fattoDa || 'admin'} · {s.motivo}</span>
                                                </li>
                                            ))}
                                        </ul>
                                    </CardContent>
                                </Card>
                            </div>
                        ) : <p className="text-sm text-muted-foreground">Cerca una persona per vederne ruoli e funzioni.</p>}
                    </div>
                )}
            </div>
        </>
    );
};

export default RuoliFunzioniPage;
