begin;

create table public.softdeck_workspaces (
    id uuid primary key,
    owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
    revision bigint not null default 0 check (revision >= 0),
    envelope jsonb,
    updated_at timestamptz not null default now()
);

create table public.softdeck_transactions (
    workspace_id uuid not null references public.softdeck_workspaces(id) on delete cascade,
    transaction_id uuid not null,
    base_revision bigint not null check (base_revision >= 0),
    committed_revision bigint not null check (committed_revision = base_revision + 1),
    checksum bytea not null check (octet_length(checksum) = 32),
    committed_at timestamptz not null default now(),
    primary key (workspace_id, transaction_id),
    unique (workspace_id, committed_revision)
);

alter table public.softdeck_workspaces enable row level security;
alter table public.softdeck_transactions enable row level security;

revoke all on public.softdeck_workspaces, public.softdeck_transactions from public, anon, authenticated;
grant select on public.softdeck_workspaces to authenticated;
grant insert (id) on public.softdeck_workspaces to authenticated;

create policy read_own_workspace on public.softdeck_workspaces
for select to authenticated using (owner_id = (select auth.uid()));
create policy create_own_workspace on public.softdeck_workspaces
for insert to authenticated with check (owner_id = (select auth.uid()));

create function public.softdeck_commit_workspace(
    workspace_id uuid, base_revision bigint, transaction_id uuid, sealed jsonb
) returns bigint
language plpgsql security definer
set search_path = ''
as $$
declare
    caller uuid := auth.uid();
    current_revision bigint;
    prior public.softdeck_transactions%rowtype;
    payload_hash bytea;
begin
    if caller is null then
        raise exception using errcode = '42501', message = 'Access denied';
    end if;

    select w.revision into current_revision
    from public.softdeck_workspaces w
    where w.id = $1 and w.owner_id = caller
    for update;

    if not found then
        raise exception using errcode = '42501', message = 'Access denied';
    end if;

    if $2 is null or $2 < 0 or $2 >= 9007199254740991 or $3 is null or $4 is null
       or jsonb_typeof($4) is distinct from 'object'
       or octet_length($4::text) > 3000000
       or not ($4 ?& array['schema', 'keyVersion', 'workspace', 'transaction', 'revision', 'purpose', 'ciphertext'])
       or ($4 - array['schema', 'keyVersion', 'workspace', 'transaction', 'revision', 'purpose', 'ciphertext']) <> '{}'::jsonb
       or $4->'schema' is distinct from '1'::jsonb
       or $4->'keyVersion' is distinct from '1'::jsonb
       or $4->>'purpose' is distinct from 'configuration'
       or lower($4->>'workspace') is distinct from $1::text
       or lower($4->>'transaction') is distinct from $3::text
       or $4->'revision' is distinct from to_jsonb($2 + 1)
       or jsonb_typeof($4->'ciphertext') is distinct from 'string'
       or length($4->>'ciphertext') not between 40 and 2796240
       or $4->>'ciphertext' !~ '^[A-Za-z0-9+/]+={0,2}$' then
        raise exception using errcode = '22023', message = 'Invalid encrypted configuration';
    end if;
    payload_hash := sha256(convert_to($4::text, 'UTF8'));
    select t.* into prior from public.softdeck_transactions t
        where t.workspace_id = $1 and t.transaction_id = $3;
    if found then
        if prior.base_revision <> $2 or prior.checksum <> payload_hash then
            raise exception using errcode = '22023', message = 'Transaction does not match';
        end if;
        return prior.committed_revision;
    end if;
    if current_revision <> $2 then
        raise exception using errcode = '40001', message = 'Revision conflict';
    end if;

    insert into public.softdeck_transactions
        (workspace_id, transaction_id, base_revision, committed_revision, checksum)
        values ($1, $3, $2, $2 + 1, payload_hash);
    update public.softdeck_workspaces w
        set revision = $2 + 1, envelope = $4, updated_at = now()
        where w.id = $1;
    return $2 + 1;
end;
$$;

revoke all on function public.softdeck_commit_workspace(uuid, bigint, uuid, jsonb) from public, anon;
grant execute on function public.softdeck_commit_workspace(uuid, bigint, uuid, jsonb) to authenticated;

commit;
