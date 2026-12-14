import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/screens/login_screen.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 뽑을 때마다 새 단어를 주는 가짜 서버. 실제 서버처럼 고정 단어를 맨 앞에 모아 보낸다.
class _Server {
  int draws = 0;

  Future<http.Response> handle(http.Request req) async {
    Object body = {'message': 'not found'};
    var status = 200;
    switch (req.url.path) {
      case '/app/user/login':
        body = {'accessToken': 'a', 'refreshToken': 'r'};
      case '/app/categories':
        body = {
          'items': [
            {'id': 'c1', 'name': '서버분야', 'wordCount': 100},
          ],
        };
      case '/app/words/draw':
        draws++;
        final locked = (jsonDecode(req.body)['lockedWordIds'] as List).cast<String>();
        body = {
          'words': [
            for (final id in locked) {'id': id, 'text': id, 'locked': true},
            for (var i = 1; i <= 3 - locked.length; i++) {'id': '$draws회$i', 'text': '$draws회$i', 'locked': false},
          ],
        };
      default:
        status = 404;
    }
    return http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
  }
}

void main() {
  late _Server server;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    await ApiService().setBaseUrl('http://test.local');
    await http.runWithClient(
      () => ApiService().login(id: 'tester', pw: 'pw'),
      () => MockClient(server.handle),
    );
  });
  tearDown(() => ApiService().logout());

  /// 로그인한 홈에서 첫 단어(1회1~3)를 뽑은 뒤 [body]를 실행한다.
  Future<void> afterFirstDraw(WidgetTester tester, Future<void> Function() body) =>
      http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: HomePage()));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, '서버분야'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('단어 뽑기'));
        await tester.pumpAndSettle();
        expect(find.text('1회1'), findsOneWidget);
        await body();
      }, () => MockClient(server.handle));

  Future<void> finishRolling(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  testWidgets('이전/이후를 고르기 전에도 다시 뽑기를 여러 번 할 수 있다', (tester) async {
    await afterFirstDraw(tester, () async {
      await tester.tap(find.text('전체 다시 뽑기'));
      await finishRolling(tester);
      expect(find.text('2회1'), findsOneWidget);

      for (final n in [3, 4]) {
        await tester.tap(find.text('다시 뽑기'));
        await finishRolling(tester);
        expect(server.draws, n);
        expect(find.text('$n회1'), findsOneWidget, reason: '오른쪽은 새 단어');
        expect(find.text('1회1'), findsOneWidget, reason: '왼쪽은 처음 단어');
      }
    });
  });

  testWidgets('뽑는 중에도 오른쪽은 왼쪽 단어를 보여 주지 않고 멈춘 칸부터 새 단어가 나온다', (tester) async {
    await afterFirstDraw(tester, () async {
      await tester.tap(find.text('전체 다시 뽑기'));
      var sawPartial = false;
      for (var t = 0; t < 30; t++) {
        await tester.pump(const Duration(milliseconds: 100));
        for (final w in ['1회1', '1회2', '1회3']) {
          expect(find.text(w), findsOneWidget, reason: '${t * 100}ms: $w 는 왼쪽에만 있어야 한다');
        }
        if (find.text('2회1').evaluate().isNotEmpty && find.text('2회3').evaluate().isEmpty) sawPartial = true;
      }
      expect(sawPartial, isTrue, reason: '첫 칸이 멈추면 나머지를 기다리지 않고 새 단어를 보여 준다');
      await finishRolling(tester);
    });
  });

  testWidgets('고정한 단어는 다시 뽑아도 같은 자리에 남는다', (tester) async {
    await afterFirstDraw(tester, () async {
      await tester.tap(find.text('1회3'));
      await tester.pump();
      await tester.tap(find.text('다시 뽑기'));
      await finishRolling(tester);
      await tester.tap(find.text('선택'));
      await tester.pumpAndSettle();
      final y = [for (final w in ['2회1', '2회2', '1회3']) tester.getTopLeft(find.text(w)).dy];
      expect(y[0] < y[1] && y[1] < y[2], isTrue);
    });
  });

  testWidgets('로그인 화면에는 아이디와 비밀번호가 미리 채워져 있지 않다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: LoginScreen(onLoginSuccess: () {}, onGuestMode: () {})));
    for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(f.controller!.text, isEmpty);
    }
  });
}
