# 유즈케이스 불일치 수정 기록

브랜치 `fix/usecase-audit` (main `ad7f51d`에서 시작). 검증 결과 문서: https://claude.ai/artifact/UjnzpqzVAsveY2f1KzRvLV

진행 방식: 실패하는 테스트(Red)를 먼저 커밋하고, 항목별로 고쳐 통과(Green)시킨다. 뽑기 동작(단어 선택·고정·이전/이후 비교)은 바꾸지 않는다.

테스트 실행: `cd frontend/idea && flutter test`

## 진행 상황

| 번호 | 내용 | 상태 | 테스트 |
| --- | --- | --- | --- |
| A1 | 기록 화면에서 로그아웃해도 화면이 그대로 | Green | usecase_audit_test `화면 이동` |
| A2 | 기록 화면에서 메뉴로 홈에 가면 작업이 사라짐 | Green | 〃 |
| A3 | 토큰 만료 후에도 홈에 머묾 | Green | 〃 |
| A4 | 실행 계획 보기 연타 시 서버 2번 호출, 창 2개 | Green | `실행 계획` |
| A5 | 실행 계획 불러오는 중 다시 만들기 버튼이 '만드는 중…' | Green | 〃 |
| A6 | 게스트 카테고리 추가 시 Authorization 오류 노출 | Green | `비로그인` |
| A7 | 게스트 피드에 Authorization 오류 노출 | Green | 〃 |
| A8 | 카테고리 추가 완료 시 하던 작업이 지워짐 | Green | `카테고리` |
| A9 | 추천 목록을 밀면 카테고리가 선택됨 | Green | 〃 |
| A10 | 카테고리 불러오는 중 표시 없음 | Green | 〃 |
| A11 | 피드 날짜가 UTC | Green | `피드` |
| B1 | 글을 복사하는데 버튼 이름이 '링크 복사' | Green | `그 밖의 구성요소` |
| B2 | 공유 링크가 localhost:8080 주소 | Green (앱 쪽) | `2차 점검` 공유 링크 |
| B3 | 홈의 뒤로가기 버튼이 동작 없음, 피드에 메뉴 없음 | Green | `그 밖의 구성요소` |
| B4 | 카테고리를 바꿔도 방향성이 남음 | Green | 〃 |
| B5 | 첫 뽑기에 진행 표시 없음 | Green | 〃 |

## 기록

- 2026-12-15 00:35 Red 테스트 18개 커밋 (17개 실패, 로그인 사용자의 '링크 복사' 1개는 현재 동작을 지키는 테스트라 통과).
- 2026-12-15 00:45 A1~A11, B1, B3, B4, B5 수정. 전체 테스트 117개 통과.
  - A1·A3: `rootNavigator`와 `showLoginScreen()`을 두어 쌓인 화면을 닫고 로그인 화면으로 보낸다. `ApiService.onSessionExpired`가 토큰 갱신 실패를 알린다. 만료 문구는 '로그인이 만료되었어요. 다시 로그인해 주세요.'
  - A2: 메뉴의 홈은 새 홈을 만들지 않고 맨 아래 홈으로 돌아간다.
  - A4·A5: 실행 계획은 `_guideLoading`으로 따로 표시한다. 기다리는 사이 아이디어가 바뀌면 결과를 버린다.
  - A6·A7: 비로그인은 서버를 부르지 않고 로그인 안내를 보여 준다.
  - A8: 카테고리 추가를 기다리는 동안 다른 작업을 시작했으면 새 카테고리로 옮기지 않고 알리기만 한다. 칩도 다시 섞지 않는다.
  - A9: 추천 목록을 `TextFieldTapRegion`으로 감싸고 `onPointerDown` 선택을 없앴다. 마우스 클릭 선택은 macOS 변형 테스트로 지킨다.
  - A10: 카테고리를 불러오는 중 표시 추가.
  - A11: `PostItem.createdAt`을 현지 시각으로 바꾼다.
  - B1: 링크를 만들 수 없는 곳의 버튼 이름은 '글 복사'.
  - B3: 첫 화면에는 뒤로가기 버튼이 없다. 피드도 다른 화면과 같은 상단 바와 메뉴를 쓴다.
  - B4: 카테고리를 바꾸면 방향성을 지운다.
  - B5: 첫 뽑기 버튼이 기다리는 동안 '뽑는 중…'으로 바뀌고 잠긴다. 뽑는 로직은 그대로다.
