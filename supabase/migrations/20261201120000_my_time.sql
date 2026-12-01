-- «Мій час» (← MyTimeBlock): майстер закриває години для своїх справ — проміжок дня з нотаткою для себе.
-- Запускати в SQL Editor після попередніх міграцій. Потрібно для синхронізації (S5), до того — не обов'язково.

create table if not exists public.my_time_blocks (
    id                uuid primary key,
    workspace_id      uuid not null references public.workspaces (id) on delete cascade,
    created_by        uuid references auth.users (id) on delete set null default auth.uid(),
    starts_at         timestamptz not null,
    ends_at           timestamptz not null,
    day_key           text not null,                 -- «2026-12-07»: день у часовому поясі майстра
    note              text not null default '',
    created_at        timestamptz not null default now(),
    updated_at        timestamptz not null default now(),
    deleted_at        timestamptz,
    server_updated_at timestamptz not null default now(),
    check (ends_at > starts_at)
);

create index if not exists my_time_blocks_sync_idx on public.my_time_blocks (workspace_id, server_updated_at);
create index if not exists my_time_blocks_day_idx  on public.my_time_blocks (workspace_id, day_key);

drop trigger if exists my_time_blocks_touch on public.my_time_blocks;
create trigger my_time_blocks_touch before insert or update on public.my_time_blocks
    for each row execute function public.touch_server_updated_at();

alter table public.my_time_blocks enable row level security;

drop policy if exists "members read"   on public.my_time_blocks;
drop policy if exists "members insert" on public.my_time_blocks;
drop policy if exists "members update" on public.my_time_blocks;
create policy "members read"   on public.my_time_blocks for select to authenticated using (public.is_workspace_member(workspace_id));
create policy "members insert" on public.my_time_blocks for insert to authenticated with check (public.is_workspace_member(workspace_id));
create policy "members update" on public.my_time_blocks for update to authenticated using (public.is_workspace_member(workspace_id)) with check (public.is_workspace_member(workspace_id));

-- Видалення лише м'яке (deleted_at)
revoke all on public.my_time_blocks from anon;
grant select, insert, update on public.my_time_blocks to authenticated;
