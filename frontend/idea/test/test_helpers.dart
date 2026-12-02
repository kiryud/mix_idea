import 'dart:math';

/// 항상 같은 값을 내는 가짜 난수. 확률로 갈리는 코드를 정해진 결과로 확인할 때 쓴다.
class FixedRandom implements Random {
  final double doubleValue;
  final int intValue;

  FixedRandom({this.doubleValue = 0, this.intValue = 0});

  @override
  double nextDouble() => doubleValue;

  @override
  int nextInt(int max) => intValue % max;

  @override
  bool nextBool() => false;
}
