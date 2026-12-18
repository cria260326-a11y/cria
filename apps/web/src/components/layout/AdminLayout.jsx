import React from 'react';
import {
    LayoutDashboard, CalendarClock, Users, GitMerge, Home, ClipboardList, Bell, Scale, CreditCard,
    ArrowLeftRight, ShieldAlert, HandCoins, Umbrella, Banknote, Percent, Calculator, Mail, Smartphone,
    MessageSquare, HelpCircle, Package, ShoppingCart, UserCog, Settings, Type, Gauge, ListChecks, ShieldCheck, MonitorCheck, NotebookPen, LogIn, History, DatabaseBackup, Workflow, Receipt, Truck, Wallet, FolderOpen, Briefcase, Undo2, UserSquare, CalendarDays, Landmark, ArrowUpRight,
} from 'lucide-react';
import DashboardLayout from '@/components/layout/DashboardLayout';
import { FUNZIONI, REPARTI, funzioniDi, haFunzione, nomeFunzioni } from '@/data/operatori';
import { useOperatoreAttivo } from '@/lib/operatoreAttivo';
import { useCorrezioniColore, useRegoleStato } from '@/lib/garanziaDemo';
import { usePermessiIt } from '@/lib/itFonte';

// Per funzione operativa (lotto 5): ogni gruppo è il lavoro di una funzione.
// Chi vede quali voci lo decidono ruolo e assegnazione, nel lotto 6; per ora
// ognuno vede tutte le voci e le pagine mostrano quello che spetta alla sua
// funzione. La funzione è quella dell'account con cui si è entrati.
// Le voci dell'amministrazione vera e propria (il gruppo lo vede anche il responsabile legale).
const AMMINISTRAZIONE = ['admin', 'resp_amministrativo', 'amministrazione', 'commercialista', 'it'];

