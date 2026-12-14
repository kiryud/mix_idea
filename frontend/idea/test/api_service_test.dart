import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'http://test.local';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

/// 가짜 서버(MockClient)로 [body]를 실행한다. 앱 코드의 http.get/post가 이 서버로 간다.
Future<T> _withServer<T>(
  Future<http.Response> Function(http.Request req) handler,
  Future<T> Function() body,
) {
  return http.runWithClient(body, () => MockClient(handler));
}

/// 로그인 요청과 프로필 요청에 답하는 기본 응답
Future<http.Response> _loginHandler(http.Request req) async {
  switch (req.url.path) {
    case '/app/user/login':
      return _json({'accessToken': 'old-access', 'refreshToken': 'refresh-1'});
    case '/app/user/profile':
      return _json({'uid': 'u1', 'name': '학생', 'email': 'a@b.c'});
  }
  return _json({'message': 'not found'}, 404);
}

void main() {
  final api = ApiService();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await api.init();
  });

  setUp(() async {
    await api.setBaseUrl(_base);
    await api.logout();
  });

  group('기본 서버 주소', () {
    const server = 'https://daelim.minq.live/team4';

    Future<SharedPreferences> prefsWith(Map<String, Object> values) {
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    test('저장된 주소가 없으면 배포 서버를 쓴다', () async {
      expect(ApiService.getDefaultBaseUrl(), server);
      expect(await ApiService.loadBaseUrl(await prefsWith({})), server);
    });

    for (final old in ['http://localhost:8080', 'http://10.0.2.2:8080']) {
      test('예전 기본값 $old 은 배포 서버로 바꾸고 로그인 정보를 지운다', () async {
        final prefs = await prefsWith({
          'api_base_url': old,
          'api_user_session': '{}',
        });
        expect(await ApiService.loadBaseUrl(prefs), server);
        expect(prefs.getString('api_base_url'), isNull);
        expect(prefs.getString('api_user_session'), isNull);
      });
    }

    test('직접 입력한 다른 주소와 로그인 정보는 유지한다', () async {
      final prefs = await prefsWith({
        'api_base_url': 'http://192.168.0.5:8080',
        'api_user_session': '{}',
      });
      expect(await ApiService.loadBaseUrl(prefs), 'http://192.168.0.5:8080');
      expect(prefs.getString('api_user_session'), '{}');
    });

    test('한 번 옮긴 뒤 직접 입력한 localhost는 유지한다', () async {
      final prefs = await prefsWith({});
      await ApiService.loadBaseUrl(prefs);
      await prefs.setString('api_base_url', 'http://localhost:8080');
      expect(await ApiService.loadBaseUrl(prefs), 'http://localhost:8080');
    });
  });

  group('로그인', () {
    test('토큰과 프로필을 세션에 저장한다', () async {
      final requests = <http.Request>[];
      await _withServer((req) {
        requests.add(req);
        return _loginHandler(req);
      }, () => api.login(id: 'student01', pw: 'pw'));

      expect(api.isLoggedIn, isTrue);
      expect(api.session!.accessToken, 'old-access');
      expect(api.session!.refreshToken, 'refresh-1');
      expect(api.session!.name, '학생');
      expect(api.session!.email, 'a@b.c');
      expect(api.session!.uid, 'u1');

      final loginReq = requests.firstWhere((r) => r.url.path == '/app/user/login');
      expect(jsonDecode(loginReq.body), {'id': 'student01', 'pw': 'pw'});
      expect(loginReq.headers.containsKey('Authorization'), isFalse);

      final profileReq = requests.firstWhere((r) => r.url.path == '/app/user/profile');
      expect(profileReq.headers['Authorization'], 'Bearer old-access');
    });

    test('프로필 조회가 실패해도 로그인은 되고 이름은 아이디로 채운다', () async {
      await _withServer((req) async {
        if (req.url.path == '/app/user/login') {
          return _json({'accessToken': 'a', 'refreshToken': 'r'});
        }
        return _json({'message': '서버 오류'}, 500);
      }, () => api.login(id: 'student01', pw: 'pw'));

      expect(api.isLoggedIn, isTrue);
      expect(api.session!.name, 'student01');
      expect(api.session!.email, '');
    });

    test('로그아웃하면 세션이 사라진다', () async {
      await _withServer(_loginHandler, () => api.login(id: 'student01', pw: 'pw'));
      await api.logout();
      expect(api.isLoggedIn, isFalse);
      expect(api.session, isNull);
    });
  });

  group('토큰 갱신', () {
    test('401이면 토큰을 갱신하고 원래 요청을 한 번만 다시 보낸다', () async {
      await _withServer(_loginHandler, () => api.login(id: 'student01', pw: 'pw'));

      final categoryAuth = <String?>[];
      var refreshCalls = 0;
      final cats = await _withServer((req) async {
        switch (req.url.path) {
          case '/app/categories':
            categoryAuth.add(req.headers['Authorization']);
            if (req.headers['Authorization'] == 'Bearer old-access') {
              return _json({'message': '만료'}, 401);
            }
            return _json({
              'items': [
                {'id': 'c1', 'name': '동물'},
              ],
            });
          case '/app/user/refresh-token':
            refreshCalls++;
            expect(jsonDecode(req.body), {'refreshToken': 'refresh-1'});
            return _json({'accessToken': 'new-access'});
        }
        return _json({}, 404);
      }, () => api.getCategories());

      expect(cats.single.name, '동물');
      expect(refreshCalls, 1);
      expect(categoryAuth, ['Bearer old-access', 'Bearer new-access']);
      expect(api.session!.accessToken, 'new-access');
      expect(api.session!.refreshToken, 'refresh-1');
    });

    test('갱신에 실패하면 로그아웃되고 401 오류를 던진다', () async {
      await _withServer(_loginHandler, () => api.login(id: 'student01', pw: 'pw'));

      var categoryCalls = 0;
      await expectLater(
        _withServer((req) async {
          if (req.url.path == '/app/categories') {
            categoryCalls++;
            return _json({'message': '만료'}, 401);
          }
          return _json({'message': '리프레시 만료'}, 401);
        }, () => api.getCategories()),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
      expect(categoryCalls, 1);
      expect(api.isLoggedIn, isFalse);
    });
  });

  group('오류 처리', () {
    test('서버 오류 본문의 message와 code를 ApiException에 담는다', () async {
      await expectLater(
        _withServer(
          (req) async => _json({'message': '이미 있는 아이디입니다.', 'code': 1001}, 409),
          () => api.signUp(id: 'a', pw: 'b', email: 'c@d.e', name: 'n', birth: '2000-01-01'),
        ),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 409)
            .having((e) => e.code, 'code', 1001)
            .having((e) => e.message, 'message', '이미 있는 아이디입니다.')),
      );
    });

    test('본문이 JSON이 아니면 HTTP 상태 코드로 문구를 만든다', () async {
      await expectLater(
        _withServer(
          (req) async => http.Response('<html>bad gateway</html>', 502),
          () => api.getCategories(),
        ),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', '요청을 처리하지 못했습니다 (HTTP 502)')),
      );
    });

    test('서버에 연결하지 못하면 statusCode 0', () async {
      await expectLater(
        _withServer(
          (req) async => throw http.ClientException('connection refused'),
          () => api.getCategories(),
        ),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 0)
            .having((e) => e.message, 'message', contains('서버에 연결할 수 없습니다'))),
      );
    });
  });

  group('요청 주소', () {
    test('서버 주소 끝의 / 는 지운다', () async {
      await api.setBaseUrl('  http://example.com///  ');
      expect(api.baseUrl, 'http://example.com');
    });

    test('피드 조회에 정렬과 개수가 붙는다', () async {
      Uri? called;
      final posts = await _withServer((req) async {
        called = req.url;
        return _json({
          'items': [
            {'id': 'p1', 'title': '제목'},
          ],
        });
      }, () => api.getPosts(sort: 'popular', limit: 5));

      expect(called!.path, '/app/posts');
      expect(called!.queryParameters, {'sort': 'popular', 'limit': '5'});
      expect(posts.single.title, '제목');
    });

    test('반응 취소는 kind를 null로 보낸다', () async {
      http.Request? sent;
      await _withServer((req) async {
        sent = req;
        return http.Response('', 204);
      }, () => api.reactPost('p1', null));

      expect(sent!.method, 'PUT');
      expect(sent!.url.path, '/app/posts/p1/reaction');
      expect(jsonDecode(sent!.body), {'kind': null});
    });
  });
}
