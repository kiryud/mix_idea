import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idea/main.dart';
import 'package:idea/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // 로그인하지 않은 상태(게스트)라 서버 대신 기본 카테고리를 쓴다
    await ApiService().logout();
  });

  Future<List<String>> pumpHomeAndReadChips(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pump();
    await tester.pump();
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    return chips.map((c) => (c.label as Text).data!).toList();
  }

  testWidgets('게스트 홈의 상단 카테고리 칩은 3개이고 모두 기본 카테고리다', (tester) async {
    final names = await pumpHomeAndReadChips(tester);

    expect(names.length, 3);
    expect(names.toSet().length, 3, reason: '같은 카테고리가 두 번 나오면 안 된다');
    for (final n in names) {
      expect(kFallbackCats, contains(n));
    }
  });

  testWidgets('칩을 누르면 그 카테고리가 선택된다', (tester) async {
    final names = await pumpHomeAndReadChips(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, names.first));
    await tester.pump();

    final selected = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .where((c) => c.selected)
        .map((c) => (c.label as Text).data)
        .toList();
    expect(selected, [names.first]);
  });
}
