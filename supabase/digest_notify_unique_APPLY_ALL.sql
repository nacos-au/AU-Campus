-- =============================================================================
-- Digest: fix ambiguous private.notify after comment mentions.
-- Symptom: "function private.notify(uuid, unknown, uuid, text) is not unique"
-- on withdraw / review / submit. Safe to re-run.
-- =============================================================================

drop function if exists private.notify(uuid, text, uuid, text);

create or replace function private.notify(
  p_user uuid,
  p_type text,
  p_article uuid,
  p_body text,
  p_comment uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_user is null or p_user = auth.uid() then
    return;
  end if;
  insert into public.notifications (user_id, type, article_id, body, comment_id)
  values (p_user, p_type, p_article, p_body, p_comment);
end;
$$;
