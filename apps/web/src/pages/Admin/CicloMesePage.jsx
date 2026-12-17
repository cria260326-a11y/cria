import React, { useMemo } from 'react';
import { Helmet } from 'react-helmet';
import { Link } from 'react-router-dom';
import {
    AlertTriangle, ArrowRight, Banknote, Bell, CheckCircle2, ChevronRight, CreditCard, Gavel, HandCoins,
    ArrowLeftRight, Scale, ShieldAlert, Umbrella, Handshake, Wallet, Siren,
} from 'lucide-react';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { FUNZIONI } from '@/data/operatori';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { useRiepilogoCicloMensile } from '@/lib/incassiDemo';
import { useRiepilogoGaranzia } from '@/lib/garanziaDemo';

// ═════════════════════════════════════════════════════════════════════════════
// IL CICLO DEL MESE — la schermata di chi lavora gli incassi e la morosità.
// Cinque fasi, nell'ordine in cui accadono, e dentro ognuna i numeri che
// contano e un clic per entrare nella schermata giusta. Le fasi e le code che
// spettano alla propria funzione sono in evidenza; il resto si vede, ma più
// piano. I numeri sono quelli dei riepiloghi delle schermate: stessa fonte,
// stesse cifre del «Lavoro di oggi».
// ═════════════════════════════════════════════════════════════════════════════

const FASI = [
    {
        id: 'incasso', numero: 1, titolo: 'Incasso', quando: 'Giorni 1–5', chi: 'Incassi', icona: Wallet, tono: 'green',
        spiega: 'Il proprietario segnala, il bonifico arriva, il semaforo resta verde.',
        voci: ['segnalazioni_aperte', 'canoni_non_arrivati', 'movimenti_non_abbinati'],
        vai: [
            { etichetta: 'Segnalazioni', percorso: '/dashboard/admin/segnalazioni', icona: Bell },
            { etichetta: 'Riconciliazione', percorso: '/dashboard/admin/riconciliazione', icona: ArrowLeftRight },
            { etichetta: 'Pagamenti', percorso: '/dashboard/admin/pagamenti', icona: CreditCard },
        ],
    },
    {
        id: 'ritardo', numero: 2, titolo: 'Ritardo', quando: 'Giorni 6–10 giallo · dall’11 rosso', chi: 'Sistema', icona: AlertTriangle, tono: 'amber',
        spiega: 'Partono da soli i solleciti. Qui restano solo le eccezioni e le contestazioni.',
        voci: ['solleciti_partiti', 'richieste_credit_manager', 'non_rilevate', 'contestazioni_aperte', 'rettifiche_seconda_firma'],
        vai: [
            { etichetta: 'Contestazioni', percorso: '/dashboard/admin/contestazioni', icona: Scale },
            { etichetta: 'Segnalazioni', percorso: '/dashboard/admin/segnalazioni', icona: Bell },
        ],
    },
    {
        id: 'mancato', numero: 3, titolo: 'Mancato incasso', quando: 'Chiusura del mese', chi: 'Gestore pratiche · Indennizzi', icona: Siren, tono: 'red',
        spiega: 'Si apre la pratica: l’indennizzo al proprietario e il recupero verso l’inquilino partono insieme.',
        voci: ['morosita_aperte', 'indennizzi_da_disporre'],
        vai: [
            { etichetta: 'Morosità', percorso: '/dashboard/admin/morosita', icona: ShieldAlert },
            { etichetta: 'Indennizzi', percorso: '/dashboard/admin/indennizzi', icona: HandCoins },
        ],
    },
    {
        id: 'accordo', numero: 4, titolo: 'Accordo di rientro', quando: 'Entro 10 giorni', chi: 'Credit manager', icona: Handshake, tono: 'blue',
        spiega: 'Il credit manager concede la dilazione con il suo mandato: la pratica passa in giallo. Il legale entra solo se salta una rata.',
        voci: ['piani_in_corso'],
        vai: [{ etichetta: 'Morosità', percorso: '/dashboard/admin/morosita', icona: ShieldAlert }],
    },
    {
        id: 'legale', numero: 5, titolo: 'Rientro fallito', quando: 'Alla prima rata saltata', chi: 'Responsabile legale · Avvocato', icona: Gavel, tono: 'slate',
        spiega: 'Il fascicolo completo passa al legale, in vista dello sfratto.',
        voci: ['legale_da_decidere'],
        vai: [{ etichetta: 'Morosità', percorso: '/dashboard/admin/morosita', icona: ShieldAlert }],
    },
];

