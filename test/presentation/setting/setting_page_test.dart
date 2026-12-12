import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sedae_budget/entity/entity.dart';
import 'package:sedae_budget/presentation/page/legal/legal.page.dart';
import 'package:sedae_budget/presentation/page/legal/legal_content.dart';
import 'package:sedae_budget/presentation/page/login/login.view_model.dart';
import 'package:sedae_budget/presentation/presentation.dart';
import 'package:sedae_budget/theme/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helper/fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'sedae',
      packageName: 'com.sedae.budget',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Widget app(ProviderContainer container) =>
      fakeScope(container, const MaterialApp(home: SettingPage()));

  testWidgets('renders and dark chip switches theme mode', (tester) async {
    final store = await fakeThemeModeStore();
    final container = fakeContainer(themeModeStore: store);
    await tester.pumpWidget(app(container));
    await tester.settle();

    expect(find.text('설정'), findsOneWidget);
    expect(find.byType(RoundIconButton), findsOneWidget);
    expect(find.byType(ThemeModeSelector), findsOneWidget);
    expect(find.text('화면'), findsOneWidget);
    expect(find.text('일반'), findsOneWidget);
    expect(find.byKey(const Key('category-manage-tile')), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget); // 설치된 앱 버전
    expect(find.text('로그아웃'), findsNothing); // 로그아웃 상태

    await tester.tap(find.text('다크'));
    await tester.settle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(store.read(), ThemeMode.dark); // 다음 실행에도 다크로 시작한다
  });

  testWidgets('앱 버전을 읽지 못하면 ...을 보인다', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'sedae',
      packageName: 'com.sedae.budget',
      version: '',
      buildNumber: '1',
      buildSignature: '',
    );
    await tester.pumpWidget(
      app(fakeContainer(themeModeStore: await fakeThemeModeStore())),
    );
    await tester.settle();

    expect(find.text('...'), findsOneWidget);
  });

  testWidgets('이용약관 · 개인정보를 누르면 약관 화면이 이용약관 탭으로 열리고, 뒤로 가면 설정이다', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SettingPage()),
        // 설정이 탭을 명시하지 않으면 개인정보처리방침으로 열리게 해, 이용약관 탭이 설정의 선택임을 확인한다.
        GoRoute(
          path: RoutePath.terms.path,
          builder: (_, state) => LegalPage(
            initialTab: state.extra as LegalTab? ?? LegalTab.privacy,
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      fakeScope(
        fakeContainer(themeModeStore: await fakeThemeModeStore()),
        MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.settle();

    await tester.tap(find.text('이용약관 · 개인정보'));
    await tester.settle();
    expect(find.byType(LegalPage), findsOneWidget);
    expect(find.text('세대 가계부 이용약관'), findsOneWidget); // 이용약관 탭
    expect(find.text('한눈에 보기'), findsNothing);

    await tester.tap(find.byType(RoundIconButton));
    await tester.settle();
    expect(find.byType(LegalPage), findsNothing);
    expect(find.text('설정'), findsOneWidget);
  });

  testWidgets('logged in: bottom logout button is shown', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = fakeContainer(
      server: await tester.seedServer(provider: AuthProvider.naver),
      themeModeStore: await fakeThemeModeStore(),
    );
    await tester.pumpWidget(app(container));
    await tester.settle();

    expect(find.byType(LogoutButton), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    expect(find.text('네이버'), findsOneWidget); // provider 배지
  });

  testWidgets('기기에서 토큰을 지우지 못하면 로그인 상태로 두고 이유를 알린다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final server = await tester.seedServer(provider: AuthProvider.naver);
    final container = fakeContainer(
      server: server,
      themeModeStore: await fakeThemeModeStore(),
    );
    await tester.pumpWidget(app(container));
    await tester.settle();
    server.tokens.failClear = true;

    await tester.tap(find.text('로그아웃'));
    await tester.settle();

    expect(find.text('로그아웃하지 못했어요. 문제가 생겼어요. 잠시 후 다시 시도해 주세요'), findsOneWidget);
    expect(find.byType(LogoutButton), findsOneWidget);
    expect(container.read(authProvider).value?.provider, AuthProvider.naver);
  });

  // 이전에는 로그아웃 응답을 기다리는 동안 다시 누르면 로그아웃을 또 실행해, 첫 응답을 기다리지 않고 로그아웃됐다.
  testWidgets('로그아웃 응답을 기다리는 동안 다시 눌러도 한 번만 실행한다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final server = await tester.seedServer(provider: AuthProvider.naver);
    final reply = server.faults.hold('POST', '/v1/auth/logout');
    final container = fakeContainer(
      server: server,
      themeModeStore: await fakeThemeModeStore(),
    );
    await tester.pumpWidget(app(container));
    await tester.settle();

    await tester.tap(find.text('로그아웃'));
    await tester.pump();
    await tester.tap(find.text('로그아웃'));
    await tester.pump();
    // 첫 로그아웃이 서버 응답을 기다리는 중이다.
    expect(container.read(authProvider).value?.provider, AuthProvider.naver);

    reply.complete();
    await tester.settle();
    expect(container.read(authProvider).value, isNull);
    expect(server.faults.count('POST', '/v1/auth/logout'), 1);
  });
}
