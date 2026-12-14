// 유즈케이스 검증: 사용자가 밟는 단계마다 구성요소가 기대대로 반응하는지 확인한다.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idea/main.dart';
import 'package:idea/screens/feed_screen.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/json_reply.dart';

class _Server {
  int draws = 0;
  int guideCalls = 0;
  bool tokenExpired = false;
  Completer<http.Response>? guideReply;
  Completer<http.Response>? categoryReply;
  Completer<http.Response>? categoriesReply;
  Completer<http.Response>? drawReply;
  Completer<http.Response>? reactionReply;
  Completer<http.Response>? postReply;
  int feedLoads = 0, reactionCalls = 0, postCalls = 0;
  bool categoriesFail = false;
  bool shareWithoutLink = false;
  final categories = <Map<String, Object>>[
    {'id': 'c1', 'name': '서버분야', 'wordCount': 100},
  ];

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path;
    if (path == '/app/user/login') return jsonReply(200, {'accessToken': 'a', 'refreshToken': 'r'});
    if (path == '/app/user/refresh-token') return jsonReply(401, {'message': '유효하지 않은 토큰'});
    if (req.headers['Authorization'] == null) return jsonReply(401, {'message': 'Authorization 헤더가 존재하지 않음'});
    if (tokenExpired) return jsonReply(401, {'message': '유효하지 않은 토큰'});
    switch ((req.method, path)) {
      case ('GET', '/app/categories'):
        if (categoriesFail) return jsonReply(500, {'message': '서버 고장'});
        if (categoriesReply != null) return categoriesReply!.future;
        return jsonReply(200, {'items': categories});
      case ('POST', '/app/categories'):
        return categoryReply!.future;
      case ('POST', '/app/words/draw'):
        draws++;
        if (drawReply != null) return drawReply!.future;
        return jsonReply(200, {'words': [for (var i = 1; i <= 3; i++) {'id': '$draws회$i', 'text': '$draws회$i', 'locked': false}]});
      case ('POST', '/app/ideas'):
        return jsonReply(201, {'idea': {'id': 'i1', 'title': '제목', 'content': '제미나이 아이디어', 'words': [], 'source': 'gemini'}});
      case ('POST', '/app/ideas/i1/guide'):
        guideCalls++;
        if (guideReply != null) return guideReply!.future;
        return _guide();
      case ('GET', '/app/saved-ideas'):
        return jsonReply(200, {'items': []});
      case ('PUT', '/app/posts/p1/reaction'):
        reactionCalls++;
        if (reactionReply != null) return reactionReply!.future;
        return reaction();
      case ('POST', '/app/posts'):
        postCalls++;
        if (postReply != null) return postReply!.future;
        return jsonReply(201, {'postId': 'p9'});
      case ('POST', '/app/shares'):
        if (shareWithoutLink) return jsonReply(201, {'postId': 'p8'});
        // 서버는 자기 설정값으로 주소를 만든다. 공개 주소를 모르는 서버는 localhost를 준다.
        return jsonReply(201, {'postId': 'p8', 'shareCode': 'abc123', 'shareUrl': 'http://localhost:8080/s/abc123'});
      case ('GET', '/app/posts'):
        feedLoads++;
        return jsonReply(200, {
          'items': [
            // 한국 시간으로는 12월 15일 0시 30분에 올린 글
            {'id': 'p1', 'ideaId': 'i1', 'title': '글', 'content': '내용', 'words': [], 'authorName': '철수', 'createdAt': '2026-12-14T15:30:00Z'},
          ],
        });
      default:
        return jsonReply(404, {'message': '없음'});
    }
  }

  static http.Response _guide() => jsonReply(201, {
        'guide': {'ideaId': 'i1', 'kind': 'general', 'label': '실행 계획', 'summary': '계획 요약', 'source': 'gemini'},
      });
  static http.Response guide() => _guide();
  static http.Response reaction() => jsonReply(200, {
        'postId': 'p1',
        'myReaction': 'like',
        'reactions': {'like': 1, 'meh': 0, 'dislike': 0},
      });
}

