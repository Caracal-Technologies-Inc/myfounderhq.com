-- Caracal Technologies: scoped desktop linking, separate from user sessions.
-- Apply only to the Caracal project after inspecting its existing schema.
begin;
create schema if not exists suite_private;
revoke all on schema suite_private from public;
grant usage on schema suite_private to anon, authenticated;

create table if not exists suite_private.desktop_links (
  proof_hash text primary key check (proof_hash ~ '^[0-9a-f]{64}$'),
  product text not null check (product in ('headquarters','magic','shopspace')),
  owner_id uuid references auth.users(id) on delete cascade,
  requested_at timestamptz not null default now(),
  approved_at timestamptz,
  activated_at timestamptz,
  revoked_at timestamptz
);
alter table suite_private.desktop_links enable row level security;
revoke all on table suite_private.desktop_links from public, anon, authenticated;
create policy desktop_links_no_direct_access on suite_private.desktop_links
  as restrictive for all to anon, authenticated using (false) with check (false);
create index if not exists desktop_links_pending_age
  on suite_private.desktop_links(requested_at) where activated_at is null;
create index if not exists desktop_links_owner_active
  on suite_private.desktop_links(owner_id, product)
  where revoked_at is null and activated_at is not null;

-- Every public function is SECURITY INVOKER; the tightly scoped functions
-- underneath live in the private schema and have a locked search path.
create or replace function suite_private.proof_hash(p_proof text)
returns text language sql immutable strict set search_path = ''
as $$
  select case when p_proof ~ '^[A-Za-z0-9_-]{43}$'
    then pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_proof,'UTF8')),'hex')
    else null end
$$;

create or replace function suite_private.begin_link(p_app text, p_proof text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_hash text := suite_private.proof_hash(p_proof);
begin
  if v_hash is null or p_app is null or p_app not in ('headquarters','magic','shopspace') then
    return '{"state":"disconnected"}'::jsonb;
  end if;
  -- Cap lifetime of unactivated requests; never replace an existing owner.
  delete from suite_private.desktop_links where activated_at is null
    and requested_at < now() - interval '1 day';
  insert into suite_private.desktop_links(proof_hash, product)
    values(v_hash,p_app) on conflict do nothing;
  if exists(select 1 from suite_private.desktop_links
    where proof_hash=v_hash and product=p_app and owner_id is null
      and revoked_at is null and requested_at > now()-interval '10 minutes') then
    return '{"state":"pending"}'::jsonb;
  end if;
  return '{"state":"disconnected"}'::jsonb;
end $$;

create or replace function suite_private.approval_info(p_app text, p_hash text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and
    coalesce((auth.jwt()->>'is_anonymous')::boolean,false)=false and
    exists(select 1 from suite_private.desktop_links
      where proof_hash=p_hash and product=p_app and owner_id is null
      and revoked_at is null and requested_at > now()-interval '10 minutes')
$$;

create or replace function suite_private.approve_link(p_app text, p_hash text)
returns boolean language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null) then
    return false;
  end if;
  update suite_private.desktop_links set owner_id=auth.uid(), approved_at=now()
    where proof_hash=p_hash and product=p_app and owner_id is null
      and revoked_at is null and requested_at > now()-interval '10 minutes';
  return found;
end $$;

create or replace function suite_private.link_status(p_app text, p_proof text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_hash text := suite_private.proof_hash(p_proof);
v_link suite_private.desktop_links%rowtype;
v_email text;
v_products jsonb;
begin
  select * into v_link from suite_private.desktop_links
    where proof_hash=v_hash and product=p_app and revoked_at is null;
  if not found then return '{"state":"disconnected"}'::jsonb; end if;
  if v_link.activated_at is null and v_link.requested_at <= now()-interval '10 minutes' then
    return '{"state":"disconnected"}'::jsonb;
  end if;
  if v_link.owner_id is null then return '{"state":"pending"}'::jsonb; end if;
  select email into v_email from auth.users where id=v_link.owner_id;
  if v_email is null then return '{"state":"disconnected"}'::jsonb; end if;
  if v_link.activated_at is null then
    update suite_private.desktop_links set activated_at=now()
      where proof_hash=v_hash and revoked_at is null and owner_id=v_link.owner_id
        and requested_at > now()-interval '10 minutes';
    if not found then return '{"state":"disconnected"}'::jsonb; end if;
  end if;
  select coalesce(jsonb_agg(distinct product),'[]'::jsonb) into v_products
    from suite_private.desktop_links where owner_id=v_link.owner_id
      and activated_at is not null and revoked_at is null;
  return jsonb_build_object('state','linked','email',v_email,'products',v_products);
end $$;

create or replace function suite_private.revoke_link(p_app text,p_proof text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
begin
  update suite_private.desktop_links set revoked_at=now()
    where proof_hash=suite_private.proof_hash(p_proof)
      and product=p_app and revoked_at is null;
  return '{"state":"disconnected"}'::jsonb;
end $$;

-- The signed-in owner may inspect and revoke links in their browser.
create or replace function suite_private.owner_links()
returns jsonb language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id',proof_hash,'product',product,
      'approved_at',approved_at) order by approved_at desc),'[]'::jsonb)
  from suite_private.desktop_links where owner_id=auth.uid()
    and auth.uid() is not null and activated_at is not null and revoked_at is null
