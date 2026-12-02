import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idea/screens/login_screen.dart';
import 'package:idea/screens/signup_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('로그인 화면', () {
    Future<void> pumpLogin(WidgetTester tester, {VoidCallback? onGuest}) {
      return tester.pumpWidget(MaterialApp(
        home: LoginScreen(
          onLoginSuccess: () {},
          onGuestMode: onGuest ?? () {},
        ),
      ));
    }

    testWidgets('아이디나 비밀번호가 비어 있으면 오류 문구를 보여 준다', (tester) async {
      await pumpLogin(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '');
      await tester.enterText(fields.at(1), '');

      await _tapText(tester, '로그인');

      expect(find.text('아이디와 비밀번호를 모두 입력해 주세요.'), findsOneWidget);
    });

    testWidgets('게스트 버튼을 누르면 게스트 모드로 들어간다', (tester) async {
      var guest = false;
      await pumpLogin(tester, onGuest: () => guest = true);

      await _tapText(tester, '로그인 없이 게스트로 둘러보기 (오프라인 모드)');

      expect(guest, isTrue);
    });

    testWidgets('회원가입 버튼을 누르면 가입 화면으로 간다', (tester) async {
      await pumpLogin(tester);

      await _tapText(tester, '회원가입');
      await tester.pumpAndSettle();

      expect(find.byType(SignUpScreen), findsOneWidget);
    });
  });

  group('회원가입 화면', () {
    // 입력 칸 순서: 아이디, 비밀번호, 비밀번호 확인, 이름, 이메일, 생년월일
    Future<void> fillAndSubmit(
      WidgetTester tester, {
      String id = 'student01',
      String pw = 'pw1234',
      String pwConfirm = 'pw1234',
      String name = '학생',
      String email = 'a@b.c',
      String birth = '2000-01-01',
    }) async {
      await tester.pumpWidget(MaterialApp(home: SignUpScreen(onSuccess: () {})));
      final fields = find.byType(TextField);
      final values = [id, pw, pwConfirm, name, email, birth];
      for (var i = 0; i < values.length; i++) {
        await tester.enterText(fields.at(i), values[i]);
      }
      await _tapText(tester, '가입 완료');
    }

    testWidgets('필수 칸이 비어 있으면 오류 문구를 보여 준다', (tester) async {
      await fillAndSubmit(tester, name: '');
      expect(find.text('모든 필수 항목을 입력해 주세요.'), findsOneWidget);
    });

    testWidgets('비밀번호 확인이 다르면 오류 문구를 보여 준다', (tester) async {
      await fillAndSubmit(tester, pwConfirm: 'different');
      expect(find.text('비밀번호가 일치하지 않습니다.'), findsOneWidget);
    });

    testWidgets('이메일에 @가 없으면 오류 문구를 보여 준다', (tester) async {
      await fillAndSubmit(tester, email: 'abc.com');
      expect(find.text('올바른 이메일 형식을 입력해 주세요.'), findsOneWidget);
    });
  });
}
