import React from 'react';
import { Helmet } from 'react-helmet';
import VetrinaHeader from '@/components/VetrinaHeader';
import VetrinaFooter from '@/components/VetrinaFooter';
import Ricco, { semplice } from '@/components/testi/Ricco';
import { useT } from '@/lib/testi';

// Versione generica. I testi sono in src/testi/catalogo/chiSiamo.js: l'admin li cambia da Testi.
const PARAGRAFI = [1, 2, 3];

const ChiSiamoPage = () => {
    const t = useT();
    return (
        <>
            <Helmet><title>{semplice(t('chiSiamo.meta.titolo'))}</title></Helmet>
            <div style={{ backgroundColor: '#FFFFFF', minHeight: '100vh' }}>
                <VetrinaHeader />

                {/* Hero */}
                <section className="max-w-3xl mx-auto px-6 pt-16 pb-10">
                    <p className="text-xs tracking-[0.2em] uppercase text-[#6B6B5E] mb-4" style={{ fontFamily: "'JetBrains Mono', monospace" }}>
                        {t('chiSiamo.hero.occhiello')}
                    </p>
                    <h1 className="text-4xl md:text-5xl font-semibold text-[#1A2D52] leading-tight mb-4" style={{ fontFamily: "'Fraunces', serif" }}>
                        <Ricco>{t('chiSiamo.hero.titolo')}</Ricco>
                    </h1>
                    <p className="text-[#6B6B5E]">
                        <Ricco>{t('chiSiamo.hero.sottotitolo')}</Ricco>
                    </p>
                </section>

                {/* Contenuto */}
                <section className="max-w-3xl mx-auto px-6 pb-20">
                    <div className="space-y-8">
                        {PARAGRAFI.map((n) => (
                            <div key={n}>
                                <h2 className="text-lg font-semibold text-[#1A2D52] mb-2" style={{ fontFamily: "'Fraunces', serif" }}>
                                    <Ricco>{t(`chiSiamo.paragrafo${n}.titolo`)}</Ricco>
                                </h2>
                                <p className="text-[15px] leading-relaxed text-[#3D3D35]">
                                    <Ricco>{t(`chiSiamo.paragrafo${n}.testo`)}</Ricco>
                                </p>
                            </div>
                        ))}
                    </div>
                </section>

                <VetrinaFooter />
            </div>
        </>
    );
};

export default ChiSiamoPage;
