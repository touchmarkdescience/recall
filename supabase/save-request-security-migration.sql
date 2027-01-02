-- Apply after abuse-protection-migration.sql. No changes to account or action data.
begin;
create or replace function public.recall_authorize_save(
  p_request_rules jsonb,
  p_token_hash text
)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  budget jsonb;
  account_id uuid;
begin
  budget := public.recall_reserve_budget(p_request_rules);
  if (budget->>'allowed')::boolean is distinct from true then
    return budget;
  end if;
  if p_token_hash is not null then
    select u.id into account_id
    from public.recall_sessions s
    join public.recall_users u on u.id = s.user_id
    where s.token_hash = p_token_hash
      and s.expires_at > pg_catalog.statement_timestamp();
  end if;
  return budget || pg_catalog.jsonb_build_object('userId', account_id);
end;
$$;
revoke all on function public.recall_authorize_save(jsonb, text) from public, anon, authenticated;
grant execute on function public.recall_authorize_save(jsonb, text) to service_role;
commit;
