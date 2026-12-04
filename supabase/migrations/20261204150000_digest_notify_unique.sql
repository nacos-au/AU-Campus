-- Fix ambiguous private.notify after comment mentions added a 5-arg overload.
-- Without dropping the old 4-arg signature, withdraw/review/submit fail with
-- "function private.notify(...) is not unique".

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
