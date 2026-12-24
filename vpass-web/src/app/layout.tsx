import type { Metadata } from "next";
import { Geist, Geist_Mono, Instrument_Serif } from "next/font/google";
import Link from "next/link";
import "./globals.css";
import { Providers } from "./providers";
import { ConnectButton } from "@/components/ConnectButton";

// Las 3 fuentes del diseño. Next.js las descarga y las sirve desde tu web.
const geist = Geist({ subsets: ["latin"], variable: "--font-geist" });
const geistMono = Geist_Mono({ subsets: ["latin"], variable: "--font-geist-mono" });
const instrument = Instrument_Serif({ subsets: ["latin"], weight: "400", style: "italic", variable: "--font-instrument" });

export const metadata: Metadata = {
  title: "VPass · Pasaporte digital del vehículo",
  description: "Historial verificable de vehículos en blockchain",
};

// Menú de navegación (las páginas las iremos creando en los siguientes pasos)
const enlaces = [
  { texto: "Consultar", href: "/consultar" },
  { texto: "Concesionario", href: "/concesionario" },
  { texto: "Taller · ITV", href: "/taller" },
  { texto: "Marketplace", href: "/marketplace" },
  { texto: "Admin", href: "/admin" },
];

// Estructura común a todas las páginas: brillos de fondo, menú flotante y contenido.
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="es" className={`${geist.variable} ${geistMono.variable} ${instrument.variable}`}>
      <body className="relative min-h-screen font-sans antialiased">
        {/* Brillos suaves de fondo (menta arriba a la izquierda, violeta a la derecha) */}
        <div aria-hidden className="pointer-events-none absolute inset-0 overflow-hidden">
          <div className="absolute -left-40 -top-56 h-[640px] w-[640px] rounded-full bg-[radial-gradient(circle,rgba(124,245,200,0.13),transparent_68%)]" />
          <div className="absolute -right-60 top-32 h-[720px] w-[720px] rounded-full bg-[radial-gradient(circle,rgba(139,124,246,0.12),transparent_66%)]" />
        </div>

        <Providers>
          {/* Menú flotante en forma de píldora */}
          <div className="relative flex justify-center px-6 pt-6">
            <header className="flex w-full max-w-[1180px] flex-wrap items-center justify-between gap-3 rounded-full border border-linea bg-[#121418]/70 py-2 pl-5 pr-2 backdrop-blur-xl">
              <Link href="/" className="flex items-center gap-2.5 text-lg font-semibold tracking-tight">
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#7CF5C8" strokeWidth="1.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
                  <path d="M12 2.5l7.5 3.2v5.8c0 4.6-3.2 8.3-7.5 10-4.3-1.7-7.5-5.4-7.5-10V5.7z" />
                  <path d="M8.8 12.2l2.3 2.3 4.3-4.6" />
                </svg>
                VPass
              </Link>
              <nav aria-label="Principal" className="flex flex-wrap gap-0.5">
                {enlaces.map((e) => (
                  <Link key={e.href} href={e.href} className="rounded-full px-4 py-2.5 text-sm font-medium text-suave transition-colors duration-300 hover:text-texto">
                    {e.texto}
                  </Link>
                ))}
              </nav>
              <ConnectButton />
            </header>
          </div>

          <main className="relative mx-auto max-w-[1180px] px-6 pb-32 pt-16">{children}</main>
        </Providers>
      </body>
    </html>
  );
}