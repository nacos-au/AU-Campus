-- =============================================================================
-- Digest: mark article authors (and co-authors) in public comments / replies.
-- Adds is_author + reply_to_is_author to private.comment_to_json, and
-- viewer_is_author to get_comment_meta, so discussion can show an Author tag
-- on the commenter, on "Replying to …", and while the author is composing.
-- Idempotent.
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
    'reply_to_is_author', (
      exists (
        select 1
        from public.article_comments rc
        where rc.id = c.reply_to_id
          and rc.author_id is not null
          and (
            exists (
              select 1
              from public.articles a
              where a.id = rc.article_id
                and a.author_id = rc.author_id
            )
            or exists (
              select 1
              from public.article_collaborators ac
              where ac.article_id = rc.article_id
                and ac.user_id = rc.author_id
            )
          )
      )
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
  'Public comment payload; includes is_author / reply_to_is_author for primary and co-authors.';

create or replace function public.get_comment_meta(p_article_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  viewer uuid := auth.uid();
  a public.articles;
  v_susp_id uuid;
  v_susp_until timestamptz;
begin
  select * into a from public.articles where id = p_article_id and status = 'published';
  if not found then
    return jsonb_build_object('count', 0, 'locked', true, 'suspended', false);
  end if;

  if viewer is not null then
    select s.id, s.until_at into v_susp_id, v_susp_until
    from public.comment_suspensions s
    where s.user_id = viewer
      and s.lifted_at is null
      and (s.until_at is null or s.until_at > now())
    order by s.created_at desc
    limit 1;
  end if;

  return jsonb_build_object(
    'count', a.comment_count,
    'locked', a.comments_locked,
    'suspended', v_susp_id is not null,
    'suspended_until', v_susp_until,
    'signed_in', viewer is not null,
    'staff', coalesce(private.is_digest_editor(viewer), false),
    'viewer_is_author', (
      viewer is not null
      and (
        a.author_id = viewer
        or exists (
          select 1
          from public.article_collaborators ac
          where ac.article_id = a.id
            and ac.user_id = viewer
        )
      )
    )
  );
end;
$$;
