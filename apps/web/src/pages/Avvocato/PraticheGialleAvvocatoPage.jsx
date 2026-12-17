import React from 'react';
import { Helmet } from 'react-helmet';
import AccordiAvvocatoPage from '@/pages/Avvocato/AccordiAvvocatoPage';
import SupervisioneAvvocatoPage from '@/pages/Avvocato/SupervisioneAvvocatoPage';

// Pratiche gialle: la morosità in corso. Le richieste di parere del credit manager e i piani di rientro, in un posto solo.
const PraticheGialleAvvocatoPage = () => (
    <div className="space-y-8 max-w-3xl">
        <Helmet><title>Pratiche gialle - CRIA</title></Helmet>
        <SupervisioneAvvocatoPage />
        <AccordiAvvocatoPage />
    </div>
);
export default PraticheGialleAvvocatoPage;
