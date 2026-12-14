import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/services/api_service.dart';
import 'package:idea/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 뽑을 때마다 새 단어를, 만들 때마다 새 아이디어를 주는 가짜 서버. 받은 요청을 기억한다.
class _Server {
  final draws = <Map<String, dynamic>>[];
  final ideas = <Map<String, dynamic>>[];
  final saved = <Map<String, dynamic>>[];

  Map<String, dynamic> _idea(int n) =>
      {'id': 'idea$n', 'title': '제미나이 제목$n', 'content': '제미나이 내용$n', 'words': [], 'source': 'gemini'};

  Future<http.Response> handle(http.Request req) async {
    http.Response json(int status, Object body) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
    Map<String, dynamic> body() => jsonDecode(req.body) as Map<String, dynamic>;
    switch ((req.method, req.url.path)) {
      case ('POST', '/app/user/login'):
        return json(200, {'accessToken': 'a', 'refreshToken': 'r'});
      case ('GET', '/app/categories'):
        return json(200, {'items': [for (final n in [1, 2]) {'id': 'c$n', 'name': '서버분야$n', 'wordCount': 100}]});
      case ('POST', '/app/words/draw'):
        draws.add(body());
        final n = draws.length;
        return json(200, {'words': [for (var i = 1; i <= 3; i++) {'id': 'w$n-$i', 'text': '서버단어$n-$i', 'locked': false}]});
      case ('POST', '/app/ideas'):
        ideas.add(body());
        return json(201, {'idea': _idea(ideas.length)});
      case ('GET', '/app/saved-ideas'):
        return json(200, {'items': saved});
      case ('POST', '/app/saved-ideas'):
        final n = int.parse((body()['ideaId'] as String).substring(4));
        final row = {'idea': _idea(n), 'categoryName': '서버분야1', 'tiers': [], 'savedAt': '2026-12-14T00:00:0${n}Z'};
        saved.insert(0, row);
        return json(201, {'saved': row, 'created': true});
      case ('DELETE', final path) when path.startsWith('/app/saved-ideas/'):
        saved.removeWhere((s) => path.endsWith(s['idea']['id'] as String));
        return http.Response('', 204);
      default:
        return json(404, {'message': '없음'});
    }
  }
}

