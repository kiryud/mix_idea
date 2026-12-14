# 요구사항 재점검과 TDD 기록

2026-12-14 기준. 앱(Flutter)과 서버(Spring Boot)에서 우리가 만든 기능을 요구사항과 하나씩 대조하고, 조건마다 어떤 테스트가 지키는지 적었다.

## 읽는 법

- **Given**은 준비된 상황, **When**은 사용자가 한 일, **Then**은 나와야 하는 결과다.
- **Red**는 구현 전에 실패하는 테스트를 먼저 쓰는 단계, **Green**은 통과할 만큼만 구현하는 단계, **Refactor**는 동작을 그대로 두고 정리하는 단계다.
- 교수님 문서(`docs/TESTING_AND_DEMO.md`)의 "기존 기능이 이미 통과하는 테스트를 소급해 TDD로 만들었다고 표현하지 않는다"를 따른다. 그래서 두 종류로 나눴다.
  - **TDD**: Red 커밋이 구현보다 먼저 있다. 실패 메시지는 그 커밋을 다시 실행해 옮겼다.
  - **확인 테스트**: 이미 구현된 기능에 나중에 붙인 테스트다. 처음부터 통과했으므로 코드를 일부러 망가뜨려 실패하는지 확인하고 되돌렸다.
- 서버 테스트는 small(DB 없이)과 large(API부터 MySQL까지)로 나누고, 앱은 위젯 테스트로 확인한다. 이름은 한글 문장이다.

## 결과

| 항목 | 결과 |
| --- | --- |
| 앱 테스트 | 99개 통과 (점검에서 6개, 서버 실패 처리에서 5개, 등급에서 3개, 기록 상세에서 5개 추가) |
| 서버 small·medium, ktlint | 181개 통과 (이번에 3개 추가) |
| 서버 large | 이 맥에 MySQL이 없어 GitHub Actions에서만 실행한다. 이번에 바꾸지 않았다 |
| 일부러 망가뜨린 코드 | 45곳 모두 테스트가 잡음 |
| 요구사항과 어긋난 것 | 1건을 찾아 고침 (아래 8번) |

## 요구사항 대조

| 요구사항 | 구현 | 테스트 |
| --- | --- | --- |
| Must 1 카테고리 선택 | 있음 | 있음 (이번에 보강) |
| Must 2 단어 3개 랜덤 뽑기 | 있음 | 있음 |
| Must 3 다시 뽑기 | 있음 | 있음 (이번에 보강) |
| Must 4 AI가 조합해 아이디어 만들기 | 있음 | 있음 (이번에 보강) |
| Must 5 반복 | 있음 | 이번에 추가 |
| Should 6 결과 저장 | 있음 | 있음 (비로그인 화면은 이번에 추가) |
| Should 7 카테고리·단어 추가 | 있음 | 있음 (서버 small은 이번에 추가) |
| Could 8 기록 모아보기 | 있음 | 있음 (순서·삭제 화면은 이번에 추가) |

## 찾아서 고친 것

로그인했는데 서버가 실패하면 앱에 든 예시 카테고리·단어·문장이 대신 나왔다. 카테고리 목록과 다시 뽑기는 안내도 없었다. "앱에 하드코딩 없이 서버에서 가져오고 아이디어는 제미나이가 만든다"는 기준과 달라 8번에서 TDD로 고쳤다.

## TDD로 만든 기능

### 1. 내 단어 추가·삭제 (본인에게만 보임)

- **Given** 로그인한 회원이 카테고리를 골랐다 **When** 단어를 추가한다 **Then** 본인 목록과 뽑기에만 나오고 다른 회원에게는 나오지 않는다
- **Given** 추가한 단어가 있다 **When** 삭제한다 **Then** 본인 단어만 지워지고, 만들어 둔 아이디어는 남는다
- **Given** 빈 단어, 21자 이상, 금지 문구, 이미 있는 단어 **When** 추가한다 **Then** 이유를 알리고 저장하지 않는다

| 구분 | 내용 |
| --- | --- |
| 테스트 | `small/UserWordServiceTest`, `large/app/idea/UserWordApiTest`, 앱 `my_words_test.dart` |
| Red | 서버 `f2f9b31`: `Unresolved reference: UserWordService` (아직 없는 기능이라 컴파일 실패) · 앱 `7c0f53d`: `Found 0 widgets with text "내 단어 추가"` |
| Green | 서버 `53e2e3d`: `user_words` 테이블과 추가·목록·삭제 API · 앱 `e3eec59`: 단어 관리 화면 |
| Refactor | 따로 한 커밋 없음 |
| 망가뜨려 확인 | 남에게도 보이게, 남의 단어로 아이디어를 만들 수 있게, 삭제가 안 되게, 뽑힌 단어도 지울 수 있게 바꾼 4곳 모두 실패 |

