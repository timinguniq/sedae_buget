import 'package:sedae_budget/entity/entity.dart';

/// 원격 설정 `initialInfo` 값(JSON)을 엔티티로 읽는다. 이 JSON 형식은 여기만 안다.
/// 부분(android·ios 버전, 서비스 상태)마다 따로 읽고, 빠졌거나 형식이 다른 부분만 null(모름)로 둔다.
/// 점검 예정 시각(`expectedTimeToBeAvailable`)은 읽지 않는다.
AppInitialInfo initialInfoFromJson(Map<String, dynamic> json) => AppInitialInfo(
  android: _version(json['android']),
  ios: _version(json['ios']),
  serviceStatus: _serviceStatus(json['serviceStatus']),
);

/// 세 값이 모두 맞아야 읽는다. 버전 번호가 유한하지 않으면(1e400 → Infinity) 맞지 않는 것으로 본다.
AppVersion? _version(Object? json) => switch (json) {
  {
    'releaseVersion': final num release,
    'minimumAvailableVersion': final num minimum,
    'link': final String link,
  }
      when release.isFinite && minimum.isFinite =>
    AppVersion(
      releaseVersion: release.toInt(),
      minimumAvailableVersion: minimum.toInt(),
      link: link,
    ),
  _ => null,
};

/// `available`(bool)이 있어야 읽는다. 공지 제목·내용은 없거나 문자열이 아니면 빈 문자열이다.
AppServiceStatus? _serviceStatus(Object? json) {
  if (json is! Map) return null;
  final available = json['available'];
  if (available is! bool) return null;
  return AppServiceStatus(
    available: available,
    noticeTitle: _text(json['noticeTitle']),
    noticeContent: _text(json['noticeContent']),
  );
}

String _text(Object? value) => value is String ? value : '';
