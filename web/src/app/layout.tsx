import type { Metadata } from 'next';
import './globals.css';

export const metadata: Metadata = {
  title: 'Repack — Zero-Knowledge E2EE Travel Belongings Manager',
  description:
    'Pack from home, track on-the-go purchases and consumables, and verify everything safely back home with client-side AES-256-GCM end-to-end encryption.',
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
