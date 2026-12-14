import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/json_reply.dart';

/// [fails]에 넣은 주소만 500을 주는 가짜 서버. 뽑을 때마다 새 단어를 준다.
class _Server {
  final fails = <String>{};
  int draws = 0;

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path;
    if (fails.contains(path)) return jsonReply(500, {'message': '서버 고장'});
    switch (path) {
      case '/app/user/login':
        return jsonReply(200, {'accessToken': 'a', 'refreshToken': 'r'});
      case '/app/categories':
        return jsonReply(200, {'items': [{'id': 'c1', 'name': '서버분야', 'wordCount': 100}]});
      case '/app/words/draw':
        draws++;
        return jsonReply(200, {'words': [for (var i = 1; i <= 3; i++) {'id': '$draws회$i', 'text': '$draws회$i', 'locked': false}]});
      case '/app/ideas':
        final ids = (jsonDecode(req.body)['wordIds'] as List).join(',');
        return jsonReply(201, {'idea': {'id': 'i1', 'title': '제목', 'content': '제미나이 $ids', 'words': [], 'source': 'gemini'}});
      default:
        return jsonReply(404, {'message': '없음'});
    }
  }
}

/// 로그인한 회원에게는 서버가 실패해도 앱에 든 예시 데이터를 보여 주지 않는다.
void main() {
  late _Server server;

  setUp(() {
    server = _Server();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiService().logout());

  /// 로그인한 홈을 열고 [body]를 실행한다.
  Future<void> home(WidgetTester tester, Future<void> Function() body) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await ApiService().setBaseUrl('http://test.local');
      await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await body();
    }, () => MockClient(server.handle));
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// 누른 뒤 오류 안내가 떠 있는 동안까지만 화면을 진행한다.
  Future<void> tapAndFail(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> selectCategory(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ChoiceChip, '서버분야'));
    await tester.pumpAndSettle();
  }

  void expectWords(List<String> words) {
    for (final w in words) {
      expect(find.text(w), findsOneWidget);
    }
  }

  testWidgets('카테고리 목록을 못 불러오면 예시 카테고리 대신 이유와 다시 시도를 보여 준다', (tester) async {
    // given: 카테고리 서버가 실패한다
    server.fails.add('/app/categories');

    // when: 로그인한 회원이 홈을 연다
    await home(tester, () async {
      // then: 앱에 든 예시 카테고리는 나오지 않고 이유가 보인다
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.textContaining('카테고리를 불러오지 못했어요'), findsOneWidget);
      expect(find.textContaining('서버 고장'), findsOneWidget);

      // when: 서버가 돌아온 뒤 다시 시도한다
      server.fails.clear();
      await tap(tester, '다시 시도');

      // then: 서버 카테고리가 나오고 안내는 사라진다
      expect(find.widgetWithText(ChoiceChip, '서버분야'), findsOneWidget);
      expect(find.textContaining('카테고리를 불러오지 못했어요'), findsNothing);
    });
  });

  testWidgets('단어 뽑기가 실패하면 예시 단어 대신 오류를 알리고 다시 뽑을 수 있다', (tester) async {
    await home(tester, () async {
      // given: 카테고리를 골랐고 뽑기 서버가 실패한다
      await selectCategory(tester);
      server.fails.add('/app/words/draw');

      // when: 단어를 뽑는다
      await tapAndFail(tester, '단어 뽑기');

      // then: 오류를 알리고 단어는 나오지 않는다
      expect(find.textContaining('단어를 뽑지 못했어요: 서버 고장'), findsOneWidget);
      expect(find.text('아이디어 만들기'), findsNothing);

      // when: 서버가 돌아온 뒤 다시 누른다
      server.fails.clear();
      await tap(tester, '단어 뽑기');

      // then: 서버 단어가 나온다
      expectWords(['1회1', '1회2', '1회3']);
    });
  });

  testWidgets('다시 뽑기가 실패하면 오류를 알리고 원래 단어와 아이디어가 그대로 남는다', (tester) async {
    await home(tester, () async {
      // given: 단어를 뽑아 아이디어까지 만들었고 뽑기 서버가 실패한다
      await selectCategory(tester);
      await tap(tester, '단어 뽑기');
      await tap(tester, '아이디어 만들기');
      server.fails.add('/app/words/draw');

      // when: 다시 뽑는다
      await tapAndFail(tester, '전체 다시 뽑기');

      // then: 오류를 알리고, 고를 새 단어 없이 원래 단어와 아이디어가 남는다
      expect(find.textContaining('다시 뽑지 못했어요: 서버 고장'), findsOneWidget);
      expect(find.text('선택'), findsNothing);
      expectWords(['1회1', '1회2', '1회3']);
      expect(find.textContaining('제미나이 1회1,1회2,1회3'), findsOneWidget);

      // when: 서버가 돌아온 뒤 다시 누른다
      server.fails.clear();
      await tester.tap(find.text('전체 다시 뽑기'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      // then: 왼쪽은 원래 단어, 오른쪽은 새 단어다
      expectWords(['1회1', '1회2', '1회3', '2회1', '2회2', '2회3']);
    });
  });

  testWidgets('이전과 이후를 고르는 중에 다시 뽑기가 실패하면 좌우 단어가 그대로 남는다', (tester) async {
    await home(tester, () async {
      // given: 한 번 다시 뽑아 이전과 이후가 나란히 있고 뽑기 서버가 실패한다
      await selectCategory(tester);
      await tap(tester, '단어 뽑기');
      await tester.tap(find.text('전체 다시 뽑기'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      server.fails.add('/app/words/draw');

      // when: 한 번 더 뽑는다
      await tapAndFail(tester, '다시 뽑기');

      // then: 오류를 알리고 좌우 단어가 그대로 남는다
      expect(find.textContaining('다시 뽑지 못했어요: 서버 고장'), findsOneWidget);
      expectWords(['1회1', '1회2', '1회3', '2회1', '2회2', '2회3']);

      // when: 이후를 고른다
      await tap(tester, '선택');

      // then: 마지막으로 성공한 단어가 남는다
      expectWords(['2회1', '2회2', '2회3']);
      expect(find.text('1회1'), findsNothing);
    });
  });

  testWidgets('아이디어 만들기가 실패하면 예시 문장 대신 오류를 알리고 다시 만들 수 있다', (tester) async {
    await home(tester, () async {
      // given: 단어를 뽑았고 아이디어 서버가 실패한다
      await selectCategory(tester);
      await tap(tester, '단어 뽑기');
      server.fails.add('/app/ideas');

      // when: 아이디어를 만든다
      await tapAndFail(tester, '아이디어 만들기');

      // then: 오류를 알리고, 예시 아이디어 없이 뽑은 단어가 남는다
      expect(find.textContaining('아이디어를 만들지 못했어요: 서버 고장'), findsOneWidget);
      expect(find.text('Mock'), findsNothing);
      expectWords(['1회1', '1회2', '1회3']);

      // when: 서버가 돌아온 뒤 다시 누른다
      server.fails.clear();
      await tap(tester, '아이디어 만들기');

      // then: 같은 단어로 서버가 만든 아이디어가 나온다
      expect(find.textContaining('제미나이 1회1,1회2,1회3'), findsOneWidget);
    });
  });

//INSERT
}
