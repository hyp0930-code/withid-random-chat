# WITHID · 위딧 랜덤채팅

아이딧 팬을 위한 익명 1:1 랜덤채팅 웹앱입니다. 이 프로젝트는 실제 매칭/실시간 채팅을 위해 Supabase 연결이 필요합니다.

## 포함 기능
- 익명 로그인(이메일/비밀번호 불필요)
- 닉네임·최애 기반 1:1 랜덤 매칭
- 실시간 메시지 구독
- 매칭 취소, 새 상대 찾기, 대화 종료
- 신고·차단 기본 기능
- 대화 종료 시 해당 대화 메시지 삭제
- 개인정보 입력을 막기 위한 안내 문구

## 1. Supabase 설정
1. Supabase에서 새 프로젝트를 만듭니다.
2. Authentication > Sign In / Providers에서 **Anonymous Sign-Ins**를 활성화합니다.
3. SQL Editor에서 `supabase.sql` 전체를 실행합니다.
4. Database > Replication(또는 Publications)에서 `withid_messages`의 Realtime을 활성화합니다.
5. Project Settings > API에서 Project URL과 anon/public key를 복사합니다.

## 2. 프런트 연결
`app.js` 맨 위의 아래 두 값을 프로젝트 값으로 바꿉니다.
- `YOUR_SUPABASE_URL`
- `YOUR_SUPABASE_ANON_KEY`

anon/public key만 사용하세요. `service_role` 키는 절대 브라우저에 넣거나 공개하지 마세요.

## 3. 배포
정적 사이트 호스팅에 `index.html`, `style.css`, `app.js`를 올리면 됩니다. 예를 들어 Git 저장소에 올린 뒤 Vercel 또는 Netlify에서 해당 저장소를 Import하고 Build Command는 비워두고 Output Directory를 프로젝트 루트로 지정합니다.

## 꼭 확인할 점
- 이 파일을 만든 것만으로 공개 인터넷 주소가 자동 생성되지는 않습니다. Supabase 프로젝트 연결과 호스팅 배포가 필요합니다.
- 공개 전에 여러 기기에서 동시 매칭, 새로고침, 연결 끊김, 신고/차단을 테스트하세요.
- 현재 신고는 신고 기록을 저장하는 기본 기능입니다. 운영자가 신고를 확인하고 대응할 수 있는 관리자 화면은 별도 구축이 필요합니다.
- 이 버전은 닉네임을 포함한 프로필을 매칭 상대에게 보여줍니다. 실명, 학교, 전화번호, SNS 아이디, 위치 등 개인정보를 입력하지 않도록 안내하세요.
- 익명 서비스라도 모르는 사람과 대화할 때는 개인정보·사진·외부 링크 공유를 피하고, 불편하면 즉시 대화를 종료하세요.
- 서비스 운영 전 보호자/담당 성인의 검토와 개인정보·이용약관 점검을 권장합니다.
