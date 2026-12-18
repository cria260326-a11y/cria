import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Helmet } from 'react-helmet';
import { NavLink, useParams } from 'react-router-dom';
import { CheckCircle2, XCircle, AlertTriangle, HelpCircle, RefreshCw, Cloud, HardDrive } from 'lucide-react';
import { Card, CardContent } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { FUNZIONI, funzioniDi } from '@/data/operatori';
import {
    TIPI_INTERVENTO, GRUPPI_ACCESSI, RUOLI_ACCESSI, usePermessiIt, caricaStatoReparti, caricaInterventi, nuovoIntervento,
    caricaAccessi, caricaOperazioni, caricaBackup,
} from '@/lib/itFonte';

// ═════════════════════════════════════════════════════════════════════════════
// REPARTO INFORMATICO — per il tecnico (funzione 'it') e l'admin.
// Il cruscotto: un riquadro grande per blocco, verde o rosso, aggiornato dalla
// sentinella ogni 15 minuti. Poi i registri: interventi, accessi, operazioni,
// e gli esiti dei backup.
// ═════════════════════════════════════════════════════════════════════════════

// voce = la regola di visibilità che apre la sezione (la decide l'amministrazione).
const SEZIONI = [
    { chiave: '', etichetta: 'Cruscotto', voce: 'cruscotto_it' },
    { chiave: 'interventi', etichetta: 'Registro interventi', voce: 'registro_interventi' },
    { chiave: 'accessi', etichetta: 'Accessi', voce: 'registro_accessi' },
    { chiave: 'operazioni', etichetta: 'Operazioni', voce: 'registro_operazioni' },
    { chiave: 'backup', etichetta: 'Backup', voce: 'cruscotto_it' },
];

const COLORI = {
    verde: { fondo: 'bg-green-600', icona: CheckCircle2, parola: 'Funziona' },
    giallo: { fondo: 'bg-amber-500', icona: AlertTriangle, parola: 'Attenzione' },
    rosso: { fondo: 'bg-red-600', icona: XCircle, parola: 'GUASTO' },
    nessuno: { fondo: 'bg-gray-400', icona: HelpCircle, parola: 'Mai controllato' },
};

const oggiIso = () => {
    const d = new Date();
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};
const quando = (iso) => {
    if (!iso) return '—';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '—';
    return `${d.toLocaleDateString('it-IT')} alle ${d.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' })}`;
};
const peso = (byte) => {
    if (byte == null) return '—';
    if (byte < 1024 * 1024) return `${Math.round(byte / 1024)} KB`;
    return `${(byte / 1024 / 1024).toFixed(1)} MB`;
};

const Avviso = ({ testo }) => <p className="py-10 text-center text-sm text-muted-foreground">{testo}</p>;
const NotaDemo = ({ demo }) => demo
    ? <p className="text-xs text-amber-700 bg-amber-50 border border-amber-200 rounded-md px-3 py-2">Modo demo: dati di esempio, non quelli veri.</p>
    : null;

// ─── Cruscotto ────────────────────────────────────────────────────────────────
// Riquadro compatto: nome, stato con icona, ultimo controllo; il dettaglio solo se giallo o rosso.
const Riquadro = ({ r }) => {
    const c = COLORI[r.stato] || COLORI.nessuno;
    const Icona = c.icona;
    return (
        <div className={`${c.fondo} text-white rounded-xl px-3.5 py-2.5 shadow-sm flex flex-col gap-0.5`}>
            <h3 className="text-sm font-semibold leading-snug">{r.nome}</h3>
            <p className="flex items-center gap-1.5 text-sm font-bold">
                <Icona className="w-4 h-4 flex-shrink-0" aria-hidden="true" /> {c.parola}
            </p>
            {r.dettaglio && r.stato !== 'verde' && <p className="text-xs font-medium bg-black/15 rounded px-2 py-0.5 leading-snug">{r.dettaglio}</p>}
            <p className="text-[11px] opacity-90">Ultimo controllo: {quando(r.controllatoIl)}</p>
        </div>
    );
};

