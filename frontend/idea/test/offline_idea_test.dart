import 'package:flutter_test/flutter_test.dart';
import 'package:idea/main.dart';
import 'package:idea/models/models.dart';

import 'test_helpers.dart';

void main() {
  group('makeOfflineIdea (게스트 모드 아이디어)', () {
    final words = [
      WordItem(id: 'w1', text: '수달', tier: Tier.rare),
      WordItem(id: 'w2', text: '등대', tier: Tier.legend),
      WordItem(id: 'w3', text: '우산', tier: Tier.epic),
    ];

    test('등급이 높은 단어부터 놓고 제목을 만든다', () {
      final idea = makeOfflineIdea(words, '동물', rnd: FixedRandom());
      expect(idea.words.map((w) => w.text), ['등대', '우산', '수달']);
      expect(idea.title, '등대 × 우산 × 수달 기획');
      expect(idea.grade, Tier.legend);
    });

    test('로컬 아이디어 표시(id local_, source mock)와 카테고리를 붙인다', () {
      final idea = makeOfflineIdea(words, '동물', rnd: FixedRandom());
      expect(idea.id, startsWith('local_'));
      expect(idea.categoryId, 'local_cat');
      expect(idea.categoryName, '동물');
      expect(idea.source, 'mock');
    });

    test('직전에 쓴 템플릿(prev)은 다시 고르지 않는다', () {
      // 난수가 항상 첫 후보를 고르게 해도, prev=0이면 0번 템플릿은 후보에서 빠진다
      final idea = makeOfflineIdea(words, '동물', prev: 0, rnd: FixedRandom());
      expect(idea.content, contains('카드를 모으는 컬렉션 앱'));
      expect(idea.content, isNot(contains('미니 게임')));
    });

    test('단어가 없으면 제목은 "아이디어"', () {
      final idea = makeOfflineIdea([], '동물', rnd: FixedRandom());
      expect(idea.title, '아이디어');
      expect(idea.grade, Tier.rare);
    });
  });

  group('extraText (등급별 덧붙는 문장)', () {
    test('레어는 덧붙이지 않는다', () {
      expect(extraText(Tier.rare, ['수달']), '');
    });

    test('에픽부터 첫 단어를 핵심 키워드로 쓴다', () {
      expect(extraText(Tier.epic, ['수달', '등대']), contains('핵심 키워드는 “수달”'));
    });

    test('미스틱은 희귀한 조합이라고 알린다', () {
      expect(extraText(Tier.mystic, ['수달']), contains('희귀한 조합'));
    });

    test('단어가 없어도 오류 없이 만든다', () {
      expect(extraText(Tier.unique, []), contains('핵심 키워드는 “”'));
    });
  });

  group('whenLabel (저장 시각 표시)', () {
    String ago(Duration d) => whenLabel(DateTime.now().subtract(d));

    test('경계마다 단위가 바뀐다', () {
      expect(ago(const Duration(seconds: 30)), '방금');
      expect(ago(const Duration(minutes: 5)), '5분 전');
      expect(ago(const Duration(minutes: 59)), '59분 전');
      expect(ago(const Duration(hours: 1)), '1시간 전');
      expect(ago(const Duration(hours: 23)), '23시간 전');
      expect(ago(const Duration(days: 1)), '1일 전');
      expect(ago(const Duration(days: 6)), '6일 전');
      expect(ago(const Duration(days: 7)), '1주 전');
      expect(ago(const Duration(days: 20)), '2주 전');
    });
  });
}
