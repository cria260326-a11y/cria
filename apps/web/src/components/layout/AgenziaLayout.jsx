import React from 'react';
import { LayoutDashboard, FileText, Search } from 'lucide-react';
import DashboardLayout from '@/components/layout/DashboardLayout';

const NAV = [
    { label: 'Panoramica', path: '/dashboard/agenzia', icon: LayoutDashboard },
    { label: 'Clienti e contratti', path: '/dashboard/agenzia/contratti', icon: FileText },
    { label: 'Interroga il database', path: '/dashboard/agenzia/interroga', icon: Search },
];

const AgenziaLayout = ({ children, titolo }) => (
    <DashboardLayout area="agenzia" nav={NAV} titolo={titolo}>{children}</DashboardLayout>
);

export default AgenziaLayout;
