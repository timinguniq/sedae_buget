import 'package:flutter_test/flutter_test.dart';
import 'package:sedae_budget/entity/entity.dart';
import 'package:sedae_budget/presentation/page/budget/ledger.view_model.dart';
import 'package:sedae_budget/presentation/page/login/login.view_model.dart';

import '../../helper/fakes.dart';

const _pet = CustomCategory(id: 'c1', name: '반려식물', base: BudgetCategory.etc);

final _now = DateTime.now();
final _thisMonth = DateTime(_now.year, _now.month, 1);

Transaction _expense(int amount) => Transaction.create(
  amount: amount,
  base: BudgetCategory.groceries,
  date: _thisMonth,
  type: TransactionType.expense,
);

/// kakao로 로그인해 [categories]·[transactions]를 심은 서버.
Future<StubServer> _server({
  List<CustomCategory> categories = const [],
  List<Transaction> transactions = const [],
}) async {
  final server = StubServer();
  await server.seed(categories: categories, transactions: transactions);
  return server;
}

/// 서버에 저장된 이달 거래.
Future<List<Transaction>> _saved(StubServer server) async =>
    (await server.transactions.getRange(
      YearMonth.of(_thisMonth).start,
      YearMonth.of(_thisMonth).end,
    )).unwrap();

/// 서버가 받은 거래 조회 수(이달·추이 모두).
int _reads(StubServer server) => server.faults.count('GET', '/v1/transactions');

