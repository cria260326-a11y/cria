#!/usr/bin/env bash
set -euo pipefail
cd apps/web/src
files=$(grep -rlE "P3|P7|P1E" --include=*.js --include=*.jsx . | grep -v "^./testi/" | grep -v "^./data/faqData")
for f in $files; do
  sed -i -E "s/'P3'/'P4'/g; s/\"P3\"/\"P4\"/g; s/PRODOTTI\.P3/PRODOTTI.P4/g; s/unaTantum\.P3/unaTantum.P4/g; s/\bP3: /P4: /g; s/\bP3:'/P4:'/g; s/'P7'/'CERT'/g; s/\"P7\"/\"CERT\"/g; s/PRODOTTI\.P7/PRODOTTI.CERT/g; s/unaTantum\.P7/unaTantum.CERT/g; s/\bP7: /CERT: /g" "$f"
done
sed -i "s/ALIQUOTE_PROVVIGIONE\.P3/ALIQUOTE_PROVVIGIONE.P4/; s/provvigioneCommerciale_p3/provvigioneCommerciale_p4/g" pages/Admin/ImpostazioniPage.jsx
sed -i "s/const { P3, P6, P7 } = PRODOTTI;/const { P4: P3, P6, CERT: P7 } = PRODOTTI;/" pages/Vetrina/IniziaPagina.jsx
python3 - <<'EOF'
import re
def sub(path, old, new):
    s=open(path).read()
    if old not in s:
        raise SystemExit("MANCA in "+path+": "+old[:60])
    open(path,'w').write(s.replace(old,new,1))
s=open('data/catalogo.js').read()
start=s.index('export const PRODOTTI = {')
end=s.index('// I prodotti che un proprietario può mettere su un contratto.')
nuovo='''export const PRODOTTI = {
    P0: {
        codice: 'P0',
        nome: 'Istruttoria',
        perChi: 'proprietario',
        prezzo: null,           // da stabilire: si imposta dalla scheda prodotto
        scalaDalProdotto: true,
        sintesi: 'Si paga sempre. Accettata: si scala da quanto dovuto per il P1 o il P2. Respinta: diventa P3.',
    },
    P1: {
        codice: 'P1',
        nome: 'Gestione finanziaria del proprietario',
        perChi: 'proprietario',
        percentuale: 8,
        quotaAppAnnua: 0,
        garanzia: true,
        franchigiaMesi: 1,
        incassa: 'proprietario',
        sintesi: 'Incassi tu il canone e ogni mese segnali se è arrivato. Se l’inquilino non paga, interviene la garanzia.',
    },
    P2: {
        codice: 'P2',
        nome: 'Gestione finanziaria di CRIA',
        perChi: 'proprietario',
        percentuale: 10,
        quotaAppAnnua: 0,
        garanzia: true,
        franchigiaMesi: 1,
        incassa: 'cria',
        sintesi: 'Incassa CRIA dall’inquilino e ti bonifica il canone. Non devi segnalare nulla. Se l’inquilino non paga, interviene la garanzia.',
    },
    P3: {
        codice: 'P3',
        nome: 'Segnalazione da istruttoria respinta',
        perChi: 'proprietario',
        garanzia: false,
        incassa: 'proprietario',
        mesiSuRifiuto: null,    // impostabile dalla scheda prodotto
        sintesi: 'Mesi di sola segnalazione, pagati con l’istruttoria respinta. Segnali l’inquilino se non paga, senza garanzia.',
    },
    P4: {
        codice: 'P4',
        nome: 'Interrogazione del database',
        perChi: 'chi sta per affittare',
        prezzo: 47,             // provvisorio, come nel database
        oreEsito: 48,
        scalabileEntroGiorni: 30,
        sintesi: 'Un’interrogazione sul candidato: semaforo e sintesi, oppure «non abbiamo informazioni».',
    },
    P5: {
        codice: 'P5',
        nome: 'Segnalazione diretta',
        perChi: 'proprietario',
        prezzoAnnuo: 47,        // provvisorio, come nel database
        garanzia: false,
        incassa: 'proprietario',
        sintesi: 'Segnali i pagamenti e costruisci lo storico dell’inquilino. Senza garanzia, senza istruttoria.',
    },
    P6: {
        codice: 'P6',
        nome: 'Abbonamento agenzie',
        perChi: 'agenzia immobiliare',
        prezzoMensile: null,
        sintesi: 'Abbonamento per interrogare il database mentre selezioni i candidati dei tuoi annunci.',
    },
    P7: {
        codice: 'P7',
        nome: 'Autocandidatura',
        perChi: 'inquilino senza storico CRIA',
        prezzoMensile: null,
        sintesi: 'Abbonamento: carichi ogni mese la ricevuta dell’affitto e il sistema la legge da solo.',
    },
    CERT: {
        codice: 'CERT',
        nome: 'Certificato di reputazione abitativa',
        perChi: 'inquilino',
        prezzo: 47,             // provvisorio, come nel database
        sintesi: 'Lo chiede e lo paga l’inquilino. Attesta un periodo, vale 6 mesi e si rigenera con i dati aggiornati.',
    },
};

'''
s=s[:start]+nuovo+s[end:]
s=s.replace("export const PRODOTTI_PROPRIETARIO = ['P1', 'P1E', 'P2', 'P5'];","export const PRODOTTI_PROPRIETARIO = ['P1', 'P2', 'P5'];")
s=s.replace("    if (codice === 'P6') return 'Abbonamento mensile · prezzo in definizione';","    if (codice === 'P6' || codice === 'P7') return 'Abbonamento mensile · prezzo in definizione';\n    if (p.prezzo == null && codice === 'P0') return 'Prezzo in definizione';")
s=re.sub(r"export const COLORE_PRODOTTO = \{.*?\};","""export const COLORE_PRODOTTO = {
    P0: 'bg-amber-100 text-amber-800',
    P1: 'bg-blue-100 text-blue-800',
    P2: 'bg-purple-100 text-purple-800',
    P3: 'bg-orange-100 text-orange-800',
    P4: 'bg-teal-100 text-teal-800',
    P5: 'bg-slate-100 text-slate-700',
    P6: 'bg-indigo-100 text-indigo-800',
    P7: 'bg-emerald-100 text-emerald-800',
    CERT: 'bg-emerald-100 text-emerald-800',
};""",s,flags=re.S)
open('data/catalogo.js','w').write(s)
for p in ['data/pratiche.js','data/datiDemo.js']:
    sub(p,"prodotto: 'P1E'","prodotto: 'P1'")
