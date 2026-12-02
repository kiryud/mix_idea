import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:idea/models/models.dart';
import 'package:idea/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

IdeaItem _idea(String id, {String title = '제목'}) => IdeaItem(
      id: id,
      categoryId: 'c1',
      categoryName: '동물',
      title: title,
      content: '내용',
      words: [WordItem(id: 'w1', text: '수달')],
      grade: Tier.epic,
      createdAt: DateTime(2026, 12, 1),
    );

void main() {
  final storage = StorageService();

  // StorageService는 앱에서 하나만 쓰는 객체라 처음 한 번만 저장소를 읽는다.
  // 그래서 깨진 기록이 섞인 저장소를 처음에 넣어 두고, 읽기 결과부터 확인한다.
  setUpAll(() async {
    final valid = SavedRecord(
      id: 'old',
      categoryName: '동물',
      at: DateTime(2026, 11, 30),
      idea: _idea('old', title: '예전 아이디어'),
    );
    SharedPreferences.setMockInitialValues({
      'saved_idea_records': ['{깨진 JSON', jsonEncode(valid.toJson())],
    });
    await storage.init();
  });

  test('저장소에 깨진 기록이 있으면 건너뛰고 나머지를 읽는다', () {
    expect(storage.records.length, 1);
    expect(storage.records.single.idea.title, '예전 아이디어');
  });

  test('새로 저장한 아이디어는 맨 앞에 들어간다', () async {
    await storage.save(_idea('new'));
    expect(storage.records.map((r) => r.id), ['new', 'old']);
    expect(storage.isSaved('new'), isTrue);
  });

  test('같은 id를 다시 저장하면 하나만 남고 맨 앞으로 온다', () async {
    await storage.save(_idea('old', title: '고친 아이디어'));
    expect(storage.records.map((r) => r.id), ['old', 'new']);
    expect(storage.records.first.idea.title, '고친 아이디어');
  });

  test('가이드도 함께 저장되고 다시 읽을 수 있다', () async {
    const guide = GuideItem(
      ideaId: 'g1',
      kind: 'food',
      label: '만드는 법',
      requirementsLabel: '재료',
      feasible: true,
      summary: '요약',
      requirements: [GuideRequirement(name: '밀가루', detail: '200g')],
      steps: [GuideStep(order: 1, title: '반죽', description: '섞는다')],
      source: 'mock',
    );
    await storage.save(_idea('g1'), guide: guide);

    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList('saved_idea_records')!;
    final back = SavedRecord.fromJson(jsonDecode(stored.first));
    expect(back.guide!.label, '만드는 법');
    expect(back.guide!.requirements.single.name, '밀가루');
    expect(back.guide!.steps.single.title, '반죽');
  });

  test('삭제하면 목록과 저장소에서 모두 빠진다', () async {
    await storage.remove('new');
    expect(storage.isSaved('new'), isFalse);

    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList('saved_idea_records')!;
    expect(stored.any((s) => s.contains('"id":"new"')), isFalse);
  });

  test('id가 비어 있으면 저장됐다고 보지 않는다', () {
    expect(storage.isSaved(''), isFalse);
  });

  test('id가 없는 아이디어도 시각으로 id를 만들어 저장한다', () async {
    await storage.save(_idea(''));
    expect(storage.records.first.id, isNotEmpty);
  });

  test('바뀔 때마다 화면에 알린다', () async {
    var notified = 0;
    void listener() => notified++;
    storage.addListener(listener);
    await storage.save(_idea('n1'));
    await storage.remove('n1');
    storage.removeListener(listener);
    expect(notified, 2);
  });
}
