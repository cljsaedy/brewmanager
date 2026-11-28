import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_database.dart';

// runs evaluation/ai_pass_rate.sql on made up days, so the query is known to work before chapter 4
void main() {
  late Database db;
  late List<String> queries;

  setUp(() async {
    db = await openTestDatabase();
    // the file has 2 queries split by ";", the last piece after the 2nd ";" is empty
    final text = await File('evaluation/ai_pass_rate.sql').readAsString();
    queries = [
      for (final part in text.split(';'))
        if (part.replaceAll(RegExp(r'--.*'), '').trim().isNotEmpty) part,
    ];
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> day(
    String date,
    String? outcome, {
    String status = 'submitted',
  }) {
    return db.insert('business_days', {
      'business_date': date,
      'status': status,
      'ai_outcome': outcome,
    });
  }

  test('pass rate counts only days the ai answered', () async {
    await day('2026-12-01', 'ai');
    await day('2026-12-02', 'ai');
    await day('2026-12-03', 'ai');
    await day('2026-12-04', 'check_failed');
    await day('2026-12-05', 'no_key');
    await day('2026-12-06', 'call_failed');
    await day('2026-12-07', 'call_failed');
    await day('2026-12-08', 'already_sent');
    // left out: a closed day, a day with no outcome, the draft
    await day('2026-12-09', null, status: 'closed');
    await day('2026-12-10', null);
    await day('2026-12-11', null, status: 'draft');

    final row = (await db.rawQuery(queries[0])).single;

    expect(row['passed'], 3);
    expect(row['failed_checks'], 1);
    expect(row['ai_answered'], 4);
    // 3 / (3 + 1) = 75%
    expect(row['pass_rate_percent'], 75.0);
    expect(row['no_key'], 1);
    expect(row['call_failed'], 2);
    expect(row['already_sent'], 1);
    expect(row['first_day'], '2026-12-01');
    expect(row['last_day'], '2026-12-08');
  });

  test('no ai answers yet gives no pass rate instead of an error', () async {
    await day('2026-12-01', 'no_key');

    final row = (await db.rawQuery(queries[0])).single;

    expect(row['pass_rate_percent'], isNull);
    expect(row['no_key'], 1);
  });

  test('the per day list is in date order', () async {
    await day('2026-12-02', 'check_failed');
    await day('2026-12-01', 'ai');

    final rows = await db.rawQuery(queries[1]);

    expect(
      [for (final r in rows) r['business_date']],
      ['2026-12-01', '2026-12-02'],
    );
    expect(rows.first['ai_outcome'], 'ai');
  });
}
