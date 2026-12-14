import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/models/models.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/json_reply.dart';

const _drawn = {'체리': 'epic', '자몽': 'epic', '오렌지': 'legend'};

/// 실제 서버처럼 아이디어 응답에는 단어 등급이 없고, 단어 순서도 뽑은 순서와 다르다.
class _Server {
  final saved = <Map<String, dynamic>>[];

  Map<String, dynamic> _idea(String id) => {
        'id': id,
        'title': '제목 $id',
        'content': '내용 $id',
        'words': [for (final w in _drawn.keys.toList().reversed) {'id': w, 'text': w}],
        'source': 'gemini',
      };

  Future<http.Response> handle(http.Request req) async {
    switch ((req.method, req.url.path)) {
      case ('POST', '/app/user/login'):
        return jsonReply(200, {'accessToken': 'a', 'refreshToken': 'r'});
      case ('GET', '/app/categories'):
        return jsonReply(200, {'items': [{'id': 'c1', 'name': '과일', 'wordCount': 100}]});
      case ('POST', '/app/words/draw'):
        return jsonReply(200, {
          'words': [for (final w in _drawn.entries) {'id': w.key, 'text': w.key, 'locked': false, 'tier': w.value}],
        });
      case ('POST', '/app/ideas'):
        return jsonReply(201, {'idea': _idea('first')});
      case ('POST', '/app/ideas/first/recombine'):
        return jsonReply(201, {'idea': _idea('second')});
      case ('GET', '/app/saved-ideas'):
        return jsonReply(200, {'items': saved});
      case ('POST', '/app/saved-ideas'):
        final body = jsonDecode(req.body);
        final row = {
          'idea': _idea(body['ideaId'] as String),
          'categoryName': '과일',
          'tiers': body['tiers'],
          'savedAt': '2026-12-14T00:00:00Z',
        };
        saved.insert(0, row);
        return jsonReply(201, {'saved': row, 'created': true});
      default:
        return jsonReply(404, {'message': '없음'});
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

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// 로그인한 회원이 에픽·에픽·레전드리 단어로 아이디어를 만든 뒤 [body]를 실행한다.
  Future<void> afterIdea(WidgetTester tester, Future<void> Function() body) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await ApiService().setBaseUrl('http://test.local');
      await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '과일'));
      await tester.pumpAndSettle();
      await tap(tester, '단어 뽑기');
      expect(find.text('레전드리 등급'), findsOneWidget);
      await tap(tester, '아이디어 만들기');
      await body();
    }, () => MockClient(server.handle));
  }

  /// 아이디어 카드에 적힌 단어와 그 글자색
  Map<String, Color?> cardColors(WidgetTester tester) {
    final colors = <String, Color?>{};
    for (final text in tester.widgetList<RichText>(find.descendant(of: find.byType(IdeaCard), matching: find.byType(RichText)))) {
      text.text.visitChildren((span) {
        if (span is TextSpan && _drawn.containsKey(span.text)) colors[span.text!] = span.style?.color;
        return true;
      });
    }
    return colors;
  }

  void expectSameAsDrawn(WidgetTester tester, String grade) {
    final context = tester.element(find.byType(IdeaCard));
    expect(find.descendant(of: find.byType(IdeaCard), matching: find.text(grade)), findsOneWidget);
    expect(cardColors(tester), {for (final w in _drawn.entries) w.key: tierColor(context, parseTier(w.value))});
  }

  testWidgets('아이디어 카드의 등급과 단어 색은 위에서 뽑은 단어 카드와 같다', (tester) async {
    // given: 에픽·에픽·레전드리 단어를 뽑았다
    // when: 아이디어를 만든다
    await afterIdea(tester, () async {
      // then: 위 카드와 같은 레전드리이고 단어마다 색도 같다
      expect(find.text('레전드리 등급'), findsOneWidget);
      expectSameAsDrawn(tester, '레전드리 아이디어');
      for (final word in _drawn.keys) {
        expect(tester.widget<Text>(find.text(word)).style?.color, cardColors(tester)[word], reason: '$word 의 위아래 색');
      }
    });
  });

  testWidgets('같은 단어로 다시 만들어도 등급과 단어 색이 그대로다', (tester) async {
    // given: 에픽·에픽·레전드리 단어로 아이디어를 만들었다
    await afterIdea(tester, () async {
      // when: 다시 만든다
      await tap(tester, '다시 만들기');

      // then: 새 아이디어도 같은 등급과 색이다
      expect(find.text('내용 second'), findsOneWidget);
      expectSameAsDrawn(tester, '레전드리 아이디어');
    });
  });

  testWidgets('저장한 아이디어는 기록 화면에서도 등급과 단어 색이 같다', (tester) async {
    // given: 에픽·에픽·레전드리 단어로 아이디어를 만들었다
    await afterIdea(tester, () async {
      // when: 저장하고 기록 화면을 연다
      await tap(tester, '아이디어 저장');
      await tester.pumpWidget(const MaterialApp(home: LogPage()));
      await tester.pumpAndSettle();

      // then: 기록에서도 같은 등급과 색이다
      expectSameAsDrawn(tester, '레전드리');
    });
  });
}
