# 아키텍처

레이어드(클린) 아키텍처. 의존성은 바깥에서 안쪽(`entity`)으로만 흐른다.

**규칙의 기준은 `test/architecture/layer_dependency_test.dart`다.** 이 문서는 그 테스트가 강제하는 내용을 설명한다. 둘이 다르면 테스트가 맞고 문서를 고친다. 규칙을 바꿀 때는 테스트와 이 문서를 함께 바꾼다.

## 레이어와 책임

| 경로 | 책임 |
|---|---|
| `lib/entity/` | 순수 도메인 모델·값 객체·결과 타입(`Result`). Flutter와 다른 레이어를 모른다 |
| `lib/domain/` | `repository/`(리포지토리 등 **인터페이스**), `usecase/`(유스케이스 — 여러 저장소를 잇는 흐름이 생길 때만 둔다. 아직 없음. 저장소 하나를 부르는 일은 viewmodel이 저장소 seam에서 바로 하고, 계산 규칙은 `entity`에 둔다), `manager/`(앱 전역 상태를 쥐는 도메인 객체 — 아직 없음). `entity`에만 의존 |
| `lib/data/` | `data_source/remote/`(retrofit **명세**와 Stub API), `data_source/local/`(로컬 저장), `dto/`(서버 JSON 형식과 엔티티 변환), `repository_impl/`(실제 통신: 명세 호출·DTO↔엔티티 변환·오류 변환) |
| `lib/core/` | 기술 기반: HTTP 클라이언트, 로컬 저장소, 설정, 광고, 분석, 로깅, DI |
| `lib/presentation/` | 화면(`page/`), 라우팅(`route/`), 공용 위젯(`widget/`), 앱 서비스(`service/`) |
| `lib/theme/` | 디자인 토큰(`foundation/`), 공용 컴포넌트(`component/`), 리소스 |

