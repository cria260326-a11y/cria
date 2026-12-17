import React from 'react';
import { Helmet } from 'react-helmet';
import { Link } from 'react-router-dom';
import { Card, CardContent } from '@/components/ui/card';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import { useCicloMensile, canoneDelMese, MESE_CORRENTE } from '@/lib/incassiDemo';
import { useProdotti, regoleDel } from '@/lib/prodottiDemo';
import { useGaranzia, apriPraticaPerRitardo } from '@/lib/garanziaDemo';
import { Button } from '@/components/ui/button';
import { toast } from 'sonner';
import { MODO_DEMO } from '@/lib/supabase';
import { OGGI } from '@/data/datiDemo';
import { fmtEuro } from '@/data/catalogo';
import { fmtData, giorniTra, aggiungiGiorni, nomeMese } from '@/lib/formato';

// ═════════════════════════════════════════════════════════════════════════════
// RIENTRO DEI CANONI — i contratti con gestione finanziaria CRIA (P2).
// Incassi controlla che il canone sia rientrato; Tesoreria esegue il bonifico al
// proprietario quando lo dice il prodotto (dopo l'incasso o alla scadenza).
// Se il canone è in ritardo oltre i giorni impostati nella scheda del prodotto,
// passa da solo al gestore pratiche, che apre il recupero.
// ═════════════════════════════════════════════════════════════════════════════

const Etichetta = ({ tono, children }) => {
    const colori = { verde: 'bg-emerald-100 text-emerald-900', giallo: 'bg-amber-100 text-amber-900', rosso: 'bg-red-100 text-red-900', grigio: 'bg-muted text-foreground' };
    return <span className={`inline-flex rounded-full px-2.5 py-0.5 text-xs font-medium ${colori[tono]}`}>{children}</span>;
};

const bonificoDel = (prodotto, r, scadenza) => {
    const regola = prodotto?.bonificoProprietario;
    if (!regola) return { testo: 'Quando parte: da decidere (scheda prodotto)', tono: 'grigio' };
    if (r.stato === 'ricevuto') {
        return r.giratoIl
            ? { testo: `Bonifico eseguito il ${fmtData(r.giratoIl)}`, tono: 'verde' }
            : { testo: `Da eseguire entro ${fmtData(aggiungiGiorni(r.ricevutoIl, 2))}`, tono: 'giallo' };
    }
    return regola === 'alla_scadenza'
        ? { testo: `Parte alla scadenza (${fmtData(scadenza)}), anche senza incasso`, tono: 'giallo' }
        : { testo: 'Non parte finché il canone non rientra', tono: 'grigio' };
};

