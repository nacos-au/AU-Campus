"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import {
  useEffect,
  useId,
  useState,
  type FormEvent,
  type ReactNode,
} from "react";
import { useTranslations } from "next-intl";
import { isActivePath } from "./CategoryNav";
import { NavSearch } from "./NavSearch";
import { LanguageSwitcher } from "./LanguageSwitcher";
import {
  IconClose,
  IconMenu,
  IconSignOut,
  IconUser,
} from "./icons";
import { digestFeatures } from "@/lib/features";
import { site } from "@/lib/site";
import type { Section } from "@/lib/types";

type Props = {
  sections: Section[];
  signedIn: boolean;
  isWriter: boolean;
  adminMode?: boolean;
  /** Live weekly issue exists — show reader link. */
  showWeekly?: boolean;
  signOutAction: () => Promise<void>;
  /** Server-rendered weather badge opposite the close control. */
  weatherSlot?: ReactNode;
};

export function MobileMenu({
  sections,
  signedIn,
  isWriter,
  adminMode = false,
  showWeekly = false,
  signOutAction,
  weatherSlot,
}: Props) {
  const t = useTranslations("nav");
  const pathname = usePathname();
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const titleId = useId();

  useEffect(() => {
    setOpen(false);
  }, [pathname]);

  useEffect(() => {
    if (!open) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setOpen(false);
    };
    window.addEventListener("keydown", onKey);
    return () => {
      document.body.style.overflow = prev;
      window.removeEventListener("keydown", onKey);
    };
  }, [open]);

  return (
    <>
      <button
        type="button"
        aria-label="Open menu"
        aria-expanded={open}
        aria-controls="mobile-nav-drawer"
        onClick={() => setOpen(true)}
        className="flex h-10 w-10 items-center justify-center text-ink"
      >
        <IconMenu className="h-6 w-6" />
      </button>

      {open && (
        <div className="fixed inset-0 z-50 md:hidden">
          <button
            type="button"
            aria-label="Close menu backdrop"
            className="absolute inset-0 bg-ink/30"
            onClick={() => setOpen(false)}
          />

          <nav
            id="mobile-nav-drawer"
            role="dialog"
            aria-modal="true"
            aria-labelledby={titleId}
            className="absolute inset-y-0 left-0 flex w-[min(100%,22rem)] flex-col bg-paper shadow-xl"
          >
            <div className="flex items-center justify-between border-b border-rule px-4 py-3">
              <button
                type="button"
                aria-label="Close menu"
                onClick={() => setOpen(false)}
                className="flex h-10 w-10 items-center justify-center"
              >
                <IconClose className="h-6 w-6" />
              </button>
              <p id={titleId} className="font-masthead text-lg font-bold">
                {site.masthead}
              </p>
              <div className="flex h-10 min-w-10 items-center justify-end">
                {weatherSlot ?? <span className="w-10" aria-hidden />}
              </div>
            </div>

            <div className="flex-1 overflow-y-auto">
              <div className="border-b border-rule px-3 py-3">
                <NavSearch inline={false} />
              </div>

              <ul className="divide-y divide-rule">
                <li>
                  <Link
                    href="/"
                    className={`block px-4 py-3.5 font-serif text-lg font-bold ${isActivePath(pathname, "/") ? "text-accent" : ""}`}
                  >
                    {t("home")}
                  </Link>
                </li>
                {sections.map((s) => (
                  <li key={s.id}>
                    <Link
                      href={`/section/${s.slug}`}
                      className={`block px-4 py-3.5 font-serif text-lg font-bold ${isActivePath(pathname, `/section/${s.slug}`) ? "text-accent" : ""}`}
                    >
                      {s.name}
                    </Link>
                  </li>
                ))}
                {digestFeatures.talent && (
                  <li>
                    <Link
                      href="/talent"
                      className={`block px-4 py-3.5 font-serif text-lg font-bold ${isActivePath(pathname, "/talent") ? "text-accent" : ""}`}
                    >
                      {t("talent")}
                    </Link>
                  </li>
                )}
                {digestFeatures.forum && (
                  <li>
                    <Link
                      href="/forum"
                      className={`block px-4 py-3.5 font-serif text-lg font-bold ${isActivePath(pathname, "/forum") ? "text-accent" : ""}`}
                    >
                      {t("forum")}
                    </Link>
                  </li>
                )}
                {showWeekly ? (
                  <li>
                    <Link
                      href="/weekly"
                      className="block px-4 py-3.5 font-serif text-lg font-bold text-accent"
                    >
                      {t("weeklyIssue")}
                    </Link>
                  </li>
                ) : digestFeatures.printEditions ? (
                  <li>
                    <Link
                      href="/editions"
                      className="block px-4 py-3.5 font-serif text-lg font-bold text-accent"
                    >
                      {t("editions")}
                    </Link>
                  </li>
                ) : null}
              </ul>

              <div className="space-y-4 border-t border-rule px-4 py-5">
                <div className="flex items-center justify-between">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-ink-soft">
                    Language
                  </span>
                  <LanguageSwitcher />
                </div>

                <div className="flex flex-col gap-1 border-t border-rule pt-4">
                  {signedIn ? (
                    <>
                      {isWriter && (
                        <Link
                          href="/admin"
                          className="py-2 text-sm font-semibold uppercase tracking-wider"
                        >
                          {t("admin")}
                        </Link>
                      )}
                      <Link
                        href="/account"
                        className="inline-flex items-center gap-2 py-2 text-sm font-semibold uppercase tracking-wider"
                      >
                        <IconUser className="h-4 w-4" />
                        Library
                      </Link>
                      <Link
                        href="/account/saved"
                        className="py-2 text-sm font-semibold uppercase tracking-wider text-ink-soft"
                      >
                        Saved stories
                      </Link>
                      <Link
                        href="/account/settings"
                        className="py-2 text-sm font-semibold uppercase tracking-wider text-ink-soft"
                      >
                        Account settings
                      </Link>
                      <form action={signOutAction}>
                        <button
                          type="submit"
                          className="inline-flex items-center gap-2 py-2 text-sm font-semibold uppercase tracking-wider text-ink-soft"
                        >
                          <IconSignOut className="h-4 w-4" />
                          {t("signOut")}
                        </button>
                      </form>
                    </>
                  ) : (
                    <Link
                      href="/login"
                      className="inline-flex items-center gap-2 py-2 text-sm font-semibold uppercase tracking-wider"
                    >
                      <IconUser className="h-4 w-4" />
                      {t("signIn")}
                    </Link>
                  )}
                </div>
              </div>
            </div>
          </nav>
        </div>
      )}
    </>
  );
}
