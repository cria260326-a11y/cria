import { useMemo, useEffect, useState } from 'react';
import { useAuth } from '@/contexts/AuthContext.jsx';
import { contestazioniDeiContratti } from '@/data/datiDemo';
import { useDocumenti, documentiDellaPersona } from '@/lib/documentiFonte';
import { useContestazioni, allaFormaDelleSchermate } from '@/lib/cicloFonte';
import { useContratti, contrattiPerVerso } from '@/lib/contrattiFonte';
import { analizzaMesi } from '@/lib/semaforo';
import { MODO_DEMO } from '@/lib/supabase';
import { mieRicevute } from '@/lib/p7Fonte';
import { useContestazioniDemo, applicaContestazioniAlContratto, applicaEsitoContestazione } from '@/lib/incassiDemo';

// Ogni pagina delle aree legge da qui: i contratti della persona collegata,
// visti dal cappello attivo. Il semaforo è calcolato una volta sola.
// Le decisioni del back office sulle contestazioni (O-10: respinta, accolta
// con rettifica) si applicano qui, così proprietario e inquilino le vedono.

const conAnalisi = (c) => ({ ...c, analisi: analizzaMesi(c.mesi) });

// Le contestazioni di quei contratti: quelle vere del database più quelle dei
// dati di prova, che spariranno quando passeranno anche loro.
const contestazioniDi = (contratti, dalDatabase, esiti) => {
    const suoi = new Set(contratti.map(c => c.id));
    return [
        ...dalDatabase.filter(k => suoi.has(k.contrattoId)).map(allaFormaDelleSchermate),
        ...contestazioniDeiContratti(contratti).map(k => applicaEsitoContestazione(k, esiti)),
    ];
};

export const useDatiProprietario = () => {
    const { persona } = useAuth();
    const esiti = useContestazioniDemo();
    const tutti = useContratti();
    const documenti = useDocumenti();
    const dalDatabase = useContestazioni();
    return useMemo(() => {
        const contratti = contrattiPerVerso(tutti, persona?.id, 'locatore').map(c => conAnalisi(applicaContestazioniAlContratto(c, esiti)));
        return {
            persona,
            contratti,
            contestazioni: contestazioniDi(contratti, dalDatabase, esiti),
            documenti: documentiDellaPersona(documenti, persona?.id, contratti),
        };
    }, [persona, esiti, tutti, documenti, dalDatabase]);
};

// Le ricevute P7 già pagate valgono come mesi pagati: sostituiscono un mese non segnalato dal proprietario
// e riempiono un mese assente. Un mese già segnalato dal proprietario (pagato, insoluto, contestato) non cambia.
const unisciRicevute = (mesi, ricevute) => {
    const segnalati = new Set(mesi.filter(m => m.stato !== 'non_rilevato').map(m => m.mese));
    const nuovi = ricevute
        .filter(r => r.stato === 'pagato' && r.pagatoIl && !segnalati.has(r.mese))
        .map(r => ({ mese: r.mese, stato: 'pagato', giorno: Number(String(r.pagatoIl).slice(8, 10)) || 1 }));
    const sostituiti = new Set(nuovi.map(n => n.mese));
    return [...mesi.filter(m => !(m.stato === 'non_rilevato' && sostituiti.has(m.mese))), ...nuovi];
};

// Nella tabella mese per mese: un mese non segnalato dal proprietario, per cui c'è una ricevuta P7 pagata, mostra il pagamento reale.
const conRicevute = (c, ricevute) => ({
    ...c,
    mesi: c.mesi.map(m => {
        const r = m.stato === 'non_rilevato' ? ricevute.find(x => x.stato === 'pagato' && x.pagatoIl && x.mese === m.mese) : null;
        return r ? { ...m, stato: 'pagato', giorno: Number(String(r.pagatoIl).slice(8, 10)) || 1, pagatoIl: r.pagatoIl } : m;
    }),
});

export const useDatiInquilino = () => {
    const { persona } = useAuth();
    const [ricevuteP7, setRicevuteP7] = useState([]);
    useEffect(() => {
        if (MODO_DEMO || !persona) return;
        let vivo = true;
        mieRicevute().then(r => { if (vivo) setRicevuteP7(r); }).catch(() => {});
        return () => { vivo = false; };
    }, [persona]);
    const esiti = useContestazioniDemo();
    const tutti = useContratti();
    const documenti = useDocumenti();
    const dalDatabase = useContestazioni();
    return useMemo(() => {
        const contratti = contrattiPerVerso(tutti, persona?.id, 'conduttore').map(c => conAnalisi(conRicevute(applicaContestazioniAlContratto(c, esiti), ricevuteP7)));
        return {
            persona,
            contratti,
            // Il semaforo della persona, non del singolo contratto (documento §13.3).
            analisiPersona: (() => { const mesi = contratti.flatMap(c => c.mesi); return analizzaMesi(unisciRicevute(mesi, ricevuteP7)); })(),
            contestazioni: contestazioniDi(contratti, dalDatabase, esiti),
            documenti: documentiDellaPersona(documenti, persona?.id, contratti),
        };
    }, [persona, esiti, tutti, documenti, dalDatabase, ricevuteP7]);
};
