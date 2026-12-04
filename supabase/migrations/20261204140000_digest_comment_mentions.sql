-- =============================================================================
-- Digest: @mentions in article comments.
-- Suggestable people = piece authors/co-authors + people already in the thread
-- (and the reply target). Mentions are plain @username in the body; only
-- mentionable users are notified. Idempotent.
-- =============================================================================

alter table public.notifications
  add column if not exists comment_id uuid
    references public.article_comments (id) on delete set null;

create index if not exists notifications_comment_idx
  on public.notifications (comment_id)
  where comment_id is not null;

-- One notify() only. Adding a defaulted 5th arg beside the old 4-arg overload
-- makes 4-arg calls ambiguous ("function is not unique"). Drop the old one first.
drop function if exists private.notify(uuid, text, uuid, text);

-- Optional comment_id for deep links; omitted by existing 4-arg callers.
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

-- Handles present in a comment body (lowercase, unique, max 8).
create or replace function private.comment_mention_handles(p_body text)
returns text[]
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    (
      select array_agg(distinct lower(m[1]))
      from regexp_matches(
        coalesce(p_body, ''),
        '(?:^|[^a-zA-Z0-9._])@([a-z0-9](?:[a-z0-9._]{1,28}[a-z0-9]))',
        'gi'
      ) as m
    ),
    '{}'::text[]
  );
$$;

-- Users who may be @tagged on this article (must have a username).
create or replace function private.comment_mentionable_user_ids(
  p_article_id uuid,
  p_parent_id uuid default null
)
returns table (user_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct x.user_id
  from (
    select a.author_id as user_id
    from public.articles a
    where a.id = p_article_id
      and a.author_id is not null

    union

    select ac.user_id
    from public.article_collaborators ac
    where ac.article_id = p_article_id

    union

    select c.author_id
    from public.article_comments c
    where c.article_id = p_article_id
      and c.author_id is not null
      and c.deleted_at is null
      and c.status in ('visible', 'collapsed')

    union

    select t.author_id
    from public.article_comments t
    where p_parent_id is not null
      and t.id = p_parent_id
      and t.author_id is not null
  ) x
  join public.profiles p on p.id = x.user_id
  where p.username is not null
    and length(p.username) >= 3;
$$;

create or replace function private.deliver_comment_mentions(
  p_comment_id uuid,
  p_previous_body text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c public.article_comments;
  art public.articles;
  actor_name text;
  handles text[];
  prev_handles text[];
  handle text;
  target uuid;
  notified int := 0;
begin
  select * into c from public.article_comments where id = p_comment_id;
  if not found
     or c.deleted_at is not null
     or c.status <> 'visible'
     or c.author_id is null then
    return;
  end if;

  select * into art from public.articles where id = c.article_id;
  if not found or art.status <> 'published' then
    return;
  end if;

  handles := private.comment_mention_handles(c.body);
  prev_handles := private.comment_mention_handles(p_previous_body);

  select coalesce(p.display_name, 'Someone') into actor_name
  from public.profiles p
  where p.id = c.author_id;

  foreach handle in array handles
  loop
    if handle = any (prev_handles) then
      continue;
    end if;

    select p.id into target
    from public.profiles p
    where lower(p.username) = handle
      and p.id is distinct from c.author_id
      and exists (
        select 1
        from private.comment_mentionable_user_ids(c.article_id, c.parent_id) m
        where m.user_id = p.id
      )
    limit 1;

    if target is null then
      continue;
    end if;

    perform private.notify(
      target,
      'comment_mention',
      c.article_id,
      actor_name || ' mentioned you on “' || left(art.title, 80) || '”',
      c.id
    );

    notified := notified + 1;
    exit when notified >= 5;
  end loop;
end;
$$;

create or replace function private.article_comments_mention_trigger()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.deliver_comment_mentions(new.id, null);
  elsif tg_op = 'UPDATE' then
    -- Newly visible comments should notify every current @mention.
    if old.status is distinct from 'visible' and new.status = 'visible' then
      perform private.deliver_comment_mentions(new.id, null);
    else
      perform private.deliver_comment_mentions(new.id, old.body);
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists article_comments_mentions on public.article_comments;
create trigger article_comments_mentions
  after insert or update of body, status
  on public.article_comments
  for each row
  execute function private.article_comments_mention_trigger();

-- Typeahead candidates for the composer (author, co-authors, thread).
create or replace function public.list_comment_mention_candidates(
  p_article_id uuid,
  p_parent_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  viewer uuid := auth.uid();
begin
  if viewer is null then
    return '[]'::jsonb;
  end if;

  if not exists (
    select 1 from public.articles a
    where a.id = p_article_id and a.status = 'published'
  ) then
    return '[]'::jsonb;
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', p.id,
          'username', p.username,
          'display_name', coalesce(p.display_name, p.username),
          'avatar_url', p.avatar_url,
          'kind', k.kind
        )
        order by k.sort_rank, coalesce(p.display_name, p.username)
      )
      from (
        select
          m.user_id,
          case
            when m.user_id = a.author_id then 'author'
            when exists (
              select 1 from public.article_collaborators ac
              where ac.article_id = a.id and ac.user_id = m.user_id
            ) then 'collaborator'
            else 'thread'
          end as kind,
          case
            when m.user_id = a.author_id then 0
            when exists (
              select 1 from public.article_collaborators ac
              where ac.article_id = a.id and ac.user_id = m.user_id
            ) then 1
            when p_parent_id is not null and exists (
              select 1 from public.article_comments t
              where t.id = p_parent_id and t.author_id = m.user_id
            ) then 2
            else 3
          end as sort_rank
        from private.comment_mentionable_user_ids(p_article_id, p_parent_id) m
        join public.articles a on a.id = p_article_id
        where m.user_id is distinct from viewer
      ) k
      join public.profiles p on p.id = k.user_id
      where p.username is not null
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.list_comment_mention_candidates(uuid, uuid) from public;
grant execute on function public.list_comment_mention_candidates(uuid, uuid) to authenticated;

comment on function public.list_comment_mention_candidates(uuid, uuid) is
  'Suggestable @mention targets for an article discussion (authors + thread).';
