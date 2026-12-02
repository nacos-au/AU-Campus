"use client";

import { useEffect, useId, useRef, useState } from "react";
import Link from "next/link";
import { IconSettings } from "@/components/icons";
import { digestFeatures } from "@/lib/features";
import type { ArticleStatus } from "@/lib/types";

export type ArticleAction = {
  id: string;
  label: string;
  href?: string;
  onClick?: () => void;
  danger?: boolean;
};

function canShareDraft(status: ArticleStatus | string | null | undefined): boolean {
  if (!digestFeatures.draftShare) return false;
  if (!status) return false;
  return status !== "published" && status !== "withdrawn" && status !== "archived";
}

/**
 * Settings gear that opens article actions (Share, Edit, Feedback, …).
 * Keeps Share reachable when a piece is with the editor and Edit is locked.
 */
export function ArticleActionsMenu({
  status,
  actions,
  onShare,
  align = "right",
  className = "",
  buttonClassName = "",
  label = "Article settings",
}: {
  status: ArticleStatus | string | null | undefined;
  /** Extra actions shown after Share when Share is available. */
  actions?: ArticleAction[];
  onShare?: () => void;
  align?: "left" | "right";
  className?: string;
  buttonClassName?: string;
  label?: string;
}) {
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const menuId = useId();

  const shareOk = Boolean(onShare) && canShareDraft(status);
  const items: ArticleAction[] = [
    ...(shareOk
      ? [
          {
            id: "share",
            label: "Share",
            onClick: () => {
              setOpen(false);
              onShare?.();
            },
          } satisfies ArticleAction,
        ]
      : []),
    ...(actions ?? []).map((a) => ({
      ...a,
      onClick: a.onClick
        ? () => {
            setOpen(false);
            a.onClick?.();
          }
        : undefined,
    })),
  ];

  useEffect(() => {
    if (!open) return;
    function onKey(e: KeyboardEvent) {
      if (e.key === "Escape") setOpen(false);
    }
    function onPointer(e: MouseEvent) {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false);
    }
    document.addEventListener("keydown", onKey);
    document.addEventListener("mousedown", onPointer);
    return () => {
      document.removeEventListener("keydown", onKey);
      document.removeEventListener("mousedown", onPointer);
    };
  }, [open]);

  if (items.length === 0) return null;

  return (
    <div ref={rootRef} className={`relative inline-flex ${className}`}>
      <button
        type="button"
        aria-label={label}
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={menuId}
        onClick={() => setOpen((v) => !v)}
        className={
          buttonClassName ||
          "inline-flex h-8 w-8 items-center justify-center border border-rule-dark text-ink-soft hover:border-ink hover:text-ink"
        }
      >
        <IconSettings className="h-4 w-4" />
      </button>
      {open && (
        <div
          id={menuId}
          role="menu"
          className={`absolute top-full z-50 mt-1 min-w-[11rem] border border-rule-dark bg-paper py-1 shadow-lg ${
            align === "right" ? "right-0" : "left-0"
          }`}
        >
          {items.map((item) =>
            item.href ? (
              <Link
                key={item.id}
                href={item.href}
                role="menuitem"
                className={`block w-full px-3 py-2 text-left text-xs font-semibold uppercase tracking-wider hover:bg-gray-50 ${
                  item.danger ? "text-red-700" : "text-ink"
                }`}
                onClick={() => setOpen(false)}
              >
                {item.label}
              </Link>
            ) : (
              <button
                key={item.id}
                type="button"
                role="menuitem"
                className={`block w-full px-3 py-2 text-left text-xs font-semibold uppercase tracking-wider hover:bg-gray-50 ${
                  item.danger ? "text-red-700" : "text-ink"
                }`}
                onClick={item.onClick}
              >
                {item.label}
              </button>
            )
          )}
        </div>
      )}
    </div>
  );
}

export { canShareDraft };
