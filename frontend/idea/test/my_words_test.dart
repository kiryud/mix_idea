import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 내 단어 API를 흉내 내는 서버. 추가·삭제한 단어를 기억한다.
class FakeServer {
  final words = <Map<String, String>>[];
  final excluded = <String>{};
  bool listFails = false;
  bool excludeFails = false;

  /// 정해 두면 빼기·삭제 응답을 이것이 끝날 때까지 미룬다.
  Completer<void>? hold;

  Future<http.Response> handle(http.Request req) async {
    http.Response json(int status, Object body) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
    final path = req.url.path;
    if (path.startsWith('/app/user-words/') && req.method == 'DELETE') {
      await hold?.future;
      words.removeWhere((w) => w['id'] == path.split('/').last);
      return http.Response('', 204);
    }
    if (path == '/app/user-words' && req.method == 'GET') {
      if (listFails) return json(500, {'message': '서버 오류'});
      return json(200, {'items': req.url.queryParameters['categoryId'] == 'c1' ? words : []});
    }
    if (path == '/app/user-words') {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      if (body['categoryId'] != 'c1') return json(404, {'message': '없음'});
      if (words.any((w) => w['text'] == body['text'])) return json(409, {'message': '이 카테고리에 이미 있는 단어입니다.'});
      final word = {'id': 'm${words.length + 1}', 'text': body['text'] as String};
      words.add(word);
      return json(201, word);
    }
    if (path == '/app/category-words') {
      if (listFails) return json(500, {'message': '서버 오류'});
      return json(200, {
        'items': [
          for (final (id, text) in [('w1', '가'), ('w2', '나')]) {'id': id, 'text': text, 'excluded': excluded.contains(id)},
        ],
      });
    }
    if (path.startsWith('/app/category-words/') && req.method == 'PUT') {
      await hold?.future;
      if (excludeFails) return json(422, {'message': '더 뺄 수 없습니다.'});
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final id = path.split('/')[3];
      body['excluded'] as bool ? excluded.add(id) : excluded.remove(id);
      return http.Response('', 204);
    }
    return switch (path) {
      '/app/user/login' => json(200, {'accessToken': 'a', 'refreshToken': 'r'}),
      '/app/categories' => json(200, {'items': [{'id': 'c1', 'name': '서버분야', 'wordCount': 100}]}),
      '/app/words/draw' => json(200, {
          'words': [
            {'id': 'm1', 'text': '별빛우산', 'locked': false},
            {'id': 'w1', 'text': '가', 'locked': false},
            {'id': 'w2', 'text': '나', 'locked': false},
          ],
        }),
      _ => json(404, {'message': '없음'}),
    };
  }
}

