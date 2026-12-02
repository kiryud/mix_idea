import 'package:flutter_test/flutter_test.dart';
import 'package:idea/models/models.dart';

import 'test_helpers.dart';

void main() {
  group('parseTier', () {
    test('서버 등급 문자열을 대소문자와 상관없이 등급으로 바꾼다', () {
      expect(parseTier('rare'), Tier.rare);
      expect(parseTier('EPIC'), Tier.epic);
      expect(parseTier('Unique'), Tier.unique);
      expect(parseTier('legend'), Tier.legend);
      expect(parseTier('mystic'), Tier.mystic);
    });

    test('등급이 없거나 모르는 값이면 확률 경계에 따라 뽑는다', () {
      Tier at(double x) => parseTier(null, FixedRandom(doubleValue: x));
      expect(at(0.0), Tier.rare);
      expect(at(0.5199), Tier.rare);
      expect(at(0.52), Tier.epic);
      expect(at(0.80), Tier.unique);
      expect(at(0.94), Tier.legend);
      expect(at(0.98), Tier.mystic);
      expect(parseTier('unknown', FixedRandom(doubleValue: 0.99)), Tier.mystic);
    });
  });

  group('bestOf', () {
    test('빈 목록이면 레어', () {
      expect(bestOf([]), Tier.rare);
    });

    test('가장 높은 등급을 고른다', () {
      expect(bestOf([Tier.epic, Tier.legend, Tier.rare]), Tier.legend);
    });
  });

  group('IdeaItem.fromJson', () {
    test('grade가 없으면 단어 중 가장 높은 등급을 쓴다', () {
      final idea = IdeaItem.fromJson({
        'id': 'i1',
        'words': [
          {'id': 'w1', 'text': '수달', 'tier': 'rare'},
          {'id': 'w2', 'text': '등대', 'tier': 'unique'},
        ],
      });
      expect(idea.grade, Tier.unique);
      expect(idea.words.map((w) => w.text), ['수달', '등대']);
    });

    test('grade가 있으면 단어 등급보다 우선한다', () {
      final idea = IdeaItem.fromJson({
        'grade': 'epic',
        'words': [
          {'id': 'w1', 'text': '수달', 'tier': 'mystic'},
        ],
      });
      expect(idea.grade, Tier.epic);
    });

    test('단어가 문자열이면 레어 등급 단어로 만든다', () {
      final idea = IdeaItem.fromJson({
        'grade': 'rare',
        'words': ['우산', '등대'],
      });
      expect(idea.words.map((w) => w.text), ['우산', '등대']);
      expect(idea.words.every((w) => w.tier == Tier.rare), isTrue);
    });

    test('빈 값에는 기본값을 넣고, 잘못된 날짜는 지금 시각으로 바꾼다', () {
      final before = DateTime.now();
      final idea = IdeaItem.fromJson({'grade': 'rare', 'createdAt': 'not-a-date'});
      expect(idea.id, '');
      expect(idea.guideType, 'general');
      expect(idea.guideLabel, '실행 계획');
      expect(idea.source, 'gemini');
      expect(idea.hasGuide, isFalse);
      expect(idea.shareUrl, isNull);
      expect(idea.createdAt.isBefore(before), isFalse);
    });

    test('인자로 준 카테고리 이름이 JSON 값보다 우선한다', () {
      final idea = IdeaItem.fromJson(
        {'grade': 'rare', 'categoryName': '서버 이름'},
        categoryName: '화면 이름',
      );
      expect(idea.categoryName, '화면 이름');
    });
  });

  group('PostItem.fromJson', () {
    test('빈 값에는 기본값을 넣는다', () {
      final post = PostItem.fromJson({});
      expect(post.id, '');
      expect(post.words, isEmpty);
      expect(post.isMine, isFalse);
      expect(post.myReaction, isNull);
      expect(post.reactions.like, 0);
      expect(post.reactions.meh, 0);
      expect(post.reactions.dislike, 0);
    });

    test('반응 수와 내 반응을 읽는다', () {
      final post = PostItem.fromJson({
        'id': 'p1',
        'words': ['수달', 3],
        'isMine': true,
        'myReaction': 'like',
        'reactions': {'like': 2, 'meh': 1, 'dislike': 0},
      });
      expect(post.words, ['수달', '3']);
      expect(post.isMine, isTrue);
      expect(post.myReaction, 'like');
      expect(post.reactions.like, 2);
      expect(post.reactions.meh, 1);
    });
  });

  test('UserSession은 JSON으로 바꿨다가 되돌려도 값이 같다', () {
    const s = UserSession(
      uid: 'u1',
      id: 'student01',
      name: '학생',
      email: 'a@b.c',
      accessToken: 'access',
      refreshToken: 'refresh',
    );
    final back = UserSession.fromJson(s.toJson());
    expect(back.uid, 'u1');
    expect(back.id, 'student01');
    expect(back.name, '학생');
    expect(back.email, 'a@b.c');
    expect(back.accessToken, 'access');
    expect(back.refreshToken, 'refresh');
  });
}