void main() {
  late _Server server;

  setUp(() {
    server = _Server();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => ApiService().logout());

  Future<void> run(WidgetTester tester, Widget app, Future<void> Function() body, {bool login = true}) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await ApiService().setBaseUrl('http://test.local');
      if (login) await ApiService().login(id: 'tester', pw: 'pw');
      await tester.pumpWidget(app);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await body();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 60));
    }, () => MockClient(server.handle));
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> drawAndCreate(WidgetTester tester, {bool create = true}) async {
    await tap(tester, find.widgetWithText(ChoiceChip, '서버분야'));
    await tap(tester, find.text('단어 뽑기'));
    if (create) await tap(tester, find.text('아이디어 만들기'));
  }

  Future<void> openMenu(WidgetTester tester, String item) async {
    await tap(tester, find.byTooltip('메뉴 열기'));
    await tap(tester, find.text(item));
  }

  group('화면 이동', () {
    testWidgets('기록 화면에서 메뉴로 로그아웃하면 로그인 화면이 보인다', (tester) async {
      await run(tester, const IdeaApp(), () async {
        // given: 로그인한 회원이 기록 화면에 있다
        await openMenu(tester, '아이디어 기록');
        expect(find.text('아이디어 만들러 가기'), findsOneWidget);

        // when: 메뉴에서 로그아웃한다
        await openMenu(tester, '로그아웃');

        // then: 로그인 화면이 보인다
        expect(find.text('아이디어 뽑기 로그인'), findsOneWidget);
        expect(find.text('아이디어 만들러 가기'), findsNothing);
      });
    });

    testWidgets('기록 화면에서 메뉴로 홈에 돌아가면 뽑아 둔 단어와 아이디어가 남아 있다', (tester) async {
      await run(tester, const IdeaApp(), () async {
        // given: 홈에서 단어를 뽑아 아이디어를 만들고 기록 화면으로 갔다
        await drawAndCreate(tester);
        expect(find.text('제미나이 아이디어'), findsOneWidget);
        await openMenu(tester, '아이디어 기록');

        // when: 메뉴에서 홈을 누른다
        await openMenu(tester, '홈 (아이디어 뽑기)');

        // then: 만들던 아이디어가 그대로 있다
        expect(find.text('제미나이 아이디어'), findsOneWidget);
      });
    });

    testWidgets('로그인이 만료되어 요청이 거절되면 로그인 화면으로 돌아간다', (tester) async {
      await run(tester, const IdeaApp(), () async {
        // given: 홈에 있는 동안 토큰이 만료됐고 갱신도 안 된다
        await tap(tester, find.widgetWithText(ChoiceChip, '서버분야'));
        server.tokenExpired = true;

        // when: 단어를 뽑는다
        await tester.tap(find.text('단어 뽑기'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // then: 로그인 화면이 보인다
        expect(find.text('아이디어 뽑기 로그인'), findsOneWidget);
      });
    });
  });

  group('실행 계획', () {
    testWidgets('실행 계획 보기를 연달아 눌러도 서버는 한 번만 부르고 창도 하나만 뜬다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        // given: 아이디어가 있고 실행 계획 응답이 늦다
        await drawAndCreate(tester);
        server.guideReply = Completer();

        // when: 응답 전에 두 번 누른다
        await tester.tap(find.text('실행 계획 보기'));
        await tester.pump();
        await tester.tap(find.text('실행 계획 보기'));
        await tester.pump();
        server.guideReply!.complete(_Server.guide());
        await tester.pumpAndSettle();

        // then
        expect(server.guideCalls, 1);
        expect(find.text('실행 계획 안내'), findsOneWidget);
      });
    });

    testWidgets('실행 계획을 불러오는 동안 다시 만들기 버튼이 만드는 중으로 바뀌지 않는다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        // given
        await drawAndCreate(tester);
        server.guideReply = Completer();

        // when: 실행 계획을 불러오는 중이다
        await tester.tap(find.text('실행 계획 보기'));
        await tester.pump();

        // then: 아이디어를 만드는 중이라고 하지 않는다
        expect(find.text('만드는 중…'), findsNothing);

        server.guideReply!.complete(_Server.guide());
        await tester.pumpAndSettle();
      });
    });
  });

  group('비로그인', () {
    testWidgets('비로그인으로 카테고리를 추가하려 하면 서버 오류 대신 로그인이 필요하다고 알린다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        // when
        await tap(tester, find.byTooltip('새 카테고리 추가'));
        if (find.widgetWithText(TextField, '카테고리 이름').evaluate().isNotEmpty) {
          await tester.enterText(find.widgetWithText(TextField, '카테고리 이름'), '수학');
          await tester.tap(find.widgetWithText(FilledButton, '추가'));
        }
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // then
        expect(find.textContaining('Authorization'), findsNothing);
        expect(find.textContaining('로그인'), findsWidgets);
      });
    });

    testWidgets('비로그인으로 피드를 열면 서버 오류 대신 로그인이 필요하다고 알린다', (tester) async {
      await run(tester, const MaterialApp(home: FeedScreen()), login: false, () async {
        await tester.pumpAndSettle();
        expect(find.textContaining('Authorization'), findsNothing);
        expect(find.textContaining('로그인'), findsWidgets);
      });
    });
  });

  group('카테고리', () {
    testWidgets('카테고리 추가를 기다리는 동안 다른 카테고리에서 뽑은 단어는 추가가 끝나도 남아 있다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        // given: 카테고리 추가를 요청해 두었다
        server.categoryReply = Completer();
        await tap(tester, find.byTooltip('새 카테고리 추가'));
        await tester.enterText(find.widgetWithText(TextField, '카테고리 이름'), '수학');
        await tester.tap(find.widgetWithText(FilledButton, '추가'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // when: 기다리는 동안 다른 카테고리에서 단어를 뽑았고, 그 뒤 추가가 끝났다
        await tester.tap(find.widgetWithText(ChoiceChip, '서버분야'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('단어 뽑기'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('1회1'), findsOneWidget);
        server.categories.add({'id': 'c2', 'name': '수학', 'wordCount': 25});
        server.categoryReply!.complete(jsonReply(201, {'category': {'id': 'c2', 'name': '수학', 'wordCount': 25}}));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        // then: 뽑아 둔 단어가 그대로 있다
        expect(find.text('1회1'), findsOneWidget);
      });
    });

    testWidgets('검색 추천 목록을 손가락으로 밀어 넘겨도 카테고리가 선택되지 않는다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        // given: 검색창을 눌러 추천 목록이 열렸다
        await tap(tester, find.widgetWithText(TextField, '카테고리 검색 또는 선택'));
        final first = find.widgetWithText(ListTile, '동물');
        expect(first, findsOneWidget);

        // when: 목록을 위로 밀어 넘긴다
        await tester.drag(first, const Offset(0, -80));
        await tester.pumpAndSettle();

        // then: 아무 카테고리도 선택되지 않았다
        expect(find.textContaining('카테고리가 선택되었어요'), findsNothing);
      });
    });

    testWidgets('카테고리를 불러오는 동안 불러오는 중이라고 보여 준다', (tester) async {
      server.categoriesReply = Completer();
      await run(tester, const MaterialApp(home: HomePage()), () async {
        // then: 응답 전에는 진행 표시나 안내가 있다
        final busy = find.byType(LinearProgressIndicator).evaluate().isNotEmpty ||
            find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
            find.textContaining('불러오는 중').evaluate().isNotEmpty;
        expect(busy, isTrue);
        server.categoriesReply!.complete(jsonReply(200, {'items': server.categories}));
        await tester.pumpAndSettle();
      });
    });
  });

  group('피드', () {
    testWidgets('피드의 날짜는 한국 시간 기준으로 보여 준다', (tester) async {
      await run(tester, const MaterialApp(home: FeedScreen()), () async {
        await tester.pumpAndSettle();
        final local = DateTime.parse('2026-12-14T15:30:00Z').toLocal();
        expect(find.text('${local.month}월 ${local.day}일'), findsOneWidget);
      });
    });
  });

  group('그 밖의 구성요소', () {
    testWidgets('마우스로 검색 추천 목록의 카테고리를 누르면 선택된다', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        // given: 검색창을 눌러 추천 목록이 열렸다
        await tap(tester, find.widgetWithText(TextField, '카테고리 검색 또는 선택'));

        // when: 마우스로 누른다
        await tester.tap(find.widgetWithText(ListTile, '직업'), kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();

        // then
        expect(find.textContaining('‘직업’ 카테고리가 선택되었어요'), findsOneWidget);
      });
    });

    testWidgets('링크를 만들 수 없을 때는 복사 버튼 이름이 글 복사다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        // given: 비로그인으로 아이디어를 만들었다
        await tap(tester, find.byType(ChoiceChip).first);
        await tap(tester, find.text('단어 뽑기'));
        await tap(tester, find.text('아이디어 만들기'));

        // then: 글만 복사할 수 있으므로 링크 복사라고 하지 않는다
        expect(find.text('링크 복사'), findsNothing);
        expect(find.text('글 복사'), findsOneWidget);
      });
    });

    testWidgets('로그인해서 만든 아이디어의 복사 버튼 이름은 링크 복사다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        await drawAndCreate(tester);
        expect(find.text('링크 복사'), findsOneWidget);
      });
    });

    testWidgets('첫 화면인 홈에는 눌러도 갈 곳이 없는 뒤로가기 버튼이 없다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        expect(find.byTooltip('뒤로가기'), findsNothing);
      });
    });

    testWidgets('피드 화면에서도 메뉴를 열 수 있다', (tester) async {
      await run(tester, const MaterialApp(home: FeedScreen()), () async {
        await tester.pumpAndSettle();
        expect(find.byTooltip('메뉴 열기'), findsOneWidget);
      });
    });

    testWidgets('카테고리를 바꾸면 앞 카테고리에 적은 방향성은 지워진다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        // given: 한 카테고리에 방향성을 적었다
        final direction = find.widgetWithText(TextField, '방향성 (선택사항, 200자 이내)');
        await tap(tester, find.byType(ChoiceChip).at(0));
        await tester.enterText(direction, '매콤한 캠핑 요리');

        // when: 다른 카테고리를 고른다
        await tap(tester, find.byType(ChoiceChip).at(1));

        // then
        expect(tester.widget<TextField>(direction).controller!.text, isEmpty);
      });
    });

    testWidgets('첫 단어 뽑기를 기다리는 동안 뽑는 중이라고 보여 준다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        // given: 뽑기 응답이 늦다
        server.drawReply = Completer();
        await tap(tester, find.widgetWithText(ChoiceChip, '서버분야'));

        // when
        await tester.tap(find.text('단어 뽑기'));
        await tester.pump();

        // then
        expect(find.text('뽑는 중…'), findsOneWidget);

        server.drawReply!.complete(jsonReply(200, {'words': [for (var i = 1; i <= 3; i++) {'id': 'w$i', 'text': '단어$i', 'locked': false}]}));
        await tester.pumpAndSettle();
        expect(find.text('단어1'), findsOneWidget);
      });
    });
  });

  group('2차 점검', () {
    testWidgets('메뉴로 기록과 피드를 오가도 화면이 쌓이지 않아 뒤로가기 한 번이면 홈이다', (tester) async {
      await run(tester, const IdeaApp(), () async {
        // given: 기록 → 피드 → 기록 순서로 메뉴를 눌렀다
        await openMenu(tester, '아이디어 기록');
        await openMenu(tester, '피드 (공유된 아이디어)');
        await openMenu(tester, '아이디어 기록');

        // when: 뒤로가기를 한 번 누른다
        await tap(tester, find.byTooltip('뒤로가기'));

        // then: 홈이다
        expect(find.widgetWithText(AppBar, '아이디어 뽑기'), findsOneWidget);
      });
    });

    testWidgets('피드에서 반응을 누르면 목록을 다시 불러오지 않고 그 글의 숫자만 바뀐다', (tester) async {
      await run(tester, const MaterialApp(home: FeedScreen()), () async {
        await tester.pumpAndSettle();

        // when
        await tap(tester, find.byIcon(Icons.thumb_up_alt_outlined));

        // then
        expect(server.feedLoads, 1);
        expect(find.byIcon(Icons.thumb_up), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
      });
    });

    testWidgets('피드에서 반응을 연달아 눌러도 서버에는 한 번만 보낸다', (tester) async {
      await run(tester, const MaterialApp(home: FeedScreen()), () async {
        await tester.pumpAndSettle();
        server.reactionReply = Completer();

        // when: 응답 전에 두 번 누른다
        await tester.tap(find.byIcon(Icons.thumb_up_alt_outlined));
        await tester.pump();
        await tester.tap(find.byIcon(Icons.thumb_up_alt_outlined));
        await tester.pump();
        server.reactionReply!.complete(_Server.reaction());
        await tester.pumpAndSettle();

        // then
        expect(server.reactionCalls, 1);
      });
    });

    testWidgets('피드에 올리기를 연달아 눌러도 서버에는 한 번만 보낸다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        await drawAndCreate(tester);
        server.postReply = Completer();

        // when
        await tester.tap(find.text('피드에 올리기'));
        await tester.pump();
        await tester.tap(find.text('피드에 올리기'));
        await tester.pump();
        server.postReply!.complete(jsonReply(201, {'postId': 'p9'}));
        await tester.pump(const Duration(milliseconds: 300));

        // then
        expect(server.postCalls, 1);
      });
    });

    testWidgets('서버가 공유 링크를 주지 않으면 복사했다고 하지 않고 실패를 알린다', (tester) async {
      server.shareWithoutLink = true;
      await run(tester, const MaterialApp(home: HomePage()), () async {
        await drawAndCreate(tester);

        // when
        await tester.tap(find.text('링크 복사'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // then
        expect(find.textContaining('복사되었어요'), findsNothing);
        expect(find.textContaining('링크를 만들지 못했어요'), findsOneWidget);
      });
    });

    testWidgets('공유 링크는 서버가 준 localhost 주소가 아니라 앱이 접속한 서버 주소로 만든다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), () async {
        // given: 앱은 http://test.local 서버에 접속해 있다
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
        await drawAndCreate(tester);

        // when
        await tester.tap(find.text('링크 복사'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        // then: 다른 기기에서도 열리는 주소다
        expect(find.textContaining('http://test.local/s/abc123'), findsOneWidget);
        expect(find.textContaining('localhost'), findsNothing);
      });
    });

    testWidgets('비로그인으로 다시 만들기를 누르면 매번 앞과 다른 문장이 나온다', (tester) async {
      await run(tester, const MaterialApp(home: HomePage()), login: false, () async {
        // given
        await tap(tester, find.byType(ChoiceChip).first);
        await tap(tester, find.text('단어 뽑기'));
        await tap(tester, find.text('아이디어 만들기'));
        String content() => tester.widget<IdeaCard>(find.byType(IdeaCard)).idea.content;

        // when, then: 여러 번 눌러도 직전과 같은 문장이 나오지 않는다
        for (var i = 0; i < 20; i++) {
          final before = content();
          await tap(tester, find.text('다시 만들기'));
          expect(content(), isNot(before));
        }
      });
    });

    testWidgets('카테고리를 불러오지 못했을 때 전체 목록을 열면 빈 화면 대신 이유를 알린다', (tester) async {
      server.categoriesFail = true;
      await run(tester, const MaterialApp(home: HomePage()), () async {
        await tester.pumpAndSettle();

        // when
        await tap(tester, find.byTooltip('전체 카테고리 보기'));

        // then
        expect(find.text('불러온 카테고리가 없어요'), findsOneWidget);
      });
    });
  });
}
