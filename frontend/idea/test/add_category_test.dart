import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  http.Response json(int status, Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

  // 앞 안내가 내려가고 다음 안내가 올라올 때까지 화면을 조금씩 진행한다
  Future<void> nextSnack(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  // 카테고리 추가 응답을 원하는 때에 보내는 서버
  Future<void> addMath(WidgetTester tester, Future<void> Function(Completer<http.Response>) body) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => ApiService().logout());
    SharedPreferences.setMockInitialValues({});
    final reply = Completer<http.Response>();
    await http.runWithClient(() async {
      await ApiService().setBaseUrl('http://test.local');
      await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('새 카테고리 추가'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '카테고리 이름'), '수학');
      await tester.tap(find.widgetWithText(FilledButton, '추가'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await body(reply);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }, () => MockClient((req) async {
          if (req.url.path == '/app/user/login') return json(200, {'accessToken': 'a', 'refreshToken': 'r'});
          if (req.url.path == '/app/categories' && req.method == 'POST') return reply.future;
          if (req.url.path == '/app/categories') {
            return json(200, {'items': [{'id': 'c1', 'name': '서버분야', 'wordCount': 100}]});
          }
          return json(404, {'message': '없음'});
        }));
  }

  testWidgets('카테고리를 추가하는 동안 단어를 만드는 중이라고 알리고 끝나면 완료를 알린다', (tester) async {
    await addMath(tester, (reply) async {
      await tester.pump(const Duration(seconds: 10));
      expect(find.textContaining('단어를 만드는 중'), findsOneWidget);

      reply.complete(json(201, {'category': {'id': 'c2', 'name': '수학', 'wordCount': 25}}));
      await nextSnack(tester);
      expect(find.textContaining('단어를 만드는 중'), findsNothing);
      expect(find.textContaining('카테고리가 추가되었습니다'), findsOneWidget);
    });
  });

  testWidgets('단어를 만들지 못하면 서버가 알려 준 이유를 보여 준다', (tester) async {
    await addMath(tester, (reply) async {
      reply.complete(json(422, {'message': '이 주제로 새 단어를 10개 이상 만들지 못했습니다.'}));
      await nextSnack(tester);
      expect(find.textContaining('단어를 만드는 중'), findsNothing);
      expect(find.textContaining('새 단어를 10개 이상 만들지 못했습니다'), findsOneWidget);
    });
  });
}