const RientroCanoniPage = () => {
    const dati = useCicloMensile();
    const { trova } = useProdotti();
    const { pratiche } = useGaranzia();
    const righe = dati.contratti
        .map(c => canoneDelMese(c, MESE_CORRENTE, dati.movimenti))
        .filter(r => r.cria && r.stato !== 'fuori');
    const scadenza = `${MESE_CORRENTE}-01`;

    const lette = righe.map(r => {
        const prodotto = trova(r.contratto.prodotto);
        const ritardo = r.stato === 'ricevuto' ? 0 : Math.max(0, giorniTra(scadenza, OGGI));
        const limite = prodotto?.giorniRitardoIncasso ?? null;
        const passato = r.stato !== 'ricevuto' && limite != null && ritardo >= limite;
        const pratica = pratiche.find(p => p.contrattoId === r.contratto.id && p.mesi.includes(MESE_CORRENTE)) || null;
        return { r, prodotto, ritardo, limite, passato, pratica, bonifico: bonificoDel(prodotto, r, scadenza) };
    });
    const inRitardo = lette.filter(x => x.r.stato !== 'ricevuto');
    const daPassare = lette.filter(x => x.passato && !x.pratica);

    // Nel database lo fa da solo ogni giorno; qui, nei mockup, lo fa questo pulsante.
    const passaOra = () => {
        let aperte = 0;
        daPassare.forEach(({ r, prodotto }) => {
            const conIndennizzo = prodotto?.indennizzoAnticipato === 'subito' && regoleDel(prodotto).indennizzo;
            if (apriPraticaPerRitardo(r.contratto.id, MESE_CORRENTE, { conIndennizzo }).ok) aperte += 1;
        });
        toast.success(`${aperte} pratiche aperte per il gestore pratiche`);
    };

    return (
        <div className="space-y-6">
            <Helmet><title>Rientro dei canoni · CRIA</title></Helmet>
            <IntestazionePagina
                titolo="Rientro dei canoni"
                sottotitolo={`Contratti con gestione finanziaria CRIA · ${nomeMese(MESE_CORRENTE).toLowerCase()}. Incassi verifica il rientro, Tesoreria esegue il bonifico, il ritardo passa al gestore pratiche.`}
            />
            <div className="grid gap-3 sm:grid-cols-3">
                <Card><CardContent className="p-4"><p className="text-xs text-muted-foreground">Contratti</p><p className="text-2xl font-bold">{lette.length}</p></CardContent></Card>
                <Card><CardContent className="p-4"><p className="text-xs text-muted-foreground">Canoni da rientrare</p><p className="text-2xl font-bold">{inRitardo.length}</p></CardContent></Card>
                <Card><CardContent className="p-4"><p className="text-xs text-muted-foreground">Passati al gestore pratiche</p><p className="text-2xl font-bold">{lette.filter(x => x.passato).length}</p></CardContent></Card>
            </div>
            {MODO_DEMO && daPassare.length > 0 && (
                <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm">
                    <span>{daPassare.length} canoni hanno superato i giorni impostati e non hanno ancora la pratica.</span>
                    <Button size="sm" onClick={passaOra}>Passa al gestore pratiche</Button>
                </div>
            )}
            <div className="space-y-2.5">
                {lette.map(({ r, ritardo, limite, passato, pratica, bonifico }) => {
                    const c = r.contratto;
                    return (
                        <div key={c.id} className="rounded-xl border border-border bg-card p-4 space-y-2">
                            <div className="flex flex-wrap items-start justify-between gap-2">
                                <div className="min-w-0">
                                    <p className="font-semibold text-foreground">{c.immobile.indirizzo}</p>
                                    <p className="text-xs text-muted-foreground">Proprietario {c.locatore.nome} · inquilino {c.conduttore.nome} · canone {fmtEuro(c.canone)}</p>
                                </div>
                                {r.stato === 'ricevuto'
                                    ? <Etichetta tono="verde">Rientrato il {fmtData(r.ricevutoIl)}</Etichetta>
                                    : <Etichetta tono={ritardo > 0 ? 'rosso' : 'giallo'}>{ritardo > 0 ? `In ritardo da ${ritardo} giorni` : `Atteso entro ${fmtData(scadenza)}`}</Etichetta>}
                            </div>
                            <div className="flex flex-wrap items-center gap-2 text-sm">
                                <Etichetta tono={bonifico.tono}>{bonifico.testo}</Etichetta>
                                {r.stato === 'ricevuto' && pratica && <Etichetta tono="giallo">Canone rientrato, pratica ancora aperta: la chiude il gestore pratiche</Etichetta>}
                                {r.stato !== 'ricevuto' && (passato
                                    ? <Etichetta tono="rosso">Passato al gestore pratiche: {limite} giorni superati{pratica ? ' · ' : (MODO_DEMO ? ' · pratica da aprire' : ' · la apre il sistema ogni mattina')}{pratica && <Link to={`/dashboard/admin/morosita/${pratica.id}`} className="underline">apri la pratica</Link>}</Etichetta>
                                    : <Etichetta tono="grigio">{limite == null ? 'Giorni di ritardo non impostati: non passa da solo' : `Passa al gestore pratiche dopo ${limite} giorni`}</Etichetta>)}
                            </div>
                        </div>
                    );
                })}
                {lette.length === 0 && <p className="text-sm text-muted-foreground">Nessun contratto con gestione finanziaria CRIA.</p>}
            </div>
        </div>
    );
};

export default RientroCanoniPage;