sub('data/direzione.js',"{ P1: 20, P1E: 30, P2: 40, P5: 10 }","{ P1: 50, P2: 40, P5: 10 }")
sub('lib/parametriCiclo.js',"['P1', 'P1E', 'P2', 'P5']","['P1', 'P2', 'P5']")
sub('lib/parametriCiclo.js',"""        'P1E.finestra': PARAMETRI.giorniFinestraCopertura,
        'P1E.sollecito1': 1,
        'P1E.sollecito2': 3,
        'P1E.chiusura': PARAMETRI.giornoChiusuraMese,
        'P1E.franchigia': P.P1E.franchigiaMesi,
""","")
sub('lib/faqDemo.js',"    { chiave: 'prezzo_P1E', etichetta: `Prezzo ${PRODOTTI.P1E.nome}, contratto esistente`, valore: () => prezzoProdotto('P1E') },\n","")
sub('lib/aggregati.js',"    { chiave: 'commissione-P1E', prodotto: 'P1E', etichetta: 'Commissioni sui canoni', nota: 'pagate dal proprietario' },\n","")
sub('lib/aggregati.js',"prodotti: ['P1', 'P1E']","prodotti: ['P1']")
sub('lib/prodottiDemo.js',"    { codice: 'P1E', tipo: 'percentuale_canone', cliente: 'proprietario', causale: 'CRIA Gestione' },\n","")
sub('pages/Onboarding/OnboardingUtente.jsx',"{ P1: 'no', P1E: 'si', P2: 'no' }","{ P1: 'no', P2: 'no' }")
sub('pages/Admin/IndennizziPage.jsx',"""{PRODOTTI.P1.franchigiaMesi} per {PRODOTTI.P1.nome} su contratto nuovo e per {PRODOTTI.P2.nome},
                                {' '}{PRODOTTI.P1E.franchigiaMesi} su contratto esistente. {PRODOTTI.P5.nome} non ha garanzia.""","""{PRODOTTI.P1.franchigiaMesi} per {PRODOTTI.P1.nome} e per {PRODOTTI.P2.nome}. {PRODOTTI.P5.nome} non ha garanzia.""")
sub('pages/Admin/VenditePage.jsx',"P1E, P5 e P7 un’aliquota","P5, P7 e il certificato un’aliquota")
sub('pages/Vetrina/PerLocatoriPage.jsx',"    P1E: { colore: '#C97B5C' },\n","")
sub('pages/Vetrina/HowItWorksPage.jsx',"P1E: 'cria-gestione-esistente', ","")
sub('pages/Vetrina/HowItWorksPage.jsx',"P1E: '#0EA5E9', ","")
EOF
sed -i 's/(P1, P1E, P5)/(P1, P5)/' components/aree/CanoneArrivato.jsx
sed -i 's/P1E, P5 e P7 non ne hanno/P5, P7 e il certificato non ne hanno/' data/direzione.js