const USCITA = {
    titolo: 'Soldi in uscita', chi: 'Tesoreria · Responsabile amministrativa', icona: Banknote,
    voci: ['bonifici_da_disporre', 'pagamenti_da_autorizzare', 'bonifici_da_eseguire', 'rendiconto_da_inviare'],
    vai: [
        { etichetta: 'Bonifici in uscita', percorso: '/dashboard/admin/bonifici', icona: Banknote },
        { etichetta: 'Indennizzi', percorso: '/dashboard/admin/indennizzi', icona: HandCoins },
        { etichetta: 'Riassicurazione', percorso: '/dashboard/admin/riassicurazione', icona: Umbrella },
    ],
};

const TONI = {
    green: { barra: 'bg-green-500', chip: 'bg-green-50 text-green-700 border-green-200' },
    amber: { barra: 'bg-amber-400', chip: 'bg-amber-50 text-amber-800 border-amber-200' },
    red: { barra: 'bg-red-500', chip: 'bg-red-50 text-red-700 border-red-200' },
    blue: { barra: 'bg-blue-500', chip: 'bg-blue-50 text-blue-700 border-blue-200' },
    slate: { barra: 'bg-slate-600', chip: 'bg-slate-100 text-slate-700 border-slate-200' },
};

// I numeri dell'operatore, se la coda è assegnata a persone: prima i suoi.
const valorePer = (voce, operatoreId) => {
    const assegnate = voce.perOperatore && Object.keys(voce.perOperatore).length > 0;
    if (!assegnate || !(operatoreId in voce.perOperatore)) return voce.valore;
    return voce.perOperatore[operatoreId];
};

const Numero = ({ voce, operatoreId, mia }) => {
    const n = valorePer(voce, operatoreId);
    return (
        <Link to={voce.percorso} className="group flex items-center gap-3 rounded-lg px-2 py-1.5 -mx-2 hover:bg-muted/60 transition">
            <span className={`w-10 text-right text-2xl font-bold tabular-nums ${n > 0 ? 'text-foreground' : 'text-muted-foreground/60'}`}>{n}</span>
            <span className="min-w-0 flex-1">
                <span className={`block text-sm leading-tight ${n > 0 ? 'text-foreground' : 'text-muted-foreground'}`}>{voce.etichetta}</span>
                {voce.nota && <span className="block text-xs text-muted-foreground truncate">{voce.nota}</span>}
            </span>
            {voce.urgenti > 0 && (
                <span className="inline-flex items-center gap-1 rounded-full bg-red-50 text-red-700 border border-red-200 px-2 py-0.5 text-xs font-medium whitespace-nowrap">
                    <AlertTriangle className="w-3 h-3" /> {voce.urgenti}
                </span>
            )}
            {mia && n > 0 && <span className="text-[10px] uppercase tracking-wide font-semibold text-primary">tua</span>}
            <ChevronRight className="w-4 h-4 text-muted-foreground/50 group-hover:text-primary flex-shrink-0" />
        </Link>
    );
};

const Scorciatoie = ({ vai }) => (
    <div className="flex flex-wrap gap-2 pt-3 border-t border-border">
        {vai.map(v => (
            <Link key={v.percorso + v.etichetta} to={v.percorso}
                className="inline-flex items-center gap-1.5 rounded-full border border-border bg-background px-3 py-1.5 text-xs font-medium text-foreground hover:border-primary/50 hover:text-primary transition">
                <v.icona className="w-3.5 h-3.5" /> {v.etichetta} <ArrowRight className="w-3 h-3 opacity-60" />
            </Link>
        ))}
    </div>
);

