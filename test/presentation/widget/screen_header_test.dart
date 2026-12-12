import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sedae_budget/presentation/presentation.dart';
import 'package:sedae_budget/theme/theme.dart';

/// [initialLocation]에서 시작하는 라우터: '/start'(START), '/page'(머리글), 홈(HOME).
GoRouter _router(String initialLocation) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: '/start',
      builder: (_, _) => const Scaffold(body: Text('START')),
    ),
    GoRoute(
      path: '/page',
      builder: (_, _) => const Scaffold(body: ScreenHeader(title: '머리글')),
    ),
    GoRoute(
      path: RoutePath.budgetHome.path,
      builder: (_, _) => const Scaffold(body: Text('HOME')),
    ),
  ],
);

void main() {
  testWidgets('돌아갈 화면이 없으면(웹에서 주소로 바로 연 경우) 닫기는 홈으로 간다', (t) async {
    final router = _router('/page');
    await t.pumpWidget(MaterialApp.router(routerConfig: router));

    await t.tap(find.byType(ScreenCloseButton));
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('연 화면이 있으면 닫기는 그 화면으로 돌아간다', (t) async {
    final router = _router('/start');
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/page');
    await t.pumpAndSettle();
    expect(find.text('머리글'), findsOneWidget);

    await t.tap(find.byType(ScreenCloseButton));
    await t.pumpAndSettle();

    expect(find.text('START'), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
  });

  group('제목', () {
    /// [header]를 [theme]으로 그리고 제목 Text를 돌려준다.
    Future<Text> pumpTitle(
      WidgetTester t,
      ScreenHeader header, {
      ThemeData? theme,
    }) async {
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: header),
        ),
      );
      return t.widget<Text>(find.text(header.title));
    }

    Color labelNormal(WidgetTester t) =>
        t.element(find.byType(ScreenHeader)).color.label.normal;

    testWidgets('기본은 왼쪽 정렬, 800·20, label.normal 색이다', (t) async {
      final title = await pumpTitle(t, const ScreenHeader(title: '설정'));

      expect(title.textAlign, TextAlign.left);
      expect(title.style!.fontSize, 20);
      expect(title.style!.fontWeight, FontWeight.w800);
      expect(title.style!.color, labelNormal(t));
    });

    testWidgets('centerTitle이면 가운데 정렬이다', (t) async {
      final title = await pumpTitle(
        t,
        const ScreenHeader(title: '카테고리 편집', centerTitle: true),
      );

      expect(title.textAlign, TextAlign.center);
    });

    // 색은 화면이 고른 글꼴의 색이 아니라 언제나 label.normal이다(다크 모드에서도).
    testWidgets('titleStyle을 주면 그 글꼴을 쓰고 색만 label.normal로 바꾼다', (t) async {
      final title = await pumpTitle(
        t,
        const ScreenHeader(
          title: '카테고리 관리',
          titleStyle: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w300,
            color: Color(0xFFFF0000),
          ),
        ),
        theme: ThemeData(brightness: Brightness.dark),
      );

      expect(title.style!.fontSize, 17);
      expect(title.style!.fontWeight, FontWeight.w300);
      expect(title.style!.color, labelNormal(t));
    });
  });
}
