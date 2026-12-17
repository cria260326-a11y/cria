import React from 'react';
import { Helmet } from 'react-helmet';
import IntestazionePagina from '@/components/aree/IntestazionePagina';
import DocumentiLegali from '@/components/avvocato/DocumentiLegali';

const DocumentiLegaliPage = () => (
    <div className="space-y-4 max-w-3xl">
        <Helmet><title>Documenti da esaminare - CRIA</title></Helmet>
        <IntestazionePagina titolo="Documenti da esaminare" sottotitolo="Contratti e convenzioni caricati dall’Amministrazione. Per ognuno lasci il tuo parere." />
        <DocumentiLegali />
    </div>
);
export default DocumentiLegaliPage;
