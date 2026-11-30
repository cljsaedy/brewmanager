import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:brewmanager/data/count_line.dart';
import 'package:brewmanager/data/count_store.dart';
import 'package:brewmanager/data/menu_item.dart';
import 'package:brewmanager/data/menu_item_store.dart';
import 'package:brewmanager/data/recipe_store.dart';
import 'package:brewmanager/data/report_store.dart';
import 'package:brewmanager/data/stock_item.dart';
import 'package:brewmanager/data/stock_item_store.dart';
import 'package:brewmanager/data/submit_store.dart';
import 'package:brewmanager/logic/count_math.dart';
import 'package:brewmanager/logic/units.dart';
import 'package:brewmanager/report/daily_report.dart';

import '../helpers/test_database.dart';

// chapter 4 accuracy test (evaluation part 1)
// the same 3 days as evaluation/accuracy_scenario.docx, typed in through the app's real stores
// (the same code the screens call), then every number is checked against the hand worked answer
// if the sheet changes, this test has to change with it, they must always match
//
// day 1 = opening count, nothing is compared (rule 3)
// day 2 and 3 = compared: actual, expected, gap, container checks, restock, no recipe yet

const StockItem beans = StockItem(
  name: 'Espresso beans',
  category: 'Coffee',
  baseUnit: BaseUnit.g,
  countType: CountType.container,
  containerLabel: 'bag',
  containerSize: 1000,
  lowMode: LowMode.containers,
  lowValue: 1,
);

const StockItem milk = StockItem(
  name: 'Fresh milk',
  category: 'Dairy',
  baseUnit: BaseUnit.ml,
  countType: CountType.container,
  containerLabel: 'carton',
  containerSize: 1000,
  lowMode: LowMode.containers,
  lowValue: 2,
);

const StockItem wings = StockItem(
  name: 'Chicken wings',
  category: 'Food',
  baseUnit: BaseUnit.pcs,
  countType: CountType.number,
  lowMode: LowMode.exact,
  lowValue: 12,
);

const StockItem fries = StockItem(
  name: 'Fries pack',
  category: 'Food',
  baseUnit: BaseUnit.pcs,
  countType: CountType.number,
  containerLabel: 'pack',
  lowMode: LowMode.exact,
  lowValue: 18,
);