- 폴더 구성: `data`는 `data_source`(`local`·`remote`)·`dto`·`repository_impl`, `domain`은 `manager`·`repository`·`usecase`로만 나눈다.
- 원격 API: 서버와의 계약은 `docs/api-contract.md`(설명)와 `test/contract/api_contract.dart`(기준)다. local 환경에서 서버 대신 답하는 Stub(`data_source/remote/stub/`)도 이 suite를 통과해야 한다. Stub이 기기에 저장하는 상태의 형식(버전 포함)은 `stub/stub_api_state.dart`만 알고, 읽을 때 던지지 않는다: 못 읽는 사용자·프로필·거래·사용자 카테고리·토큰은 그것만 버리고 나머지로 답하며, 사용자별로 나누기 전 형식과 모르는 버전은 빈 상태로 시작한다(release 빌드도 Stub을 쓰므로 저장 형식 때문에 앱이 '연결 안 됨'에 갇히지 않게). 기기 저장소 읽기 자체가 실패하면 다음 요청이 다시 읽는다. `data_source/remote/*_api.dart`는 retrofit 애너테이션으로 엔드포인트만 선언하고 DTO만 주고받는다. 호출과 실패 번역(`repository_impl/api_call.dart`의 `guardApi`)·엔티티 변환은 `repository_impl`이 한다. 명세나 DTO를 바꾸면 코드 생성을 다시 실행한다. 서버의 분류 id와 `BudgetCategory`의 대응은 `dto/category_wire.dart`만 안다(빠짐없는 switch). entity는 id를 모르고, 거래·사용자 카테고리는 `BudgetCategory` 값을 가진다. 서버가 보낸 분류 id는 DTO를 엔티티로 바꿀 때만 판정한다: 모르는 분류(서버가 늘린 분류, 수입에 적힌 아무 값)는 기타로 읽고, 또래 통계의 모르는 분류 키는 버린다. 수입의 분류는 앱이 쓰지 않으므로 읽은 대로 두고 다시 저장할 때 그대로 보낸다. 나이대도 같다: API 값과 `AgeGroup`의 대응은 `dto/age_group_wire.dart`만 알고(빠짐없는 switch), 모르는 나이대로 저장된 프로필은 없는 프로필로 읽어 온보딩에서 다시 고르게 하고, 세대별 평균의 모르는 나이대 행은 버리고, 또래 통계는 요청한 나이대로 읽는다. 또래 통계는 프로필의 나이대로 읽고(프로필을 기다린다, 기본 나이대는 없다), 세대별 평균은 세션에 묶여 있고(언제 읽는지는 아래 '세션에 묶인 서버 데이터'), 나이대 문구(나이대 카드의 배지·설명 — 온보딩·프로필 수정, 리포트 대표 소비)는 `presentation/widget/common/age_group_text.dart`만 정한다.
- 서버 연결: 어느 서버로 보낼지(환경·주소), 인터셉터 순서(세션 → 요청 로그 → 서버 바로 앞 `beforeServer` → local이면 Stub)는 `core/http_client/server_connection.dart`의 `connectToServer`만 정한다. 환경은 빌드할 때 `--dart-define=env=<이름>`으로만 정하고 `core/app_config/environment_config.dart`의 `AppEnvironment.current`가 읽는다: 지정하지 않았으면 local, 모르는 이름이면 시작할 때 멈춘다. local 환경이면 Stub이 서버 대신 답하고, local이 아닌데 주소가 비었으면 시작할 때 멈춘다. 서버에 닿는 저장소 다섯(인증·프로필·거래·카테고리·또래 통계)과 그 세션은 composition root의 `ServerRepositories.connect`(`core/dependency_injection/server_repositories.dart`) 하나가 조립하고, 앱(DI의 `configureServerDependencies`)과 테스트(`StubServer`)가 같이 쓴다. 요청 로그는 앱이 release 빌드에서 끄고, 테스트도 끈다(`StubServer(log: true)`로 켠다). 웹은 연결 시간 제한을 두지 않는다. 브라우저는 연결 중인지 응답을 기다리는지 구별하지 못해, 제한이 있으면 서버가 처리했는데 응답만 늦은 것도 연결 시간 초과(다시 읽지 않음)로 알리기 때문이다. 제한이 없으면 웹의 시간 초과는 모두 받기·보내기 시간 초과(다시 읽음)로 알린다. 대신 웹은 받기 시간 제한을 30초로 둔다. 웹 어댑터는 연결+받기 시간을 요청 전체의 기한으로 쓰므로, 전체 기한이 앱과 같은 30초(연결 15초 + 받기 15초)로 남는다.
- 오류 규약: `domain/repository`의 비동기 메서드는 모두 `Future<Result<T>>`를 돌려준다(`test/architecture/layer_dependency_test.dart`는 `Future<`로 시작하는 선언이 `Future<Result<`인지만 강제한다. `AuthRepository.sessionExpired`(`Stream`)처럼 `Future`가 아닌 멤버는 검사 밖이다). 실패 이유는 `FailureReason` 도메인 enum이고, HTTP 상태코드·전송 오류 코드는 `repository_impl/api_call.dart`에서 번역돼 domain으로 넘어가지 않는다. 서버가 준 도메인 코드(`CATEGORY_DUPLICATE` 등)만 `ErrorResult.code`로, 서버가 쓴 문구만 `ErrorResult.message`로 남는다(계약 밖 422의 문구는 남기지 않아, invalid여도 앱 문구가 보인다). 저장소는 던지지 않는다 — 해석할 수 없는 응답도 `guardApi`가 server 실패로 바꾸고, 실패가 값인 경우(프로필 없음 `PROFILE_NOT_FOUND`, `/me` 401 = 로그아웃, 거래·사용자 카테고리 삭제의 404 = 이미 지워짐 → 성공)도 `guardApi`의 `recover`로만 정한다. 실패한 요청이 서버에 반영됐을 수 있는지(`ErrorResult.mayHaveApplied`)도 `guardApi`만 정한다: 연결한 뒤 시간 초과, 요청을 보낸 뒤 연결이 끊김(이유는 offline), 읽을 수 없는 응답(서버는 처리하고 답했다 — 실패 이유는 server 그대로라 문구는 같다. 깨진 JSON뿐 아니라 최상위 형태가 명세와 다른 JSON — 객체 자리의 목록 등, Dio가 응답 형 변환에서 실패한다 — 도 읽을 수 없는 응답이다)은 반영됐을 수 있고, 연결하지 못했거나(연결 시간 초과 포함) 서버가 오류로 답했으면(4xx·5xx) 반영되지 않았다. 깨진 JSON 본문은 Dio가 상태코드를 남기지 않아 오류 응답이어도 구별할 수 없으므로 반영됐을 수 있는 쪽으로 본다. 호출부는 실패 이유로 이것을 짐작하지 않는다. 화면은 provider 안에서 `Result.unwrap()`으로 `AsyncValue` 오류로 바꾸거나, 변경 작업이면 `Result`를 그대로 받아 문구를 띄운다. 화면이 사용자 동작(저장·삭제·로그인·로그아웃)을 실행하는 방법은 `presentation/widget/common/user_action_runner.dart`의 `UserActionRunner` 하나다: 응답을 기다리는 동안 다시 누른 것은 무시하고(버튼을 꺼 둘지는 화면이 `busy`로 정한다. 확인창을 거치는 카테고리 삭제는 기다리는 동안 확인창도 열지 않는다), 응답이 왔을 때 화면이 닫혔으면 아무것도 하지 않고, 실패는 `failureMessage` 문구를 스낵바로(카테고리 추가·수정 시트만 시트 안에) 보이고, 성공하면 화면이 준 다음 단계를 부른다. 사용자에게 보이는 실패 문구는 `presentation/widget/common/failure_message.dart`의 `failureMessage`(하던 일 + 이유)만 정하고, 서버 문구는 conflict·invalid일 때만 이유로 쓴다. 달 화면의 불러오기 실패(이달 거래·추이·사용자 카테고리·세대별 평균, 또래 통계는 `LoadErrorView.peer`)는 `page/budget/widget/load_error_view.dart`의 `LoadErrorView`를 쓰고, 그 '다시 시도'는 언제나 달 화면의 '다시 시도' 신호(`page/login/session_data.view_model.dart`의 `monthScreenRetryProvider`의 `retry` — 달 화면이 읽는 서버 데이터를 모두 다시 읽기)다. 화면은 다시 시도할 방법을 고르지 않는다.
- 상태 관리: Riverpod. 통신이 필요한 화면은 `page/<기능>/<화면>.view_model.dart`에 Notifier·provider를 둔다. 여러 화면이 함께 보는 서버 데이터는 화면이 아니라 그 데이터 이름의 viewmodel(`page/<기능>/<데이터>.view_model.dart`)에 둔다: 장부 `budget/ledger.view_model.dart`, 또래 통계·세대별 평균 `compare/peer_stats.view_model.dart`, 프로필 `onboarding/profile.view_model.dart`(온보딩이 처음 저장하고 설정의 프로필 수정도 쓴다). 예외가 둘 있다: 세션은 화면 이름 그대로 `login/login.view_model.dart`에 있고, 서버 데이터를 엮어 만든 이달 개요(`monthOverviewProvider`)는 홈 화면의 `budget/budget_home.view_model.dart`에 있다. 세션에 묶인 서버 데이터를 언제 읽는지(아래)는 데이터가 아니라 규칙이라 세션 옆 `login/session_data.view_model.dart`에 둔다.
  - 재시도: 실패한 provider는 다시 부르지 않고 바로 실패를 드러낸다(다시 읽기는 사용자가 누르는 '다시 시도'). 앱(`main.dart`)과 테스트(`fakeContainer`)는 `presentation/service/app_container.dart`의 `appContainer`로 컨테이너를 만들어 같은 정책으로 돈다. provider마다 `retry`를 따로 두지 않는다.
  - 세션에 묶인 서버 데이터: 언제 읽는지는 `page/login/session_data.view_model.dart` 하나가 정한다. 세션 규칙(`readSessionData`)은 로그인 전에는 서버를 부르지 않고 비어 있고, 세션이 바뀌면(로그인·로그아웃·만료) 다시 읽는 것이다. 달 화면이 읽는 서버 데이터(이달 거래·최근 6개월 추이·사용자 카테고리·또래 통계·세대별 평균)는 모두 `readMonthScreenData`(세션 규칙 + 달 화면의 '다시 시도')로 읽는다. 그래서 '다시 시도'(`monthScreenRetryProvider`의 `retry`) 한 번에 모두 다시 읽고, 다시 읽을 provider 목록은 따로 없다. 새 달 화면 데이터도 이것으로 읽는다. 다시 읽기는 의존 변경(`watch`)이 아니라 invalidate라서, 다시 읽는 동안에도 화면은 이미 그린 값·오류를 그대로 보이고 이달 개요의 불러오는 중·오류 규칙도 그대로다. 프로필은 세션 규칙만 따르고 '다시 시도'에 다시 읽지 않는다(다시 읽는 동안 세션 게이트가 '확인 중'으로 돌아가 가드가 지금 화면을 버릴 수 있다).
  - 장부: 로그인 세션에 묶인 가계부 데이터(이달 거래·최근 6개월 추이·사용자 카테고리)는 `page/budget/ledger.view_model.dart`에 둔다. 언제 읽는지는 세션에 묶인 서버 데이터의 규칙(`readMonthScreenData`)을 따른다. 변경 뒤 무엇을 다시 읽을지도 여기서만 정한다(화면은 `ref.invalidate`하지 않는다). 변경이 성공했거나 실패가 서버에 반영됐을 수 있다고 말하면(`ErrorResult.mayHaveApplied` — 판정은 `guardApi`: 연결한 뒤 시간 초과, 서버가 처리했지만 읽을 수 없는 응답) 다시 읽고, 아니면(연결이 안 됐거나 — 연결 시간 초과 포함, 요청이 서버에 가지 않았다 — 서버가 거절했으면) 다시 읽지 않는다. 장부는 실패 이유로 짐작하지 않는다. 다시 읽어도 실패는 그대로 화면에 돌려준다(입력 화면은 열린 채고, 초안의 id가 정해져 있어 다시 저장해도 하나다). 보고 있는 달(`selectedMonthProvider`)은 모든 탭이 함께 보는 `YearMonth`(`entity/budget/year_month.dart`)다. 이전·다음, 이번 달인가, 이번 달보다 뒤로·2020년 1월(`YearMonth.earliest`)보다 앞으로 가지 않음, 이름('이번 달'·'M월'·'yyyy년 M월'·'yyyy.MM'), 날짜가 이 달에 드는가, 새 거래의 기본 날짜는 이 값이 정한다. 오늘은 인자로 받는다. 화면 계층(presentation)에서 시계는 이 viewmodel만 `selectedMonthProvider.notifier`의 `today`로 읽는다: 화면은 `DateTime.now()`를 부르지 않고, 오늘이 필요한 규칙(새 거래의 기본 날짜·고를 수 있는 가장 늦은 날짜·날짜 그룹 머리글·리포트 기준일)에는 `today`를 넘긴다. `today`는 부를 때마다 읽어 자정을 넘겨도 새 오늘이지만, 보고 있는 달은 처음 만들 때 한 번 정하므로 앱을 켜 둔 채 달이 바뀌면 보고 있는 달과 그 이름은 새 달로 바뀌지 않는다. 보고 있는 달의 이름은 `viewedMonthNameProvider`로, 달만 쓴 이름은 `YearMonth.shortName`('M월')·`dottedName`('yyyy.MM')으로 읽고 화면에서 따로 만들지 않는다.
  - 보고 있는 달: 달의 합계·건수·분류별 지출·필터·분석 조각·소득·잔액·저축률과 거래 이름은 `entity/budget/viewed_month.dart`의 `ViewedMonth`가 정한다. 수입은 카테고리가 없어 분류별 집계·건수·필터에 들지 않는다. 소득은 프로필 월소득(없으면 이달 수입 합계)이고 잔액·저축률의 기준이다. 장부의 `viewedMonthProvider`가 이 값을 만든다.
  - 이달 개요: 달을 보여주는 화면(홈·비교·내역·리포트·분석)은 `budget_home.view_model.dart`의 `monthOverviewProvider` 하나를 읽는다. 그 값인 `entity/budget/month_overview.dart`의 `MonthOverview`가 보고 있는 달(`ViewedMonth`)을 또래와 견준 결과(총지출·순위·분류별·분석 행·가장 큰 차이·저축률·또래가 가장 많이 쓰는 분류·막대 비율·또래 초과)를 내고, 또래 통계를 못 읽었을 때와 빈 달(지출 0원 — 또래와 견주지 않는다)에 무엇을 뺄지를 정한다. 달 전체의 상황은 `standing` 하나(`PeerUnavailable`·`PeerEmptyMonth`·`PeerCompared`)로 답하고, 총지출·순위·저축률 비교와 그 막대는 `PeerCompared`에만 있다. 화면은 이 상황으로 갈라 그린다.
  - 금액 표기: 금액을 어떻게 쓸지(쉼표·₩·만/억/원 단위·반올림·음수 기호 `−`)는 `presentation/widget/common/won_text.dart`의 `WonText`만 정한다. 위젯은 디자인이 정한 자리 종류(전체 `₩1,920,000`·쉼표만·부호 `+6,800`·짧게 `1.5만`·짧게+원 `192만원`)만 고른다.
  - 분석 행·지출 추이: 분석 화면의 줄(금액이 큰 n줄과 나머지를 묶은 '그 외' 줄, 이달 지출에서 각 줄이 차지하는 몫(지출 0원이면 0), 또래 비교는 기본 분류 줄에만 붙고 그 분류의 사용자 카테고리까지 합친 금액으로 견준다 — 홈·비교와 같은 값)은 `MonthOverview.analysisRows`가, 리포트의 최근 6개월 지출 추이(기간·달별 합계)는 `entity/budget/spending_trend.dart`의 `SpendingTrend`가 낸다. 화면은 색만 입힌다.
  - 거래의 카테고리(표시 이름·기본 분류)는 `entity/budget/category_catalog.dart`의 `CategoryCatalog`로만 판정한다. 화면은 카탈로그를 장부의 `categoryCatalogProvider` 하나에서 얻는다. 사용자 카테고리 목록을 아직 못 읽었으면(읽는 중·실패) 카탈로그는 '모름'(`CategoryCatalog.unknown`)이고, 그 거래는 적힌 기본 분류로 보인다. 화면은 목록(`AsyncValue`)으로 카탈로그를 만들지 않는다.
  - 또래 비교: 내 금액과 또래 평균의 비교(더·덜·비슷, %, 배율, 크게 넘음)는 `entity/peer/peer_comparison.dart`의 `PeerComparison`이 정하고, `PeerStats`가 월 합계·분류별·가장 큰 차이를 이 값으로 내준다. 또래 값이 없으면(평균 0·빠짐) 비교는 null이고, 표본이 없으면 순위(`PeerStats.rankOf`)도 null이다. 순위의 '많이 쓰는 쪽 N%'는 등수 ÷ 인원을 올림한 값이다('100명 중 34등'이면 34%, 1등이면 1% 이상). 그 비교를 무엇이라 말할지(자리별 문구·기호·배율 글, 자리별 색조(글자색·배지 색·막대색), 저축률 한마디와 홈 저축률 줄, 상황별 홈 pill, 리포트 "이달의 발견" 본문·아랫줄과 분석할 지출이 없을 때의 문구, 비교 탭 인사이트 배너, 내역 타일의 또래 초과 배지, 순위 문구 '많이 쓰는 쪽 N%'·'N명 중 M등')는 `presentation/widget/common/peer_text.dart`만 정하고, 위젯은 받은 값을 배치만 한다.
  - 거래 입력: 입력 화면의 규칙(카테고리 선택·저장 가능 여부·고를 수 있는 가장 이른·늦은 날짜·저장할 거래)은 `entity/budget/transaction_draft.dart`의 `TransactionDraft`가 가진다. 초안은 장부가 시작한다(`newDraft` — 보고 있는 달에 적는다, `editDraft(tx)` — 지금 아는 카탈로그로 판정한다). 장부의 `save(draft)`가 추가·수정을 정하고, 다 불러온 사용자 카테고리 목록으로 카테고리를 맞춘다(지워진 사용자 카테고리는 기본 분류로). 목록을 읽지 못해 카탈로그가 '모름'이면 지워졌는지 판정하지 않고 고른 그대로 저장한다.
  - 카테고리 입력: 추가·수정 시트의 규칙(이름 다듬기·저장 가능 여부·상위 분류)은 `entity/budget/category_draft.dart`의 `CategoryDraft`가 가진다. 이름 규칙(앞뒤 공백을 떼고 보이는 글자로 1~10자, 이모지 하나도 한 자)과 글자 수 세기는 `entity/budget/category_name.dart`의 `CategoryName`만 정하고, 초안·시트의 글자 수 표시와 입력 제한(둘 다 앞뒤 공백을 뗀 이름으로 센다. 시트의 입력 제한은 `page/budget/widget/category_name_length_limit.dart`의 `CategoryNameLengthLimit`)·Stub이 이것을 쓴다. 거래 초안처럼 id를 한 번 정하므로 시간 초과 뒤 다시 저장해도 카테고리는 하나다. 장부의 `save(draft)`가 추가·수정을 정한다.
  - 세션 게이트: 앱이 어디로 갈지는 `route/auth_gate.dart`의 `SessionGate`(확인 중·연결 안 됨·로그아웃·프로필 필요·준비됨)와 순수 함수 `sessionRedirect`만 정한다. 인증·프로필 확인에 실패하면 로그아웃·프로필 없음이 아니라 '연결 안 됨'(`/unreachable`, 다시 시도)이다. 가드가 보내지 않는 화면은 스플래시와 약관(`/terms`)뿐이다. 약관은 로그인 화면이 동의를 받으므로 세션 상태와 상관없이 push로 열리고, 닫으면 연 화면으로 돌아간다. push로 연 화면(약관·설정·프로필 수정·거래 입력·카테고리 분석·카테고리 관리)의 닫기 버튼은 머리글 모듈 `widget/layout/screen_header.dart`가 갖는다: 머리글 `ScreenHeader`(닫기 버튼 + 제목, 화면은 제목·아이콘 ‹/✕·제목 정렬·오른쪽 자리만 고른다)를 쓰고, 머리글 배치가 다른 화면(카테고리 분석·거래 입력)은 그 닫기 버튼 `ScreenCloseButton`만 쓴다. 경로(`RoutePath`)는 `route/route_path.dart`에 따로 두고 `custom_route.dart`가 다시 내보내며, `close_screen.dart`는 경로만 import한다(공용 머리글이 화면들을 import하지 않게). 닫는 방법은 `route/close_screen.dart`의 `popOrHome` 하나다: 돌아갈 화면이 없으면(웹에서 주소로 바로 연 경우) 홈으로 보내 가드가 행선지를 고르게 한다(약관·개인정보처리방침 본문은 `asset/legal/legal_content.json`에만 있고 `page/legal/`이 읽어 그린다. 어느 탭으로 열지는 `LegalTab`을 `extra`로 넘기고, 없으면 이용약관이다). 스플래시·온보딩·로그인 화면은 행선지를 고르지 않는다(`context.go`로 게이트 화면을 고르지 않는다). 프로필(나이대·월 소득)은 온보딩과 설정의 프로필 수정(`/setting/profile`, 같은 고르기 위젯 `widget/common/`의 `AgeGroupPicker`·`IncomePicker`)에서 `userProfileProvider`의 `save`로 저장한다. 저장은 프로필을 다시 읽지 않고 저장한 값으로 바꾸므로, 저장하는 동안에도 게이트는 '준비됨'에서 움직이지 않는다(가드가 수정 화면을 버리지 않는다).
  - 세션: 토큰 보관·요청 헤더·401 해석·저장소 실패는 `core/http_client/session.dart`의 `Session`만 정한다. 토큰은 `AuthTokenStore` adapter에 둔다(앱: `core/local_storage/secure_auth_token_store.dart`의 보안 저장소 — 설치 뒤 처음 켤 때 비우고, 비우지 못하면 그 실행은 남은 토큰을 쓰지 않는다 / 테스트: 메모리). 서버가 지금 가진 토큰을 거부하면(401, 앱을 켤 때도 쓰는 중에도) 토큰을 지우고 만료를 알린다. 기기에서 토큰을 읽지 못하면 세션이 없는 것으로 본다(켤 때는 로그인 화면, 쓰는 중이면 만료와 같다). 만료 신호는 `AuthRepository.sessionExpired`로 domain에 드러나고, `AuthNotifier`가 로그아웃 상태로 바꾼 뒤 로그인 화면이 안내한다. 로그아웃은 이 기기의 토큰을 먼저 지우고, 지웠을 때만 그 토큰으로 서버에 알린다. 서버가 응답하지 않아도 성공이고, 토큰을 지우지 못하면 서버에도 알리지 않아 세션이 그대로 살아 있고 로그인 상태 그대로 실패 문구를 띄운다. 로그인의 소셜 id_token → 서버 세션 교환은 `AuthRepositoryImpl`이 한다.
  - 앱 이용 가능 여부(점검·업데이트): 판정은 `entity/core/app_status.dart`의 `AppStatus.of`, 재료(원격 설정·빌드 번호)는 `core/app_config/remote_config.dart`의 `AppStatusSource`(원격 설정 `initialInfo`의 JSON 형식은 `core/app_config/initial_info_json.dart`만 알고, 엔티티는 JSON을 모른다), 안내는 `page/initial/app_status_dialog.dart`가 한다. 앱을 켤 때는 스플래시가, 쓰는 중 원격 설정이 바뀌면 `MyApp`이 안내한다. 원격 값은 부분(서비스 상태, android·ios 버전)마다 따로 읽고, 빠졌거나 형식이 다른 부분만 모름(null)으로 두어 나머지로 판정한다(값 하나 때문에 점검·강제 업데이트가 함께 사라지지 않게). 서비스 상태는 `available`(bool)이 없으면 모름이고 점검으로 보지 않는다. 공지 제목·내용이 없으면 빈 문자열로 읽고, 안내가 앱 기본 문구를 쓴다. 버전은 세 값(출시·최소 버전, 스토어 링크)이 모두 맞아야 읽고, 이 플랫폼의 버전을 모르면 업데이트만 묻지 않는다(점검은 그대로 안내한다). 점검 예정 시각은 읽지 않는다. 판정은 점검이 먼저, 그다음 업데이트다. 원격 값 전체를 못 읽으면(원격 설정을 쓸 수 없음, JSON 객체가 아님) 쓸 수 있는 것으로 보고, 빌드 번호를 모르면 업데이트를 묻지 않는다. 스플래시가 이 판정을 기다리므로 원격 설정을 가져오는 시간 제한은 10초다.
