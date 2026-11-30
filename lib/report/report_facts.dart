import '../data/stock_item.dart';
import '../logic/formatting.dart';
import 'daily_report.dart';
import 'report_text.dart';
import 'template_summary.dart';

// the facts the ai gets (rule 10): every number already worked out by the app, plus the notes word for word
// never prices or anything personal, only stock items, menu item names, counts and notes
// the app decides what goes in each list and in what order, no thresholds: every gap and every finished container is in
// each gap's note sits next to its own numbers so the ai links the right note to the right item
// owner wording only, the word "tally" is never in here
//
// written so the ai can copy it straight into sentences:
// - labels are plain words with spaces ("containers finished"), not code names like containers_finished,
//   since the ai used to copy those code names into the owner's summary
// - every amount already has its unit, written the same way the report writes it ("2,200 ml", "3 cartons",
//   "6 packs"), so the ai never glues a number and a unit together by itself (like "2200ml")
// - nothing is null, a missing value is just left out, so the word "null" cant end up in the text
Map<String, Object?> reportFacts(DailyReport report) {
  final day = report.day;
  final from = day.coversFrom;
  final note = day.dayNote;

  return {
    'date': formatLongDate(day.businessDate),
    if (from != null) 'this count covers': formatCovers(from, day.businessDate),
    'menu items ordered today': report.madeTotal,
    // every number item whose gap isnt 0, biggest first (compared to what the orders explain), with its note
    // no threshold, a gap of 1 piece is listed too
    'items used more or less than the orders explain': [
      for (final row in rankedGapRows(report))
        {
          'item': row.item.name,
          'used': amountText(row.item, row.actual!),
          'the orders explain': amountText(row.item, row.expected!),
          'difference': _differenceText(row),
          if (_hasText(row.line.note)) 'staff note': row.line.note,
        },
    ],
    'items that matched the orders': [
      for (final row in matchedRows(report)) row.item.name,
    ],
    'items to restock': [
      for (final row in report.restock)
        {
          'item': row.item.name,
          'left': endText(row),
          'restock level': row.item.lowText,
          if (_hasText(row.line.note)) 'staff note': row.line.note,
        },
    ],
    // every container finished today, what it held vs what the orders since the last one explain (rule 7)
    // no judging and no difference worked out, the owner reads both amounts
    'containers finished': [
      for (final check in report.checks)
        {
          'item': check.item.name,
          'finished': formatContainers(
            check.containers.toDouble(),
            check.item.containerName,
          ),
          'they held': amountText(check.item, check.containerTotal),
          'orders counted since': check.sinceDate == day.businessDate
              ? 'today'
              : formatShortDate(check.sinceDate),
          // no recipe uses the item, so there is nothing to compare with
          'the orders explain': check.expectedSinceLast == null
              ? 'nothing, no recipe uses it'
              : amountText(check.item, check.expectedSinceLast!),
        },
    ],
    'ordered with no recipe yet': report.noRecipe,
    'opening count items': [
      for (final row in report.usage)
        if (row.isOpening) row.item.name,
    ],
    'what an opening count means': openingText,
    'closed days': [
      for (final date in report.closedDates) formatShortDate(date),
    ],
    if (_hasText(note)) 'day note': note,
    // the closing line, the same text the template uses, empty when there are gaps
    'closing line': templateSummary(report).fine,
  };
}

// the gap in words with its unit, like "3 pcs more than the orders explain" or "1 pack less than the orders explain"
String _differenceText(UsageRow row) {
  final way = row.gap! > 0 ? 'more' : 'less';
  return '${amountText(row.item, row.gap!.abs())} $way than the orders explain';
}

bool _hasText(String? text) => text != null && text.trim().isNotEmpty;
