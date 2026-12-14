import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';

// Popup di privacy e cookie. Senza una scelta dell'utente non parte nessuno
// strumento di analisi: Google Analytics si carica solo dopo «Accetta» (o dopo
// «Personalizza» con le statistiche attive). La scelta si ricorda nel browser e
// si può cambiare dal link «Preferenze cookie» nel piè di pagina.
//
// L'ID di misurazione si imposta con la variabile VITE_GA_ID (es. G-XXXXXXXXXX).
// Se manca, il popup funziona lo stesso ma non si carica nulla.

const CHIAVE = 'cria_consenso_cookie';
const ID_GA = import.meta.env.VITE_GA_ID;
export const APRI_PREFERENZE = 'cria:preferenze-cookie';

const leggi = () => {
    try { return JSON.parse(localStorage.getItem(CHIAVE)); } catch { return null; }
};
const salva = (v) => {
    try { localStorage.setItem(CHIAVE, JSON.stringify(v)); } catch { /* browser senza storage: si chiede a ogni visita */ }
};

const caricaAnalytics = () => {
    if (!ID_GA || window.__criaGaCaricato) return;
    window.__criaGaCaricato = true;
    window.dataLayer = window.dataLayer || [];
    window.gtag = function () { window.dataLayer.push(arguments); };
    window.gtag('js', new Date());
    window.gtag('config', ID_GA, { anonymize_ip: true });
    const s = document.createElement('script');
    s.async = true;
    s.src = `https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(ID_GA)}`;
    document.head.appendChild(s);
};

const disattivaAnalytics = () => {
    if (ID_GA) window[`ga-disable-${ID_GA}`] = true;
};

const ConsensoCookie = () => {
    const [aperto, setAperto] = useState(false);
    const [dettagli, setDettagli] = useState(false);
    const [statistiche, setStatistiche] = useState(false);

    useEffect(() => {
        const scelta = leggi();
        if (!scelta) setAperto(true);
        else if (scelta.statistiche) caricaAnalytics();
        const riapri = () => {
            setStatistiche(!!leggi()?.statistiche);
            setDettagli(true);
            setAperto(true);
        };
        window.addEventListener(APRI_PREFERENZE, riapri);
        return () => window.removeEventListener(APRI_PREFERENZE, riapri);
    }, []);

    const scegli = (conStatistiche) => {
        salva({ tecnici: true, statistiche: conStatistiche, il: new Date().toISOString() });
        if (conStatistiche) caricaAnalytics();
        else disattivaAnalytics();
        setAperto(false);
        setDettagli(false);
    };

    if (!aperto) return null;

    const bottone = { padding: '10px 18px', borderRadius: 999, fontSize: 14, fontWeight: 600, cursor: 'pointer' };

    return (
        <div role="dialog" aria-live="polite" aria-label="Privacy e cookie"
            style={{ position: 'fixed', left: 16, right: 16, bottom: 16, zIndex: 9999, maxWidth: 560, marginInline: 'auto',
                background: '#131A33', color: '#FFFFFF', border: '1px solid rgba(255,255,255,0.12)', borderRadius: 16,
                padding: 20, boxShadow: '0 12px 40px rgba(0,0,0,0.35)', fontFamily: 'inherit' }}>
            <p style={{ fontSize: 15, fontWeight: 600, marginBottom: 6 }}>Privacy e cookie</p>
            <p style={{ fontSize: 13.5, lineHeight: 1.5, color: 'rgba(255,255,255,0.8)', marginBottom: 12 }}>
                Usiamo cookie tecnici, necessari al funzionamento del sito, e, solo se acconsenti, cookie statistici
                (Google Analytics) per capire come viene usato. Puoi cambiare idea in ogni momento. Leggi
                la <Link to="/privacy" style={{ color: '#E8B59C', textDecoration: 'underline' }}>Privacy Policy</Link> e
                la <Link to="/cookie" style={{ color: '#E8B59C', textDecoration: 'underline' }}>Cookie Policy</Link>.
            </p>

            {dettagli && (
                <div style={{ fontSize: 13.5, marginBottom: 12, display: 'grid', gap: 8 }}>
                    <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', opacity: 0.7 }}>
                        <input type="checkbox" checked disabled style={{ marginTop: 3 }} />
                        <span><strong>Tecnici</strong> — accesso, sicurezza, preferenze. Sempre attivi.</span>
                    </label>
                    <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
                        <input type="checkbox" checked={statistiche} onChange={(e) => setStatistiche(e.target.checked)} style={{ marginTop: 3 }} />
                        <span><strong>Statistici</strong> — Google Analytics, con IP anonimizzato.</span>
                    </label>
                </div>
            )}

            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                {dettagli ? (
                    <button type="button" onClick={() => scegli(statistiche)} style={{ ...bottone, background: '#E8B59C', color: '#131A33', border: 'none' }}>Salva la scelta</button>
                ) : (
                    <>
                        <button type="button" onClick={() => scegli(true)} style={{ ...bottone, background: '#E8B59C', color: '#131A33', border: 'none' }}>Accetta tutto</button>
                        <button type="button" onClick={() => scegli(false)} style={{ ...bottone, background: 'transparent', color: '#FFFFFF', border: '1px solid rgba(255,255,255,0.35)' }}>Rifiuta</button>
                        <button type="button" onClick={() => setDettagli(true)} style={{ ...bottone, background: 'transparent', color: 'rgba(255,255,255,0.8)', border: 'none', textDecoration: 'underline' }}>Personalizza</button>
                    </>
                )}
            </div>
        </div>
    );
};

export default ConsensoCookie;
