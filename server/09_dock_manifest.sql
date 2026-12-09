-- Dock Manifest, moved in from its own Supabase project (lutkzzxsmudnfaitqlfy),
-- which was paused on 30 Oct 2026 and later deleted. The page lives on at
-- hadibaghdadi2005-svg.github.io/shipments-dashboard and now signs in with
-- warehouse accounts. Its old tables were called shipments and
-- shipment_attachments; both names collide with the warehouse, hence dock_.

create or replace function dock_access() returns boolean
  language sql stable set search_path = public
as $$ select my_role() in ('admin', 'office') $$;

create table if not exists dock_shipments (
  id            uuid primary key default gen_random_uuid(),
  date          date not null,
  reference     text not null default '',
  gz            int  not null default 0 check (gz >= 0),
  gz_weight     double precision not null default 0 check (gz_weight >= 0),
  hk            int  not null default 0 check (hk >= 0),
  hk_weight     double precision not null default 0 check (hk_weight >= 0),
  app_gz        int  not null default 0 check (app_gz >= 0),
  app_gz_weight double precision not null default 0 check (app_gz_weight >= 0),
  app_hk        int  not null default 0 check (app_hk >= 0),
  app_hk_weight double precision not null default 0 check (app_hk_weight >= 0),
  app           int  not null default 0,
  app_weight    double precision not null default 0,
  total_cartons int  not null default 0,
  total_weight  double precision not null default 0,
  notes         text not null default '',
  created_by    uuid references profiles(id) on delete set null default auth.uid(),
  created_at    timestamptz not null default now()
);
create index if not exists dock_shipments_date on dock_shipments (date desc);

create table if not exists dock_attachments (
  id           uuid primary key default gen_random_uuid(),
  shipment_id  uuid not null references dock_shipments(id) on delete cascade,
  file_name    text not null,
  storage_path text not null unique,
  file_size    bigint,
  uploaded_by  uuid references profiles(id) on delete set null default auth.uid(),
  created_at   timestamptz not null default now()
);
create index if not exists dock_attachments_shipment on dock_attachments (shipment_id);

alter table dock_shipments   enable row level security;
alter table dock_attachments enable row level security;

drop policy if exists dock_shipments_all on dock_shipments;
create policy dock_shipments_all on dock_shipments for all to authenticated
  using (dock_access()) with check (dock_access());
drop policy if exists dock_attachments_all on dock_attachments;
create policy dock_attachments_all on dock_attachments for all to authenticated
  using (dock_access()) with check (dock_access());

revoke all on dock_shipments, dock_attachments from anon;
grant select, insert, update, delete on dock_shipments, dock_attachments to authenticated;

-- Private bucket for the attached spreadsheets; only dock users reach it.
insert into storage.buckets (id, name, public)
values ('dock-attachments', 'dock-attachments', false)
on conflict (id) do nothing;

drop policy if exists dock_files_select on storage.objects;
create policy dock_files_select on storage.objects for select to authenticated
  using (bucket_id = 'dock-attachments' and dock_access());
drop policy if exists dock_files_insert on storage.objects;
create policy dock_files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'dock-attachments' and dock_access());
drop policy if exists dock_files_delete on storage.objects;
create policy dock_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'dock-attachments' and dock_access());

-- The page refreshes when someone else logs a shipment or attaches a file.
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin alter publication supabase_realtime add table dock_shipments;   exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table dock_attachments; exception when duplicate_object then null; end;
  end if;
end $$;