- DI: `get_it`. 등록은 composition root인 `lib/core/dependency_injection/`에서만 한다. composition root는 data·domain 구현을 모두 알기 때문에 `main.dart`와 `presentation/service/*_provider.dart`만 import하고, `core/core.dart` 배럴도 다시 내보내지 않는다(배럴을 import한 파일이 전이로 data·domain에 묶이지 않게). 화면이 의존성을 얻는 **seam은 `presentation/service/*_provider.dart`** 하나다(`dependency_provider.dart`·`ad_provider.dart`·`theme_mode_provider.dart`). viewmodel·페이지는 `ref.watch/read(…Provider)`로만 얻고 locator를 직접 부르지 않는다. 테스트는 전역 locator를 등록하는 대신 이 provider를 `overrideWithValue`로 바꾼다.
- 테마: Material 테마는 `theme/material_theme.dart`의 `materialTheme(AppTheme)`가 토큰으로 만든다. 사용자가 고른 모드(시스템·라이트·다크)는 `presentation/service/theme_mode_provider.dart`의 `themeModeProvider`가 쥐고, `core/local_storage/theme_mode_store.dart`가 앱을 켤 때 읽어 둔 저장소에서 동기로 읽어 첫 화면부터 그 모드로 그린다. 글자 크기는 고정하고 기기의 글자 크기 설정을 따르지 않는다(`main.dart`의 `TextScaler.noScaling`, 사용자 결정 2026-10-24).
- 라우팅: `go_router` (`lib/presentation/route/`).
- 코드 생성: `freezed`, `json_serializable`, `retrofit_generator`. 생성 파일(`*.g.dart`, `*.freezed.dart`)은 커밋하며, 의존성 검사에서는 제외한다.