void main() {
  late _Server server;

  setUp(() {
    server = _Server();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiService().logout());

  Future<void> run(WidgetTester tester, Future<void> Function() body, {bool login = true}) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await ApiService().setBaseUrl('http://test.local');
      await ApiService().logout();
      if (login) await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await body();
    }, () => MockClient(server.handle));
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> reroll(WidgetTester tester) async {
    await tester.tap(find.text('전체 다시 뽑기'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  testWidgets('로그인하면 카테고리와 단어를 모두 서버에서 가져온다', (tester) async {
    await run(tester, () async {
      // given: 서버에 카테고리가 두 개 있고 로그인한 회원이 홈에 있다
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).map((c) => (c.label as Text).data);
      expect(chips.toSet(), {'서버분야1', '서버분야2'});

      // when: 카테고리를 고르고 단어를 뽑는다
      await tap(tester, find.widgetWithText(ChoiceChip, '서버분야2'));
      await tap(tester, find.text('단어 뽑기'));

      // then: 고른 카테고리로 서버에 요청하고 서버가 준 단어 세 개를 보여 준다
      expect(server.draws.single['categoryId'], 'c2');
      for (var i = 1; i <= 3; i++) {
        expect(find.text('서버단어1-$i'), findsOneWidget);
      }
    });
  });

  testWidgets('뽑은 단어 세 개를 서버에 보내고 서버가 만든 아이디어를 보여 준다', (tester) async {
    await run(tester, () async {
      // given: 로그인한 회원이 단어 세 개를 뽑았다
      await tap(tester, find.widgetWithText(ChoiceChip, '서버분야1'));
      await tap(tester, find.text('단어 뽑기'));

      // when: 아이디어를 만든다
      await tap(tester, find.text('아이디어 만들기'));

      // then: 화면의 단어 세 개가 그대로 서버에 가고 서버의 아이디어가 나온다
      expect(server.ideas.single['categoryId'], 'c1');
      expect(server.ideas.single['wordIds'], ['w1-1', 'w1-2', 'w1-3']);
      expect(find.textContaining('제미나이 제목1'), findsOneWidget);
      expect(find.textContaining('제미나이 내용1'), findsOneWidget);
    });
  });

  testWidgets('아이디어를 만든 뒤에도 다시 뽑아 새 아이디어를 계속 만들 수 있다', (tester) async {
    await run(tester, () async {
      // given: 첫 단어로 아이디어를 만들었다
      await tap(tester, find.widgetWithText(ChoiceChip, '서버분야1'));
      await tap(tester, find.text('단어 뽑기'));
      await tap(tester, find.text('아이디어 만들기'));

      for (final n in [2, 3]) {
        // when: 다시 뽑아 새 단어를 고르고 또 만든다
        await reroll(tester);
        await tap(tester, find.text('선택'));
        await tap(tester, find.text('아이디어 만들기'));

        // then: 직전 단어를 알려 주며 다시 뽑고, 새 단어로 만든 새 아이디어가 나온다
        expect(server.draws.last['previousWordIds'], ['w${n - 1}-1', 'w${n - 1}-2', 'w${n - 1}-3']);
        expect(server.ideas.last['wordIds'], ['w$n-1', 'w$n-2', 'w$n-3']);
        expect(find.textContaining('제미나이 내용$n'), findsOneWidget);
      }
    });
  });

  testWidgets('저장한 아이디어를 기록 화면에서 최신순으로 모아 보고 지울 수 있다', (tester) async {
    await run(tester, () async {
      // given: 아이디어 두 개를 차례로 저장했다
      await tap(tester, find.widgetWithText(ChoiceChip, '서버분야1'));
      await tap(tester, find.text('단어 뽑기'));
      await tap(tester, find.text('아이디어 만들기'));
      await tap(tester, find.text('아이디어 저장'));
      await reroll(tester);
      await tap(tester, find.text('선택'));
      await tap(tester, find.text('아이디어 만들기'));
      await tap(tester, find.text('아이디어 저장'));

      // when: 기록 화면을 연다
      await tester.pumpWidget(const MaterialApp(home: LogPage()));
      await tester.pumpAndSettle();

      // then: 나중에 저장한 것이 먼저 나온다
      List<String> shown() => tester.widgetList<IdeaCard>(find.byType(IdeaCard)).map((c) => c.idea.id).toList();
      expect(find.text('저장한 아이디어 2개'), findsOneWidget);
      expect(shown(), ['idea2', 'idea1']);

      // when: 맨 위 기록을 지운다
      await tap(tester, find.text('편집'));
      await tap(tester, find.text('삭제').first);

      // then: 화면과 서버에서 그 기록만 빠진다
      expect(shown(), ['idea1']);
      expect(server.saved.map((s) => s['idea']['id']), ['idea1']);
    });
  });

  testWidgets('로그인하지 않아도 뽑고 만들어 이 기기에 저장하고 기록에서 볼 수 있다', (tester) async {
    addTearDown(() async {
      for (final r in [...StorageService().records]) {
        await StorageService().remove(r.id);
      }
    });
    await run(tester, login: false, () async {
      // given: 로그인하지 않은 사람이 단어를 뽑아 아이디어를 만들었다
      await tap(tester, find.byType(ChoiceChip).first);
      await tap(tester, find.text('단어 뽑기'));
      await tester.tap(find.text('아이디어 만들기'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      // when: 저장하고 기록 화면을 연다
      await tester.tap(find.text('아이디어 저장'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('이 기기에 저장했어요'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: LogPage()));
      await tester.pumpAndSettle();

      // then: 서버에는 아무것도 가지 않고 기기 기록에 남는다
      expect(find.text('저장한 아이디어 1개'), findsOneWidget);
      expect(server.draws.length + server.ideas.length + server.saved.length, 0);
    });
  });
}
