import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_service_status.freezed.dart';

@freezed
abstract class AppServiceStatus with _$AppServiceStatus {
  /// 공지 제목·내용은 원격 값에 없으면 빈 문자열이다.
  const factory AppServiceStatus({
    required bool available,
    required String noticeTitle,
    required String noticeContent,
  }) = _AppServiceStatus;
}
