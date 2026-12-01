-- Open (non-invitation) voting.
-- A vote stays anonymous: the vote row holds a poll, a choice and a time.
-- Duplicate protection is a SHA-256 hash of a random participant token kept by the
-- browser; the hash cannot be turned back into a person and is never joined to a vote.

create table if not exists public.poll_participants (
  participant_hash text primary key,
  poll_id text not null references public.polls(id),
  created_at timestamptz not null default now()
);
alter table public.poll_participants enable row level security;
revoke all on public.poll_participants from anon, authenticated;

-- One vote per participant token per poll; the token hash is stored, never the vote.
create or replace function public.cast_open_vote(p_participant_hash text, p_choice text, p_poll_id text default 'freedom-of-free-will')
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_open boolean;
  v_allowed boolean;
begin
  select p.opens_at <= now() and (p.closes_at is null or p.closes_at > now())
    into v_open
  from public.polls p where p.id = p_poll_id;
  if v_open is null then return 'unknown_poll'; end if;
  if not v_open then return 'closed'; end if;

  select exists (
    select 1 from public.polls p, jsonb_array_elements(p.choices) as choices(choice)
    where p.id = p_poll_id and choice->>'id' = p_choice
  ) into v_allowed;
  if not v_allowed then return 'invalid_choice'; end if;

  insert into public.poll_participants(participant_hash, poll_id)
    values (p_participant_hash, p_poll_id)
    on conflict (participant_hash) do nothing;
  if not found then return 'duplicate'; end if;

  insert into public.votes(poll_id, choice) values (p_poll_id, p_choice);
  return 'accepted';
end;
$$;
revoke all on function public.cast_open_vote(text, text, text) from public, anon, authenticated;
grant execute on function public.cast_open_vote(text, text, text) to service_role;