- B2는 코드로 고칠 수 없다. team4 네임스페이스에 Ingress가 없어 main 서버에 공개 주소가 없다. 공개 주소가 생기면 `spring.yaml`에 `SERVER_PUBLIC_URL`을 넣는다.

## 2차 점검 (추가로 찾아 고친 것)

| 번호 | 내용 | 상태 | 테스트 |
| --- | --- | --- | --- |
| C1 | 메뉴로 기록↔피드를 오가면 화면이 계속 쌓임 | Green | usecase_audit_test `2차 점검` |
| C2 | 피드 반응을 누르면 목록 전체를 다시 불러와 화면이 맨 위로 튐 | Green | 〃 |
| C3 | 피드 반응 연타 시 서버에 여러 번 보냄 | Green | 〃 |
| C4 | 피드에 올리기 연타 시 서버에 여러 번 보냄 | Green | 〃 |
| C5 | 서버가 링크를 안 줘도 '복사되었어요'라고 함 | Green | 〃 |
| C6 | 비로그인 다시 만들기가 5번에 1번꼴로 같은 문장 | Green | 〃 |
| C7 | 카테고리를 못 불러왔을 때 전체 목록 시트가 빈 화면 | Green | 〃 |

- 2026-12-15 00:55 C1~C7 Red 커밋 후 수정. 전체 테스트 124개 통과.
  - 문구도 함께 다듬었다: '피드 등록 실패' → '피드에 올리지 못했어요', '링크 생성 실패' → '링크를 만들지 못했어요', '반응 변경 실패' → '반응을 바꾸지 못했어요'.

## 남은 일

- B2 후속: 아래 '공개 주소 조사' 참고.
- 시연 앱(`mix_idea-demo/demo-web-build`)은 이 브랜치로 다시 빌드해야 수정이 반영된다.

## 공개 주소 조사 (2026-12-15 00:40)

- `https://daelim.minq.live/team4` 는 dev 배포(Lightsail, `aiMode: mock`)다. 앱의 기본 서버 주소가 이미 이것이다.
- main(k3s `classroom`, `k8s.minq.live`)에는 Ingress 컨트롤러가 없다. 교수님 예제는 `team` 네임스페이스에 NodePort 30080(`spring-public`)을 열고, 클러스터 밖 서버의 Caddy가 `https://daelim.minq.live/main/` 만 그 포트로 넘긴다. `/main4` 같은 팀별 main 경로는 없다(안내 문구만 돌아온다).
- 따라서 team4 main의 공개 주소는 클러스터 밖 Caddy에 경로가 추가돼야 생긴다. kubectl 권한으로는 그 설정을 바꿀 수 없다.
- 앱 쪽 수정: 공유 링크를 서버가 준 `shareUrl` 대신 `앱이 접속한 서버 주소 + /s/공유코드`로 만든다. `https://daelim.minq.live/team4/s/...` 경로가 spring까지 가는 것은 확인했다.

## 기말 기준 대조 (2026-12-15 01:30)

교수님 노션 "기말 평가 안내" 3-2에 "시연은 `daelim.minq.live/팀번호` 주소에서 합니다"라고 적혀 있다.
따라서 앱이 붙어야 하는 서버는 Mac 터널(localhost:8080)이 아니라 `https://daelim.minq.live/team4`(교수님 서버의 dev 배포)다.