### 2. 내 뽑기에서 빼기·되살리기

- **Given** 카테고리에 단어가 있다 **When** 한 단어를 뺀다 **Then** 내 뽑기에만 안 나오고 다른 회원에게는 그대로 나온다
- **Given** 뺀 단어가 있다 **When** 되살린다 **Then** 다시 뽑힌다
- **Given** 뽑을 단어가 세 개 남았다 **When** 하나를 더 뺀다 **Then** 거절하고 이유를 알린다

| 구분 | 내용 |
| --- | --- |
| 테스트 | `small/CategoryWordServiceTest`, `large/app/idea/CategoryWordApiTest`, 앱 `my_words_test.dart` |
| Red | 서버 `0c28b92`: `Unresolved reference: CategoryWordService` · 앱 `b4ba22d`: `Found 0 widgets with text "이 카테고리 단어 2개"` |
| Green | 서버 `109786f`: `excluded_words` 테이블과 빼기 API, 뽑기 후보에서 제외 · 앱 `b661408`: 단어마다 빼기·되살리기 버튼 |
| Refactor | 따로 한 커밋 없음 |
| 망가뜨려 확인 | 뺀 단어가 또 나오게, 세 개 남아도 빠지게, 되살리기가 안 되게(서버·앱) 바꾼 4곳 모두 실패 |
| 남은 한계 | 단어가 네 개 남았을 때 서로 다른 두 개를 거의 동시에 빼면 두 개만 남을 수 있다. 코드를 읽고 찾았고 재현 테스트는 없다. 되살리면 풀린다 |

### 3. 새 카테고리는 AI가 만든 새 단어 10개 이상

- **Given** 기존 단어와 겹치지 않는 주제(수학) **When** 카테고리를 만든다 **Then** 새 단어 10개 이상이 들어가고 바로 뽑을 수 있다
- **Given** AI가 실패하거나 두 번 요청해도 10개가 안 된다 **When** 카테고리를 만든다 **Then** 이유를 알리고 카테고리도 단어도 남기지 않는다
- **Given** 이미 있는 카테고리 **When** 같은 이름으로 만든다 **Then** AI를 부르지 않고 그대로 돌려준다
- **Given** 단어를 만드는 중 **When** 기다린다 **Then** 만드는 중이라는 안내가 보인다

| 구분 | 내용 |
| --- | --- |
| 테스트 | `small/CategoryWordGenerationTest`, `small/CategoryServiceTest`(이번에 추가), `small/GeminiAiClientTest`, `large/app/idea/CategoryCreationApiTest`, 앱 `add_category_test.dart` |
| Red | 서버 `8bb24cf`: `Unresolved reference: generateWords` · 앱 `0224b89`: `Found 0 widgets with text containing 단어를 만드는 중` |
| Green | 서버 `052b85a`: AI에 단어를 요청하고 중복·금지어를 거른 뒤 한 번에 저장 · 앱 `4b77e91`: 안내 문구 |
| Refactor | 따로 한 커밋 없음 |
| 망가뜨려 확인 | 9개도 허용, 새 단어를 저장 안 함, 실패해도 생성, 안내 없음으로 바꾼 4곳 모두 실패 |
| 테스트가 못 보는 것 | 테스트는 시연용 AI를 쓴다. 제미나이가 실제로 만드는 단어의 품질은 화면에서 봐야 한다 |

### 4. 목록을 못 불러와도 추가 칸 유지

- **Given** 단어 목록 요청이 실패한다 **When** 관리 화면을 연다 **Then** 입력칸이 보이고 단어를 추가할 수 있다

| 구분 | 내용 |
| --- | --- |
| 테스트 | 앱 `my_words_test.dart` |
| Red | `d7c46cf`: `Found 0 widgets with type "TextField"` |
| Green | `0cb67b3`: 오류를 작은 안내로 바꾸고 입력칸을 항상 표시 |
| Refactor | 따로 한 커밋 없음 |
| 망가뜨려 확인 | 실패 시 입력칸을 숨기게 바꾸니 실패 |