void main() {
  test('보고 있는 달은 2020년 1월에서 더 앞으로 가지 않는다', () {
    final c = fakeContainer();
    final months = c.read(selectedMonthProvider.notifier);
    for (var i = 0; i < 12 * 20; i++) {
      months.prev();
    }
    expect(c.read(selectedMonthProvider), YearMonth.earliest);
    expect(months.canGoPrevious, isFalse);
  });

  test('거래를 추가하면 최근 6개월 추이에도 반영된다', () async {
    final c = fakeContainer(server: await _server());
    expect((await c.read(selfTrendProvider.future)).last.expense, 0);

    final res = await c
        .read(monthlyTransactionsProvider.notifier)
        .save(TransactionDraft.create(_thisMonth).withAmount(7000));
    expect(res.failureOrNull, isNull);

    expect(
      (await c.read(monthlyTransactionsProvider.future)).single.amount,
      7000,
    );
    expect((await c.read(selfTrendProvider.future)).last.expense, 7000);
  });

  // 거래를 저장할 때 사용자 카테고리 목록을 아직 읽지 않았어도, 다 읽은 목록으로 판정한다.
  test('저장은 불러온 사용자 카테고리 목록으로 카테고리를 맞춘다', () async {
    final server = await _server(categories: const [_pet]);
    final c = fakeContainer(server: server);

    await c
        .read(monthlyTransactionsProvider.notifier)
        .save(
          TransactionDraft.create(_thisMonth).withAmount(1000).pickCustom(_pet),
        );

    final saved = (await _saved(server)).single;
    expect(saved.customCategoryId, _pet.id);
    expect(saved.base, BudgetCategory.etc);
  });

  // 목록을 못 읽었다고 거래 저장까지 막지 않는다. 지워졌는지 판정할 수 없으니 고른 그대로 둔다.
  test('사용자 카테고리 목록을 못 읽어도 고른 그대로 저장한다', () async {
    final server = await _server(categories: const [_pet]);
    server.faults.fail('GET', '/v1/categories');
    final c = fakeContainer(server: server);

    final res = await c
        .read(monthlyTransactionsProvider.notifier)
        .save(
          TransactionDraft.create(_thisMonth).withAmount(1000).pickCustom(_pet),
        );

    expect(res.failureOrNull, isNull);
    expect((await _saved(server)).single.customCategoryId, _pet.id);
  });

  test('사용자 카테고리 목록을 읽기 전이나 못 읽었으면 카탈로그는 모름이다', () async {
    final server = await _server(categories: const [_pet]);
    server.faults.fail('GET', '/v1/categories');
    final c = fakeContainer(server: server);

    expect(c.read(categoryCatalogProvider).isComplete, isFalse);
    await expectLater(
      c.read(customCategoriesProvider.future),
      throwsA(anything),
    );
    expect(c.read(categoryCatalogProvider).isComplete, isFalse);
  });

  test('사용자 카테고리 목록을 읽으면 카탈로그는 그 목록이다', () async {
    final c = fakeContainer(server: await _server(categories: const [_pet]));
    await c.read(customCategoriesProvider.future);

    final catalog = c.read(categoryCatalogProvider);
    expect(catalog.isComplete, isTrue);
    expect(catalog.customs, [_pet]);
  });

  // 다시 읽기가 실패했다고 보이던 사용자 카테고리 이름이 기본 분류 이름으로 바뀌지 않는다.
  test('사용자 카테고리 목록을 다시 읽다 실패해도 카탈로그는 앞서 읽은 목록이다', () async {
    final server = await _server(categories: const [_pet]);
    final c = fakeContainer(server: server);
    final sub = c.listen(categoryCatalogProvider, (_, _) {});
    await c.read(customCategoriesProvider.future);

    server.faults.fail('GET', '/v1/categories');
    c.invalidate(customCategoriesProvider);
    await expectLater(
      c.read(customCategoriesProvider.future),
      throwsA(anything),
    );

    expect(sub.read().customs, [_pet]);
  });

  test('새 거래 초안은 보고 있는 달에 적는다', () {
    final c = fakeContainer();
    c.read(selectedMonthProvider.notifier).prev();

    final draft = c.read(monthlyTransactionsProvider.notifier).newDraft();
    expect(YearMonth.of(draft.date), c.read(selectedMonthProvider));
    expect(draft.isEdit, isFalse);
  });

  test('거래를 고치는 초안은 지금 아는 사용자 카테고리로 판정한다', () async {
    final c = fakeContainer(server: await _server(categories: const [_pet]));
    await c.read(customCategoriesProvider.future);
    final tx = Transaction.create(
      amount: 1000,
      base: BudgetCategory.groceries,
      date: _thisMonth,
      type: TransactionType.expense,
      customCategoryId: _pet.id,
    );

    final draft = c.read(monthlyTransactionsProvider.notifier).editDraft(tx);
    expect(draft.base, BudgetCategory.etc); // 사용자 카테고리의 지금 상위 분류
    expect(draft.customCategoryId, _pet.id);
  });

  // Stub 서버가 사용자마다 데이터를 따로 둔다(계약). 장부는 세션이 바뀌면 새 사용자로 다시 읽어야 한다.
  test('다른 사용자로 다시 로그인하면 이전 사용자의 장부가 남지 않는다', () async {
    final c = fakeContainer(
      server: await _server(
        categories: const [_pet],
        transactions: [_expense(1111)],
      ),
    );
    expect(
      (await c.read(monthlyTransactionsProvider.future)).single.amount,
      1111,
    );
    expect((await c.read(selfTrendProvider.future)).last.expense, 1111);
    expect(await c.read(customCategoriesProvider.future), const [_pet]);

    await c.read(authProvider.notifier).signOut();
    await c.read(authProvider.notifier).signIn(AuthProvider.google);

    expect(await c.read(monthlyTransactionsProvider.future), isEmpty);
    expect((await c.read(selfTrendProvider.future)).last.expense, 0);
    expect(await c.read(customCategoriesProvider.future), isEmpty);
  });

  test('로그아웃하면 서버를 부르지 않고 비어 있다', () async {
    final server = await _server(transactions: [_expense(1000)]);
    final c = fakeContainer(server: server);
    expect(await c.read(monthlyTransactionsProvider.future), hasLength(1));

    await c.read(authProvider.notifier).signOut();
    final reads = _reads(server);

    expect(await c.read(monthlyTransactionsProvider.future), isEmpty);
    expect(_reads(server), reads);
  });

  // 서버는 카테고리를 지우면 그 거래를 기본 분류로 되돌리고, 상위 분류를 바꾸면 거래를 옮긴다.
  test('사용자 카테고리를 지우면 이달 거래를 다시 읽는다', () async {
    final server = await _server(categories: const [_pet]);
    final c = fakeContainer(server: server);
    await c.read(monthlyTransactionsProvider.future);
    final reads = _reads(server);

    await c.read(customCategoriesProvider.notifier).remove(_pet);
    await c.read(monthlyTransactionsProvider.future);

    expect(_reads(server), reads + 1);
    expect(await c.read(customCategoriesProvider.future), isEmpty);
  });

  test('사용자 카테고리의 상위 분류를 바꾸면 이달 거래를 다시 읽는다', () async {
    final server = await _server(categories: const [_pet]);
    final c = fakeContainer(server: server);
    await c.read(monthlyTransactionsProvider.future);
    final reads = _reads(server);

    await c
        .read(customCategoriesProvider.notifier)
        .save(CategoryDraft.edit(_pet).pickBase(BudgetCategory.recreation));
    await c.read(monthlyTransactionsProvider.future);

    expect(_reads(server), reads + 1);
  });

  // 서버는 저장했는데 응답이 시간 초과로 사라지면 사용자는 다시 누른다. 같은 카테고리여야 한다.
  test('응답을 잃은 카테고리 추가를 다시 저장해도 카테고리는 하나다', () async {
    final server = await _server();
    server.faults.loseResponse('PUT', '/v1/categories');
    final c = fakeContainer(server: server);
    final notifier = c.read(customCategoriesProvider.notifier);
    final draft = CategoryDraft.create().withName('반려식물');

    final first = await notifier.save(draft);
    final retry = await notifier.save(draft);

    expect(first.failureOrNull?.reason, FailureReason.timeout);
    expect(retry.failureOrNull, isNull);
    expect((await server.categories.getAll()).unwrap().map((e) => e.name), [
      '반려식물',
    ]);
    expect((await c.read(customCategoriesProvider.future)).map((e) => e.name), [
      '반려식물',
    ]);
  });

  // 서버는 지웠는데 응답이 시간 초과로 사라지면, 장부가 지운 거래를 계속 보여줬다(그 거래를 저장하면 되살아났다).
  test('응답을 잃은 거래 삭제 뒤에도 장부는 서버와 같다', () async {
    final server = await _server(transactions: [_expense(1000)]);
    server.faults.loseResponse('DELETE', '/v1/transactions');
    final c = fakeContainer(server: server);
    final shown = (await c.read(monthlyTransactionsProvider.future)).single;

    final res = await c
        .read(monthlyTransactionsProvider.notifier)
        .delete(shown);

    expect(res.failureOrNull?.reason, FailureReason.timeout);
    expect(await c.read(monthlyTransactionsProvider.future), isEmpty);
  });

  // 서버는 저장했는데 응답을 읽지 못하면(필수 필드가 빠진 2xx) 실패로 알린다. 이전에는 장부가 이것을
  // 서버가 거절한 것으로 보고 다시 읽지 않아, 저장한 거래가 달이나 세션이 바뀔 때까지 보이지 않았다.
  test('응답을 읽지 못한 거래 저장은 실패지만 장부는 저장된 거래를 보여준다', () async {
    final server = await _server();
    server.faults.garbleResponse('PUT', '/v1/transactions');
    final c = fakeContainer(server: server);
    expect(await c.read(monthlyTransactionsProvider.future), isEmpty);

    final res = await c
        .read(monthlyTransactionsProvider.notifier)
        .save(TransactionDraft.create(_thisMonth).withAmount(7000));

    expect(res.failureOrNull?.reason, FailureReason.server);
    expect((await _saved(server)).single.amount, 7000);
    expect(
      (await c.read(monthlyTransactionsProvider.future)).single.amount,
      7000,
    );
  });

  test('응답을 읽지 못한 사용자 카테고리 저장은 실패지만 목록은 저장된 카테고리를 보여준다', () async {
    final server = await _server();
    server.faults.garbleResponse('PUT', '/v1/categories');
    final c = fakeContainer(server: server);
    expect(await c.read(customCategoriesProvider.future), isEmpty);

    final res = await c
        .read(customCategoriesProvider.notifier)
        .save(CategoryDraft.create().withName('반려식물'));

    expect(res.failureOrNull?.reason, FailureReason.server);
    expect((await c.read(customCategoriesProvider.future)).map((e) => e.name), [
      '반려식물',
    ]);
  });

  test('응답을 잃은 사용자 카테고리 삭제 뒤에도 목록은 서버와 같다', () async {
    final server = await _server(categories: const [_pet]);
    server.faults.loseResponse('DELETE', '/v1/categories');
    final c = fakeContainer(server: server);
    await c.read(customCategoriesProvider.future);

    final res = await c.read(customCategoriesProvider.notifier).remove(_pet);

    expect(res.failureOrNull?.reason, FailureReason.timeout);
    expect(await c.read(customCategoriesProvider.future), isEmpty);
  });

  // 연결이 안 돼 요청이 서버에 가지 않았으면 바뀐 것이 없다. 다시 읽으면 뒤 화면까지 실패로 바뀐다.
  test('저장이 실패하면 다시 읽지 않는다', () async {
    final server = await _server(categories: const [_pet]);
    server.faults.fail('DELETE', '/v1/categories');
    final c = fakeContainer(server: server);
    await c.read(monthlyTransactionsProvider.future);
    final reads = _reads(server);

    final res = await c.read(customCategoriesProvider.notifier).remove(_pet);
    await c.read(monthlyTransactionsProvider.future);

    expect(res.failureOrNull, isNotNull);
    expect(_reads(server), reads);
  });
}
