import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  var fail = true;

  Future<http.Response> server(http.Request req) async {
    http.Response json(int status, Object body) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
    Map<String, Object> idea(String id, String name) =>
        {'idea': {'id': id, 'title': '$name 아이디어', 'content': '$name 내용', 'words': [], 'source': 'gemini'}};
    return switch (req.url.path) {
      '/app/user/login' => json(200, {'accessToken': 'a', 'refreshToken': 'r'}),
      '/app/categories' => json(200, {'items': [{'id': 'c1', 'name': '서버분야', 'wordCount': 100}]}),
      '/app/words/draw' => json(200, {'words': [for (final w in ['가', '나', '다']) {'id': w, 'text': w, 'locked': false}]}),
      '/app/ideas' => json(201, idea('first', '처음')),
      '/app/ideas/first/recombine' =>
        fail ? json(502, {'message': 'AI 응답 오류'}) : json(201, idea('second', '새로운')),
      _ => json(404, {'message': '없음'}),
    };
  }

  testWidgets('다시 만들기가 서버 오류로 실패하면 오류를 알리고 다시 누를 수 있다', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => ApiService().logout());

    await http.runWithClient(() async {
      // 준비: 로그인한 회원이 아이디어를 하나 만든다
      await ApiService().setBaseUrl('http://test.local');
      await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '서버분야'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('단어 뽑기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('아이디어 만들기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('처음 내용'), findsOneWidget);

      // 실행: 다시 만들기가 서버 오류로 실패한다
      await tester.tap(find.text('다시 만들기'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // 검증: 오류를 알리고, 만들던 아이디어는 남고, 다시 누르면 성공한다
      expect(find.textContaining('AI 응답 오류'), findsOneWidget);
      expect(find.text('만드는 중…'), findsNothing);
      expect(find.textContaining('처음 내용'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('다시 만들기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('새로운 내용'), findsOneWidget);
    }, () => MockClient(server));
  });
}
