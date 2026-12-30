-- 在专用 Supabase 项目 SQL Editor 中运行。重复运行不会清空答卷。
begin;
create table if not exists public.lh_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.lh_answers (
  seq bigint generated always as identity primary key,
  answer_id uuid unique not null,
  received_at timestamptz not null default now(),
  channel text not null check (channel in ('guest','team')),
  payload jsonb not null
);
alter table public.lh_answers enable row level security;
alter table public.lh_admins enable row level security;
revoke all on public.lh_answers,public.lh_admins from public,anon,authenticated;
grant select on public.lh_admins to authenticated;
grant select,delete on public.lh_answers to authenticated;
drop policy if exists lh_self on public.lh_admins;
create policy lh_self on public.lh_admins for select to authenticated using (user_id=(select auth.uid()));
drop policy if exists lh_read on public.lh_answers;
create policy lh_read on public.lh_answers for select to authenticated using (exists(select 1 from public.lh_admins where user_id=(select auth.uid())));
drop policy if exists lh_delete on public.lh_answers;
create policy lh_delete on public.lh_answers for delete to authenticated using (exists(select 1 from public.lh_admins where user_id=(select auth.uid())));

create schema if not exists lh_private;
revoke all on schema lh_private from public, anon, authenticated;
grant usage on schema lh_private to anon;
create or replace function lh_private.lh_submit(p_data jsonb,p_channel text)
returns boolean language plpgsql security definer set search_path='' as $$
declare k uuid;
begin
 if auth.uid() is not null or (auth.jwt()->>'role') is distinct from 'anon' then raise exception 'anonymous submit only'; end if;
 if (p_channel in ('guest','team') and jsonb_typeof(p_data)='object'
    and octet_length(p_data::text) between 100 and 2000000
    and p_data->'trial'='false'::jsonb and jsonb_typeof(p_data->'end')='string'
    and jsonb_typeof(p_data->'start')='string'
    and jsonb_typeof(p_data->'cards')='array'
    and jsonb_typeof(p_data->'ink')='array'
    and jsonb_typeof(p_data->'moves')='array'
    and jsonb_typeof(p_data->'more')='array'
    and coalesce(p_data->>'age','')<>'18岁以下'
    and (p_channel='team' or (p_data->>'role' in ('潮汕地区游客','非潮汕地区游客') and p_data->>'consent'='adult-v1'))
 ) is not true then raise exception 'invalid answer'; end if;
 k:=(p_data->>'key')::uuid;
 insert into public.lh_answers(answer_id,channel,payload) values(k,p_channel,p_data)
 on conflict (answer_id) do nothing;
 if not found and not exists(select 1 from public.lh_answers where answer_id=k and channel=p_channel and payload=p_data)
 then raise exception 'submission conflict'; end if;
 return true;
end $$;
revoke all on function lh_private.lh_submit(jsonb,text) from public,anon,authenticated;
grant execute on function lh_private.lh_submit(jsonb,text) to anon;

create or replace function public.lh_submit(p_data jsonb,p_channel text)
returns boolean language sql security invoker set search_path='' as $$
 select lh_private.lh_submit(p_data,p_channel)
$$;
revoke all on function public.lh_submit(jsonb,text) from public,anon,authenticated;
grant execute on function public.lh_submit(jsonb,text) to anon;
notify pgrst,'reload schema';
commit;