const NAV_GROUPS = [
    {
        label: 'Oggi',
        items: [
            // La panoramica dell'azienda, per ora, la apre l'admin.
            { label: 'Panoramica', path: '/dashboard/admin', icon: LayoutDashboard, soloAdmin: true },
            { label: 'Il lavoro di oggi', path: '/dashboard/admin/lavoro', icon: ListChecks },
            { label: 'Scadenze', path: '/dashboard/admin/scadenze', icon: CalendarClock },
        ],
    },
    {
        label: 'Anagrafica',
        items: [
            { label: 'Utenti', path: '/dashboard/admin/clienti', icon: Users },
            { label: 'Revisione anagrafiche', path: '/dashboard/admin/anagrafiche', icon: GitMerge },
            { label: 'Contratti e immobili', path: '/dashboard/admin/contratti', icon: Home, anche: ['/dashboard/admin/immobili'] },
        ],
    },
    {
        label: 'Istruttoria',
        items: [
            { label: 'Pratiche da deliberare', path: '/dashboard/admin/onboarding', icon: ClipboardList },
            { label: 'Supervisione dell’avvocato', path: '/dashboard/admin/supervisione-avvocato', icon: ClipboardList, soloFunzioni: ['admin', 'istruttoria', 'gestore_pratica', 'resp_legale'] },
            { label: 'Ricevute P7 da controllare', path: '/dashboard/admin/ricevute-p7', icon: ClipboardList, soloFunzioni: ['admin', 'istruttoria', 'gestore_pratica'] },
        ],
    },
    {
        label: 'Ciclo mensile',
        items: [
            { label: 'Il ciclo del mese', path: '/dashboard/admin/ciclo', icon: Workflow },
            { label: 'Segnalazioni', path: '/dashboard/admin/segnalazioni', icon: Bell },
            { label: 'Contestazioni', path: '/dashboard/admin/contestazioni', icon: Scale },
            { label: 'Pagamenti', path: '/dashboard/admin/pagamenti', icon: CreditCard },
            { label: 'Riconciliazione', path: '/dashboard/admin/riconciliazione', icon: ArrowLeftRight },
            { label: 'Rientro dei canoni', path: '/dashboard/admin/rientro-canoni', icon: Undo2 },
        ],
    },
    {
        label: 'Garanzia',
        items: [
            { label: 'Morosità', path: '/dashboard/admin/morosita', icon: ShieldAlert },
            { label: 'Registro dei colori', path: '/dashboard/admin/registro-colori', icon: ClipboardList, soloFunzioni: ['admin', 'resp_amministrativo', 'amministrazione', 'responsabile_operativo'] },
            { label: 'Indennizzi', path: '/dashboard/admin/indennizzi', icon: HandCoins },
            { label: 'Riassicurazione', path: '/dashboard/admin/riassicurazione', icon: Umbrella },
        ],
    },
    {
        label: 'Amministrazione',
        // Fase H4: anche il responsabile legale, che qui vede solo Documenti legali e Pratiche extra.
        soloFunzioni: ['admin', 'resp_amministrativo', 'amministrazione', 'commercialista', 'it', 'resp_legale'],
        items: [
            { label: 'Fatture', path: '/dashboard/admin/amministrazione/fatture', icon: Receipt, soloFunzioni: AMMINISTRAZIONE },
            { label: 'Fornitori e contratti', path: '/dashboard/admin/amministrazione/fornitori', icon: Truck, soloFunzioni: AMMINISTRAZIONE },
            { label: 'Note spese', path: '/dashboard/admin/amministrazione/noteSpese', icon: Wallet, soloFunzioni: AMMINISTRAZIONE },
            { label: 'Documenti e scadenze', path: '/dashboard/admin/amministrazione/documenti', icon: FolderOpen, soloFunzioni: AMMINISTRAZIONE },
            { label: 'Professionisti esterni', path: '/dashboard/admin/amministrazione/professionisti', icon: Briefcase, soloFunzioni: AMMINISTRAZIONE },
            { label: 'Documenti legali', path: '/dashboard/admin/documenti-legali', icon: FolderOpen, soloFunzioni: ['admin', 'resp_legale', 'resp_amministrativo', 'amministrazione'] },
            { label: 'Pratiche extra', path: '/dashboard/admin/pratiche-extra', icon: Scale, soloFunzioni: ['admin', 'resp_legale', 'resp_amministrativo', 'amministrazione'] },
            { label: 'Regole dei colori', path: '/dashboard/admin/regole-colori', icon: ShieldAlert, soloFunzioni: ['admin', 'resp_amministrativo', 'amministrazione'] },
        ],
    },
    {
        label: 'Tesoreria e conti',
        items: [
            { label: 'Bonifici in uscita', path: '/dashboard/admin/bonifici', icon: Banknote },
            { label: 'Provvigioni', path: '/dashboard/admin/provvigioni', icon: Percent },
            { label: 'Compensi avvocati', path: '/dashboard/admin/compensi-avvocati', icon: Percent, soloFunzioni: ['admin', 'resp_amministrativo', 'incassi'] },
            { label: 'Agenzie convenzionate', path: '/dashboard/admin/agenzie', icon: Percent, soloFunzioni: ['admin', 'resp_commerciale'] },
            { label: 'Compensi commerciali', path: '/dashboard/admin/compensi-commerciali', icon: Percent, soloFunzioni: ['admin', 'resp_commerciale'] },
            { label: 'Contabilità', path: '/dashboard/admin/contabilita', icon: Calculator },
        ],
    },
    {
        label: 'Personale e paghe',
        soloFunzioni: ['admin', 'resp_amministrativo', 'tesoreria'],
        items: [
            { label: 'Dipendenti', path: '/dashboard/admin/dipendenti', icon: UserSquare },
            { label: 'Turni e presenze', path: '/dashboard/admin/turni', icon: CalendarDays, soloFunzioni: ['admin', 'resp_amministrativo'] },
            { label: 'Stipendi', path: '/dashboard/admin/stipendi', icon: Landmark },
            { label: 'Pagamenti in uscita', path: '/dashboard/admin/pagamenti-uscita', icon: ArrowUpRight },
        ],
    },
    {
        label: 'Comunicazioni',
        items: [
            { label: 'Email', path: '/dashboard/admin/email', icon: Mail },
            { label: 'Notifiche e SMS', path: '/dashboard/admin/notifiche', icon: Smartphone },
            { label: 'Assistenza', path: '/dashboard/admin/assistenza', icon: MessageSquare },
        ],
    },
    {
        label: 'Sito pubblico',
        items: [
            { label: 'Testi', path: '/dashboard/admin/testi', icon: Type },
            { label: 'FAQ', path: '/dashboard/admin/faq', icon: HelpCircle },
        ],
    },
    {
        label: 'Prodotto e direzione',
        items: [
            { label: 'Prodotti', path: '/dashboard/admin/prodotti', icon: Package },
            { label: 'Vendite', path: '/dashboard/admin/vendite', icon: ShoppingCart },
        ],
    },
    {
        // Reparto informatico (fase F): cruscotto della sentinella, registri e backup.
        // Chi vede ogni voce lo decide l'amministrazione (regole di visibilità, voci dei registri IT).
        label: 'Reparto informatico',
        items: [
            { label: 'Cruscotto', path: '/dashboard/admin/it', icon: MonitorCheck, voceIt: 'cruscotto_it' },
            { label: 'Registro interventi', path: '/dashboard/admin/it/interventi', icon: NotebookPen, voceIt: 'registro_interventi' },
            { label: 'Accessi', path: '/dashboard/admin/it/accessi', icon: LogIn, voceIt: 'registro_accessi' },
            { label: 'Operazioni', path: '/dashboard/admin/it/operazioni', icon: History, voceIt: 'registro_operazioni' },
            { label: 'Backup', path: '/dashboard/admin/it/backup', icon: DatabaseBackup, voceIt: 'cruscotto_it' },
        ],
    },
    {
        label: 'Persone e sistema',
        items: [
            { label: 'Collaboratori', path: '/dashboard/admin/collaboratori', icon: UserCog },
            // Fase H2: ruoli e funzioni (es. responsabile legale), solo l'admin.
            { label: 'Ruoli e funzioni', path: '/dashboard/admin/ruoli', icon: ShieldCheck, soloAdmin: true },
            { label: 'Impostazioni', path: '/dashboard/admin/impostazioni', icon: Settings },
            { label: 'Visibilità e accessi', path: '/dashboard/admin/visibilita', icon: ShieldCheck, soloFunzioni: ['admin', 'dpo'] },
        ],
    },
];

