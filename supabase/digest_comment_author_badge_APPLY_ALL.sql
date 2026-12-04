-- =============================================================================
-- Digest: mark article authors (and co-authors) in public comments / replies.
-- Adds is_author to private.comment_to_json so the discussion UI can show an
-- Author tag. Idempotent.
-- =============================================================================

create or replace function private.comment_to_json(
  c public.article_comments,
  viewer uuid,
  staff boolean
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', c.id,
    'article_id', c.article_id,
    'parent_id', c.parent_id,
    'reply_to_id', c.reply_to_id,
    'reply_to_name', (
      select rp.display_name
      from public.article_comments rc
      join public.profiles rp on rp.id = rc.author_id
      where rc.id = c.reply_to_id
    ),
    'author_id', c.author_id,
    'author_name', coalesce(p.display_name, 'Former member'),
    'author_username', p.username,
    'author_avatar', p.avatar_url,
    'badge', case
      when p.role::text in ('writer', 'editor', 'admin') then
        coalesce(
          nullif(to_jsonb(p) ->> 'desk_credit', ''),
          case when p.role::text = 'editor' then 'editor' else 'writer' end
        )
      else null
    end,
    'is_author', (
      c.author_id is not null
      and (
        exists (
          select 1
          from public.articles a
          where a.id = c.article_id
            and a.author_id = c.author_id
        )
        or exists (
          select 1
          from public.article_collaborators ac
          where ac.article_id = c.article_id
            and ac.user_id = c.author_id
        )
      )
    ),
    'body', case
      when c.deleted_at is not null or c.status = 'removed' then ''
      else c.body
    end,
    'status', c.status,
    'deleted', c.deleted_at is not null,
    'removed_reason', case when c.status = 'removed' then c.removed_reason else null end,
    'like_count', c.like_count,
    'reply_count', (
      select count(*)
      from public.article_comments r
      where r.parent_id = c.id
        and r.deleted_at is null
        and (r.status <> 'held' or r.author_id = viewer or staff)
    ),
    'liked_by_me', exists (
      select 1 from public.comment_likes l
      where l.comment_id = c.id and l.user_id = viewer
    ),
    'is_mine', (c.author_id is not null and c.author_id = viewer),
    'can_edit', (
      c.author_id is not null
      and c.author_id = viewer
      and c.deleted_at is null
      and c.status <> 'removed'
      and c.created_at > now() - interval '10 minutes'
    ),
    'edited_at', c.edited_at,
    'created_at', c.created_at
  )
  from (select 1) _
  left join public.profiles p on p.id = c.author_id;
$$;

comment on function private.comment_to_json(public.article_comments, uuid, boolean) is
  'Public comment payload; includes is_author for primary and co-authors.';
