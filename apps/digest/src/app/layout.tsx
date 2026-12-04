import type { Metadata } from "next";
import {
  Averia_Serif_Libre,
  Libre_Franklin,
  Source_Serif_4,
} from "next/font/google";
import { NextIntlClientProvider } from "next-intl";
import { getLocale } from "next-intl/server";
import { isRtlLocale } from "@/i18n/locales";
import { site } from "@/lib/site";
import { brandOgImage, siteOrigin, socialMetadata } from "@/lib/og";
import { ConfirmProvider } from "@/components/ConfirmDialog";
import { GoogleAnalytics } from "@/components/GoogleAnalytics";
import { Providers } from "@/components/Providers";
import "./globals.css";

const franklin = Libre_Franklin({
  variable: "--font-franklin",
  subsets: ["latin", "latin-ext"],
});

const sourceSerif = Source_Serif_4({
  variable: "--font-source-serif",
  subsets: ["latin", "latin-ext"],
});

const masthead = Averia_Serif_Libre({
  variable: "--font-averia",
  weight: ["400", "700"],
  subsets: ["latin"],
});

export const metadata: Metadata = {
  metadataBase: new URL(siteOrigin()),
  title: {
    default: `${site.name} — ${site.university}`,
    template: `%s — ${site.name}`,
  },
  description: site.tagline,
  ...socialMetadata({
    title: site.name,
    description: site.tagline,
    image: brandOgImage(),
  }),
};

export default async function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  const locale = await getLocale();

  return (
    <html
      lang={locale}
      dir={isRtlLocale(locale) ? "rtl" : "ltr"}
      className={`${franklin.variable} ${sourceSerif.variable} ${masthead.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col">
        <GoogleAnalytics />
        <NextIntlClientProvider>
          <Providers>
            <ConfirmProvider>{children}</ConfirmProvider>
          </Providers>
        </NextIntlClientProvider>
      </body>
    </html>
  );
}