const Cruscotto = () => {
    const [stato, setStato] = useState(null);
    const carica = useCallback(async () => setStato(await caricaStatoReparti()), []);
    useEffect(() => {
        carica();
        const giro = setInterval(carica, 60000);
        return () => clearInterval(giro);
    }, [carica]);
    if (!stato) return <Avviso testo="Carico lo stato dei blocchi…" />;
    if (!stato.ok) return <Avviso testo={stato.messaggio} />;
    const conta = (s) => stato.righe.filter(r => r.stato === s).length;
    const rossi = conta('rosso');
    return (
        <div className="space-y-5">
            <NotaDemo demo={stato.demo} />
            <div className={`rounded-2xl px-6 py-5 text-white flex flex-wrap items-center justify-between gap-4 ${rossi ? 'bg-red-700' : 'bg-green-700'}`}>
                <p className="text-2xl font-bold">
                    {rossi ? `${rossi} blocc${rossi === 1 ? 'o' : 'hi'} in guasto` : 'Tutti i blocchi funzionano'}
                </p>
                <div className="flex items-center gap-5 text-lg font-semibold">
                    {[['bg-green-400', conta('verde'), 'verdi'], ['bg-amber-300', conta('giallo'), 'gialli'], ['bg-red-400', rossi, 'rossi']].map(([c, n, t]) => (
                        <span key={t} className="inline-flex items-center gap-2" title={t}><span className={`w-4 h-4 rounded-full ${c} ring-2 ring-white`} />{n}</span>
                    ))}
                    <Button variant="secondary" size="sm" onClick={carica} className="gap-2"><RefreshCw className="w-4 h-4" /> Aggiorna</Button>
                </div>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-3 items-start">
                {[...stato.righe].sort((a, b) => (a.stato === 'rosso' ? 0 : 1) - (b.stato === 'rosso' ? 0 : 1) || a.ordine - b.ordine)
                    .map(r => <Riquadro key={r.reparto} r={r} />)}
            </div>
            <p className="text-xs text-muted-foreground">La sentinella prova ogni blocco ogni 15 minuti. Quando un blocco diventa rosso, il tecnico riceve email, SMS e notifica in app, e il guasto resta nel registro degli interventi.</p>
        </div>
    );
};