$$;

create or replace function suite_private.owner_revoke(p_hash text)
returns boolean language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then return false; end if;
  update suite_private.desktop_links set revoked_at=now()
    where proof_hash=p_hash and owner_id=auth.uid() and revoked_at is null;
  return found;
end $$;

revoke all on all functions in schema suite_private from public, anon, authenticated;
grant execute on function suite_private.begin_link(text,text), suite_private.link_status(text,text),
  suite_private.revoke_link(text,text) to anon, authenticated;
grant execute on function suite_private.approval_info(text,text),suite_private.approve_link(text,text),
  suite_private.owner_links(),suite_private.owner_revoke(text) to authenticated;

create or replace function public.suite_begin_link(p_app text,p_proof text)
returns jsonb language sql security invoker set search_path = ''
as $$ select suite_private.begin_link(p_app,p_proof) $$;
create or replace function public.suite_link_status(p_app text,p_proof text)
returns jsonb language sql security invoker set search_path = ''
as $$ select suite_private.link_status(p_app,p_proof) $$;
create or replace function public.suite_revoke_link(p_app text,p_proof text)
returns jsonb language sql security invoker set search_path = ''
as $$ select suite_private.revoke_link(p_app,p_proof) $$;
create or replace function public.suite_approval_info(p_app text,p_hash text)
returns boolean language sql security invoker set search_path = ''
as $$ select suite_private.approval_info(p_app,p_hash) $$;
create or replace function public.suite_approve_link(p_app text,p_hash text)
returns boolean language sql security invoker set search_path = ''
as $$ select suite_private.approve_link(p_app,p_hash) $$;
create or replace function public.suite_owner_links()
returns jsonb language sql security invoker set search_path = ''
as $$ select suite_private.owner_links() $$;
create or replace function public.suite_owner_revoke(p_hash text)
returns boolean language sql security invoker set search_path = ''
as $$ select suite_private.owner_revoke(p_hash) $$;

revoke all on function public.suite_begin_link(text,text),public.suite_link_status(text,text),
  public.suite_revoke_link(text,text),public.suite_approval_info(text,text),
  public.suite_approve_link(text,text),public.suite_owner_links(),public.suite_owner_revoke(text)
  from public,anon,authenticated;
grant execute on function public.suite_begin_link(text,text),public.suite_link_status(text,text),
  public.suite_revoke_link(text,text) to anon,authenticated;
grant execute on function public.suite_approval_info(text,text),public.suite_approve_link(text,text),
  public.suite_owner_links(),public.suite_owner_revoke(text) to authenticated;
-- A built-in event-trigger function should not be exposed as a client RPC.
do $$ begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;
notify pgrst,'reload schema';
commit;