void main() {
  late FakeServer server;

  setUp(() {
    server = FakeServer();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiService().logout());

  Future<void> run(WidgetTester tester, Future<void> Function() body, {bool login = true}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await ApiService().setBaseUrl('http://test.local');
      await ApiService().logout();
      if (login) await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.pumpAndSettle();
      await body();
    }, () => MockClient(server.handle));
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('내 카테고리 관리'));
    await tester.pumpAndSettle();
    expect(find.textContaining('’ 카테고리 관리'), findsOneWidget);
  }

  Future<void> add(WidgetTester tester, String text) async {
    await tester.enterText(find.widgetWithText(TextField, '추가할 단어'), text);
    await tester.tap(find.widgetWithText(FilledButton, '추가'));
    await tester.pumpAndSettle();
  }

  testWidgets('로그인하면 카테고리에 내 단어를 추가하고 목록에서 지울 수 있다', (tester) async {
    await run(tester, () async {
      await open(tester);
      expect(find.textContaining('아직 추가한 단어가 없어요'), findsOneWidget);

      await add(tester, ' 별빛우산 ');
      expect(server.words.single['text'], '별빛우산');
      expect(find.widgetWithText(ListTile, '별빛우산'), findsOneWidget);

      await tester.tap(find.byTooltip('별빛우산 삭제'));
      await tester.pumpAndSettle();
      expect(server.words, isEmpty);
      expect(find.widgetWithText(ListTile, '별빛우산'), findsNothing);
    });
  });

  testWidgets('추가가 거절되면 이유를 보여 주고 적은 글자를 남긴다', (tester) async {
    server.words.add({'id': 'm1', 'text': '별빛우산'});
    await run(tester, () async {
      await open(tester);
      await add(tester, '별빛우산');
      expect(find.text('이 카테고리에 이미 있는 단어입니다.'), findsOneWidget);
      expect(find.widgetWithText(TextField, '별빛우산'), findsOneWidget);
      expect(server.words.length, 1);
    });
  });

  testWidgets('목록을 불러오지 못하면 알리고 다시 시도할 수 있다', (tester) async {
    server
      ..listFails = true
      ..words.add({'id': 'm1', 'text': '별빛우산'});
    await run(tester, () async {
      await open(tester);
      expect(find.textContaining('불러오지 못했어요'), findsOneWidget);
      server.listFails = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, '별빛우산'), findsOneWidget);
    });
  });

  testWidgets('목록을 불러오지 못해도 입력칸이 보이고 단어를 추가할 수 있다', (tester) async {
    server.listFails = true;
    await run(tester, () async {
      await open(tester);
      expect(find.widgetWithText(TextField, '추가할 단어'), findsOneWidget);

      server.listFails = false;
      await add(tester, '별빛우산');
      expect(server.words.single['text'], '별빛우산');
      expect(find.widgetWithText(ListTile, '별빛우산'), findsOneWidget);
      expect(find.textContaining('불러오지 못했어요'), findsNothing);
    });
  });

  testWidgets('지금 뽑혀 있는 내 단어는 지울 수 없다', (tester) async {
    server.words.add({'id': 'm1', 'text': '별빛우산'});
    await run(tester, () async {
      await tester.tap(find.text('단어 뽑기'));
      await tester.pumpAndSettle();
      await open(tester);
      expect(find.textContaining('지금 뽑혀 있어요'), findsOneWidget);
      await tester.tap(find.byTooltip('별빛우산 삭제'));
      await tester.pumpAndSettle();
      expect(server.words.length, 1);
    });
  });

  testWidgets('카테고리 단어를 내 뽑기에서 빼고 되살릴 수 있다', (tester) async {
    await run(tester, () async {
      await open(tester);
      expect(find.text('이 카테고리 단어 2개'), findsOneWidget);

      await tester.tap(find.byTooltip('가 내 뽑기에서 빼기'));
      await tester.pumpAndSettle();
      expect(server.excluded, {'w1'});
      expect(find.text('이 카테고리 단어 2개 · 뺀 단어 1개'), findsOneWidget);

      await tester.tap(find.byTooltip('가 되살리기'));
      await tester.pumpAndSettle();
      expect(server.excluded, isEmpty);
      expect(find.byTooltip('가 내 뽑기에서 빼기'), findsOneWidget);
    });
  });

  for (final (action, button) in [('빼기', '가 내 뽑기에서 빼기'), ('되살리기', '가 되살리기'), ('삭제', '별빛우산 삭제')]) {
    testWidgets('$action 응답을 기다리는 동안에도 추가 버튼과 다른 단어 버튼은 그대로 쓸 수 있다', (tester) async {
      server.words.add({'id': 'm1', 'text': '별빛우산'});
      if (action == '되살리기') server.excluded.add('w1');
      await run(tester, () async {
        bool enabled(Finder f) => tester.widget<ButtonStyleButton>(f).onPressed != null;
        final addButton = find.widgetWithText(FilledButton, '추가');
        final otherWord = find.descendant(of: find.byTooltip('나 내 뽑기에서 빼기'), matching: find.byType(TextButton));
        await open(tester);

        server.hold = Completer<void>();
        await tester.tap(find.byTooltip(button));
        await tester.pump();
        expect(enabled(addButton), isTrue);
        expect(enabled(otherWord), isTrue);
        await add(tester, '달빛');
        expect(find.widgetWithText(ListTile, '달빛'), findsOneWidget);

        server.hold!.complete();
        await tester.pumpAndSettle();
        expect(find.byTooltip(button), findsNothing);
        expect(find.widgetWithText(ListTile, '달빛'), findsOneWidget);
      });
    });
  }

  testWidgets('뺄 수 없으면 이유를 보여 주고 목록은 그대로 둔다', (tester) async {
    server.excludeFails = true;
    await run(tester, () async {
      await open(tester);
      await tester.tap(find.byTooltip('가 내 뽑기에서 빼기'));
      await tester.pumpAndSettle();
      expect(find.text('더 뺄 수 없습니다.'), findsOneWidget);
      expect(find.byTooltip('가 내 뽑기에서 빼기'), findsOneWidget);
    });
  });

  testWidgets('로그인하지 않으면 입력창 대신 로그인 안내가 나온다', (tester) async {
    await run(tester, login: false, () async {
      await open(tester);
      expect(find.textContaining('로그인하면'), findsOneWidget);
      expect(find.text('추가할 단어'), findsNothing);
    });
  });
}
