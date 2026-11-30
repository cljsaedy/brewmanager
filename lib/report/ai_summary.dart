import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../data/email_settings_store.dart';
import '../data/report_store.dart';
import '../security/key_store.dart';
import 'daily_email.dart';
import 'groq_client.dart';
import 'number_check.dart';
import 'report_facts.dart';
import 'summary_parts.dart';

// what happened when the app tried the ai summary
// saved in business_days.ai_outcome so the evaluation can count passed vs fell back (chapter 4)
enum SummaryOutcome {
  // the ai text passed the number check and is in the email now
  ai('ai'),
  // no groq key saved, the template stays
  noKey('no_key'),
  // the call failed: no internet, timeout, wrong key, groq error
  callFailed('call_failed'),
  // the ai answered but failed the app's checks: not the 5-part json shape, a number not in the facts,
  // the word "tally", markdown, or a code word like an underscore name (any of these = the whole template stays)
  checkFailed('check_failed'),
  // the ai text passed every check, but the daily email was already sent so it isnt changed anymore
  // counted on its own in the evaluation, not in the pass rate
  alreadySent('already_sent');

  const SummaryOutcome(this.dbValue);

  // the text saved in the db
  final String dbValue;
}

// tries to put the ai summary in a submitted day's daily email (rule 10)
// submit always queues the email with the template summary first, inside its transaction,
// so the day is never stuck waiting for the internet. this runs after that:
// if the ai text passes the number check it takes the template's place, if anything goes wrong the template stays
class AiSummary {
  AiSummary(this._db, this._keys, this._http);

  final Database _db;
  final KeyStore _keys;
  final http.Client _http;

  // app_settings key of the last try in words, shown in owner settings
  // like "call failed: ClientException: Failed host lookup" so a failure says what went wrong
  static const String lastTryKey = EmailSettingsStore.lastAiTryKey;

  // longest error text kept, a groq error body can be long
  static const int _maxErrorLength = 300;

  // what went wrong on this try, null when nothing did
  String? _problem;

  // never throws, every problem just keeps the template
  // the outcome is saved on the day every time, whatever it is, and the last try is saved in words
  Future<SummaryOutcome> improve(int dayId) async {
    _problem = null;
    final outcome = await _attempt(dayId);
    try {
      await _db.update(
        'business_days',
        {'ai_outcome': outcome.dbValue},
        where: 'id = ?',
        whereArgs: [dayId],
      );
      await _db.insert('app_settings', {
        'key': lastTryKey,
        'value': _lastTryText(outcome),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (_) {
      // only the notes are lost, the email is fine
    }
    return outcome;
  }

  // like "check failed: did not match: 4" or "call failed: GroqException: HTTP 401: ..."
  String _lastTryText(SummaryOutcome outcome) {
    final words = outcome.dbValue.replaceAll('_', ' ');
    final problem = _problem;
    if (problem == null) return words;
    final short = problem.length > _maxErrorLength
        ? '${problem.substring(0, _maxErrorLength)}...'
        : problem;
    return '$words: $short';
  }

  Future<SummaryOutcome> _attempt(int dayId) async {
    try {
      final key = await _keys.read(ApiKey.groqKey);
      if (key == null || key.isEmpty) return SummaryOutcome.noKey;

      final report = await ReportStore(_db).load(dayId);
      final facts = jsonEncode(reportFacts(report));

      final String text;
      try {
        text = await GroqClient(_http, key).summarize(facts);
      } catch (error) {
        // the error's text says what happened, like "Failed host lookup" = no internet
        _problem = error.toString();
        return SummaryOutcome.callFailed;
      }

      // the answer must be json in the 5-part shape, then every part must pass the checks
      final SummaryParts parts;
      try {
        parts = SummaryParts.fromJson(jsonDecode(text));
      } on FormatException catch (error) {
        _problem = 'not the summary shape: ${error.message}';
        return SummaryOutcome.checkFailed;
      }
      final problem = summaryProblem(parts, facts);
      if (problem != null) {
        _problem = problem;
        return SummaryOutcome.checkFailed;
      }

      // the email body and summary_source change together or not at all
      return await _db.transaction((txn) async {
        final changed = await txn.update(
          'outbox',
          {'html_body': dailyEmailHtml(report, parts, fromAi: true)},
          where: "kind = 'daily' AND day_id = ? AND status = 'queued'",
          whereArgs: [dayId],
        );
        if (changed == 0) return SummaryOutcome.alreadySent;

        await txn.update(
          'business_days',
          {'summary_source': 'ai'},
          where: 'id = ?',
          whereArgs: [dayId],
        );
        return SummaryOutcome.ai;
      });
    } catch (error) {
      // like secure storage not reading, the template stays and the day is fine
      _problem = error.toString();
      return SummaryOutcome.callFailed;
    }
  }
}

// words and marks the owner must never see in the summary (rule 10)
// tally = the barista's word, the owner reads orders
final RegExp _tallyWord = RegExp(r'\btall(y|ied|ies)\b', caseSensitive: false);

// markdown: * # or a backtick anywhere, or a line starting with a dash or dot like a bullet
// they would show as plain symbols in the email
final RegExp _markdown = RegExp(r'[*#`]|^\s*[-•]\s', multiLine: true);

// a code name leaking from the facts into the owner's text, like "containers_finished" or "null"
// an underscore never shows up in a normal sentence, and null is what code writes for "nothing"
final RegExp _codeWord = RegExp(r'_|\bnull\b', caseSensitive: false);

// checks every part of the ai summary, gives back what is wrong, or null when all of it passes
// any problem in any part = the whole template is used instead, never half ai and half template
// the number check runs on each part on its own so a mismatch says which part it was in
String? summaryProblem(SummaryParts parts, String facts) {
  for (final entry in parts.byKey.entries) {
    final text = entry.value;
    final check = checkNumbers(text, facts);
    if (!check.passed) {
      return 'did not match: ${check.mismatches.join(', ')} (in ${entry.key})';
    }
    if (_tallyWord.hasMatch(text)) {
      return 'used the word tally (in ${entry.key})';
    }
    if (_markdown.hasMatch(text)) {
      return 'used markdown or symbols (in ${entry.key})';
    }
    if (_codeWord.hasMatch(text)) {
      return 'used a code word like an underscore name (in ${entry.key})';
    }
  }
  if (parts.byKey.values.every((text) => text.isEmpty)) {
    return 'the answer was empty';
  }
  return null;
}
