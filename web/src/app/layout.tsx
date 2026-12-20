import type { Metadata } from 'next';
import './globals.css';

export const metadata: Metadata = {
  title: 'Travel Checklist — Belongings & Journey Lifecycle',
  description:
    'Synchronized travel packing, on-the-go acquisitions, consumables tracking, checkpoints, and return verification backed by Neon PostgreSQL.',
  manifest: '/manifest.json',
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" className="dark">
      <body className="min-h-screen antialiased">{children}</body>
    </html>
  );
}