### 5. 이름을 "내 카테고리 관리"로

- **Given** 카테고리를 골랐다 **When** "내 카테고리 관리"를 누른다 **Then** "‘이름’ 카테고리 관리" 화면이 열린다

| 구분 | 내용 |
| --- | --- |
| 테스트 | 앱 `my_words_test.dart` |
| Red | `17d4aca`: `Found 0 widgets with text "내 카테고리 관리"` |
| Green | `9e35c15`: 버튼·제목·안내 문구만 변경 |
| Refactor | 필요 없음 |
| 망가뜨려 확인 | 이름을 되돌리니 실패 |

### 6. 빼는 동안에도 추가 버튼 유지

- **Given** 빼기·되살리기·삭제 응답을 기다리는 중 **When** 추가 버튼이나 다른 단어를 누른다 **Then** 평소처럼 쓸 수 있고 결과가 모두 남는다

| 구분 | 내용 |
| --- | --- |
| 테스트 | 앱 `my_words_test.dart` (되살리기는 이번에 추가) |
| Red | `39d256d`: `Expected: true, Actual: <false>` (추가 버튼이 꺼짐) |
| Green | `e185ae9`: 화면 전체 대신 누른 단어만 잠금 |
| Refactor | 따로 한 커밋 없음 |
| 망가뜨려 확인 | 전체 잠금으로 되돌리니 실패 |

### 7. 다시 만들기가 실패해도 멈추지 않기

- **Given** 만들어 둔 아이디어가 있다 **When** 다시 만들기가 서버 오류로 실패한다 **Then** 오류를 알리고, 아이디어는 남고, 다시 누르면 된다

| 구분 | 내용 |
| --- | --- |
| 테스트 | 앱 `recombine_test.dart` |
| Red | `fec4d59`: `Found 1 widget with text "만드는 중…"` (대기가 안 풀림) |
| Green | `49a522c`: 실패하면 대기 상태를 푼다 |
| Refactor | 따로 한 커밋 없음 |
| 망가뜨려 확인 | 수정한 줄을 빼니 실패 |

### 8. 로그인했으면 서버가 실패해도 예시로 바꾸지 않기

테스트는 모두 앱 `server_failure_test.dart`에 있다.

| Given-When-Then | Red에서 본 실패 | Green에서 한 최소 변경 |
| --- | --- | --- |
| **Given** 카테고리 서버가 실패한다 **When** 로그인한 회원이 홈을 연다 **Then** 예시 대신 이유와 "다시 시도"가 보이고, 누르면 서버 목록이 나온다 | `58b0b18`: `Expected: no matching candidates, Actual: Found 3 widgets with type "ChoiceChip"` (예시 3개가 나옴) | `19d6f55`: 로그인했으면 예시로 넘어가지 않고 안내를 표시 |
| **Given** 뽑기 서버가 실패한다 **When** 단어를 뽑는다 **Then** 예시 단어 없이 이유를 알리고 다시 뽑을 수 있다 | `ab28f4d`: `Found 0 widgets with text containing 단어를 뽑지 못했어요: 서버 고장` | `f6918d2`: 서버 카테고리면 예시로 넘어가지 않음 |
| **Given** 뽑은 단어와 아이디어가 있고 뽑기 서버가 실패한다 **When** 다시 뽑는다 **Then** 이유를 알리고 원래 단어와 아이디어가 남는다. 이전과 이후를 고르는 중이었으면 좌우 단어가 모두 남는다 | `5b8a125`: `Found 0 widgets with text containing 다시 뽑지 못했어요: 서버 고장` | `3e237da`: 실패하면 다시 뽑기 전 상태로 되돌림 |
| **Given** 단어를 뽑았고 아이디어 서버가 실패한다 **When** 아이디어를 만든다 **Then** 예시 문장 없이 이유를 알리고, 다시 누르면 같은 단어로 만든다 | `edbf6c0`: `Found 0 widgets with text containing 아이디어를 만들지 못했어요: 서버 고장` | `e2c1287`: 서버 카테고리면 예시 문장을 만들지 않음 |

