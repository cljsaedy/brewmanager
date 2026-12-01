import 'package:flutter_test/flutter_test.dart';

import 'package:brewmanager/owner/analytics/usage_chart.dart';

void main() {
  group('niceStep', () {
    test('small amounts step by 1, never by half a piece', () {
      expect(niceStep(0), 1);
      expect(niceStep(3), 1);
      expect(niceStep(5), 1);
    });

    test('bigger amounts get a round step for about 5 lines', () {
      // 23 / 5 = 4.6 -> 5
      expect(niceStep(23), 5);
      // 48 / 5 = 9.6 -> 10
      expect(niceStep(48), 10);
      // 140 / 5 = 28 -> 50
      expect(niceStep(140), 50);
      // 8 / 5 = 1.6 -> 2
      expect(niceStep(8), 2);
    });
  });
}
