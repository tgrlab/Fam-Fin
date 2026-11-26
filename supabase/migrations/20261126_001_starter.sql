-- Fam-Fin: starter database schema (review and execute in a dedicated staging project first)
-- NO financial records or secrets should be stored in this repository.
create extension if not exists pgcrypto;

create table if not exists public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null default '우리 가족',
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.household_members (
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','member')),
  primary key (household_id, user_id)
);

create table if not exists public.household_snapshots (
  household_id uuid primary key references public.households(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb check (jsonb_typeof(payload)='object'),
  revision bigint not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

-- Security-definer helper avoids RLS recursion on member lookup.
create or replace function public.fam_fin_is_member(hid uuid)
returns boolean
language sql stable security definer set search_path=''
as $$
  select exists (
    select 1 from public.household_members m
    where m.household_id = hid and m.user_id = auth.uid()
  )
$$;

-- Automatically provision owner membership and empty data for a new household.
create or replace function public.fam_fin_household_init()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  insert into public.household_members(household_id,user_id,role)
    values(new.id,new.created_by,'owner');
  insert into public.household_snapshots(household_id,payload,revision,updated_by)
    values(new.id,'{}'::jsonb,0,new.created_by);
  return new;
end
$$;

drop trigger if exists fam_fin_household_created on public.households;
create trigger fam_fin_household_created
after insert on public.households
for each row execute function public.fam_fin_household_init();

alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.household_snapshots enable row level security;

drop policy if exists fam_fin_households_select on public.households;
create policy fam_fin_households_select on public.households
for select to authenticated using (created_by=auth.uid() or public.fam_fin_is_member(id));

drop policy if exists fam_fin_households_insert on public.households;
create policy fam_fin_households_insert on public.households
for insert to authenticated with check (created_by=auth.uid());

drop policy if exists fam_fin_members_select on public.household_members;
create policy fam_fin_members_select on public.household_members
for select to authenticated using (public.fam_fin_is_member(household_id));

drop policy if exists fam_fin_snapshots_select on public.household_snapshots;
create policy fam_fin_snapshots_select on public.household_snapshots
for select to authenticated using (public.fam_fin_is_member(household_id));

-- Snapshot writes only through a revision-checked RPC.
-- No INSERT/UPDATE/DELETE RLS policies exist for snapshots.
create or replace function public.fam_fin_save_snapshot(
  hid uuid, next_payload jsonb, expected_revision bigint
)
returns bigint language plpgsql security definer set search_path=''
as $$
declare new_revision bigint;
begin
  if auth.uid() is null or not public.fam_fin_is_member(hid) then
    raise exception 'Not authorized for household';
  end if;
  if jsonb_typeof(next_payload) <> 'object' or
     pg_catalog.octet_length(next_payload::text) > 1048576 then
    raise exception 'Invalid or oversized payload';
  end if;
  update public.household_snapshots
  set payload=next_payload, revision=revision+1,
      updated_at=now(), updated_by=auth.uid()
  where household_id=hid and revision=expected_revision
  returning revision into new_revision;
  if new_revision is null then
    raise exception 'Version conflict: reload before saving';
  end if;
  return new_revision;
end
$$;

-- Remove broad public execution rights. Membership will be invited via a
-- separate audited workflow in a future revision; do NOT expose service_role.
revoke all on function public.fam_fin_is_member(uuid) from public;
revoke all on function public.fam_fin_household_init() from public;
revoke all on function public.fam_fin_save_snapshot(uuid,jsonb,bigint) from public;
grant execute on function public.fam_fin_is_member(uuid) to authenticated;
grant execute on function public.fam_fin_save_snapshot(uuid,jsonb,bigint) to authenticated;

-- Secure defaults: only authenticated members can read snapshots.
-- Migration must be audited, applied in staging, and tested with two accounts
-- before any real financial data is entered.
