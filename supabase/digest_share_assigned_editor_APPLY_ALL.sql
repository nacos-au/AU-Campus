-- =============================================================================
-- Digest: assigned editors can manage private draft share links.
-- Authors and staff already could; pieces "with editor" left writers without a
-- share surface (composer Edit is locked) and assigned editors were not named
-- in can_manage_article_share. Idempotent.
-- =============================================================================

create or replace function private.can_manage_article_share(
  p_article_id uuid,
  uid uuid default auth.uid()
)
returns boolean
language sql
security definer
set search_path = ''
stable
as $$
  select uid is not null and (
    private.is_staff()
    or exists (
      select 1 from public.articles a
      where a.id = p_article_id
        and (
          a.author_id = uid
          or a.assigned_editor_id = uid
        )
    )
  );
$$;

comment on function private.can_manage_article_share(uuid, uuid) is
  'Author, assigned editor, or staff may create/revoke private draft share links.';
