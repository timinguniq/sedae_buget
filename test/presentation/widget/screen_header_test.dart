import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sedae_budget/presentation/presentation.dart';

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
}
