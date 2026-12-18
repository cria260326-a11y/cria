import React from 'react';
import { Card, CardContent } from '@/components/ui/card';
import { fmtData } from '@/lib/formato';

// I dati delle parti del contratto della pratica. Il database li manda completi
// solo all'avvocato affidatario e al gestore della pratica (fasi H e H2); agli
// altri interni nome, email e telefono; a tutti gli altri il nome.
const indirizzoDi = (x) => (typeof x === 'string' ? x : x ? [x.via, [x.cap, x.citta].filter(Boolean).join(' '), x.provincia].filter(Boolean).join(', ') : '');
const Parte = ({ titolo, parte }) => {
    if (!parte) return null;
    const righe = [
        ['Telefono', parte.telefono], ['Email', parte.email], ['PEC', parte.pec],
        ['Codice fiscale', parte.codiceFiscale], ['Partita IVA', parte.partitaIva],
        ['Nascita', [parte.dataNascita ? fmtData(parte.dataNascita) : null, parte.luogoNascita].filter(Boolean).join(', ')],
        ['Indirizzo', indirizzoDi(parte.indirizzo)], ['Residenza / sede', parte.residenza],
    ].filter(([, v]) => v);
    return (
        <div className="space-y-1">
            <p className="text-xs font-semibold uppercase tracking-wider text-muted-foreground">{titolo}</p>
            <p className="font-medium text-foreground">{parte.ragioneSociale || parte.nome || '—'}</p>
            {righe.length === 0 && <p className="text-xs text-muted-foreground">Nessun recapito.</p>}
            {righe.map(([k, v]) => <p key={k} className="text-xs"><span className="text-muted-foreground">{k}:</span> {v}</p>)}
        </div>
    );
};
const PartiPratica = ({ contratto }) => (
    <Card>
        <CardContent className="pt-4 grid sm:grid-cols-2 gap-4 text-sm">
            <Parte titolo="Inquilino" parte={contratto?.conduttore} />
            <Parte titolo="Proprietario" parte={contratto?.locatore} />
        </CardContent>
    </Card>
);

export default PartiPratica;
