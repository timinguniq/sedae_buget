import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sedae_budget/core/app_config/environment_config.dart';
import 'package:sedae_budget/core/http_client/server_connection.dart';
import 'package:sedae_budget/core/http_client/session.dart';

import '../../helper/stub_server.dart';

/// local 환경에서 서버 대신 답하는 인터셉터. 받은 요청을 기록하고 200으로 답한다.
class _LocalServer extends Interceptor {
  final requests = <RequestOptions>[];

  @override
  void onRequest(RequestOptions o, RequestInterceptorHandler h) {
    requests.add(o);
    h.resolve(Response(requestOptions: o, statusCode: 200, data: {'ok': true}));
  }
}

Dio _connect(
  AppEnvironment env, {
  bool requestLog = false,
  bool web = false,
  _LocalServer? local,
  List<Interceptor> beforeServer = const [],
  String? token,
}) => connectToServer(
  env: env,
  session: Session(MemoryAuthTokenStore(token)),
  localServer: () => local ?? _LocalServer(),
  beforeServer: beforeServer,
  requestLog: requestLog,
  web: web,
);

/// [body]가 print한 줄을 모은다.
Future<List<String>> _printed(Future<void> Function() body) async {
  final lines = <String>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => lines.add(line),
    ),
  );
  return lines;
}

void main() {
  test('환경 이름이 없으면 local(Stub)이다', () {
    expect(AppEnvironment.parse(''), AppEnvironment.local);
    expect(AppEnvironment.parse('dev'), AppEnvironment.dev);
  });

  test('모든 환경을 제 이름으로 읽는다', () {
    for (final e in AppEnvironment.values) {
      expect(AppEnvironment.parse(e.name), e);
    }
  });

  // 이전에는 오류 로그만 남기고 local(Stub)로 떴다. 이름을 잘못 적은 빌드(prod 대신 production)가 Stub으로 나갔다.
  test('모르는 환경 이름이면 시작할 때 멈춘다', () {
    expect(() => AppEnvironment.parse('production'), throwsStateError);
  });

  test('local이면 토큰을 붙인 요청에 서버 대신 local 서버가 답한다', () async {
    final local = _LocalServer();
    final res = await _connect(
      AppEnvironment.local,
      local: local,
      token: 'stub.kakao',
    ).get('/v1/me');
    expect(res.data, {'ok': true});
    expect(local.requests.single.headers['Authorization'], 'Bearer stub.kakao');
  });

  // 테스트의 고장 손잡이 자리다. 이전에는 테스트가 interceptors.length - 1에 끼워, Stub이 마지막이라는 것을 알아야 했다.
  test('beforeServer는 토큰을 붙인 요청을 local 서버 바로 앞에서 받는다', () async {
    final local = _LocalServer();
    final seen = <String?>[];
    final before = InterceptorsWrapper(
      onRequest: (o, h) {
        seen.add(o.headers['Authorization'] as String?);
        expect(local.requests, isEmpty);
        h.next(o);
      },
    );
    await _connect(
      AppEnvironment.local,
      local: local,
      beforeServer: [before],
      token: 't',
    ).get('/v1/me');
    expect(seen, ['Bearer t']);
    expect(local.requests, hasLength(1));
  });

  // 이전에는 경고 로그만 남기고 모든 호출이 네트워크 오류('연결 안 됨')가 됐다.
  test('local이 아닌데 서버 주소가 비었으면 시작할 때 멈춘다', () {
    final unset = AppEnvironment.values.where(
      (e) => e != AppEnvironment.local && e.server.isEmpty,
    );
    for (final env in unset) {
      expect(() => _connect(env), throwsStateError, reason: env.name);
    }
  });

  group('시간 제한', () {
    test('앱은 연결·보내기·받기 모두 15초다', () {
      final o = _connect(AppEnvironment.local).options;
      expect(o.connectTimeout, const Duration(seconds: 15));
      expect(o.sendTimeout, const Duration(seconds: 15));
      expect(o.receiveTimeout, const Duration(seconds: 15));
    });

    // 브라우저는 연결 중인지 응답을 기다리는지 구별하지 못한다. 연결 시간 제한을 두면 서버가 처리했는데
    // 응답만 늦은 것도 연결 시간 초과(요청이 서버에 가지 않음)가 되어, 장부가 다시 읽지 않는다.
    // 웹 어댑터는 연결+받기 시간을 요청 전체의 기한으로 쓴다. 이전에는 연결 제한을 빼면서 그 기한이 30초에서 15초로 줄었다.
    test('웹은 연결 제한을 두지 않고 받기 30초로 전체 기한 30초를 지킨다', () {
      final o = _connect(AppEnvironment.local, web: true).options;
      expect(o.connectTimeout, isNull);
      expect(o.receiveTimeout, const Duration(seconds: 30));
    });

    // web을 넘기지 않으면 kIsWeb을 따른다. VM 테스트에서는 false라 앱의 시간 제한이다.
    test('web을 넘기지 않으면 실행 환경을 따른다(VM은 앱: 연결·받기 15초)', () {
      final o = connectToServer(
        env: AppEnvironment.local,
        session: Session(MemoryAuthTokenStore()),
        localServer: _LocalServer.new,
        requestLog: false,
      ).options;
      expect(o.connectTimeout, const Duration(seconds: 15));
      expect(o.receiveTimeout, const Duration(seconds: 15));
    });
  });

  group('요청 로그', () {
    Future<List<String>> signInLog({required bool requestLog}) =>
        _printed(() async {
          await _connect(AppEnvironment.local, requestLog: requestLog).post(
            '/v1/auth/login',
            data: {'provider': 'kakao', 'idToken': 'secret-id-token'},
          );
        });

    test('켜면 요청 바디까지 남긴다', () async {
      expect(
        (await signInLog(requestLog: true)).join('\n'),
        contains('secret-id-token'),
      );
    });

    // 앱은 release 빌드에서 끈다(로그인 idToken·거래 금액·메모가 기기 로그에 남지 않게). 테스트도 끈다.
    test('끄면 남기지 않는다', () async {
      expect(await signInLog(requestLog: false), isEmpty);
    });
  });
}
