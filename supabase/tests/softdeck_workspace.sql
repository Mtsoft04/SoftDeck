begin;

insert into auth.users (id, email)
values ('704efe1f-66b1-4f20-b3da-53e3ed854f22', 'owner@example.invalid'),
       ('b0aa8dac-cd8a-49fc-8897-8ffccc94f460', 'other@example.invalid');

set local role authenticated;
set local "request.jwt.claim.sub" = '704efe1f-66b1-4f20-b3da-53e3ed854f22';
insert into public.softdeck_workspaces (id) values ('436aaf48-b8e2-4687-b672-9fa30082d0f1');

do $$
declare
    workspace uuid := '436aaf48-b8e2-4687-b672-9fa30082d0f1';
    transaction_id uuid := 'cdc710e5-8dd3-41f6-8c42-2f69b0e38c2d';
    stale_transaction uuid := 'dbaad71c-0944-4767-9de7-c7d373da40d6';
    fixture jsonb;
    result bigint;
begin
    fixture := jsonb_build_object(
        'schema', 1, 'keyVersion', 1, 'workspace', workspace,
        'transaction', transaction_id, 'revision', 1,
        'purpose', 'configuration', 'ciphertext', repeat('a', 40));
    result := public.softdeck_commit_workspace(workspace, 0, transaction_id, fixture);
    if result <> 1 then raise exception 'Commit did not advance revision'; end if;
    result := public.softdeck_commit_workspace(workspace, 0, transaction_id, fixture);
    if result <> 1 then raise exception 'Replay did not return same revision'; end if;
    begin
        perform public.softdeck_commit_workspace(workspace, 0, transaction_id, fixture || '{"ciphertext":"invalid"}');
        raise exception 'Invalid request succeeded';
    exception when invalid_parameter_value then null;
    end;
    begin
        perform public.softdeck_commit_workspace(workspace, 0, stale_transaction,
            fixture || jsonb_build_object('transaction', stale_transaction));
        raise exception 'Stale commit succeeded';
    exception when serialization_failure then null;
    end;
    if (select revision from public.softdeck_workspaces where id = workspace) <> 1 then
        raise exception 'A rejected update changed the head';
    end if;
    begin
        update public.softdeck_workspaces set revision = 10 where id = workspace;
        raise exception 'Direct write succeeded';
    exception when insufficient_privilege then null;
    end;
end;
$$;

set local "request.jwt.claim.sub" = 'b0aa8dac-cd8a-49fc-8897-8ffccc94f460';
do $$
begin
    if exists(select 1 from public.softdeck_workspaces) then
        raise exception 'Cross-account read succeeded';
    end if;
    begin
        perform public.softdeck_commit_workspace('436aaf48-b8e2-4687-b672-9fa30082d0f1', 0,
            'cdc710e5-8dd3-41f6-8c42-2f69b0e38c2d', '{}'::jsonb);
        raise exception 'Cross-account commit succeeded';
    exception when insufficient_privilege then null;
    end;
end;
$$;

set local role anon;
set local "request.jwt.claim.sub" = '';
do $$
begin
    begin
        perform count(*) from public.softdeck_workspaces;
        raise exception 'Anonymous read succeeded';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.softdeck_commit_workspace('436aaf48-b8e2-4687-b672-9fa30082d0f1', 0,
            'cdc710e5-8dd3-41f6-8c42-2f69b0e38c2d', '{}'::jsonb);
        raise exception 'Anonymous commit succeeded';
    exception when insufficient_privilege then null;
    end;
end;
$$;

rollback;
