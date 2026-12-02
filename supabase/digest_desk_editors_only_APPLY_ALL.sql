-- =============================================================================
-- Digest: review assignments go to desk editors only — never admin accounts.
--
-- Base newsroom roles: reader / writer / editor.
-- Admin is ops (Admin Mode / app_roles / profiles.role = admin), not a review desk.
-- Safe to re-run.
-- =============================================================================

-- Who may sit on the review desk (auto-assign, sticky continuity, manual pick).
create or replace function private.is_assignable_desk_editor(uid uuid)
returns boolean
language sql
security definer
set search_path = ''
stable
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = uid
      and p.role = 'editor'
      and coalesce(p.is_super_admin, false) = false
  );
$$;

comment on function private.is_assignable_desk_editor(uuid) is
  'Desk editors only. Admins and super-admins are never auto-assigned reviews.';

-- Fair rotation across desk editors (excludes author via exclude_uid).
create or replace function private.pick_least_busy_editor(exclude_uid uuid default null)
returns uuid
language sql
security definer
set search_path = ''
stable
as $$
  select p.id
  from public.profiles p
  where private.is_assignable_desk_editor(p.id)
    and (exclude_uid is null or p.id is distinct from exclude_uid)
  order by (
    select count(*)::int
    from public.articles a
    where a.assigned_editor_id = p.id
      and a.status = 'awaiting_editor'
  ) asc,
  (
    select count(*)::int
    from public.article_revisions r
    where r.assigned_editor_id = p.id
      and r.state = 'awaiting_editor'
  ) asc,
  random()
  limit 1;
$$;

-- Independent reviewer: not author, not collaborator.
create or replace function private.pick_independent_editor(p_article_id uuid)
returns uuid
language sql
security definer
set search_path = ''
stable
as $$
  select p.id
  from public.profiles p
  where private.is_assignable_desk_editor(p.id)
    and not private.is_article_party(p_article_id, p.id)
  order by (
    select count(*)::int
    from public.articles a
    where a.assigned_editor_id = p.id
      and a.status = 'awaiting_editor'
  ) asc,
  (
    select count(*)::int
    from public.article_revisions r
    where r.assigned_editor_id = p.id
      and r.state = 'awaiting_editor'
  ) asc,
  random()
  limit 1;
$$;

-- Sole-editor failover counts the desk only (not admins).
create or replace function private.digest_editor_count()
returns int
language sql
security definer
set search_path = ''
stable
as $$
  select count(*)::int
  from public.profiles p
  where p.role = 'editor'
    and coalesce(p.is_super_admin, false) = false;
$$;

-- Keep sticky reviewer only if they are still a desk editor; otherwise re-pick.
-- Path B self-review only when the owner is a desk editor (not admin-only).
create or replace function public.submit_article(
  p_article_id uuid,
  p_editor uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  a public.articles;
  r public.article_revisions;
  editor_id uuid;
  sticky uuid;
begin
  select * into a from public.articles where id = p_article_id;
  if not found then
    raise exception 'Article not found';
  end if;
  if a.author_id is distinct from actor then
    raise exception 'Only the owner can submit this article';
  end if;

  select coalesce(
    (select assigned_editor_id
       from public.article_revisions
      where article_id = p_article_id
      limit 1),
    a.assigned_editor_id
  ) into sticky;

  if p_editor is not null then
    if not (
      private.is_super_admin(actor)
      or exists (
        select 1 from public.profiles p
        where p.id = actor and p.role = 'admin'
      )
      or exists (
        select 1 from public.app_roles ar
        where ar.user_id = actor and ar.app = 'digest' and ar.role = 'admin'
      )
    ) then
      raise exception 'Only an admin can choose a specific editor';
    end if;
    if private.is_article_collaborator(p_article_id, p_editor) then
      raise exception 'Collaborators cannot review this piece';
    end if;
    if not private.is_assignable_desk_editor(p_editor) then
      raise exception 'Assignee must be a desk editor (not an admin account)';
    end if;
    editor_id := p_editor;
  elsif sticky is not null
    and private.is_assignable_desk_editor(sticky)
    and not private.is_article_party(p_article_id, sticky)
  then
    editor_id := sticky;
  else
    editor_id := private.pick_independent_editor(p_article_id);
  end if;

  -- Path B: no independent editor → owner self-review only if they are a desk editor.
  if editor_id is null and private.is_assignable_desk_editor(actor) then
    editor_id := actor;
  end if;

  if editor_id is null then
    raise exception 'No editor is available to review this article';
  end if;
  if private.is_article_collaborator(p_article_id, editor_id) then
    raise exception 'Collaborators cannot review this piece';
  end if;
  if not private.is_assignable_desk_editor(editor_id) then
    raise exception 'Assignee must be a desk editor (not an admin account)';
  end if;

  if a.status = 'published' then
    select * into r from public.article_revisions where article_id = p_article_id;
    if not found then
      raise exception 'Make an edit before submitting';
    end if;
    if r.state = 'awaiting_editor' then
      raise exception 'Already with the editor';
    end if;
    update public.article_revisions
      set state = 'awaiting_editor',
          assigned_editor_id = editor_id,
          updated_at = now()
      where article_id = p_article_id;
    perform private.notify(
      editor_id, 'review_requested', p_article_id,
      'Edit awaiting your review: ' || a.title
    );
  else
    if a.status not in ('draft', 'awaiting_writer') then
      raise exception 'Already with the editor';
    end if;
    update public.articles
      set status = 'awaiting_editor',
          assigned_editor_id = editor_id,
          updated_at = now()
      where id = p_article_id;
    perform private.notify(
      editor_id, 'review_requested', p_article_id,
      'New piece awaiting your review: ' || a.title
    );
  end if;
end;
$$;

revoke all on function public.submit_article(uuid, uuid) from public;
grant execute on function public.submit_article(uuid, uuid) to authenticated;

-- Leaving the desk (editor → anything else, including admin) clears their queue.
create or replace function private.profiles_role_reassign()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  was_desk boolean;
  now_desk boolean;
begin
  was_desk := old.role = 'editor';
  now_desk := new.role = 'editor';
  if was_desk and not now_desk then
    perform private.reassign_editor_queue(old.id);
  end if;
  return new;
end;
$$;

-- One-shot: move any open review off admin / super-admin accounts onto desk editors.
do $$
declare
  sid uuid;
begin
  for sid in
    select distinct a.assigned_editor_id
    from public.articles a
    join public.profiles p on p.id = a.assigned_editor_id
    where a.status in ('awaiting_editor', 'awaiting_writer')
      and (
        p.role is distinct from 'editor'
        or coalesce(p.is_super_admin, false)
      )
  loop
    perform private.reassign_editor_queue(sid);
  end loop;

  for sid in
    select distinct r.assigned_editor_id
    from public.article_revisions r
    join public.profiles p on p.id = r.assigned_editor_id
    where r.state in ('awaiting_editor', 'awaiting_writer')
      and (
        p.role is distinct from 'editor'
        or coalesce(p.is_super_admin, false)
      )
  loop
    perform private.reassign_editor_queue(sid);
  end loop;
end;
$$;
