import Link from "next/link";
import type { ReactNode } from "react";
import { MENTION_TOKEN_RE } from "@/lib/comments";

/** Plain-text comment body with @username links. Other URLs stay inert. */
export function CommentBody({ body }: { body: string }) {
  const nodes: ReactNode[] = [];
  const re = new RegExp(MENTION_TOKEN_RE.source, MENTION_TOKEN_RE.flags);
  let last = 0;
  let match: RegExpExecArray | null;
  let key = 0;

  while ((match = re.exec(body)) !== null) {
    const prefix = match[1] ?? "";
    const username = match[2] ?? "";
    const start = match.index;

    if (start > last) {
      nodes.push(body.slice(last, start));
    }
    if (prefix) nodes.push(prefix);
    nodes.push(
      <Link
        key={`m-${key++}`}
        href={`/author/${username.toLowerCase()}`}
        className="font-semibold text-accent hover:text-accent-hover"
      >
        @{username}
      </Link>
    );
    last = start + match[0].length;
  }

  if (last < body.length) nodes.push(body.slice(last));

  return (
    <p className="whitespace-pre-wrap break-words text-[15px] leading-relaxed text-ink">
      {nodes.length > 0 ? nodes : body}
    </p>
  );
}