확인한 것 (모두 읽기 전용)

- 앱 기본 서버 주소(`ApiService.defaultBaseUrl`)는 이미 `https://daelim.minq.live/team4`다.
- `/team4/common/health` 200 (database up, aiMode mock), `/team4/common/deploy-demo` version team-v1.
- `/team4/app/*`는 로그인 없이는 401, `/team4/s/<코드>`는 스프링까지 도달한다. 공유 링크는 이 주소로 만들어지면 밖에서도 열린다.
- CORS 사전 요청은 `http://localhost:3000` 출처에서 통과한다. 로컬에서 띄운 웹 앱이 이 서버에 붙을 수 있다.
- dev와 main 브랜치의 `src`, `frontend` 내용은 같다. 서버 코드는 이번 수정에서 바뀌지 않았으므로, 수정 내용은 앱을 이 브랜치로 다시 빌드하면 바로 반영된다.
- `/team4/demo-web`은 404다. 공개 주소에는 API만 있고 화면은 올라가 있지 않다. 화면은 시연 기기에서 Flutter 앱을 띄워 이 서버에 연결해야 한다.

아직 기준과 어긋나는 것

- 시연용 빌드(`~/project_repo/mix_idea-demo/demo-web-build`)는 예전 코드이고 서버 주소가 localhost:8080(main 터널)이다. 기준대로면 `/team4`에 붙는 새 빌드가 필요하다.
- dev 서버 AI는 mock이다(교수님 서버 설정). 시연에서 Gemini 문장은 나오지 않는다. main의 Gemini는 kubectl proxy로만 보여 줄 수 있다.
- 팀 노션 "기말 제출" 3번 테스트 결과 캡처 칸이 비어 있다(Actions Summary 표 캡처 필요).
- 같은 페이지 2번 Should 7 "단어 직접 추가는 일부"는 내 단어 관리 화면이 생긴 지금 기준으로 다시 적어야 한다.
- 이 브랜치는 아직 dev에 병합되지 않았다. "push → Actions → 배포" 기록에 이번 수정을 남기려면 PR이 필요하다.
- team4 main 공개 주소는 교수님 서버의 Caddy 설정이 있어야 해서 kubectl로는 만들 수 없다. 클러스터는 건드리지 않았다.

## main 공개 경로 재확인 (2026-12-15 01:25, 읽기 전용)

교수님 자료(예제 저장소 `MinQDU014/idea-support-server`의 마크다운 16개와 `deploy/classroom-eks`) 기준으로 다시 확인했다. 클러스터에는 아무것도 만들지 않았다.

- 자료에 적힌 main 접속 방법은 `kubectl proxy`의 Service proxy 주소와 `kubectl port-forward`뿐이다(`deploy/classroom-eks/README.md` 7절, 8절). README 54~55행은 "NodePort는 공개하지 않는다", "외부 LoadBalancer는 기본 구성에 없다"고 적는다.
- 공개용 설정은 예제 `team` 공간의 `spring-public` 하나다. 주석에 목적이 "강사 PC의 Locust"로 적혀 있고, 서버의 Caddy가 `/main/`만 이 포트(30080)로 넘긴다. 팀별 main 공개 주소는 자료 어디에도 없다.
- 클러스터 전체에서 ClusterIP가 아닌 Service는 그 `spring-public` 하나뿐이다. 다른 팀(1, 2, 3, 8)도 전부 ClusterIP만 있다. IngressClass, Ingress, Gateway는 0개다.
- 밖에서 열린 포트는 80과 443뿐이다(6443, 30080 등은 닫힘). 노드는 사설 IP(192.168.88.164)라서 team4에 NodePort나 LoadBalancer를 만들어도 밖에서 닿지 않는다.

결론: 자료에 팀 main을 공개하는 방법이 없으므로 만들지 않는다. main은 자료대로 kubectl proxy로 보여 준다.
