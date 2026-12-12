import 'dart:io' show HttpException, SocketException;

import 'package:dio/dio.dart';
import 'package:sedae_budget/core/util/logger/custom_logger.dart';
import 'package:sedae_budget/entity/entity.dart';

final _logger = CustomLogger.create(tag: 'api');

/// retrofit 호출([run])을 [Result]로 바꾼다. repository는 서버를 모두 이것으로 부른다.
///
/// 모든 실패가 여기서 [ErrorResult]로 끝나고 repository는 던지지 않는다.
/// - 응답을 못 받음: 연결한 뒤의 시간 초과(요청이 서버에 닿았을 수 있다)면 timeout, 그 밖(연결 시간 초과 포함)은 offline.
/// - 오류 응답: 상태코드로 [FailureReason]을 정하고, 서버 바디 `{code, message}`의 도메인 코드와 문구만 옮긴다
///   (계약 밖 422의 문구는 옮기지 않는다).
///   HTTP 상태·전송 오류 코드와 Dio의 개발자용 문구는 여기서 버린다.
/// - 해석할 수 없는 성공 응답(깨진 JSON·최상위 형태가 다른 JSON·빈 바디·빠진 필드·모르는 값): server.
///
/// 요청이 서버에 반영됐을 수 있는지([ErrorResult.mayHaveApplied])도 여기서만 정한다. 호출부(장부)는 이유로
/// 짐작하지 않고 이 값만 본다.
/// - 반영됐을 수 있다: 연결한 뒤의 시간 초과, 읽을 수 없는 응답(서버는 처리하고 답했다 — Dio가 본문 해석·형 변환에
///   실패한 것 포함). 깨진 JSON 본문은 Dio가 상태코드를 남기지 않아 오류 응답이어도 성공 응답과 구별할 수
///   없으므로, 반영됐을 수 있는 쪽으로 본다.
/// - 반영됐을 수 있다: 연결한 뒤 끊김(요청을 보낸 뒤 응답을 다 받기 전에 연결이 닫히거나 끊겼다). 이유는 offline.
/// - 반영되지 않았다: 연결하지 못함(연결 시간 초과 포함), 서버가 오류로 답함(4xx·5xx).
///
/// [recover]가 실패를 값으로 바꾸면(예: 프로필이 아직 없음) 그 값으로 성공한다. null이면 실패 그대로다.
Future<Result<T>> guardApi<T>(
  Future<T> Function() run, {
  Result<T>? Function(ErrorResult failure)? recover,
}) async {
  try {
    return Result.success(await run());
  } on DioException catch (e) {
    final failure = _failureOf(e);
    return recover?.call(failure) ?? Result.failure(failure);
  } catch (e, s) {
    _logger.e('서버 응답을 해석하지 못했어요', error: e, stackTrace: s);
    return const Result.failure(
      ErrorResult(
        reason: FailureReason.server,
        message: '',
        mayHaveApplied: true,
      ),
    );
  }
}

ErrorResult _failureOf(DioException e) {
  switch (e.type) {
    // 연결 시간 초과는 요청이 서버에 가지 않았으므로 아래 offline이다.
    // 웹은 이것을 구별하지 못해 연결 시간 제한을 두지 않는다(core/http_client/server_connection.dart).
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return const ErrorResult(
        reason: FailureReason.timeout,
        message: '',
        mayHaveApplied: true,
      );
    case DioExceptionType.badResponse:
      final status = e.response?.statusCode;
      final data = e.response?.data;
      final body = data is Map && data['code'] is String ? data : null;
      final message = body?['message'];
      return ErrorResult(
        reason: _reasonOf(status),
        // 422는 계약 밖이라(입력 오류는 400) 사용자에게 보일 문구라는 보장이 없다. invalid로만 두고
        // 문구는 버려, 화면이 앱 문구('입력한 값을 확인해 주세요')를 쓰게 한다(docs/api-contract.md).
        // 문구가 문자열이 아닌 것도(계약 밖) 버린다 — 던지지 않는다.
        message: status == 422 || message is! String ? '' : message,
        code: body?['code'] as String?,
      );
    // 응답은 받았지만 본문을 해석할 수 없다. 연결 문제가 아니라 서버 쪽이다.
    // - 깨진 JSON(FormatException): Dio는 본문을 상태코드 검사보다 먼저 해석하고 이 오류에 응답을 남기지 않아,
    //   오류 응답인지 알 수 없다.
    // - 최상위 형태가 다른 JSON(객체 자리의 목록 등, TypeError): Dio가 성공 응답의 본문을 명세의 형으로 바꾸다 실패한다.
    case DioExceptionType.unknown
        when e.error is FormatException || e.error is TypeError:
      return const ErrorResult(
        reason: FailureReason.server,
        message: '',
        mayHaveApplied: true,
      );
    // 연결한 뒤 끊김: Dio의 IO adapter는 응답 머리를 받기 전에 닫힌 연결을 connectionError(HttpException)로,
    // 보내는 중·받는 중 끊긴 소켓 오류를 그대로 던져 unknown으로 준다. 연결하지 못한 것은
    // connectionError(SocketException)라 아래 default다. 웹은 이것을 구별하지 못해 default다.
    case DioExceptionType.connectionError || DioExceptionType.unknown
        when e.error is HttpException ||
            (e.type == DioExceptionType.unknown && e.error is SocketException):
      return const ErrorResult(
        reason: FailureReason.offline,
        message: '',
        mayHaveApplied: true,
      );
    default:
      return const ErrorResult(reason: FailureReason.offline, message: '');
  }
}

FailureReason _reasonOf(int? status) {
  if (status == null) return FailureReason.unknown;
  if (status >= 500) return FailureReason.server;
  return switch (status) {
    401 => FailureReason.unauthorized,
    403 => FailureReason.forbidden,
    404 => FailureReason.notFound,
    409 => FailureReason.conflict,
    400 || 422 => FailureReason.invalid,
    _ => FailureReason.unknown,
  };
}
