-- ═══════════════════════════════════════════════════════════════════════════
--  스택 업! 원터치 쌓기 v2.1 — 세계 랭킹 Supabase 스키마 (무료 플랜 · 0원)
--
--  사용법
--   1. supabase.com → 무료 프로젝트 (1초 판결과 같은 프로젝트를 그대로 써도 됩니다 — 테이블 이름이 달라 충돌 없음)
--   2. Dashboard → SQL Editor → New query → 이 파일 전체 복사·붙여넣기 → Run
--   3. Project Settings → API 에서 Project URL 과 anon public key 를 복사해
--      www/index.html 맨 위의 SUPABASE_URL / SUPABASE_ANON_KEY 에 붙여넣기
--      (anon public key 만! service_role 키는 절대 앱에 넣지 마세요.)
--   ※ 여러 번 실행해도 안전(idempotent)합니다.
--
--  테이블: public.stack_scores — 한 사람(player_id)당 한 줄, 최고 기록만 유지
--   · 순위 = best_score DESC, best_at ASC (같은 기록이면 먼저 달성한 사람이 위)
--   · 클라이언트는 player_id 를 UUID v4 로 만들어 localStorage 에 보관합니다 (로그인·이메일 없음)
-- ═══════════════════════════════════════════════════════════════════════════

-- ── 1. 랭킹 테이블 ──────────────────────────────────────────────────────────
create table if not exists public.stack_scores (
  player_id   text primary key
              check (player_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'),
  nickname    text not null
              check (char_length(nickname) between 1 and 16
                     and nickname = btrim(nickname)
                     and nickname !~ '[<>[:cntrl:]]'),
  best_score  integer not null
              check (best_score between 1 and 999),     -- 층수(블록 수). 0층은 등록하지 않음
  best_at     bigint not null default (extract(epoch from now())::bigint),  -- 이 최고 기록을 세운 시각(동점 타이브레이커)
  updated_at  bigint not null default (extract(epoch from now())::bigint)
);

-- 순위 조회(Top 50 · 내 순위)용 인덱스
create index if not exists stack_scores_rank_idx
  on public.stack_scores (best_score desc, best_at asc);

-- ── 2. RLS (Row Level Security) — 공개 읽기 + anon 등록/갱신 ─────────────────
alter table public.stack_scores enable row level security;

drop policy if exists stack_scores_read on public.stack_scores;
create policy stack_scores_read on public.stack_scores
  for select to anon, authenticated using (true);

drop policy if exists stack_scores_insert on public.stack_scores;
create policy stack_scores_insert on public.stack_scores
  for insert to anon, authenticated
  with check (
    best_score between 1 and 999
    and char_length(nickname) between 1 and 16
    and nickname = btrim(nickname)
    and nickname !~ '[<>[:cntrl:]]'
  );

-- 무인증(anon) 랭킹이라 갱신은 열어 두되, 점수는 트리거로 '내려가지 않게'만 강제한다.
-- 한계(솔직한 기록): 로그인이 없는 무료 랭킹이므로 악의적인 제3자가 남의 닉네임을 바꾸는 것까지는
-- 막지 못한다. 최고 점수 하향·player_id 변경은 아래 트리거가 차단한다.
drop policy if exists stack_scores_update on public.stack_scores;
create policy stack_scores_update on public.stack_scores
  for update to anon, authenticated
  using (true)
  with check (
    best_score between 1 and 999
    and char_length(nickname) between 1 and 16
    and nickname = btrim(nickname)
    and nickname !~ '[<>[:cntrl:]]'
  );

grant select, insert, update on public.stack_scores to anon, authenticated;

-- ── 3. 가드 트리거 ──────────────────────────────────────────────────────────
--  · 최고 기록은 절대 내려가지 않는다 (greatest(기존, 새 값))
--  · 점수가 오른 경우에만 best_at 을 지금 시각으로 (서버 시계 사용 → 조작 불가)
--  · player_id(행 소유자)는 바꿀 수 없다
create or replace function public.stack_scores_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' then
    new.player_id := old.player_id;
    if new.best_score > old.best_score then
      new.best_at := extract(epoch from now())::bigint;
    else
      new.best_score := old.best_score;
      new.best_at := old.best_at;
    end if;
  else
    new.best_at := extract(epoch from now())::bigint;
  end if;
  new.updated_at := extract(epoch from now())::bigint;
  return new;
end;
$$;

drop trigger if exists stack_scores_guard_trg on public.stack_scores;
create trigger stack_scores_guard_trg
  before insert or update on public.stack_scores
  for each row execute function public.stack_scores_guard();

-- ── 4. 확인용 쿼리 (SQL Editor 에서 직접 실행해 보세요) ─────────────────────
--  전체 인원:      select count(*) from public.stack_scores;
--  세계 Top 50:    select best_score, nickname, to_timestamp(best_at) as achieved_at
--                    from public.stack_scores order by best_score desc, best_at asc limit 50;
--  세계 순위 계산:  select count(*) + 1 as my_rank from public.stack_scores
--                    where best_score > 12;                       -- 예: 내 최고 12층
--  상위 %:         위 my_rank / 전체 인원 * 100 (클라이언트에서 계산해 '상위 N%' 표시)

-- ── 5. 참고: 앱 클라이언트(www/index.html)가 쓰는 요청 ───────────────────────
--  GET  /rest/v1/stack_scores?select=player_id,nickname,best_score,best_at
--         &order=best_score.desc,best_at.asc&limit=50                → 실시간 Top 50
--  POST /rest/v1/stack_scores?on_conflict=player_id                 → 내 최고 기록 upsert
--         Prefer: resolution=merge-duplicates,return=minimal
--         body: [{"player_id":"<uuid>","nickname":"...","best_score":12}]
--  GET  /rest/v1/stack_scores?select=player_id&best_score=gt.12     → 나보다 높은 인원(count)
--  GET  /rest/v1/stack_scores?select=player_id&best_score=eq.12&best_at=lt.<내 best_at> → 동점 선착(count)
