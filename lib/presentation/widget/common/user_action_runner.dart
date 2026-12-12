import 'package:flutter/material.dart';
import 'package:sedae_budget/entity/entity.dart';
import 'package:sedae_budget/presentation/widget/common/failure_message.dart';

/// 화면이 사용자 동작(저장·삭제·로그인·로그아웃)을 실행하는 유일한 방법.
///
/// 누르면 한 번만 보낸다: 응답을 기다리는 동안([busy]) 다시 누른 것은(다시 그리기 전에 두 번 눌린 것도) 무시한다.
/// 응답이 왔을 때 화면이 닫혔으면 아무것도 하지 않는다. 실패면 [failureMessage] 문구를 스낵바로 보여주고,
/// 성공이면 화면의 다음 단계를 부른다.
mixin UserActionRunner<W extends StatefulWidget> on State<W> {
  bool _busy = false;

  /// 응답을 기다리는 중이면 true. 그동안 버튼을 꺼 두는 화면이 읽는다.
  bool get busy => _busy;

  /// [send]로 [action]을 보낸다. 성공하면 받은 값으로 [onSuccess]를 부른다.
  /// 실패 문구는 스낵바로 보여주고, [onFailure]를 주면 스낵바 대신 그것이 받는다(문구를 화면 안에 보일 때).
  Future<void> runAction<T>(
    UserAction action,
    Future<Result<T>> Function() send, {
    void Function(T data)? onSuccess,
    void Function(String message)? onFailure,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await send();
    if (!mounted) return;
    setState(() => _busy = false);
    final error = res.failureOrNull;
    if (error == null) {
      onSuccess?.call((res as Success<T>).data);
      return;
    }
    final message = failureMessage(action, error);
    if (onFailure != null) {
      onFailure(message);
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