- **Refactor** `9b8cbe9`: 세 곳에 흩어진 "예시 카테고리인지" 확인을 함수 하나로 모았다. 91개가 그대로 통과했다.
- **회귀 방지**: 뽑는 애니메이션, 좌우 카드, 다시 뽑기 버튼 조건은 바꾸지 않았다. 연속 세 번 다시 뽑기와 좌우 단어가 다른지는 `reroll_test.dart`가 고치기 전과 후에 모두 통과했다.
- **망가뜨려 확인**: 단어·좌우 카드·아이디어 복구와 버튼 풀기, 목록 안내, 대기 풀기를 하나씩 뺀 7곳 모두 실패.
- **비로그인**은 지금처럼 예시를 쓴다. 다시 만들기는 원래 예시로 바꾸지 않았고 7번에서 확인한다.

### 9. 뽑은 단어와 아이디어의 등급을 같게

서버는 단어 등급을 보내지 않는다. 앱이 아이디어 응답을 읽을 때 등급을 다시 무작위로 매겨서, 위 카드는 레전드리인데 아이디어는 에픽으로 나왔다. 점검할 때 등급을 서로 비교하는 조건을 빠뜨려 사용자가 화면에서 먼저 찾았다.

- **Given** 에픽·에픽·레전드리 단어를 뽑았다 **When** 아이디어를 만든다 **Then** 위 카드와 아이디어 카드가 모두 레전드리이고 단어마다 색이 같다
- **Given** 그 아이디어가 있다 **When** 다시 만든다 **Then** 등급과 색이 그대로다
- **Given** 그 아이디어가 있다 **When** 저장하고 기록을 연다 **Then** 기록에서도 등급과 색이 같다

| 구분 | 내용 |
| --- | --- |
| 테스트 | 앱 `consistent_grade_test.dart` |
| Red | `c8b54ab`: `Found 0 widgets with text "레전드리 아이디어"` (세 테스트 모두 실패) |
| Green | `8515cbb`: 뽑을 때 정한 등급을 단어 id로 찾아 아이디어에 그대로 쓴다. 등급 계산은 원래 있던 `bestOf` 하나를 함께 쓴다 |
| Refactor | `cd372f6`: 만들기와 다시 만들기에서 겹치던 응답 읽기를 하나로 모음 |
| 망가뜨려 확인 | 만들 때, 다시 만들 때, 저장할 때 등급을 안 넘기게 바꾼 3곳 모두 실패 |
| 남은 한계 | 이미 저장한 것과 같은 단어 조합을 나중에 다시 뽑으면, 홈은 새로 뽑힌 등급을, 기록은 저장 당시 등급을 보여 준다 |

### 10. 기록은 눌러서 보고, 편집은 삭제만

기록 카드를 눌러도 아무것도 열리지 않았고, 실행 계획 버튼은 "편집"을 눌러야 보였다. 보기와 관리를 나눴다.

- **Given** 실행 계획이 있는 아이디어를 서버에(또는 이 기기에) 저장했다 **When** 기록 카드를 누른다 **Then** 상세가 열리고 실행 계획을 볼 수 있다
- **Given** 실행 계획이 없는 서버 아이디어다 **When** 실행 계획 보기를 누른다 **Then** 새로 만들어 보여 주고, 실패하면 이유를 알린다
- **Given** 실행 계획이 없고 만들 수도 없는 기록이다 **When** 카드를 누른다 **Then** 저장된 실행 계획이 없다고 알린다
- **Given** 편집 모드다 **When** 카드를 누른다 **Then** 아무것도 열리지 않고 삭제만 할 수 있다

| 구분 | 내용 |
| --- | --- |
| 테스트 | 앱 `history_detail_test.dart` |
| Red | `7dad825`: 다섯 테스트 모두 실패. 상세가 안 열림(`Found 0 widgets with text "과일을 나눠 먹는 모임"`), 편집 모드에 `실행 계획 보기`가 보임 |
| Green | `727c3ef`: 카드를 누르면 상세 시트를 열고, 편집 모드에서는 삭제 버튼만 남김 |
| Refactor | `97df48e`: 홈과 상세에서 겹치던 아이디어 글 복사를 하나로 모음 |
| 망가뜨려 확인 | 눌러도 안 열림, 편집 중에도 열림, 편집 중 버튼 보임, 실패 이유 없음, 없다는 안내 없음 5곳 모두 실패 |

## 확인 테스트로 지키는 기능

구현이 먼저 있던 기능이다. Red 대신 일부러 망가뜨렸을 때 나온 메시지를 적었다. "이번에 추가"한 테스트도 처음부터 통과했으므로 최소 변경(Green)은 없다.

