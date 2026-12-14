import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/models/models.dart';
import 'package:idea/services/api_service.dart';
import 'package:idea/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/json_reply.dart';

const _guide = {'ideaId': 'i1', 'kind': 'general', 'label': '실행 계획', 'summary': '과일 모임 계획', 'source': 'gemini'};

/// 저장한 아이디어 하나를 돌려주고, 실행 계획을 만들면 기억하는 가짜 서버
class _Server {
  Map<String, Object>? guide;
  bool guideFails = false;

  Future<http.Response> handle(http.Request req) async {
    switch ((req.method, req.url.path)) {
      case ('POST', '/app/user/login'):
        return jsonReply(200, {'accessToken': 'a', 'refreshToken': 'r'});
      case ('GET', '/app/saved-ideas'):
        return jsonReply(200, {
          'items': [
            {
              'idea': {'id': 'i1', 'title': '과일 모임', 'content': '과일을 나눠 먹는 모임', 'words': [], 'source': 'gemini'},
              'categoryName': '과일',
              'tiers': [],
              'guide': guide,
              'savedAt': '2026-12-14T00:00:00Z',
            },
          ],
        });
      case ('POST', '/app/ideas/i1/guide'):
        if (guideFails) return jsonReply(502, {'message': 'AI 응답 오류'});
        guide = _guide;
        return jsonReply(201, {'guide': _guide});
      default:
        return jsonReply(404, {'message': '없음'});
    }
  }
}

void main() {
  final storage = StorageService();
  late _Server server;

  setUp(() async {
    server = _Server();
    SharedPreferences.setMockInitialValues({});
    await ApiService().setBaseUrl('http://test.local');
    await ApiService().logout();
  });
  tearDown(() async {
    await ApiService().logout();
    for (final r in [...storage.records]) {
      await storage.remove(r.id);
    }
  });

  /// 기록 화면을 열고 [body]를 실행한다.
  Future<void> openLog(WidgetTester tester, Future<void> Function() body, {bool login = false}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      if (login) await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(const MaterialApp(home: LogPage()));
      await tester.pumpAndSettle();
      await body();
    }, () => MockClient(server.handle));
  }

  /// 비로그인으로 이 기기에 저장한 아이디어
  Future<void> saveOnDevice({GuideItem? guide}) => storage.save(
        IdeaItem(
          id: 'local_1',
          categoryId: 'local_cat',
          categoryName: '과일',
          title: '과일 모임',
          content: '과일을 나눠 먹는 모임',
          words: [WordItem(id: 'w1', text: '체리', tier: Tier.epic)],
          grade: Tier.epic,
          createdAt: DateTime(2026, 12, 14),
        ),
        guide: guide,
      );

  final sheet = find.byType(BottomSheet);
  Finder inSheet(Finder target) => find.descendant(of: sheet, matching: target);

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> expectDetailAndGuide(WidgetTester tester) async {
    // when: 기록 카드를 누른다
    await tap(tester, find.byType(IdeaCard));

    // then: 상세가 열리고 실행 계획까지 볼 수 있다
    expect(inSheet(find.text('과일을 나눠 먹는 모임')), findsOneWidget);
    await tap(tester, inSheet(find.text('실행 계획 보기')));
    expect(find.text('실행 계획 안내'), findsOneWidget);
    expect(find.textContaining('과일 모임 계획'), findsOneWidget);
  }

  testWidgets('서버에 저장한 기록을 누르면 상세와 실행 계획을 볼 수 있다', (tester) async {
    // given: 실행 계획이 있는 아이디어가 서버에 저장돼 있다
    server.guide = _guide;
    await openLog(tester, login: true, () => expectDetailAndGuide(tester));
  });

  testWidgets('이 기기에 저장한 기록을 누르면 상세와 실행 계획을 볼 수 있다', (tester) async {
    // given: 실행 계획이 있는 아이디어가 이 기기에 저장돼 있다
    await saveOnDevice(guide: GuideItem.fromJson(_guide));
    await openLog(tester, () => expectDetailAndGuide(tester));
  });

  testWidgets('실행 계획이 없는 서버 아이디어는 상세에서 만들 수 있고 실패하면 이유를 알린다', (tester) async {
    // given: 실행 계획이 없는 아이디어가 서버에 있고 만들기가 실패한다
    server.guideFails = true;
    await openLog(tester, login: true, () async {
      await tap(tester, find.byType(IdeaCard));

      // when: 실행 계획을 본다
      await tap(tester, inSheet(find.text('실행 계획 보기')));

      // then: 이유를 알리고 상세는 그대로다
      expect(inSheet(find.textContaining('AI 응답 오류')), findsOneWidget);
      expect(find.text('실행 계획 안내'), findsNothing);

      // when: 서버가 돌아온 뒤 다시 누른다
      server.guideFails = false;
      await tap(tester, inSheet(find.text('실행 계획 보기')));

      // then: 새로 만든 실행 계획이 열린다
      expect(find.text('실행 계획 안내'), findsOneWidget);
    });
  });

  testWidgets('실행 계획이 없고 만들 수도 없는 기록은 없다고 알린다', (tester) async {
    // given: 실행 계획 없이 이 기기에 저장한 아이디어가 있다
    await saveOnDevice();
    await openLog(tester, () async {
      // when: 기록 카드를 누른다
      await tap(tester, find.byType(IdeaCard));

      // then: 상세는 보이고 실행 계획은 없다고 나온다
      expect(inSheet(find.text('과일을 나눠 먹는 모임')), findsOneWidget);
      expect(inSheet(find.text('저장된 실행 계획이 없어요')), findsOneWidget);
      expect(find.text('실행 계획 보기'), findsNothing);
    });
  });

  testWidgets('편집 모드에서는 삭제만 할 수 있고 상세와 실행 계획은 열리지 않는다', (tester) async {
    // given: 실행 계획이 있는 기록이 있고 편집 모드다
    await saveOnDevice(guide: GuideItem.fromJson(_guide));
    await openLog(tester, () async {
      await tap(tester, find.text('편집'));

      // when: 기록 카드를 누른다
      await tap(tester, find.byType(IdeaCard));

      // then: 아무것도 열리지 않고 보기 버튼 없이 삭제만 있다
      expect(sheet, findsNothing);
      expect(find.text('실행 계획 보기'), findsNothing);
      expect(find.text('링크 복사'), findsNothing);

      // when: 삭제를 누른다
      await tap(tester, find.text('삭제'));

      // then: 기록이 지워진다
      expect(find.byType(IdeaCard), findsNothing);
    });
  });
}