## 허용·금지 의존성

| 레이어 | import 금지 |
|---|---|
| `entity` | `core`, `domain`, `data`, `presentation`, `theme`, `package:flutter/` |
| `domain` | `data`, `presentation`, `core`, `theme`, `package:flutter/` |
| `data` | `presentation`, `theme`, `package:flutter/`, 로컬 저장 기술(`drift`, `shared_preferences`, `flutter_secure_storage`) — 단 `lib/data/data_source/local/`은 허용 |
| `core` | `presentation`, `theme`. `domain`, `data` — 단 `lib/core/dependency_injection/`(composition root)는 허용 |
| `presentation` | `data` 전부(`repository_impl`·`dto`·`data_source`). DI(`core/dependency_injection`, `core/core.dart`)는 `service/*_provider.dart`에서만 접근 |
| 모든 레이어 | `core/dependency_injection` — 단 composition root 자신과 `presentation/service/*_provider.dart`는 허용(`main.dart`는 레이어 밖) |
| `presentation/page` | `shared_preferences` 직접 사용 |
| `theme` | `presentation`, `domain`, `data` |
| `domain`·`entity`·`presentation`·`theme` | `package:dio/` (HTTP는 `core`·`data`에만) |
| 모든 레이어 | `package:google_mobile_ads/` — 단 AdMob 구현 `lib/core/ads/admob_ad_service.dart`는 허용(`AdService` 경계와 화면은 `LoadedBanner`만 본다) |

