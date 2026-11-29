import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:brewmanager/data/email_settings_store.dart';
import 'package:brewmanager/main.dart';
import 'package:brewmanager/owner/owner_section_screen.dart';
import 'package:brewmanager/owner/recovery_code_screen.dart';
import 'package:brewmanager/security/key_store.dart';

import '../helpers/tablet_screen.dart';
import '../helpers/test_database.dart';

// the owner section sending the new recovery code email right away after forgot pin (rule 11)
void main() {
  late Database db;
  late MemoryKeyStore keys;
  // how many emails the fake mailjet got
  late int mailjetCalls;

  setUp(() async {
    db = await openTestDatabase(noIsolate: true);
    keys = MemoryKeyStore();
    mailjetCalls = 0;
    await EmailSettingsStore(db, keys).saveEmails(
      ownerEmail: 'owner@example.com',
      senderEmail: 'reports@example.com',
    );
    keys.values[ApiKey.mailjetKey] = 'test-key';
    keys.values[ApiKey.mailjetSecret] = 'test-secret';
    await db.insert('outbox', {
      'kind': 'recovery',
      'subject': 'BrewManager PIN recovery code',
      'html_body': '<h2>7KQ2-M9XA</h2>',
      'created_at': '2026-11-02T10:00:00.000Z',
    });
  });

  tearDown(() async {
    await db.close();
  });

  // a fake mailjet that takes every email
  http.Client mailjetOk() {
    return MockClient((_) async {
      mailjetCalls++;
      return http.Response('{"Messages":[{"Status":"success"}]}', 200);
    });
  }

  // the tabs and the sender use the db on their own, so give them real time
  Future<void> waitForDb(WidgetTester tester) async {
    for (var round = 0; round < 10; round++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
  }

  Future<String?> recoveryStatus(WidgetTester tester) async {
    final rows = await tester.runAsync(
      () => db.query('outbox', where: "kind = 'recovery'"),
    );
    return rows!.single['status'] as String?;
  }

  Future<void> openOwner(WidgetTester tester, {required bool send}) async {
    useTabletScreen(tester);
    await tester.pumpWidget(
      BrewManagerApp(
        home: OwnerSectionScreen(
          db: db,
          keys: keys,
          httpClient: mailjetOk(),
          sendEmailsOnOpen: send,
        ),
      ),
    );
    await waitForDb(tester);
  }

  testWidgets('sendEmailsOnOpen sends the waiting recovery email', (
    tester,
  ) async {
    await openOwner(tester, send: true);

    expect(mailjetCalls, 1);
    expect(await recoveryStatus(tester), 'sent');
  });

  testWidgets('a normal pin open does not send by itself', (tester) async {
    await openOwner(tester, send: false);

    expect(mailjetCalls, 0);
    expect(await recoveryStatus(tester), 'queued');
  });

  testWidgets(
    'after forgot pin, "I saved it" opens the owner section that sends',
    (tester) async {
      useTabletScreen(tester);
      await tester.pumpWidget(
        BrewManagerApp(
          home: RecoveryCodeScreen(code: '7KQ2-M9XA', db: db),
        ),
      );
      await tester.tap(find.text('I saved it'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final owner = tester.widget<OwnerSectionScreen>(
        find.byType(OwnerSectionScreen),
      );
      expect(owner.sendEmailsOnOpen, isTrue);
    },
  );
}
