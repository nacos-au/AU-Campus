-- =============================================================================
-- Digest: lock article content while status is awaiting_editor.
-- Authors (including staff authors) must withdraw to draft before editing.
-- Non-content updates (reassign, desk move, locks) still allowed.
-- Safe to re-run.
-- =============================================================================

create or replace function private.enforce_article_gate()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
begin
  -- SQL editor / service role: no end-user actor, no gate.
  if actor is null then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.status = 'published'
       and not (actor = new.author_id and private.is_sole_digest_editor(actor)) then
      raise exception 'Submit the article for another editor to approve';
    end if;
  end if;

  if new.status = 'awaiting_editor' then
    if new.assigned_editor_id is null then
      raise exception 'Assign a different editor';
    end if;
    if new.assigned_editor_id = new.author_id
       and not private.is_sole_digest_editor(new.author_id) then
      raise exception 'Assign a different editor';
    end if;
    if not private.is_digest_editor(new.assigned_editor_id) then
      raise exception 'Assignee must be an editor';
    end if;
  end if;

  if tg_op = 'UPDATE' then
    -- Content is frozen while with the editor. Withdraw (or request-changes /
    -- approve) changes status; those paths are not blocked here.
    if old.status = 'awaiting_editor'
       and new.status = 'awaiting_editor'
       and (
         new.title is distinct from old.title
         or new.dek is distinct from old.dek
         or new.body is distinct from old.body
         or new.cover_url is distinct from old.cover_url
         or new.cover_caption is distinct from old.cover_caption
         or new.byline is distinct from old.byline
         or new.byline_mode is distinct from old.byline_mode
         or new.series_id is distinct from old.series_id
         or new.language is distinct from old.language
         or new.sponsored_by is distinct from old.sponsored_by
       ) then
      raise exception
        'This piece is with the editor. Withdraw it to draft before editing.';
    end if;

    if new.assigned_editor_id is distinct from old.assigned_editor_id then
      if actor = new.author_id
         and old.status in ('draft', 'awaiting_writer', 'awaiting_editor')
         and new.status in ('draft', 'awaiting_writer', 'awaiting_editor') then
        null;
      elsif private.is_digest_admin(actor) then
        null;
      else
        raise exception 'Only an admin can reassign this article';
      end if;
      if new.assigned_editor_id = new.author_id
         and not private.is_sole_digest_editor(new.author_id) then
        raise exception 'Assign a different editor';
      end if;
    end if;

    if new.status = 'published' and old.status is distinct from 'published' then
      if actor = new.author_id then
        if not private.is_sole_digest_editor(actor) then
          raise exception 'You cannot publish your own article';
        end if;
      elsif actor is distinct from new.assigned_editor_id then
        raise exception 'Only the assigned editor can publish this article';
      end if;
      if not private.is_digest_editor(actor) then
        raise exception 'Only an editor can publish';
      end if;
    end if;

    if new.status = 'awaiting_writer' and old.status is distinct from 'awaiting_writer' then
      if actor = new.author_id or actor is distinct from old.assigned_editor_id then
        raise exception 'Only the assigned editor can send this back to the writer';
      end if;
    end if;

    if old.status = 'awaiting_editor'
       and new.status = 'draft'
       and actor is distinct from new.author_id
       and actor is distinct from old.assigned_editor_id
       and not private.is_digest_admin(actor) then
      raise exception 'Only the author, assigned editor, or an admin can return this to draft';
    end if;

    if old.status = 'published'
       and new.status is distinct from 'published'
       and not private.is_digest_editor(actor) then
      raise exception 'Only an editor can unpublish';
    end if;
  end if;

  return new;
end;
$$;