const Fase = ({ fase, voci, operatore }) => {
    const tono = TONI[fase.tono];
    const miaFunzione = (v) => v.funzione === operatore?.funzione || v.gestitaDa === operatore?.funzione || operatore?.funzione === 'admin';
    const totale = voci.reduce((t, v) => t + valorePer(v, operatore?.id), 0);
    const urgenti = voci.reduce((t, v) => t + (v.urgenti || 0), 0);
    const mia = voci.some(miaFunzione);
    return (
        <div className={`relative flex flex-col rounded-2xl border bg-card overflow-hidden ${mia ? 'border-primary/40 shadow-sm' : 'border-border opacity-95'}`}>
            <div className={`h-1.5 ${tono.barra}`} />
            <div className="p-4 flex flex-col gap-3 flex-1">
                <div className="flex items-start gap-3">
                    <span className="flex h-9 w-9 flex-shrink-0 items-center justify-center rounded-xl bg-muted text-foreground">
                        <fase.icona className="w-5 h-5" />
                    </span>
                    <div className="min-w-0 flex-1">
                        <p className="text-xs text-muted-foreground">Fase {fase.numero} · {fase.quando}</p>
                        <h2 className="text-base font-semibold text-foreground leading-tight">{fase.titolo}</h2>
                    </div>
                    <div className="text-right">
                        <p className={`text-3xl font-bold tabular-nums leading-none ${totale > 0 ? 'text-foreground' : 'text-muted-foreground/60'}`}>{totale}</p>
                        {urgenti > 0
                            ? <p className="text-[11px] font-medium text-red-600 mt-1">{urgenti} urgenti</p>
                            : <p className="text-[11px] text-muted-foreground mt-1 inline-flex items-center gap-1">{totale === 0 && <CheckCircle2 className="w-3 h-3 text-green-600" />}{totale === 0 ? 'a posto' : 'da lavorare'}</p>}
                    </div>
                </div>
                <p className="text-xs text-muted-foreground">{fase.spiega}</p>
                <div className="space-y-0.5">
                    {voci.length === 0
                        ? <p className="text-sm text-muted-foreground py-2">Nessuna coda da mostrare.</p>
                        : voci.map(v => <Numero key={v.chiave} voce={v} operatoreId={operatore?.id} mia={miaFunzione(v)} />)}
                </div>
                <div className="mt-auto">
                    <p className={`inline-block rounded-full border px-2 py-0.5 text-[11px] font-medium mb-2 ${tono.chip}`}>{fase.chi}</p>
                    <Scorciatoie vai={fase.vai} />
                </div>
            </div>
        </div>
    );
};

const CicloMesePage = () => {
    const { operatore } = useOperatoreAttivo();
    const ciclo = useRiepilogoCicloMensile();
    const garanzia = useRiepilogoGaranzia();
    const tutte = useMemo(() => [...ciclo, ...garanzia], [ciclo, garanzia]);
    const perChiave = (chiavi) => chiavi.map(k => tutte.find(v => v.chiave === k)).filter(Boolean);
    const funzione = FUNZIONI[operatore?.funzione]?.etichetta;

    return (
        <div className="space-y-6">
            <Helmet><title>Il ciclo del mese — CRIA</title></Helmet>
            <IntestazionePagina
                titolo="Il ciclo del mese"
                sottotitolo={`Dall'incasso al recupero, in cinque fasi.${funzione ? ` Le code della tua funzione (${funzione}) sono in evidenza.` : ''}`}
            />

            {/* La linea delle fasi: dove si trova il lavoro adesso. */}
            <div className="hidden lg:flex items-center gap-1" aria-hidden="true">
                {FASI.map((f, i) => (
                    <React.Fragment key={f.id}>
                        <div className={`h-2 flex-1 rounded-full ${TONI[f.tono].barra}`} />
                        {i < FASI.length - 1 && <ChevronRight className="w-4 h-4 text-muted-foreground/50 -mx-0.5" />}
                    </React.Fragment>
                ))}
            </div>

            <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
                {FASI.map(f => <Fase key={f.id} fase={f} voci={perChiave(f.voci)} operatore={operatore} />)}
                <div className="flex flex-col rounded-2xl border border-border bg-card overflow-hidden">
                    <div className="h-1.5 bg-primary" />
                    <div className="p-4 flex flex-col gap-3 flex-1">
                        <div className="flex items-start gap-3">
                            <span className="flex h-9 w-9 flex-shrink-0 items-center justify-center rounded-xl bg-muted text-foreground"><USCITA.icona className="w-5 h-5" /></span>
                            <div className="min-w-0 flex-1">
                                <p className="text-xs text-muted-foreground">Sempre attivo</p>
                                <h2 className="text-base font-semibold text-foreground leading-tight">{USCITA.titolo}</h2>
                            </div>
                        </div>
                        <p className="text-xs text-muted-foreground">Chi dispone non autorizza: servono due persone diverse.</p>
                        <div className="space-y-0.5">
                            {perChiave(USCITA.voci).map(v => (
                                <Numero key={v.chiave} voce={v} operatoreId={operatore?.id}
                                    mia={v.funzione === operatore?.funzione || operatore?.funzione === 'admin'} />
                            ))}
                        </div>
                        <div className="mt-auto">
                            <p className="inline-block rounded-full border border-border bg-muted px-2 py-0.5 text-[11px] font-medium mb-2 text-foreground">{USCITA.chi}</p>
                            <Scorciatoie vai={USCITA.vai} />
                        </div>
                    </div>
                </div>
            </div>
        </div>
    );
};

export default CicloMesePage;
