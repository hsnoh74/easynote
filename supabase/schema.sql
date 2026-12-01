-- =====================================================================
-- EasyNote — Supabase 초기 설정 SQL
-- 사용법: Supabase 대시보드 → SQL Editor → New query → 이 파일 전체를 붙여넣고 Run
-- 여러 번 실행해도 안전하도록(idempotent) 작성되어 있습니다.
-- =====================================================================

-- 1) 메모 테이블 ------------------------------------------------------
create table if not exists public.notes (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title       text not null default '',
  body        text not null default '',
  category    text not null default '',
  kind        text not null default 'text' check (kind in ('text', 'checklist')),
  items       jsonb not null default '[]'::jsonb,   -- 체크리스트 항목 [{id,text,done}]
  images      jsonb not null default '[]'::jsonb,   -- Storage 경로 목록
  note_date   date not null default current_date,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists notes_user_date_idx on public.notes (user_id, note_date desc);

-- 2) 사용자별 설정(카테고리 목록, 카테고리 색상) -------------------------
create table if not exists public.app_settings (
  user_id     uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  categories  jsonb not null default '["홈","작업","일기","Work"]'::jsonb,
  cat_colors  jsonb not null default '{}'::jsonb,
  updated_at  timestamptz not null default now()
);

-- 3) updated_at 자동 갱신 ----------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists notes_set_updated_at on public.notes;
create trigger notes_set_updated_at
  before update on public.notes
  for each row execute function public.set_updated_at();

drop trigger if exists app_settings_set_updated_at on public.app_settings;
create trigger app_settings_set_updated_at
  before update on public.app_settings
  for each row execute function public.set_updated_at();

-- 4) 접근 권한(GRANT) + 행 단위 보안(RLS) ---------------------------------
--    2026년 5월 30일 이후 만든 Supabase 프로젝트는 새 테이블이 API 에 자동 노출되지 않으므로
--    "로그인한 사용자(authenticated)" 에게만 명시적으로 권한을 줍니다. (anon = 비로그인 에는 주지 않음)
grant select, insert, update, delete on public.notes        to authenticated;
grant select, insert, update, delete on public.app_settings to authenticated;

--    RLS: 로그인한 "본인 데이터"만 읽고 쓸 수 있게 막습니다.
alter table public.notes        enable row level security;
alter table public.app_settings enable row level security;

drop policy if exists "notes_select_own" on public.notes;
drop policy if exists "notes_insert_own" on public.notes;
drop policy if exists "notes_update_own" on public.notes;
drop policy if exists "notes_delete_own" on public.notes;

create policy "notes_select_own" on public.notes
  for select to authenticated using (user_id = (select auth.uid()));
create policy "notes_insert_own" on public.notes
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "notes_update_own" on public.notes
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "notes_delete_own" on public.notes
  for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "settings_select_own" on public.app_settings;
drop policy if exists "settings_insert_own" on public.app_settings;
drop policy if exists "settings_update_own" on public.app_settings;
drop policy if exists "settings_delete_own" on public.app_settings;

create policy "settings_select_own" on public.app_settings
  for select to authenticated using (user_id = (select auth.uid()));
create policy "settings_insert_own" on public.app_settings
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "settings_update_own" on public.app_settings
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "settings_delete_own" on public.app_settings
  for delete to authenticated using (user_id = (select auth.uid()));

-- 5) 사진 저장소(Storage): 비공개 버킷 + 본인 폴더만 접근 ------------------
--    파일 경로 규칙: <내 user id>/<메모 id>/<파일>.jpg
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('note-images', 'note-images', false, 5242880, array['image/jpeg'])
on conflict (id) do update
  set public = false,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg'];

drop policy if exists "note_images_select_own" on storage.objects;
drop policy if exists "note_images_insert_own" on storage.objects;
drop policy if exists "note_images_update_own" on storage.objects;
drop policy if exists "note_images_delete_own" on storage.objects;

create policy "note_images_select_own" on storage.objects
  for select to authenticated
  using (bucket_id = 'note-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "note_images_insert_own" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'note-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "note_images_update_own" on storage.objects
  for update to authenticated
  using (bucket_id = 'note-images' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'note-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "note_images_delete_own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'note-images' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- 6) 트리거 함수는 API 로 직접 호출될 필요가 없으므로 실행 권한을 회수 ------------
revoke execute on function public.set_updated_at() from public, anon, authenticated;

-- 7) (선택) 3일마다 도는 keepalive.yml 이 "비로그인 상태로 빈 조회"를 할 수 있게 하는 권한.
--    RLS 에 anon 용 정책이 없으므로 이 권한이 있어도 어떤 행도 읽을 수 없습니다. (항상 빈 결과)
--    keepalive 를 쓰지 않을 거면 이 줄은 실행하지 않아도 됩니다.
grant select on public.app_settings to anon;
