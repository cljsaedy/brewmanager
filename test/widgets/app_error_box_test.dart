import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:brewmanager/widgets/app_error_box.dart';

// the box shown in place of a broken part of a screen (release build only, see main.dart)
void main() {
  testWidgets('shows the message with no theme around it', (tester) async {
    await tester.pumpWidget(const AppErrorBox());

    expect(find.text(appErrorText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits in a tiny space without overflowing', (tester) async {
    await tester.pumpWidget(
      const Center(
        child: SizedBox(width: 80, height: 30, child: AppErrorBox()),
      ),
    );

    expect(find.text(appErrorText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
