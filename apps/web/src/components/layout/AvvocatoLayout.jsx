import React from 'react';
import { LayoutDashboard, ClipboardList, Euro, Gavel, FolderOpen, CheckCircle2, Scale } from 'lucide-react';
import DashboardLayout from '@/components/layout/DashboardLayout';

const NAV = [
    { label: 'Panoramica', path: '/dashboard/avvocato', icon: LayoutDashboard },
    { label: 'Documenti da esaminare', path: '/dashboard/avvocato/documenti', icon: FolderOpen },
    { label: 'Pratiche rosse', path: '/dashboard/avvocato/sfratti', icon: Gavel },
    { label: 'Pratiche gialle', path: '/dashboard/avvocato/gialle', icon: ClipboardList, anche: ['/dashboard/avvocato/accordi', '/dashboard/avvocato/supervisione'] },
    { label: 'Pratiche evase', path: '/dashboard/avvocato/evase', icon: CheckCircle2 },
    { label: 'Pratiche extra', path: '/dashboard/avvocato/extra', icon: Scale },
    { label: 'Compensi', path: '/dashboard/avvocato/compensi', icon: Euro },
];

const AvvocatoLayout = ({ children, titolo }) => (
    <DashboardLayout area="avvocato" nav={NAV} titolo={titolo}>{children}</DashboardLayout>
);

export default AvvocatoLayout;
