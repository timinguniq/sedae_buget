import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sedae_budget/presentation/page/login/login.view_model.dart';

// 세션에 묶인 서버 데이터(장부·또래 통계·세대별 평균·프로필)를 언제 읽는지는 여기서만 정한다.
//
// - 세션 규칙: 로그인 전에는 서버를 부르지 않고 비어 있다. 세션이 바뀌면(로그인·로그아웃·만료) 다시 읽는다.
// - 달 화면의 '다시 시도': 달 화면이 읽는 서버 데이터(이달 거래·최근 6개월 추이·사용자 카테고리·또래 통계·
//   세대별 평균)는 모두 [readMonthScreenData]로 읽으므로, '다시 시도'([MonthScreenRetryNotifier.retry]) 한 번에
//   모두 다시 읽는다. 프로필은 세션 규칙만 따르고 다시 읽지 않는다(다시 읽는 동안 세션 게이트가 '확인 중'으로
//   돌아가 가드가 지금 화면을 버릴 수 있다).

/// 세션에 묶인 서버 데이터를 [read]로 읽는다. 로그인 전이면 서버를 부르지 않고 [signedOut]이다.
/// 이것을 부른 provider는 세션이 바뀌면 다시 읽는다.
Future<T> readSessionData<T>(
  Ref ref, {
  required T signedOut,
  required Future<T> Function() read,
}) async {
  if (await ref.watch(authProvider.future) == null) return signedOut;
  return read();
}

/// 달 화면이 읽는 서버 데이터를 [read]로 읽는다. 세션 규칙([readSessionData])에 더해 달 화면의 '다시 시도'에 다시 읽는다.
/// provider를 만들 때 처음 부른다(읽는 중에 누른 '다시 시도'도 놓치지 않게).
Future<T> readMonthScreenData<T>(
  Ref ref, {
  required T signedOut,
  required Future<T> Function() read,
}) {
  // 의존이 바뀐 것(watch)이 아니라 invalidate로 다시 읽는다. 그래야 다시 읽는 동안에도 화면이 이미 그린 값·오류를
  // 그대로 보인다(watch로 다시 읽으면 불러오는 중으로 바뀌어 그린 내용이 사라진다).
  ref.listen(monthScreenRetryProvider, (_, _) => ref.invalidateSelf());
  return readSessionData(ref, signedOut: signedOut, read: read);
}

/// 달 화면의 '다시 시도' 신호. 값은 누른 횟수이고, [readMonthScreenData]로 읽는 provider가 바뀔 때 다시 읽는다.
class MonthScreenRetryNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// 불러오기에 실패한 달 화면의 '다시 시도'(`LoadErrorView`). 달 화면이 읽는 서버 데이터를 모두 다시 읽는다.
  void retry() => state++;
}

final monthScreenRetryProvider =
    NotifierProvider<MonthScreenRetryNotifier, int>(
      MonthScreenRetryNotifier.new,
    );
