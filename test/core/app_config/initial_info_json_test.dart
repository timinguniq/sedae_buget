import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sedae_budget/core/app_config/initial_info_json.dart';
import 'package:sedae_budget/entity/entity.dart';

AppInitialInfo _parse(Map<String, dynamic> json) => initialInfoFromJson(json);

const _androidJson = {
  'releaseVersion': 20,
  'minimumAvailableVersion': 15,
  'link': 'android-store',
};

const _android = AppVersion(
  releaseVersion: 20,
  minimumAvailableVersion: 15,
  link: 'android-store',
);

const _ios = AppVersion(
  releaseVersion: 30,
  minimumAvailableVersion: 25,
  link: 'ios-store',
);

const _maintenance = AppServiceStatus(
  available: false,
  noticeTitle: '점검 중',
  noticeContent: '곧 돌아올게요',
);

/// 원격 설정 `initialInfo` 값(JSON). [serviceStatus]는 서비스 상태 JSON의 키를 덮어쓴다.
Map<String, dynamic> _json({Map<String, dynamic> serviceStatus = const {}}) => {
  'android': _androidJson,
  'ios': {
    'releaseVersion': 30,
    'minimumAvailableVersion': 25,
    'link': 'ios-store',
  },
  'serviceStatus': {
    'available': false,
    'noticeTitle': '점검 중',
    'noticeContent': '곧 돌아올게요',
    'expectedTimeToBeAvailable': '2026-09-24 23:59:59',
    ...serviceStatus,
  },
};

void main() {
  test('initialInfo의 모든 부분을 읽는다', () {
    expect(
      _parse(_json()),
      const AppInitialInfo(
        android: _android,
        ios: _ios,
        serviceStatus: _maintenance,
      ),
    );
  });

  test('서비스 중이면 available을 true로 읽는다', () {
    expect(
      _parse(_json(serviceStatus: {'available': true})).serviceStatus,
      const AppServiceStatus(
        available: true,
        noticeTitle: '점검 중',
        noticeContent: '곧 돌아올게요',
      ),
    );
  });

  // JSON 숫자는 20.0처럼 소수점을 붙여 올 수 있다.
  test('버전 번호는 실수로 와도 정수로 읽는다', () {
    final json = _json()
      ..['android'] = {
        'releaseVersion': 20.0,
        'minimumAvailableVersion': 15.0,
        'link': 'android-store',
      };
    expect(_parse(json).android, _android);
  });

  // 이전에는 점검 예정 시각이 비었거나 형식이 다르면 전체를 버려 점검·강제 업데이트가 모두 사라졌다.
  test('점검 예정 시각은 읽지 않는다 — 비었거나 형식이 달라도 나머지를 읽는다', () {
    for (final expected in ['', '2026/09/24', null]) {
      final info = _parse(
        _json(serviceStatus: {'expectedTimeToBeAvailable': expected}),
      );
      expect(info.serviceStatus, _maintenance);
      expect(info.android, _android);
      expect(info.ios, _ios);
    }
  });

  test('ios 부분이 없으면 iOS 버전만 모르고 android·서비스 상태는 읽는다', () {
    final info = _parse(_json()..remove('ios'));
    expect(info.ios, isNull);
    expect(info.android, _android);
    expect(info.serviceStatus, _maintenance);
  });

  test('버전 부분의 값이 빠졌거나 타입이 다르면 그 플랫폼 버전만 모른다', () {
    final broken = <Map<String, dynamic>>[
      {..._androidJson}..remove('link'),
      {..._androidJson, 'releaseVersion': '20'},
      {..._androidJson, 'minimumAvailableVersion': null},
    ];
    for (final android in broken) {
      final info = _parse(_json()..['android'] = android);
      expect(info.android, isNull, reason: '$android');
      expect(info.ios, _ios);
      expect(info.serviceStatus, _maintenance);
    }
    expect(_parse(_json()..['android'] = 'oops').android, isNull);
  });

  // jsonDecode는 1e400을 Infinity로 읽는다. 이전에는 정수로 바꾸다 예외가 나 값 전체를 버렸다.
  test('버전 번호가 유한하지 않으면 그 플랫폼 버전만 모른다', () {
    final infinity = jsonDecode('1e400');
    for (final field in ['releaseVersion', 'minimumAvailableVersion']) {
      final info = _parse(
        _json()..['android'] = {..._androidJson, field: infinity},
      );
      expect(info.android, isNull, reason: field);
      expect(info.ios, _ios);
      expect(info.serviceStatus, _maintenance);
    }
  });

  test('서비스 상태가 없거나 available이 bool이 아니면 서비스 상태만 모르고 버전은 읽는다', () {
    final infos = [
      _parse(_json()..remove('serviceStatus')),
      _parse(_json()..['serviceStatus'] = []),
      _parse(_json(serviceStatus: {'available': 'false'})),
      _parse(_json()..['serviceStatus'] = {'noticeTitle': '점검 중'}),
    ];
    for (final info in infos) {
      expect(info.serviceStatus, isNull);
      expect(info.android, _android);
      expect(info.ios, _ios);
    }
  });

  // 비어 있으면 안내 화면이 앱 기본 문구를 쓴다.
  test('공지 제목·내용이 없거나 문자열이 아니면 빈 문자열로 읽는다', () {
    final json = _json()
      ..['serviceStatus'] = {'available': false, 'noticeContent': 3};
    expect(
      _parse(json).serviceStatus,
      const AppServiceStatus(
        available: false,
        noticeTitle: '',
        noticeContent: '',
      ),
    );
  });

  test('아무 부분도 없으면 모두 모른다', () {
    expect(_parse({}), const AppInitialInfo());
  });
}
