import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sedae_budget/presentation/page/budget/widget/category_name_length_limit.dart';

const _limit = CategoryNameLengthLimit();
final _nine = '가' * 9;

/// 커서가 끝에 있는 [text]. [composing]은 조합 중(한글 등)인 범위.
TextEditingValue _typed(String text, {TextRange composing = TextRange.empty}) =>
    TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
      composing: composing,
    );

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  // 입력 제한은 LengthLimitingTextInputFormatter와 같게 막고, 글자 수만 CategoryName으로 센다.
  // 이전에는 넘치는 입력을 통째로 거절해 붙여넣기가 아무것도 넣지 않았다.
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('${platform.name}: 10자가 넘는 이름을 붙여 넣으면 앞 10자만 남긴다', () {
      debugDefaultTargetPlatformOverride = platform;

      expect(
        _limit.formatEditUpdate(_typed(''), _typed('가나다라마바사아자차카타')),
        _typed('가나다라마바사아자차'),
      );
      // 앞 공백은 글자 수에 넣지 않으므로 공백 뒤로 10자가 들어간다.
      expect(
        _limit.formatEditUpdate(_typed(''), _typed('  가나다라마바사아자차카타')),
        _typed('  가나다라마바사아자차'),
      );
    });

    // 꽉 찼는지도 보이는 글자로, 앞뒤 공백을 떼고 센다. UTF-16이나 공백까지 세면 꽉 찬 이름으로 보고 지우기를 막는다.
    test('${platform.name}: 이모지·앞 공백이 있는 꽉 찬 이름에서도 지울 수 있다', () {
      debugDefaultTargetPlatformOverride = platform;

      expect(
        _limit.formatEditUpdate(_typed('🐶' * 10), _typed('🐶' * 9)),
        _typed('🐶' * 9),
      );
      expect(
        _limit.formatEditUpdate(_typed('  ${'가' * 10}'), _typed('  $_nine')),
        _typed('  $_nine'),
      );
    });

    // 이모지 5개(UTF-16로 10)는 꽉 차지 않았으므로, 넘치는 붙여넣기도 통째로 거절하지 않고 10자까지 남긴다.
    test('${platform.name}: 이모지 5개 이름에 붙여 넣으면 앞 10자만 남긴다', () {
      debugDefaultTargetPlatformOverride = platform;

      expect(
        _limit.formatEditUpdate(_typed('🐶' * 5), _typed('${'🐶' * 5}가나다라마바사')),
        _typed('${'🐶' * 5}가나다라마'),
      );
    });
  }

  // Android는 조합을 IME가 맡으므로 조합 중이어도 넘치면 바로 자른다(Flutter 기본).
  group('Android', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

    // 고른 글자를 바꾸는 입력은 꽉 찬 칸에서도 받고 10자로 자른다(LengthLimitingTextInputFormatter와 같다).
    test('꽉 찬 이름에서 고른 글자 위에 더 긴 글을 붙여 넣으면 앞 10자만 남긴다', () {
      const full = TextEditingValue(
        text: '가나다라마바사아자차',
        selection: TextSelection(baseOffset: 0, extentOffset: 1), // '가'를 고른다
      );
      const pasted = TextEditingValue(
        text: 'XY나다라마바사아자차',
        selection: TextSelection.collapsed(offset: 2),
      );

      expect(
        _limit.formatEditUpdate(full, pasted),
        const TextEditingValue(
          text: 'XY나다라마바사아자',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
    });

    // 이전에는 넘친 값에서 지우는 입력도 그 전 값으로 되돌려 지울 수 없었다.
    test('이미 넘친 이름에서도 지울 수 있다', () {
      // 11자로 지운 뒤 10자로 자른다.
      expect(
        _limit.formatEditUpdate(_typed('가' * 12), _typed('가' * 11)),
        _typed('가' * 10),
      );
      // 꽉 찬 이름에서도 지운다.
      expect(
        _limit.formatEditUpdate(_typed('가' * 10), _typed('가' * 9)),
        _typed('가' * 9),
      );
    });

    // 꽉 찬 칸에 끼워 넣은 글자가 끝 글자를 밀어내지 않는다(LengthLimitingTextInputFormatter와 같다).
    test('꽉 찬 이름 가운데에 글자를 넣으면 받지 않는다', () {
      final full = _typed('가나다라마바사아자차');
      const inserted = TextEditingValue(
        text: '가나다라마X바사아자차',
        selection: TextSelection.collapsed(offset: 6),
      );

      expect(_limit.formatEditUpdate(full, inserted), full);
    });

    test('조합 중이어도 넘치면 바로 자르고, 조합 범위도 잘린 글 안으로 줄인다', () {
      expect(
        _limit.formatEditUpdate(
          _typed(_nine),
          _typed('$_nineにほ', composing: const TextRange(start: 9, end: 11)),
        ),
        _typed('$_nineに', composing: const TextRange(start: 9, end: 10)),
      );
      // 조합 범위가 모두 잘려 나가면 조합도 없앤다.
      expect(
        _limit.formatEditUpdate(
          _typed(_nine),
          _typed('$_nine가나', composing: const TextRange(start: 10, end: 11)),
        ),
        _typed('$_nine가'),
      );
    });
  });

  // iOS·macOS·웹은 조합(한글 등)이 끝난 뒤에 자른다(Flutter 기본). 이전에는 10자째를 조합하는 중에 친 다음 글자를
  // 거절해, 그 자음이 10자째의 받침으로 붙었다.
  group('iOS', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    test('조합 중에는 넘쳐도 받고, 조합이 끝나면 10자로 자른다', () {
      // 10자째 조합 중에 'ㅏ'를 쳐서 '간' → '가나'.
      final overflowing = _typed(
        '$_nine가나',
        composing: const TextRange(start: 10, end: 11),
      );
      expect(
        _limit.formatEditUpdate(
          _typed('$_nine간', composing: const TextRange(start: 9, end: 10)),
          overflowing,
        ),
        overflowing,
      );

      // 조합이 끝났다.
      expect(
        _limit.formatEditUpdate(overflowing, _typed('$_nine가나')),
        _typed('$_nine가'),
      );
    });

    test('꽉 찬 칸에서는 새 조합을 시작하지 않는다', () {
      final full = _typed('$_nine가');

      expect(
        _limit.formatEditUpdate(
          full,
          _typed('$_nine가ㄴ', composing: const TextRange(start: 10, end: 11)),
        ),
        full,
      );
    });
  });
}
