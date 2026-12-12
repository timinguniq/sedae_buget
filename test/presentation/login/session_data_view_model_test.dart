import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sedae_budget/entity/entity.dart';
import 'package:sedae_budget/presentation/page/budget/ledger.view_model.dart';
import 'package:sedae_budget/presentation/page/compare/peer_stats.view_model.dart';
import 'package:sedae_budget/presentation/page/login/login.view_model.dart';
import 'package:sedae_budget/presentation/page/login/session_data.view_model.dart';
import 'package:sedae_budget/presentation/page/onboarding/profile.view_model.dart';

import '../../helper/fakes.dart';

/// 서버가 받은 조회 수. 달 화면이 읽는 서버 데이터와 프로필의 경로별.
Map<String, int> _reads(StubServer server) => {
  for (final path in [
    '/v1/transactions', // 이달 거래·최근 6개월 추이
    '/v1/categories',
    '/v1/peer/stats',
    '/v1/peer/generations',
    '/v1/me/profile',
  ])
    path: server.faults.count('GET', path),
};

/// 달 화면이 읽는 서버 데이터(이달 거래·추이·사용자 카테고리·또래 통계·세대별 평균)와 프로필을 다 읽는다.
Future<void> _readAll(ProviderContainer c) async {
  await c.read(monthlyTransactionsProvider.future);
  await c.read(selfTrendProvider.future);
  await c.read(customCategoriesProvider.future);
  await c.read(peerStatsProvider.future);
  await c.read(generationAvgProvider.future);
  await c.read(userProfileProvider.future);
}

void main() {
  test('로그인 전에는 달 화면 데이터도 프로필도 서버를 부르지 않고 비어 있다', () async {
    final server = StubServer();
    final c = fakeContainer(server: server);

    expect(await c.read(monthlyTransactionsProvider.future), isEmpty);
    expect(
      (await c.read(selfTrendProvider.future)).map((m) => m.expense),
      everyElement(0),
    );
    expect(await c.read(customCategoriesProvider.future), isEmpty);
    expect(await c.read(peerStatsProvider.future), isNull);
    expect(await c.read(generationAvgProvider.future), isEmpty);
    expect(await c.read(userProfileProvider.future), isNull);
    expect(_reads(server).values, everyElement(0));
  });

  // 프로필을 다시 읽으면 세션 게이트가 '확인 중'으로 돌아가 가드가 지금 화면을 버릴 수 있다.
  test('다시 시도는 달 화면이 읽는 서버 데이터를 모두 다시 읽고 프로필은 다시 읽지 않는다', () async {
    final server = StubServer();
    await server.seed(profile: noIncomeProfile);
    final c = fakeContainer(server: server);
    await _readAll(c);
    final before = _reads(server);

    c.read(monthScreenRetryProvider.notifier).retry();
    await _readAll(c);

    expect(_reads(server), {
      '/v1/transactions': before['/v1/transactions']! + 2, // 이달 거래·추이
      '/v1/categories': before['/v1/categories']! + 1,
      '/v1/peer/stats': before['/v1/peer/stats']! + 1,
      '/v1/peer/generations': before['/v1/peer/generations']! + 1,
      '/v1/me/profile': before['/v1/me/profile'],
    });
  });

  // '다시 시도' 신호를 첫 읽기가 끝난 뒤에야 들으면, 읽는 중에 누른 것을 놓쳐 첫 읽기의 실패가 그대로 남는다.
  test('첫 읽기 중에 누른 다시 시도도 놓치지 않는다', () async {
    final server = StubServer();
    await server.seed(profile: noIncomeProfile);
    final first = server.faults.hold('GET', '/v1/peer/generations');
    final c = fakeContainer(server: server);
    // 리포트 화면처럼 계속 본다.
    final sub = c.listen(generationAvgProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(authProvider.future);
    await Future<void>.delayed(Duration.zero); // 첫 읽기가 서버 앞에 붙잡힌다

    c.read(monthScreenRetryProvider.notifier).retry();
    // 다시 읽은 값이 온다. 첫 읽기는 아직 붙잡혀 있다.
    expect(
      (await c
              .read(generationAvgProvider.future)
              .timeout(const Duration(seconds: 5)))
          .keys,
      AgeGroup.values,
    );

    // 첫 읽기는 실패로 끝난다. 늦게 온 실패가 다시 읽은 값을 덮지 않는다.
    server.faults.fail(
      'GET',
      '/v1/peer/generations',
      reason: FailureReason.server,
      times: 1,
    );
    first.complete();
    await Future<void>.delayed(Duration.zero);
    expect(c.read(generationAvgProvider).value?.keys, AgeGroup.values);
  });
}
