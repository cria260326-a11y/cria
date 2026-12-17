import React from 'react';
import { Helmet } from 'react-helmet';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import PraticheExtra from '@/components/avvocato/PraticheExtra';

const PraticheExtraAdminPage = () => (
    <div className="space-y-4 max-w-3xl">
        <Helmet><title>Pratiche extra - CRIA</title></Helmet>
        <IntestazionePagina titolo="Pratiche extra" sottotitolo="Controversie con clienti, fornitori, dipendenti, commerciali e agenzie. Le apri qui e le assegni all’avvocato." />
        <PraticheExtra ufficio />
    </div>
);
export default PraticheExtraAdminPage;