// ─── Registro interventi ─────────────────────────────────────────────────────
const Interventi = ({ operatore }) => {
    const [reparti, setReparti] = useState([]);
    const [filtro, setFiltro] = useState({ reparto: '', tipo: '' });
    const [elenco, setElenco] = useState(null);
    const [modulo, setModulo] = useState({ reparto: '', tipo: 'intervento', descrizione: '' });
    const [esito, setEsito] = useState(null);

    const carica = useCallback(async () => setElenco(await caricaInterventi(filtro)), [filtro]);
    useEffect(() => { carica(); }, [carica]);
    useEffect(() => { caricaStatoReparti().then(s => s.ok && setReparti(s.righe)); }, []);
    const nomeReparto = (c) => reparti.find(r => r.reparto === c)?.nome || c;

    const salva = async (e) => {
        e.preventDefault();
        const r = await nuovoIntervento(modulo, operatore ? `${operatore.cognome || ''} ${operatore.nome || ''}`.trim() : 'tu');
        setEsito(r);
        if (r.ok) { setModulo(m => ({ ...m, descrizione: '' })); carica(); }
    };

    return (
        <div className="space-y-5">
            <Card>
                <CardContent className="p-5">
                    <form onSubmit={salva} className="space-y-3">
                        <h3 className="font-semibold text-foreground">Nuovo intervento</h3>
                        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                            <label className="text-sm space-y-1">
                                <span className="text-muted-foreground">Reparto</span>
                                <select className="w-full h-10 rounded-md border border-input bg-background px-3 text-sm" value={modulo.reparto}
                                    onChange={e => setModulo(m => ({ ...m, reparto: e.target.value }))} required>
                                    <option value="">Scegli…</option>
                                    {reparti.map(r => <option key={r.reparto} value={r.reparto}>{r.nome}</option>)}
                                </select>
                            </label>
                            <label className="text-sm space-y-1">
                                <span className="text-muted-foreground">Tipo</span>
                                <select className="w-full h-10 rounded-md border border-input bg-background px-3 text-sm" value={modulo.tipo}
                                    onChange={e => setModulo(m => ({ ...m, tipo: e.target.value }))}>
                                    {Object.entries(TIPI_INTERVENTO).map(([k, v]) => <option key={k} value={k}>{v.etichetta}</option>)}
                                </select>
                            </label>
                        </div>
                        <label className="text-sm space-y-1 block">
                            <span className="text-muted-foreground">Cosa è successo e cosa è stato fatto</span>
                            <Textarea rows={3} value={modulo.descrizione} onChange={e => setModulo(m => ({ ...m, descrizione: e.target.value }))} />
                        </label>
                        <div className="flex items-center gap-3">
                            <Button type="submit">Registra</Button>
                            {esito && <span className={`text-sm ${esito.ok ? 'text-green-700' : 'text-red-600'}`}>{esito.ok ? 'Registrato.' : esito.messaggio}</span>}
                        </div>
                        <p className="text-xs text-muted-foreground">La prova di ripristino mensile si registra qui con il tipo «Prova di ripristino».</p>
                    </form>
                </CardContent>
            </Card>

            <div className="flex flex-wrap gap-3">
                <select className="h-9 rounded-md border border-input bg-background px-3 text-sm" value={filtro.reparto} onChange={e => setFiltro(f => ({ ...f, reparto: e.target.value }))}>
                    <option value="">Tutti i blocchi</option>
                    {reparti.map(r => <option key={r.reparto} value={r.reparto}>{r.nome}</option>)}
                </select>
                <select className="h-9 rounded-md border border-input bg-background px-3 text-sm" value={filtro.tipo} onChange={e => setFiltro(f => ({ ...f, tipo: e.target.value }))}>
                    <option value="">Tutti i tipi</option>
                    {Object.entries(TIPI_INTERVENTO).map(([k, v]) => <option key={k} value={k}>{v.etichetta}</option>)}
                </select>
            </div>

            <Card>
                <CardContent className="p-0">
                    {!elenco && <Avviso testo="Carico il registro…" />}
                    {elenco && !elenco.ok && <Avviso testo={elenco.messaggio} />}
                    {elenco?.ok && elenco.righe.length === 0 && <Avviso testo="Nessun intervento registrato." />}
                    {elenco?.ok && elenco.righe.length > 0 && (
                        <ul className="divide-y divide-border">
                            {elenco.righe.map(r => (
                                <li key={r.id} className="p-4 space-y-1">
                                    <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-sm">
                                        <span className={`rounded-full px-2.5 py-0.5 text-xs font-semibold ${TIPI_INTERVENTO[r.tipo]?.classe || 'bg-muted'}`}>{TIPI_INTERVENTO[r.tipo]?.etichetta || r.tipo}</span>
                                        <span className="font-semibold text-foreground">{nomeReparto(r.reparto)}</span>
                                        <span className="text-xs text-muted-foreground">{quando(r.il)}</span>
                                        <span className="text-xs text-muted-foreground">· {r.operatore || 'sistema'}</span>
                                    </div>
                                    <p className="text-sm text-foreground">{r.descrizione}</p>
                                </li>
                            ))}
                        </ul>
                    )}
                </CardContent>
            </Card>
        </div>
    );
};

