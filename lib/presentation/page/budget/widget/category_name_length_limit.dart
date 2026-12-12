import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:sedae_budget/entity/entity.dart';

/// 사용자 카테고리 이름 칸의 길이 제한. [LengthLimitingTextInputFormatter]가 플랫폼 기본 방식으로 막는 것과 같고, 글자 수만
/// [CategoryName]으로 센다(앞뒤 공백은 세지 않는다). 넘치는 입력(붙여넣기 포함)은 [CategoryName.fittingPrefix]까지 남긴다.
class CategoryNameLengthLimit extends TextInputFormatter {
  const CategoryNameLengthLimit();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (CategoryName.fits(newValue.text)) return newValue;
    final full = CategoryName.countOf(oldValue.text) == CategoryName.maxLength;
    switch (LengthLimitingTextInputFormatter.getDefaultMaxLengthEnforcement()) {
      case MaxLengthEnforcement.none:
        return newValue;
      case MaxLengthEnforcement.enforced:
        // 꽉 찬 칸에 더 넣으면 그 전 값을 둔다(자르면 가운데 넣은 글자가 끝 글자를 밀어낸다).
        if (full && oldValue.selection.isCollapsed) return oldValue;
      case MaxLengthEnforcement.truncateAfterCompositionEnds:
        if (full && !oldValue.composing.isValid) return oldValue;
        // 조합 중(한글 등)인 값은 넘쳐도 받고 조합이 끝나면 자른다. 조합 중에 막으면 다음 자음이 받침으로 붙는다.
        if (newValue.composing.isValid) return newValue;
    }
    return _truncate(newValue);
  }

  /// [value]를 [CategoryName.fittingPrefix]로 자른다. 선택·조합 범위는 잘린 글 안으로 줄인다
  /// ([LengthLimitingTextInputFormatter.truncate]와 같다).
  static TextEditingValue _truncate(TextEditingValue value) {
    final text = CategoryName.fittingPrefix(value.text);
    final composing = value.composing;
    return TextEditingValue(
      text: text,
      selection: value.selection.copyWith(
        baseOffset: math.min(value.selection.start, text.length),
        extentOffset: math.min(value.selection.end, text.length),
      ),
      composing: !composing.isCollapsed && text.length > composing.start
          ? TextRange(
              start: composing.start,
              end: math.min(composing.end, text.length),
            )
          : TextRange.empty,
    );
  }
}
