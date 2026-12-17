import React from 'react';
import { Helmet } from 'react-helmet';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import DocumentiLegali from '@/components/avvocato/DocumentiLegali';

const DocumentiLegaliAdminPage = () => (
    <div className="space-y-4 max-w-3xl">
        <Helmet><title>Documenti legali - CRIA</title></Helmet>
        <IntestazionePagina titolo="Documenti legali" sottotitolo="Contratti, convenzioni e altri documenti da far esaminare all’avvocato. Qui vedi anche il suo parere." />
        <DocumentiLegali ufficio />
    </div>
);
export default DocumentiLegaliAdminPage;
