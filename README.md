# EasyNote (Supabase 버전)

카테고리 · 달력 · 체크리스트 · 사진을 지원하는 개인 메모 웹앱입니다.
화면은 **GitHub Pages**로 배포하고, 메모와 사진은 내 **Supabase** 프로젝트(Postgres + Storage)에 저장합니다.

```
브라우저 ──(HTTPS)──▶ GitHub Pages : web/index.html  (화면만, 데이터 없음)
   │
   └──(HTTPS, 로그인 토큰)──▶ Supabase : Auth(로그인) · Postgres(메모) · Storage(사진)
                                      └ RLS 규칙으로 "내 데이터만" 접근 가능
```

## 폴더 구성

| 경로 | 설명 |
|---|---|
| `web/index.html` | 앱 화면 전체 (빌드 과정 없는 단일 파일) |
| `web/config.js` | **내 Supabase URL / publishable 키를 넣는 파일** (공개되어도 되는 값) |
| `supabase/schema.sql` | Supabase **SQL Editor**에 한 번 붙여넣어 실행하는 설정 (테이블 · 보안 규칙 · 사진 저장소) |
| `.github/workflows/pages.yml` | `web/` 가 바뀌면 GitHub Pages 에 자동 배포 (+ secret 키 실수 차단) |
| `.github/workflows/keepalive.yml` | (선택) 3일마다 가벼운 요청을 보내 무료 프로젝트 일시정지를 예방 |

## 빠른 시작

1. [supabase.com](https://supabase.com) 에서 프로젝트를 만든다 (리전은 Seoul 권장).
2. **SQL Editor**에 `supabase/schema.sql` 전체를 붙여넣고 **Run**.
3. **Authentication → Users → Add user → Create new user** 로 내 계정(이메일/비밀번호)을 만든다 (*Auto Confirm User* 체크).
4. 계정을 만든 뒤 **Authentication → Sign In / Providers** 에서 **Allow new users to sign up** 을 끈다.
5. 프로젝트 URL 과 **publishable 키**를 `web/config.js` 에 넣는다. (**secret 키 / service_role 키는 절대 X**)
6. 이 폴더를 GitHub 저장소(Public)의 `main` 에 올리고, **Settings → Pages → Source = GitHub Actions** 로 설정한다.
7. `https://내아이디.github.io/저장소이름/` 에 접속해 로그인한다.

자세한 화면별 안내는 함께 제공된 **「EasyNote_Supabase_설정_가이드.docx」** 를 보세요.

## 보안 모델 (중요)

- `config.js` 의 URL/publishable 키는 **브라우저에 노출되는 것이 정상**입니다. 그 키만으로는 아무 데이터도 읽을 수 없습니다.
- 실제 보호는 **RLS(행 단위 보안)** 가 합니다. `schema.sql` 이 "로그인한 본인 행만 읽기/쓰기"를 강제하고, 비로그인(anon)에게는 테이블 권한을 주지 않습니다.
- 사진은 **비공개 버킷**에 `내ID/메모ID/…` 경로로 저장되며, 보기용 임시 링크(서명 URL, 1시간)로만 열립니다.
- 가입은 막아 두고(4번), 내 계정 하나만 사용하세요.

## 로컬에서 먼저 써 보기 (테스트 모드)

`web/config.js` 를 비워 두거나 기본값 그대로 두면 **테스트 모드**로 동작합니다. 메모가 그 브라우저의 localStorage 에만 저장되며, 화면 상단에 안내 배너가 표시됩니다.

## 백업

무료 플랜에는 자동 백업이 포함되지 않습니다. 앱의 **카테고리 관리 → 계정·데이터 → 전체 내보내기(JSON)** 로 사진 포함 백업 파일을 받아 두세요. (같은 화면의 "가져오기"로 복원)
