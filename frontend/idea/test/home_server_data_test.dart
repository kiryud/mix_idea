import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/screens/login_screen.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

/// 로그인한 홈 화면이 쓰는 가짜 서버. [fail]에 든 경로는 503으로 실패한다.
class _Server {
  final fail = <String>{};
  final calls = <String>[];

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path;
    calls.add(path);
    if (fail.contains(path)) {
      return _json({'code': 1109, 'message': '서버 점검 중'}, 503);
    }
    switch (path) {
      case '/app/user/login':
        return _json({'accessToken': 'a', 'refreshToken': 'r'});
      case '/app/categories':
        return _json({
          'items': [
            {'id': 'c1', 'name': '서버분야', 'wordCount': 100},
          ],
        });
      case '/app/words/draw':
        return _json({
          'words': [
            for (final t in ['서버단어1', '서버단어2', '서버단어3']) {'id': t, 'text': t},
          ],
        });
      case '/app/ideas':
        return _json({
          'idea': {'id': 'i1', 'title': '서버 아이디어', 'content': '서버 본문', 'source': 'gemini'},
        }, 201);
    }
    return _json({'message': 'not found'}, 404);
  }
}

void main() {
  late _Server server;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    final api = ApiService();
    await api.setBaseUrl('http://test.local');
    await http.runWithClient(
      () => api.login(id: 'tester', pw: 'pw'),
      () => MockClient(server.handle),
    );
  });

  tearDown(() => ApiService().logout());

  Future<void> onHome(WidgetTester tester, Future<void> Function() body) =>
      http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: HomePage()));
        await tester.pumpAndSettle();
        await body();
      }, () => MockClient(server.handle));

  Future<void> draw(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ChoiceChip, '서버분야'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('단어 뽑기'));
    await tester.pumpAndSettle();
  }

  void expectNoExampleWords() {
    for (final w in kFallbackData.values.expand((e) => e)) {
      expect(find.text(w), findsNothing);
    }
  }

  testWidgets('로그인하면 분야·단어·아이디어가 모두 서버에서 온다', (tester) async {
    await onHome(tester, () async {
      await draw(tester);
      expect(find.text('서버단어1'), findsOneWidget);
      await tester.tap(find.text('아이디어 만들기'));
      await tester.pumpAndSettle();
      expect(find.text('서버 본문'), findsOneWidget);
      expect(find.textContaining('게스트 모드'), findsNothing);
      expect(server.calls, containsAll(['/app/categories', '/app/words/draw', '/app/ideas']));
    });
  });

  testWidgets('분야 조회가 실패하면 예시 대신 오류와 다시 시도를 보여 준다', (tester) async {
    server.fail.add('/app/categories');
    await onHome(tester, () async {
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.textContaining('카테고리를 불러오지 못했어요'), findsOneWidget);

      server.fail.clear();
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, '서버분야'), findsOneWidget);
    });
  });

  testWidgets('단어 뽑기가 실패하면 예시 단어로 대체하지 않는다', (tester) async {
    server.fail.add('/app/words/draw');
    await onHome(tester, () async {
      await draw(tester);
      expect(find.textContaining('단어 뽑기 실패: 서버 점검 중'), findsOneWidget);
      expect(find.text('단어 뽑기'), findsOneWidget);
      expectNoExampleWords();
    });
  });

  testWidgets('다시 뽑기가 실패하면 오류를 보이고 이전 단어를 유지한다', (tester) async {
    await onHome(tester, () async {
      await draw(tester);
      server.fail.add('/app/words/draw');
      await tester.tap(find.text('전체 다시 뽑기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('다시 뽑기 실패: 서버 점검 중'), findsOneWidget);
      expect(find.text('서버단어1'), findsOneWidget);
      expect(find.text('아이디어 만들기'), findsOneWidget);
      expectNoExampleWords();
    });
  });

  testWidgets('아이디어 생성이 실패하면 예시 문장을 만들지 않는다', (tester) async {
    server.fail.add('/app/ideas');
    await onHome(tester, () async {
      await draw(tester);
      await tester.tap(find.text('아이디어 만들기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('아이디어 생성 실패: 서버 점검 중'), findsOneWidget);
      expect(find.byType(IdeaCard), findsNothing);
    });
  });

  testWidgets('로그인 화면에는 아이디와 비밀번호가 미리 채워져 있지 않다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: LoginScreen(onLoginSuccess: () {}, onGuestMode: () {}),
    ));
    for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(f.controller!.text, isEmpty);
    }
  });
}
