import 'package:flutter/material.dart';
import 'package:sedae_budget/presentation/route/close_screen.dart';
import 'package:sedae_budget/theme/theme.dart';

/// push로 연 화면의 닫기 버튼: 원형 ‹ 또는 ✕. 누르면 [CloseScreen.popOrHome]으로 닫는다.
/// 머리글 배치가 [ScreenHeader]와 다른 화면(카테고리 분석·거래 입력)은 이 버튼만 쓴다.
class ScreenCloseButton extends StatelessWidget {
  const ScreenCloseButton({super.key, this.icon = Icons.chevron_left});

  /// ‹(돌아가기) 또는 ✕(입력·편집 닫기).
  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      RoundIconButton(icon: icon, onTap: context.popOrHome);
}

/// push로 연 화면의 머리글: [ScreenCloseButton] + 12 + 제목(+ 오른쪽 자리).
/// 화면은 제목·아이콘·제목 정렬·오른쪽 위젯만 고르고, 닫는 방법은 고르지 않는다.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.icon = Icons.chevron_left,
    this.closeKey,
    this.titleStyle,
    this.centerTitle = false,
    this.trailing,
    this.bottom = 16,
  });

  final String title;
  final IconData icon;

  /// 닫기 버튼의 key(화면 테스트가 찾는 자리).
  final Key? closeKey;

  /// 제목 글꼴. 없으면 800·20(설정·프로필 수정·약관). 색은 언제나 label.normal이다.
  final TextStyle? titleStyle;

  /// true면 제목을 닫기 버튼과 [trailing] 사이 가운데에 둔다.
  final bool centerTitle;

  /// 제목 오른쪽 자리(예: 카테고리 편집의 '완료').
  final Widget? trailing;

  /// 머리글 아래 여백.
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 4, 22, bottom),
      child: Row(
        children: [
          ScreenCloseButton(key: closeKey, icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              textAlign: centerTitle ? TextAlign.center : TextAlign.left,
              style:
                  (titleStyle ?? context.typo.pageTitle.copyWith(fontSize: 20))
                      .copyWith(color: context.color.label.normal),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
