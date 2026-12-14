import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/models/models.dart';
import 'package:idea/services/api_service.dart';
import 'package:idea/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 저장 API를 흉내 내는 서버. 로그인한 아이디별로 기록을 따로 둔다.
class _Server {
  bool hasApi = true;
  int? failWith;
  String user = '';
  final Map<String, List<Map<String, dynamic>>> saved = {};
  List<Map<String, dynamic>> get mine => saved.putIfAbsent(user, () => []);

  Future<http.Response> handle(http.Request req) async {
    http.Response json(int status, Object body) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
    final path = req.url.path;
    if (path == '/app/user/login') {
      user = jsonDecode(req.body)['id'] as String;
      return json(200, {'accessToken': 'a', 'refreshToken': 'r'});
    }
    if (path == '/app/categories') {
      return json(200, {'items': [{'id': 'c1', 'name': '동물', 'wordCount': 100}]});
    }
    if (path == '/app/words/draw') {
      return json(200, {'words': [for (final w in ['가', '나', '다']) {'id': w, 'text': w, 'locked': false}]});
    }
    if (path == '/app/ideas') {
      return json(201, {'idea': {'id': 'made', 'title': '만든 것', 'content': '내용', 'words': [], 'source': 'gemini'}});
    }
    if (!path.startsWith('/app/saved-ideas') || !hasApi) return json(404, {'code': 1102, 'message': '없음'});
    if (failWith != null) return json(failWith!, {'message': '서버 고장'});
    if (req.method == 'GET') return json(200, {'items': mine});
    if (req.method == 'DELETE') {
      mine.removeWhere((s) => s['idea']['id'] == req.url.pathSegments.last);
      return http.Response('', 204);
    }
    final body = jsonDecode(req.body);
    if (body['ideaId'] == 'missing') return json(404, {'code': 1102, 'message': '없는 아이디어'});
    final row = {
      'idea': {
        'id': body['ideaId'],
        'categoryId': 'c1',
        'title': '서버 ${body['ideaId']}',
        'content': '내용',
        'words': [for (final w in ['가', '나', '다']) {'id': w, 'text': w}],
        'source': 'gemini',
      },
      'categoryName': '동물',
      'tiers': body['tiers'],
      'guide': null,
      'savedAt': '2026-12-14T00:00:00Z',
    };
    mine.insert(0, row);
    return json(201, {'saved': row, 'created': true});
  }
}

IdeaItem _idea(String id) => IdeaItem(
      id: id,
      categoryId: 'c1',
      categoryName: '동물',
      title: '앱 $id',
      content: '내용',
      words: [
        WordItem(id: '가', text: '가'),
        WordItem(id: '나', text: '나', tier: Tier.mystic),
        WordItem(id: '다', text: '다', tier: Tier.epic),
      ],
      grade: Tier.mystic,
      createdAt: DateTime(2026, 12, 1),
    );

