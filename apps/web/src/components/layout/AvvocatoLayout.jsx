import React from 'react';
import { LayoutDashboard, ClipboardList, FileText, Euro, Gavel } from 'lucide-react';
import DashboardLayout from '@/components/layout/DashboardLayout';

const NAV = [
    { label: 'Panoramica', path: '/dashboard/avvocato', icon: LayoutDashboard },
    { label: 'Sfratti', path: '/dashboard/avvocato/sfratti', icon: Gavel },
    { label: 'Accordi di rientro', path: '/dashboard/avvocato/accordi', icon: FileText },
    { label: 'Supervisione', path: '/dashboard/avvocato/supervisione', icon: ClipboardList },
    { label: 'Compensi', path: '/dashboard/avvocato/compensi', icon: Euro },
];

const AvvocatoLayout = ({ children, titolo }) => (
    <DashboardLayout area="avvocato" nav={NAV} titolo={titolo}>{children}</DashboardLayout>
);

export default AvvocatoLayout;