// ─── Accessi ─────────────────────────────────────────────────────────────────
const COLORE_GRUPPO = {
    interni: 'bg-indigo-100 text-indigo-800', proprietari: 'bg-teal-100 text-teal-800', inquilini: 'bg-sky-100 text-sky-800',
    clienti_verifiche: 'bg-cyan-100 text-cyan-800', agenzie: 'bg-orange-100 text-orange-800', commerciali: 'bg-amber-100 text-amber-800',
    avvocati: 'bg-purple-100 text-purple-800', altri: 'bg-gray-100 text-gray-700',
};
const Accessi = () => {
    const [filtro, setFiltro] = useState({ giorno: oggiIso(), persona: '', gruppo: '', ruolo: '' });
    const [elenco, setElenco] = useState(null);
    useEffect(() => { let vivo = true; caricaAccessi(filtro).then(r => vivo && setElenco(r)); return () => { vivo = false; }; }, [filtro]);
    // Riassunto per persona: prima entrata e ultima uscita del giorno.
    const perPersona = useMemo(() => {
        if (!elenco?.ok) return [];
        const m = {};
        for (const r of elenco.righe) {
            const k = r.persona_nome;
            m[k] = m[k] || { nome: k, entrata: null, uscita: null, volte: 0 };
            m[k].volte += 1;
            if (r.evento === 'entrata' && (!m[k].entrata || r.il < m[k].entrata)) m[k].entrata = r.il;
            if (r.evento === 'uscita' && (!m[k].uscita || r.il > m[k].uscita)) m[k].uscita = r.il;
        }
        return Object.values(m).sort((a, b) => a.nome.localeCompare(b.nome));
    }, [elenco]);
    const ora = (iso) => iso ? new Date(iso).toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' }) : '—';

    return (
        <div className="space-y-5">
            <NotaDemo demo={elenco?.demo} />
            <div className="flex flex-wrap gap-3">
                <Input type="date" className="w-44" value={filtro.giorno} onChange={e => setFiltro(f => ({ ...f, giorno: e.target.value }))} />
                <Input placeholder="Cerca una persona" className="w-56" value={filtro.persona} onChange={e => setFiltro(f => ({ ...f, persona: e.target.value }))} />
                <select aria-label="Gruppo" className="h-10 rounded-md border border-input bg-background px-3 text-sm" value={filtro.gruppo} onChange={e => setFiltro(f => ({ ...f, gruppo: e.target.value }))}>
                    <option value="">Tutti i gruppi</option>
                    {Object.entries(GRUPPI_ACCESSI).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                </select>
                <select aria-label="Ruolo" className="h-10 rounded-md border border-input bg-background px-3 text-sm" value={filtro.ruolo} onChange={e => setFiltro(f => ({ ...f, ruolo: e.target.value }))}>
                    <option value="">Ogni ruolo</option>
                    {Object.entries(RUOLI_ACCESSI).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                    <optgroup label="Funzione interna">
                        {Object.entries(FUNZIONI).map(([k, v]) => <option key={k} value={k}>{v.etichetta}</option>)}
                    </optgroup>
                </select>
            </div>
            {perPersona.length > 0 && (
                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
                    {perPersona.map(p => (
                        <div key={p.nome} className="rounded-xl border border-border bg-card p-4">
                            <p className="font-semibold text-foreground truncate">{p.nome}</p>
                            <p className="text-sm text-muted-foreground">Entrata {ora(p.entrata)} · Uscita {ora(p.uscita)}</p>
                        </div>
                    ))}
                </div>
            )}
            <Card>
                <CardContent className="p-0 overflow-x-auto">
                    {!elenco && <Avviso testo="Carico gli accessi…" />}
                    {elenco && !elenco.ok && <Avviso testo={elenco.messaggio} />}
                    {elenco?.ok && elenco.righe.length === 0 && <Avviso testo="Nessun accesso in questo giorno." />}
                    {elenco?.ok && elenco.righe.length > 0 && (
                        <table className="w-full text-sm">
                            <thead className="bg-muted/50 text-left text-xs uppercase text-muted-foreground">
                                <tr><th className="px-4 py-2">Quando</th><th className="px-4 py-2">Persona</th><th className="px-4 py-2">Gruppo e ruolo</th><th className="px-4 py-2">Evento</th><th className="px-4 py-2">Da dove</th></tr>
                            </thead>
                            <tbody className="divide-y divide-border">
                                {elenco.righe.map(r => (
                                    <tr key={r.id}>
                                        <td className="px-4 py-2 whitespace-nowrap">{quando(r.il)}</td>
                                        <td className="px-4 py-2">{r.persona_nome}</td>
                                        <td className="px-4 py-2 text-xs">
                                            {(r.gruppi || []).map(g => (
                                                <span key={g} className={`mr-1 rounded-full px-2 py-0.5 font-semibold ${COLORE_GRUPPO[g] || 'bg-gray-100 text-gray-700'}`}>{GRUPPI_ACCESSI[g] || g}</span>
                                            ))}
                                            <span className="text-muted-foreground">{[...(r.ruoli || []), ...(r.funzione ? String(r.funzione).split(',').map(f => FUNZIONI[f]?.etichetta || f) : [])].filter(Boolean).join(', ')}</span>
                                        </td>
                                        <td className="px-4 py-2">
                                            <span className={`rounded-full px-2 py-0.5 text-xs font-semibold ${r.evento === 'entrata' ? 'bg-green-100 text-green-800' : 'bg-gray-200 text-gray-800'}`}>{r.evento}</span>
                                        </td>
                                        <td className="px-4 py-2 text-muted-foreground">{r.dettaglio || '—'}</td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    )}
                </CardContent>
            </Card>
        </div>
    );
};

// ─── Operazioni ──────────────────────────────────────────────────────────────
const CAMBI_MOSTRATI = 4;
const Cambi = ({ colonne }) => {
    if (!colonne) return <span className="text-muted-foreground">—</span>;
    const voci = Object.entries(colonne);
    const testo = (v) => (v === null || v === undefined ? '∅' : typeof v === 'object' ? JSON.stringify(v) : String(v));
    return (
        <span className="text-xs">
            {voci.slice(0, CAMBI_MOSTRATI).map(([k, [prima, dopo]]) => (
                <span key={k} className="block"><b>{k}</b>: {testo(prima).slice(0, 40)} → {testo(dopo).slice(0, 40)}</span>
            ))}
            {voci.length > CAMBI_MOSTRATI && <span className="text-muted-foreground">e altre {voci.length - CAMBI_MOSTRATI}</span>}
        </span>
    );
};
const COLORE_OPERAZIONE = { INSERT: 'bg-green-100 text-green-800', UPDATE: 'bg-sky-100 text-sky-800', DELETE: 'bg-red-100 text-red-800' };
const NOME_OPERAZIONE = { INSERT: 'creazione', UPDATE: 'modifica', DELETE: 'cancellazione' };

const Operazioni = () => {
    const [filtro, setFiltro] = useState({ giorno: oggiIso(), operatore: '', tabella: '' });
    const [elenco, setElenco] = useState(null);
    useEffect(() => {
        let vivo = true;
        const t = setTimeout(() => caricaOperazioni(filtro).then(r => vivo && setElenco(r)), 250);
        return () => { vivo = false; clearTimeout(t); };
    }, [filtro]);
    return (
        <div className="space-y-5">
            <NotaDemo demo={elenco?.demo} />
            <div className="flex flex-wrap gap-3">
                <Input type="date" className="w-44" value={filtro.giorno} onChange={e => setFiltro(f => ({ ...f, giorno: e.target.value }))} />
                <Input placeholder="Operatore (o «sistema»)" className="w-56" value={filtro.operatore} onChange={e => setFiltro(f => ({ ...f, operatore: e.target.value }))} />
                <Input placeholder="Tabella (es. contratti)" className="w-56" value={filtro.tabella} onChange={e => setFiltro(f => ({ ...f, tabella: e.target.value.trim() }))} />
            </div>
            <Card>
                <CardContent className="p-0 overflow-x-auto">
                    {!elenco && <Avviso testo="Carico le operazioni…" />}
                    {elenco && !elenco.ok && <Avviso testo={elenco.messaggio} />}
                    {elenco?.ok && elenco.righe.length === 0 && <Avviso testo="Nessuna operazione con questi filtri." />}
                    {elenco?.ok && elenco.righe.length > 0 && (
                        <table className="w-full text-sm">
                            <thead className="bg-muted/50 text-left text-xs uppercase text-muted-foreground">
                                <tr><th className="px-4 py-2">Quando</th><th className="px-4 py-2">Operatore</th><th className="px-4 py-2">Cosa</th><th className="px-4 py-2">Tabella</th><th className="px-4 py-2">Riga</th><th className="px-4 py-2">Colonne cambiate</th></tr>
                            </thead>
                            <tbody className="divide-y divide-border align-top">
                                {elenco.righe.map(r => (
                                    <tr key={r.id}>
                                        <td className="px-4 py-2 whitespace-nowrap">{quando(r.il)}</td>
                                        <td className="px-4 py-2">{r.operatore}</td>
                                        <td className="px-4 py-2"><span className={`rounded-full px-2 py-0.5 text-xs font-semibold ${COLORE_OPERAZIONE[r.operazione]}`}>{NOME_OPERAZIONE[r.operazione] || r.operazione}</span></td>
                                        <td className="px-4 py-2 font-mono text-xs">{r.tabella}</td>
                                        <td className="px-4 py-2 font-mono text-xs break-all">{r.chiave || '—'}</td>
                                        <td className="px-4 py-2"><Cambi colonne={r.colonne} /></td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    )}
                </CardContent>
            </Card>
            <p className="text-xs text-muted-foreground">Si vedono le ultime 500 operazioni che corrispondono ai filtri.</p>
        </div>
    );
};

// ─── Backup ──────────────────────────────────────────────────────────────────
const UltimaCopia = ({ titolo, icona: Icona, riga }) => {
    const vecchia = riga && (Date.now() - new Date(riga.eseguito_il).getTime()) > 26 * 3600 * 1000;
    const colore = !riga ? 'bg-gray-400' : riga.esito !== 'ok' || vecchia ? 'bg-red-600' : 'bg-green-600';
    return (
        <div className={`${colore} text-white rounded-2xl p-6 min-h-[170px] flex flex-col justify-between`}>
            <div className="flex items-start justify-between">
                <h3 className="text-xl font-bold">{titolo}</h3>
                <Icona className="w-12 h-12" aria-hidden="true" />
            </div>
            {riga ? (
                <div className="space-y-1">
                    <p className="text-2xl font-extrabold">{riga.esito === 'ok' ? (vecchia ? 'Troppo vecchia' : 'Copia valida') : 'Copia in errore'}</p>
                    <p className="text-sm">{quando(riga.eseguito_il)} · {peso(riga.dimensione_byte)}</p>
                    {riga.note && <p className="text-xs bg-black/15 rounded px-2 py-1">{riga.note}</p>}
                </div>
            ) : <p className="text-2xl font-extrabold">Nessuna copia ancora</p>}
        </div>
    );
};

const Backup = () => {
    const [elenco, setElenco] = useState(null);
    useEffect(() => { caricaBackup().then(setElenco); }, []);
    const ultima = (d) => elenco?.ok ? elenco.righe.find(r => r.destinazione === d) : null;
    return (
        <div className="space-y-5">
            <NotaDemo demo={elenco?.demo} />
            <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
                <UltimaCopia titolo="Server cloud (secondo provider)" icona={Cloud} riga={ultima('cloud')} />
                <UltimaCopia titolo="PC del reparto tecnico" icona={HardDrive} riga={ultima('pc')} />
            </div>
            <Card>
                <CardContent className="p-0 overflow-x-auto">
                    {!elenco && <Avviso testo="Carico gli esiti…" />}
                    {elenco && !elenco.ok && <Avviso testo={elenco.messaggio} />}
                    {elenco?.ok && elenco.righe.length === 0 && <Avviso testo="Nessun backup registrato: gli script di ops/ scrivono qui l'esito di ogni copia." />}
                    {elenco?.ok && elenco.righe.length > 0 && (
                        <table className="w-full text-sm">
                            <thead className="bg-muted/50 text-left text-xs uppercase text-muted-foreground">
                                <tr><th className="px-4 py-2">Quando</th><th className="px-4 py-2">Dove</th><th className="px-4 py-2">Esito</th><th className="px-4 py-2">Peso</th><th className="px-4 py-2">Archivio</th><th className="px-4 py-2">Note</th></tr>
                            </thead>
                            <tbody className="divide-y divide-border">
                                {elenco.righe.map(r => (
                                    <tr key={r.id}>
                                        <td className="px-4 py-2 whitespace-nowrap">{quando(r.eseguito_il)}</td>
                                        <td className="px-4 py-2">{r.destinazione === 'cloud' ? 'Cloud' : 'PC tecnico'}</td>
                                        <td className="px-4 py-2"><span className={`rounded-full px-2 py-0.5 text-xs font-semibold ${r.esito === 'ok' ? 'bg-green-100 text-green-800' : 'bg-red-100 text-red-800'}`}>{r.esito}</span></td>
                                        <td className="px-4 py-2">{peso(r.dimensione_byte)}</td>
                                        <td className="px-4 py-2 font-mono text-xs">{r.archivio || '—'}</td>
                                        <td className="px-4 py-2 text-muted-foreground">{r.note || '—'}</td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    )}
                </CardContent>
            </Card>
            <p className="text-xs text-muted-foreground">Due copie al giorno, una sul server cloud e una sul PC del reparto tecnico, conservate 30 giorni. Come tornare operativi: ops/RIPRISTINO.md.</p>
        </div>
    );
};

// ─── La pagina ───────────────────────────────────────────────────────────────
const RepartoInformaticoPage = () => {
    const { sezione = '' } = useParams();
    const { operatore } = useOperatoreAttivo();
    const permessi = usePermessiIt(funzioniDi(operatore).join(','));
    const aperte = SEZIONI.filter(s => permessi?.[s.voce]);
    const puo = aperte.length > 0;
    const attiva = aperte.find(s => s.chiave === sezione) || aperte[0] || SEZIONI[0];

    return (
        <>
            <Helmet><title>Reparto informatico - CRIA</title></Helmet>
            <div className="space-y-6">
                <IntestazionePagina
                    titolo={`Reparto informatico · ${attiva.etichetta}`}
                    sottotitolo="Lo stato di ogni blocco della piattaforma, i registri e i backup. Chi vede cosa lo decide l'amministrazione."
                />
                {!permessi ? <Avviso testo="Controllo cosa puoi vedere…" /> : !puo ? <Avviso testo="Nessuna sezione del reparto informatico è aperta per il tuo ruolo: lo decide l'amministrazione (Visibilità e accessi)." /> : (
                    <>
                        <nav className="flex flex-wrap gap-2" aria-label="Sezioni del reparto informatico">
                            {aperte.map(s => (
                                <NavLink key={s.chiave} end to={`/dashboard/admin/it${s.chiave ? `/${s.chiave}` : ''}`}
                                    className={({ isActive }) => `rounded-full px-4 py-1.5 text-sm font-medium border ${isActive ? 'bg-primary text-primary-foreground border-primary' : 'bg-card text-foreground border-border hover:bg-muted'}`}>
                                    {s.etichetta}
                                </NavLink>
                            ))}
                        </nav>
                        {attiva.chiave === '' && <Cruscotto />}
                        {attiva.chiave === 'interventi' && <Interventi operatore={operatore} />}
                        {attiva.chiave === 'accessi' && <Accessi />}
                        {attiva.chiave === 'operazioni' && <Operazioni />}
                        {attiva.chiave === 'backup' && <Backup />}
                    </>
                )}
            </div>
        </>
    );
};

export default RepartoInformaticoPage;