| 요구사항 | Given-When-Then | 테스트 | 망가뜨린 곳과 실패 메시지 |
| --- | --- | --- | --- |
| Must 1 카테고리 선택 | **Given** 로그인한 회원이 홈에 있다 **When** 카테고리를 골라 뽑는다 **Then** 서버 카테고리만 보이고 고른 카테고리로 요청한다 | `demo_flow_test.dart` (이번에 추가), `home_chips_test.dart` | 내장 목록 사용: `Expected: ['서버분야1', '서버분야2'] Actual: ['스포츠', '직업', '악기']` |
| Must 2 단어 3개 | **Given** 카테고리에 단어가 있다 **When** 뽑는다 **Then** 서로 다른 단어 세 개가 나온다 | `small/WordComponentTest` | 두 개만 뽑기: `Expected ServerErrorException to be thrown, but nothing was thrown` 외 |
| Must 3 다시 뽑기 | **Given** 뽑은 단어가 있다 **When** 다시 뽑는다 **Then** 직전 단어 대신 새 단어가 나오고, 고정한 단어는 남고, 고르기 전에도 계속 뽑을 수 있다 | `small/WordComponentTest`, `reroll_test.dart`, `demo_flow_test.dart` (이번에 추가) | 직전 단어 우선: `expected: <true> but was: <false>` · 직전 단어를 안 보냄: `Actual: []` · 고르기 전 막음: `Expected: <3> Actual: <2>` |
| Must 4 AI 조합 | **Given** 단어 세 개를 뽑았다 **When** 아이디어를 만든다 **Then** 그 세 단어가 서버에 가고 서버가 만든 아이디어가 나온다 | `demo_flow_test.dart` (이번에 추가), `small/IdeaGenerationTest`, `large/app/idea/IdeaApiIntegrationTest` | 두 개만 보냄: `Actual: ['w1-1', 'w1-2']` · 앱이 대신 만듦: `Expected: ['idea2', 'idea1'] Actual: ['local_…', 'local_…']` |
| Must 5 반복 | **Given** 아이디어를 만들었다 **When** 다시 뽑아 또 만들기를 두 번 한다 **Then** 매번 새 단어로 만든 새 아이디어가 나온다 | `demo_flow_test.dart` (이번에 추가) | 선택 뒤 대기를 안 풂: `Found 0 widgets with text "아이디어 만들기"` |
| Should 6 저장 (로그인) | **Given** 로그인했다 **When** 저장한다 **Then** 서버에만 저장되고 본인 목록에만 나온다 | `small/SavedIdeaServiceTest`, `large/app/idea/SavedIdeaApiTest`, `server_saved_ideas_test.dart` | 기기에 저장: `Expected: SavedTo.server Actual: SavedTo.device` · 다른 회원 이름으로 저장: `Argument(s) are different!` |
| Should 6 저장 (비로그인) | **Given** 로그인하지 않았다 **When** 저장한다 **Then** 서버를 부르지 않고 이 기기 기록에 남는다 | `demo_flow_test.dart` (이번에 추가), `server_saved_ideas_test.dart` | 저장을 건너뜀: `Found 0 widgets with text "저장한 아이디어 1개"` |
| Could 8 기록 모아보기 | **Given** 두 개를 저장했다 **When** 기록을 열고 하나를 지운다 **Then** 최신순으로 보이고 그 기록만 서버에서도 지워진다 | `demo_flow_test.dart` (이번에 추가), `storage_service_test.dart` | 순서 뒤집기: `Expected: ['idea2', 'idea1'] Actual: ['idea1', 'idea2']` · 서버에서 안 지움: `Actual: ['idea2', 'idea1']` |
| Gemini 일시 오류 1회 재시도 | **Given** 제미나이가 일시 오류를 낸다 **When** 요청한다 **Then** 한 번만 다시 시도하고, 또 실패하면 멈춰 알린다 | `small/GeminiAiClientTest` | 재시도 끄기: `expected: <2> but was: <1>` |

## 점검 작업의 커밋

1. `test:` 빠진 조건의 테스트를 Given-When-Then 주석과 함께 추가. 처음부터 통과했다.
2. `refactor:` 앱 테스트 파일 5개에 복사돼 있던 가짜 JSON 응답을 `test/support/json_reply.dart`로 모았다. 정리 뒤에도 86개가 그대로 통과했다.

점검에서는 앱과 서버의 실제 코드를 바꾸지 않았다. 그 뒤 8번부터 10번까지는 앱 코드만 바꿨다.