// In testata, con che funzione si sta lavorando.
const FunzioneInTestata = ({ operatore }) => (
    <span className="hidden sm:inline-flex items-center gap-1.5 rounded-full bg-muted px-3 py-1 text-xs font-medium text-foreground">
        <Gauge className="w-3.5 h-3.5 text-muted-foreground" /> {[...new Set(funzioniDi(operatore).map(f => REPARTI[FUNZIONI[f]?.reparto]).filter(Boolean))].map(x => `${x} · `).join('')}{nomeFunzioni(operatore)}
    </span>
);

// Le voci che non sono di chi guarda non compaiono nel menu.
const menuPer = (operatore, permessiIt) => NAV_GROUPS
    .filter(g => !g.soloFunzioni || haFunzione(operatore, g.soloFunzioni))
    .map(g => ({ ...g, items: g.items.filter(v => (!v.soloAdmin || haFunzione(operatore, 'admin')) && (!v.soloFunzioni || haFunzione(operatore, v.soloFunzioni))
        && (!v.voceIt || permessiIt?.[v.voceIt] === true)) }))
    .filter(g => g.items.length > 0);

const AdminLayout = ({ children, titolo }) => {
    const { operatore } = useOperatoreAttivo();
    const permessiIt = usePermessiIt(funzioniDi(operatore).join(','));
    useRegoleStato();
    useCorrezioniColore();
    return (
        <DashboardLayout area="admin" navGroups={menuPer(operatore, permessiIt)} titolo={titolo} azioniTestata={operatore && <FunzioneInTestata operatore={operatore} />}>
            {operatore ? children : (
                <p className="text-sm text-muted-foreground">Questo account non ha una funzione interna: chiedi all’admin di assegnartela.</p>
            )}
        </DashboardLayout>
    );
};

export default AdminLayout;