void main() {
  final storage = StorageService();
  late _Server server;

  Future<T> online<T>(Future<T> Function() body) => http.runWithClient(body, () => MockClient(server.handle));
  Future<void> login(String id) => online(() => ApiService().login(id: id, pw: 'pw'));
  Future<int> onDevice() async =>
      ((await SharedPreferences.getInstance()).getStringList('saved_idea_records') ?? []).length;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    await ApiService().setBaseUrl('http://test.local');
    await ApiService().logout();
    for (final r in [...storage.records]) {
      await storage.remove(r.id);
    }
  });
  tearDown(() => ApiService().logout());

  test('로그인하지 않으면 서버를 부르지 않고 기기에 저장한다', () async {
    expect(await online(() => storage.save(_idea('i1'))), SavedTo.device);
    expect(await onDevice(), 1);
    expect(server.saved, isEmpty);
  });

  test('로그인하면 서버에만 저장하고 다시 읽어도 등급이 그대로다', () async {
    await login('u1');
    expect(await online(() => storage.save(_idea('i1'))), SavedTo.server);
    expect(server.mine.length, 1);
    expect(await onDevice(), 0);

    await online(storage.refresh);
    expect(storage.isSaved('i1'), isTrue);
    expect(storage.records.single.idea.words.map((w) => w.tier), [Tier.rare, Tier.mystic, Tier.epic]);
    expect(storage.records.single.idea.grade, Tier.mystic);
  });

  test('다른 계정이나 로그아웃 상태에서는 앞 사람의 서버 기록이 보이지 않는다', () async {
    await login('u2');
    await online(() => storage.save(_idea('i1')));
    await online(storage.refresh);
    expect(storage.records, hasLength(1));
    await ApiService().logout();
    expect(storage.records, isEmpty);
    await login('u3');
    expect(storage.records, isEmpty);
    await online(storage.refresh);
    expect(storage.records, isEmpty);
  });

  test('서버 저장이 실패하면 오류를 내고 기기에도 저장하지 않는다', () async {
    await login('u4');
    server.failWith = 500;
    await expectLater(online(() => storage.save(_idea('i1'))), throwsA(isA<ApiException>()));
    server.failWith = null;
    await expectLater(online(() => storage.save(_idea('missing'))), throwsA(isA<ApiException>()));
    expect(storage.isSaved('i1'), isFalse);
    expect(await onDevice(), 0);
  });

  test('저장 API가 없는 서버면 예전처럼 기기에 저장하고 지울 수 있다', () async {
    server.hasApi = false;
    await login('u5');
    expect(await online(() => storage.save(_idea('i1'))), SavedTo.deviceNoServerApi);
    expect(storage.usesServer, isFalse);
    expect(storage.isSaved('i1'), isTrue);
    expect(storage.records, hasLength(1));
    await online(() => storage.remove('i1'));
    expect(storage.records, isEmpty);
  });

  test('앱에서 만든 예시 아이디어는 로그인해도 기기에 저장한다', () async {
    await login('u6');
    expect(await online(() => storage.save(_idea('local_1'))), SavedTo.deviceLocalIdea);
    expect(server.mine, isEmpty);
  });

  test('삭제는 서버에서 먼저 하고 실패하면 목록에 남긴다', () async {
    await login('u7');
    await online(() => storage.save(_idea('i1')));
    await online(storage.refresh);
    server.failWith = 500;
    await expectLater(online(() => storage.remove('i1')), throwsA(isA<ApiException>()));
    expect(storage.records, hasLength(1));
    server.failWith = null;
    await online(() => storage.remove('i1'));
    expect(storage.records, isEmpty);
    expect(server.mine, isEmpty);
  });

  testWidgets('기록 화면은 서버 기록과 기기 기록을 구분하고 오류가 나면 다시 시도할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await storage.save(_idea('old')); // 로그인 전 기기에 저장한 기록
    await login('u8');
    await online(() => ApiService().saveIdea('i1', []));
    server.failWith = 500;
    await online(() async {
      await tester.pumpWidget(const MaterialApp(home: LogPage()));
      await tester.pumpAndSettle();
      expect(find.textContaining('서버 기록을 불러오지 못했어요'), findsOneWidget);

      server.failWith = null;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text('저장한 아이디어 2개'), findsOneWidget);
      expect(find.textContaining('이 기기에만 있음'), findsOneWidget);
      expect(find.textContaining('서버 기록을 불러오지 못했어요'), findsNothing);
    });
  });

  testWidgets('홈에서 저장이 실패하면 오류를 보여 주고 다시 누르면 서버에 저장된다', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await login('u9');
    await online(() async {
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '동물'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('단어 뽑기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('아이디어 만들기'));
      await tester.pumpAndSettle();

      server.failWith = 500;
      await tester.tap(find.text('아이디어 저장'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('저장하지 못했어요'), findsOneWidget);
      expect(find.text('저장됨'), findsNothing);

      server.failWith = null;
      await tester.tap(find.text('아이디어 저장'));
      await tester.pumpAndSettle();
      expect(find.text('저장됨'), findsOneWidget);
      expect(server.mine.single['idea']['id'], 'made');
    });
  });
}
