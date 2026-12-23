import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "MAD CITY — Terminal de Mercado, Crafteos y 3 Subastas (WoW: Forever)",
  description:
    "Terminal oficial del clan Mad City para World of Warcraft: Forever. Comparador Alianza vs. Horda vs. Goblins (-15%), Laboratorio de 12 Profesiones e Histórico de Velas OHLC.",
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="es" className="dark">
      <body className="min-h-screen bg-[#050608] text-zinc-100 antialiased selection:bg-emerald-500/30 selection:text-emerald-200">
        {children}
      </body>
    </html>
  );
}