void main() {
  late Database db;
  late CountStore counts;
  late SubmitStore submits;
  // fake clock, moved to each day's closing time below
  late DateTime now;

  late int beansId;
  late int milkId;
  late int wingsId;
  late int friesId;
  late int latteId;
  late int americanoId;
  late int wingsMenuId;
  late int friesMenuId;
  late int waffleId;

  setUp(() async {
    db = await openTestDatabase();
    // setup is done the day before the first count, so every recipe is active on all 3 days (rule 12)
    now = DateTime.utc(2026, 11, 1, 10);
    counts = CountStore(db, clock: () => now);
    submits = SubmitStore(db, clock: () => now);
    final stock = StockItemStore(db);
    final menu = MenuItemStore(db, clock: () => now);
    final recipes = RecipeStore(db, clock: () => now);

    beansId = await stock.add(beans);
    milkId = await stock.add(milk);
    wingsId = await stock.add(wings);
    friesId = await stock.add(fries);

    latteId = await menu.add(const MenuItem(name: 'Latte', category: 'Coffee'));
    americanoId = await menu.add(
      const MenuItem(name: 'Americano', category: 'Coffee'),
    );
    wingsMenuId = await menu.add(
      const MenuItem(name: 'Chicken Wings (6 pcs)', category: 'Food'),
    );
    friesMenuId = await menu.add(
      const MenuItem(name: 'French Fries', category: 'Food'),
    );
    // waffle has no recipe on purpose, it must show as "no recipe yet"
    waffleId = await menu.add(const MenuItem(name: 'Waffle', category: 'Food'));

    // the recipes on the sheet
    await recipes.addLine(latteId, beansId, 18);
    await recipes.addLine(latteId, milkId, 200);
    await recipes.addLine(americanoId, beansId, 18);
    await recipes.addLine(wingsMenuId, wingsId, 6);
    await recipes.addLine(friesMenuId, friesId, 1);

    // the first count date picked in the setup wizard
    await db.insert('app_settings', {
      'key': CountStore.firstCountDateKey,
      'value': '2026-11-02',
    });
  });

  tearDown(() async {
    await db.close();
  });

  // ---- the barista's actions, the same calls the screens make ----

  // the draft read fresh, every action below works on the newest saved values
  Future<CountRow> row(int itemId) async {
    final draft = await counts.loadDraft();
    return draft.rows.firstWhere((r) => r.item.id == itemId);
  }

  Future<void> tally(int menuItemId, int times) async {
    final dayId = (await counts.loadDraft()).day.id;
    for (var i = 0; i < times; i++) {
      await counts.tally.add(dayId, menuItemId);
    }
  }

  // sealed + opened, opened is either a level button or a typed exact amount
  Future<void> countContainer(
    int itemId, {
    required int sealed,
    double level = levelNone,
    double? exact,
  }) async {
    await counts.saveContainerCount(
      await row(itemId),
      sealed: sealed,
      level: level,
      exactQty: exact,
    );
  }

  Future<void> countNumber(int itemId, double number) async {
    await counts.saveNumberCount((await row(itemId)).line.id, number);
  }

  Future<void> note(int itemId, String text) async {
    await counts.saveNote((await row(itemId)).line.id, text);
  }

  // qty in base units, like the panel does after turning cartons into ml
  Future<void> restock(int itemId, double qty) async {
    await counts.addRestock(await row(itemId), qty);
  }

  Future<void> finish(int itemId, {int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await counts.finishContainer(await row(itemId));
    }
  }

  // submits the draft on its own date at 9pm and gives back the report the owner gets
  Future<DailyReport> submit(String date) async {
    final draft = await counts.loadDraft();
    expect(draft.day.businessDate, date);
    now = DateTime.parse('${date}T21:00:00Z');
    await submits.submit(draft.day.id, date: date);
    return ReportStore(db).load(draft.day.id);
  }

  // ---- the 3 days on the sheet ----

  Future<DailyReport> day1() async {
    await tally(latteId, 6);
    await tally(americanoId, 4);
    await tally(wingsMenuId, 2);
    await tally(friesMenuId, 5);
    await countContainer(beansId, sealed: 2, exact: 600);
    await countContainer(milkId, sealed: 3, exact: 400);
    await countNumber(wingsId, 48);
    await countNumber(friesId, 20);
    return submit('2026-11-02');
  }

  Future<DailyReport> day2() async {
    await tally(latteId, 11);
    await tally(americanoId, 8);
    await tally(wingsMenuId, 3);
    await tally(friesMenuId, 6);
    await tally(waffleId, 2);
    // beans: same sealed, the opened bag now looks half full
    await countContainer(beansId, sealed: 2, level: level50);
    // milk: 3 cartons finished (the opened one, then 2 full ones), then the 4th looks 75% full
    await finish(milkId, times: 3);
    await countContainer(milkId, sealed: 0, level: level75);
    await countNumber(wingsId, 27);
    await note(wingsId, '3 pcs dropped on the floor');
    await restock(friesId, 10);
    await countNumber(friesId, 24);
    return submit('2026-11-03');
  }

  Future<DailyReport> day3() async {
    await tally(latteId, 9);
    await tally(americanoId, 12);
    await tally(wingsMenuId, 2);
    await tally(friesMenuId, 8);
    await tally(waffleId, 1);
    await counts.saveDayNote(
      (await counts.loadDraft()).day.id,
      'Milk delivery came at 9am',
    );
    // beans: the opened bag finished, a new one opened and weighed at 650 g
    await finish(beansId);
    await countContainer(beansId, sealed: 1, exact: 650);
    // milk: 4 cartons arrived, 2 finished, the opened one looks half full
    await restock(milkId, 4000);
    await finish(milkId, times: 2);
    await countContainer(milkId, sealed: 2, level: level50);
    await restock(wingsId, 24);
    await countNumber(wingsId, 37);
    await countNumber(friesId, 17);
    return submit('2026-11-04');
  }

  UsageRow usageOf(DailyReport report, String name) {
    return report.usage.firstWhere((u) => u.item.name == name);
  }

  CheckRow checkOf(DailyReport report, String name) {
    return report.checks.firstWhere((c) => c.item.name == name);
  }

  // restock recommended items, by name
  List<String> restockOf(DailyReport report) {
    return [
      for (final u in report.usage)
        if (u.restock) u.item.name,
    ]..sort();
  }

  test('day 1: opening count, nothing is compared', () async {
    final report = await day1();

    for (final u in report.usage) {
      expect(u.actual, isNull, reason: u.item.name);
      expect(u.expected, isNull, reason: u.item.name);
      expect(u.gap, isNull, reason: u.item.name);
    }
    expect(report.checks, isEmpty);
    // ends: beans 2 x 1000 + 600, milk 3 x 1000 + 400
    expect(usageOf(report, 'Espresso beans').line.endQty, 2600);
    expect(usageOf(report, 'Fresh milk').line.endQty, 3400);
    expect(usageOf(report, 'Chicken wings').line.endQty, 48);
    expect(usageOf(report, 'Fries pack').line.endQty, 20);
    expect(restockOf(report), isEmpty);
  });

  test('day 2: matches the hand worked numbers', () async {
    await day1();
    final report = await day2();

    // espresso beans: expected (11 + 8) x 18 = 342 g
    // actual 2600 + 0 - (2 x 1000 + 0.5 x 1000) = 100 g, estimated so no gap (container item)
    final b = usageOf(report, 'Espresso beans');
    expect(b.line.startQty, 2600);
    expect(b.line.endQty, 2500);
    expect(b.expected, 342);
    expect(b.actual, 100);
    expect(b.gap, isNull);

    // fresh milk: expected 11 x 200 = 2200 ml
    // actual 3400 + 0 - (0 + 0.75 x 1000) = 2650 ml, no gap (container item)
    final m = usageOf(report, 'Fresh milk');
    expect(m.line.outCount, 3);
    expect(m.line.endQty, 750);
    expect(m.expected, 2200);
    expect(m.actual, 2650);
    expect(m.gap, isNull);

    // chicken wings: expected 3 x 6 = 18, actual 48 + 0 - 27 = 21, gap +3
    final w = usageOf(report, 'Chicken wings');
    expect(w.expected, 18);
    expect(w.actual, 21);
    expect(w.gap, 3);
    expect(w.line.note, '3 pcs dropped on the floor');

    // fries pack: expected 6 x 1 = 6, actual 20 + 10 - 24 = 6, gap 0
    final f = usageOf(report, 'Fries pack');
    expect(f.line.inQty, 10);
    expect(f.expected, 6);
    expect(f.actual, 6);
    expect(f.gap, 0);

    // milk container check, the first one after the opening count:
    // held = 400 (opened at the opening count) + 1000 x (3 - 1) = 2400 ml
    // orders since Nov 2 = day 2 only (the opening day adds nothing) = 2200 ml
    expect(report.checks, hasLength(1));
    final c = checkOf(report, 'Fresh milk');
    expect(c.containers, 3);
    expect(c.containerTotal, 2400);
    expect(c.expectedSinceLast, 2200);
    expect(c.sinceDate, '2026-11-02');

    // milk 750 ml is at or below 2 cartons (2000 ml), fries 24 is above 18
    expect(restockOf(report), ['Fresh milk']);
    expect(report.noRecipe, ['Waffle']);
  });

  test('day 3: matches the hand worked numbers', () async {
    await day1();
    await day2();
    final report = await day3();

    // espresso beans: expected (9 + 12) x 18 = 378 g
    // actual 2500 + 0 - (1 x 1000 + 650) = 850 g, no gap (container item)
    final b = usageOf(report, 'Espresso beans');
    expect(b.line.startQty, 2500);
    expect(b.line.outCount, 1);
    expect(b.line.endQty, 1650);
    expect(b.expected, 378);
    expect(b.actual, 850);
    expect(b.gap, isNull);

    // fresh milk: expected 9 x 200 = 1800 ml
    // actual 750 + 4000 - (2 x 1000 + 0.5 x 1000) = 2250 ml, no gap (container item)
    final m = usageOf(report, 'Fresh milk');
    expect(m.line.inQty, 4000);
    expect(m.line.outCount, 2);
    expect(m.line.endQty, 2500);
    expect(m.expected, 1800);
    expect(m.actual, 2250);
    expect(m.gap, isNull);

    // chicken wings: expected 2 x 6 = 12, actual 27 + 24 - 37 = 14, gap +2, no note
    final w = usageOf(report, 'Chicken wings');
    expect(w.line.inQty, 24);
    expect(w.expected, 12);
    expect(w.actual, 14);
    expect(w.gap, 2);
    expect(w.line.note, isNull);

    // fries pack: expected 8 x 1 = 8, actual 24 + 0 - 17 = 7, gap -1
    final f = usageOf(report, 'Fries pack');
    expect(f.expected, 8);
    expect(f.actual, 7);
    expect(f.gap, -1);

    expect(report.checks, hasLength(2));
    // beans, the first check after the opening count (no bag finished on day 2):
    // held = 600 (opened at the opening count) + 1000 x (1 - 1) = 600 g
    // orders since Nov 2 = day 2 (342) + day 3 (378) = 720 g
    final cb = checkOf(report, 'Espresso beans');
    expect(cb.containers, 1);
    expect(cb.containerTotal, 600);
    expect(cb.expectedSinceLast, 720);
    expect(cb.sinceDate, '2026-11-02');

    // milk, a normal check (a carton was finished on day 2):
    // held = 1000 x 2 = 2000 ml, orders since Nov 3 = day 3 only = 1800 ml
    final cm = checkOf(report, 'Fresh milk');
    expect(cm.containers, 2);
    expect(cm.containerTotal, 2000);
    expect(cm.expectedSinceLast, 1800);
    expect(cm.sinceDate, '2026-11-03');

    // fries 17 is at or below 18, milk 2500 is above 2000 now
    expect(restockOf(report), ['Fries pack']);
    expect(report.noRecipe, ['Waffle']);
    expect(report.day.dayNote, 'Milk delivery came at 9am');
  });
}
