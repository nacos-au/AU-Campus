"use client";

import {
  useEffect,
  useId,
  useMemo,
  useRef,
  useState,
  type KeyboardEvent,
  type TextareaHTMLAttributes,
} from "react";
import { ProfileAvatar } from "@/components/ProfileAvatar";
import { createClient } from "@/lib/supabase/client";
import {
  mentionKindLabel,
  mentionQueryAt,
  type MentionCandidate,
} from "@/lib/comments";

type Props = Omit<
  TextareaHTMLAttributes<HTMLTextAreaElement>,
  "value" | "onChange"
> & {
  articleId: string;
  parentId?: string | null;
  value: string;
  maxLength: number;
  onValueChange: (next: string) => void;
};

export function MentionField({
  articleId,
  parentId = null,
  value,
  maxLength,
  onValueChange,
  ...rest
}: Props) {
  const supabase = useMemo(() => createClient(), []);
  const listId = useId();
  const taRef = useRef<HTMLTextAreaElement>(null);
  const [candidates, setCandidates] = useState<MentionCandidate[]>([]);
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [query, setQuery] = useState<{ start: number; query: string } | null>(
    null
  );

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const { data } = await supabase.rpc("list_comment_mention_candidates", {
        p_article_id: articleId,
        p_parent_id: parentId,
      });
      if (!cancelled && Array.isArray(data)) {
        setCandidates(data as MentionCandidate[]);
      }
    })().catch(() => {});
    return () => {
      cancelled = true;
    };
  }, [supabase, articleId, parentId]);

  const filtered = useMemo(() => {
    if (!query) return [];
    const q = query.query.toLowerCase();
    return candidates
      .filter(
        (c) =>
          c.username.toLowerCase().startsWith(q) ||
          c.display_name.toLowerCase().includes(q)
      )
      .slice(0, 6);
  }, [candidates, query]);

  useEffect(() => {
    setActive(0);
    setOpen(Boolean(query) && filtered.length > 0);
  }, [query, filtered.length]);

  function syncMentionState(next: string, caret: number) {
    setQuery(mentionQueryAt(next, caret));
  }

  function insertMention(c: MentionCandidate) {
    const el = taRef.current;
    if (!el || !query) return;
    const caret = el.selectionStart ?? value.length;
    const before = value.slice(0, query.start);
    const after = value.slice(caret);
    const inserted = `@${c.username} `;
    const next = `${before}${inserted}${after}`.slice(0, maxLength);
    onValueChange(next);
    setQuery(null);
    setOpen(false);
    requestAnimationFrame(() => {
      const pos = before.length + inserted.length;
      el.focus();
      el.setSelectionRange(pos, pos);
    });
  }

  function onKeyDown(e: KeyboardEvent<HTMLTextAreaElement>) {
    if (!open || filtered.length === 0) return;
    if (e.key === "ArrowDown") {
      e.preventDefault();
      setActive((i) => (i + 1) % filtered.length);
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      setActive((i) => (i - 1 + filtered.length) % filtered.length);
    } else if (e.key === "Enter" || e.key === "Tab") {
      e.preventDefault();
      insertMention(filtered[active] ?? filtered[0]);
    } else if (e.key === "Escape") {
      e.preventDefault();
      setOpen(false);
      setQuery(null);
    }
  }

  return (
    <div className="relative">
      <textarea
        {...rest}
        ref={taRef}
        value={value}
        maxLength={maxLength}
        onChange={(e) => {
          const next = e.target.value.slice(0, maxLength);
          onValueChange(next);
          syncMentionState(next, e.target.selectionStart);
        }}
        onClick={(e) =>
          syncMentionState(value, (e.target as HTMLTextAreaElement).selectionStart)
        }
        onKeyUp={(e) =>
          syncMentionState(value, (e.target as HTMLTextAreaElement).selectionStart)
        }
        onKeyDown={onKeyDown}
        aria-autocomplete="list"
        aria-controls={open ? listId : undefined}
        aria-expanded={open}
        className={
          rest.className ??
          "block w-full resize-y border border-rule-dark bg-white px-3 py-2.5 text-[15px] leading-relaxed text-ink placeholder:text-ink-soft/70 focus:border-ink focus:outline-none"
        }
      />
      {open && (
        <ul
          id={listId}
          role="listbox"
          className="absolute left-0 right-0 z-30 mt-1 max-h-56 overflow-y-auto border border-rule-dark bg-paper shadow-lg"
        >
          {filtered.map((c, i) => (
            <li key={c.id} role="option" aria-selected={i === active}>
              <button
                type="button"
                onMouseDown={(e) => e.preventDefault()}
                onClick={() => insertMention(c)}
                className={`flex w-full items-center gap-2.5 px-3 py-2 text-left text-sm hover:bg-accent-soft ${
                  i === active ? "bg-accent-soft" : ""
                }`}
              >
                <ProfileAvatar
                  url={c.avatar_url}
                  name={c.display_name}
                  size="sm"
                />
                <span className="min-w-0 flex-1">
                  <span className="block truncate font-semibold text-ink">
                    {c.display_name}
                  </span>
                  <span className="block truncate text-xs text-ink-soft">
                    @{c.username}
                  </span>
                </span>
                <span className="shrink-0 text-[10px] font-bold uppercase tracking-wider text-accent">
                  {mentionKindLabel(c.kind)}
                </span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
