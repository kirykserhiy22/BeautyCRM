-- Витрати майстра (← Expense): оренда, матеріали, навчання… Аналітика рахує чистий прибуток = дохід − витрати.
-- Запускати в SQL Editor після попередніх міграцій. Потрібно для синхронізації (S5), до того — не обов'язково.

create table if not exists public.expenses (
    id                uuid primary key,
    workspace_id      uuid not null references public.workspaces (id) on delete cascade,
    created_by        uuid references auth.users (id) on delete set null default auth.uid(),
    amount            numeric(12, 2) not null check (amount > 0),
    title             text not null default '',
    category          text not null default 'other',   -- materials, tools, rent, education, marketing, other
    spent_on          date not null,
    created_at        timestamptz not null default now(),
    updated_at        timestamptz not null default now(),
    deleted_at        timestamptz,
    server_updated_at timestamptz not null default now()
);

create index if not exists expenses_sync_idx  on public.expenses (workspace_id, server_updated_at);
create index if not exists expenses_spent_idx on public.expenses (workspace_id, spent_on);

drop trigger if exists expenses_touch on public.expenses;
create trigger expenses_touch before insert or update on public.expenses
    for each row execute function public.touch_server_updated_at();

alter table public.expenses enable row level security;

drop policy if exists "members read"   on public.expenses;
drop policy if exists "members insert" on public.expenses;
drop policy if exists "members update" on public.expenses;
create policy "members read"   on public.expenses for select to authenticated using (public.is_workspace_member(workspace_id));
create policy "members insert" on public.expenses for insert to authenticated with check (public.is_workspace_member(workspace_id));
create policy "members update" on public.expenses for update to authenticated using (public.is_workspace_member(workspace_id)) with check (public.is_workspace_member(workspace_id));

-- Видалення лише м'яке (deleted_at), тож delete не дозволяємо — як у клієнтів і послуг
revoke all on public.expenses from anon;
grant select, insert, update on public.expenses to authenticated;