## 예시

```dart
// 허용: viewmodel이 provider seam에서 저장소 인터페이스를 얻는다 (lib/presentation/page/budget/ledger.view_model.dart)
import 'package:sedae_budget/domain/domain.dart';
import 'package:sedae_budget/presentation/service/dependency_provider.dart';
// CategoryRepository get _categories => ref.read(categoryRepositoryProvider);

// 금지: 페이지·viewmodel이 locator를 직접 부른다 → service/*_provider.dart를 거친다
// 금지: presentation이 data(repository_impl·dto·data_source)를 import한다 → domain 인터페이스에 의존한다
import 'package:sedae_budget/data/repository_impl/category_repository_impl.dart';

// 금지: domain이 Flutter나 core를 안다
import 'package:flutter/material.dart';
```

## 도구가 못 잡는 경계

import 규칙은 문자열 검사라 의미적 위반은 잡지 못한다. 아키텍처 검증(`AGENTS.md`의 검증 절차)에서 diff로 확인한다.

- `domain`·`entity`에 화면·위젯 개념(색, 문구 포맷, 라우트 이름)이 들어오지 않는가
- viewmodel 밖에서 DI를 우회해 접근하지 않는가(전역 변수, 정적 접근자 등)
- `data`의 JSON·API 세부(DTO 포함)가 `domain` 인터페이스 시그니처로 새지 않는가
- `data_source/remote` 명세에 호출 로직·엔티티 변환이 들어가지 않는가(명세는 선언만)
- 화면이 금액을 `NumberFormat`·`'₩'`로 직접 쓰지 않고 `WonText`를 쓰는가
- 화면·집계가 거래의 카테고리를 `CategoryCatalog` 밖에서 판정하지 않는가(거래에 적어 둔 `tx.base`를 직접 쓰지 않는다 — 사용자 카테고리의 현재 상위 분류를 놓친다)
- 화면이 또래 비교를 `PeerComparison` 밖에서 판정하지 않는가(`mine > peer`·`avgByCategory[c]`를 직접 견주지 않는다)
- 화면·위젯이 `PeerStats`의 비교 메서드(`compareTotal`·`compareCategory`·`rankOf`·`largestCategoryGap`)를 직접 부르지 않고 `MonthOverview`에서 읽는가(빈 달·또래 없음 규칙을 건너뛰게 된다)
- 쓰기가 서버에 반영됐을 수 있는지를 실패 이유(`FailureReason`, 예: `reason == timeout`)로 짐작하지 않고 `ErrorResult.mayHaveApplied`(`guardApi`만 정한다)로 보는가
- 화면이 사용자 동작의 `Result`를 직접 다루지 않고(`failureMessage`·`showSnackBar`를 직접 부르거나 진행 중 플래그를 따로 두지 않고) `UserActionRunner.runAction`으로 실행하는가
- push로 연 화면이 닫기 버튼을 따로 만들거나 `context.pop`으로 닫지 않고 `ScreenHeader`·`ScreenCloseButton`(`popOrHome`)으로 닫는가
- 세션에 묶인 서버 데이터를 `authProvider.future`를 직접 보거나 provider를 손으로 나열해 invalidate하며 읽지 않고 `readSessionData`·`readMonthScreenData`로 읽는가
