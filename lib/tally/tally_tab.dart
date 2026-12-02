import 'package:flutter/material.dart';

import '../data/menu_item.dart';
import '../data/tally_store.dart';
import '../logic/formatting.dart';
import '../theme/app_theme.dart';
import '../widgets/category_title.dart';
import '../widgets/save_failed.dart';

// the barista's tally: tap a menu item each time one is made
// left = menu grid by category, right = today's list with - and + to fix mistakes
// the grid can only add, so a stray tap there can never lower a number
class TallyTab extends StatefulWidget {
  const TallyTab({
    super.key,
    required this.dayId,
    required this.store,
    required this.onChanged,
  });

  // these 2 are null while still loading from the db
  final int? dayId;
  final TallyStore? store;
  // called after every save, the count tab needs it for its used today badges
  final VoidCallback onChanged;

  @override
  State<TallyTab> createState() => _TallyTabState();
}

class _TallyTabState extends State<TallyTab> {
  // width of the list on the right, the grid gets the rest
  static const double _listWidth = 280;

  // the most width one tile can take, the grid fits as many across as it can
  static const double _tileMaxWidth = 200;
  static const double _tileHeight = 84;

  // below this width the search goes on its own line under the title (small tablet)
  static const double _wideHeader = 520;
  static const double _searchWidth = 240;

  // the menu items, null while loading
  List<MenuItem>? _items;

  // menu item id -> how many today
  // kept here so every tap shows at once, the db saves the same +1 or -1 behind it
  final Map<int, int> _quantities = {};

  // the search box above the grid, it only filters the grid, never today's list
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = widget.store;
    final dayId = widget.dayId;
    if (store == null || dayId == null) return;

    final rows = await store.load(dayId);
    // mounted = this screen is still open
    if (!mounted) return;
    setState(() {
      _items = rows.map((row) => row.item).toList();
      for (final row in rows) {
        _quantities[row.item.id!] = row.qty;
      }
    });
  }

  int _qty(MenuItem item) => _quantities[item.id!] ?? 0;

  Future<void> _add(MenuItem item) async {
    setState(() => _quantities[item.id!] = _qty(item) + 1);
    await _save(() => widget.store!.add(widget.dayId!, item.id!));
  }

  Future<void> _remove(MenuItem item) async {
    if (_qty(item) == 0) return;

    setState(() => _quantities[item.id!] = _qty(item) - 1);
    await _save(() => widget.store!.remove(widget.dayId!, item.id!));
  }

  // runs 1 autosave, the counter already changed on screen before it
  // if the db didnt save it the barista is told and the counts are read again,
  // so the screen goes back to what really is saved
  Future<void> _save(Future<void> Function() save) async {
    // taken before the await, the screen can be gone after it
    final messenger = ScaffoldMessenger.of(context);
    try {
      await save();
    } catch (_) {
      showSaveFailed(messenger);
      await _load();
    }
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: Card(child: _menuSide(context))),
        const SizedBox(width: 12),
        SizedBox(
          width: _listWidth,
          child: Card(child: _listSide(context)),
        ),
      ],
    );
  }

  // the left side: loading, a message, or the title + search + grid
  Widget _menuSide(BuildContext context) {
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());

    // an archived item stays in today's list but cant be picked from the menu anymore
    final active = items.where((item) => !item.isArchived).toList();
    if (active.isEmpty) return _emptyMessage(context);

    // search by name, ignoring case
    final query = _search.text.trim().toLowerCase();
    final shown = query.isEmpty
        ? active
        : active
              .where((item) => item.name.toLowerCase().contains(query))
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _menuHeader(context, active.length),
        const Divider(),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: Text(
                    'No menu items match "${_search.text.trim()}".',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : _grid(shown),
        ),
      ],
    );
  }

  // "Menu" with a short how-to under it, and the search box
  Widget _menuHeader(BuildContext context, int count) {
    final text = Theme.of(context).textTheme;
    final countText = count == 1 ? '1 menu item' : '$count menu items';
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Menu', style: text.titleLarge),
        const SizedBox(height: 2),
        Text(
          '$countText  ·  tap one each time it is made',
          style: text.bodySmall,
        ),
      ],
    );

    // LayoutBuilder = gives the width the header gets
    // wide: search beside the title, narrow (small tablet): search on its own line under it
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
      child: LayoutBuilder(
        builder: (context, size) {
          if (size.maxWidth >= _wideHeader) {
            return Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 16),
                SizedBox(width: _searchWidth, child: _searchBox()),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [title, const SizedBox(height: 10), _searchBox()],
          );
        },
      ),
    );
  }

  Widget _searchBox() {
    return TextField(
      key: const Key('tally_search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      // redraws the grid on every letter
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Find a menu item',
        isDense: true,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close),
                onPressed: () => setState(_search.clear),
              ),
      ),
    );
  }

  // shown when the owner has not added any menu items yet
  Widget _emptyMessage(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.restaurant_menu,
            size: 40,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 10),
          Text('No menu items yet', style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            'The owner adds them in the owner section.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }

  // one small grid per category with its title above it
  // items already come sorted by category, a new group starts whenever the category changes
  Widget _grid(List<MenuItem> items) {
    final groups = <List<MenuItem>>[];
    String? lastCategory;

    for (final item in items) {
      // compare in lowercase so "Coffee" and "coffee" end up in one group
      final category = item.category.toLowerCase();
      if (category != lastCategory) {
        groups.add([]);
        lastCategory = category;
      }
      groups.last.add(item);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        for (final group in groups) ...[
          CategoryTitle(group.first.category, count: group.length),
          // shrinkWrap + no scroll = the grid is only as tall as its tiles, the ListView does the scrolling
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: _tileMaxWidth,
              mainAxisExtent: _tileHeight,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            children: [for (final item in group) _tile(item)],
          ),
        ],
      ],
    );
  }

  // one menu item, a tap adds 1
  // the price is only a hint to pick the right item, it never gets saved or added up
  Widget _tile(MenuItem item) {
    final qty = _qty(item);
    final price = item.priceHint;
    final tallied = qty > 0;

    // Material + InkWell = tap ripple
    // a tile with a quantity gets a cream background and a caramel border so it stands out
    return Material(
      color: tallied ? AppColors.cream : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        side: tallied
            ? const BorderSide(color: AppColors.caramel, width: 1.5)
            : const BorderSide(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('tally_tile_${item.id}'),
        onTap: () => _add(item),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (price != null)
                      Text(
                        formatAmount(price),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // tallied: the number in a round caramel badge
              // not yet: a faint + so the barista knows a tap adds one
              if (tallied)
                Container(
                  constraints: const BoxConstraints(minWidth: 30),
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.caramel,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Text(
                    '$qty',
                    key: Key('tally_count_${item.id}'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                )
              else
                const Icon(Icons.add, size: 20, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  // the right side: today's list
  Widget _listSide(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tallied = (_items ?? const <MenuItem>[])
        .where((item) => _qty(item) > 0)
        .toList();
    // only counts, never money: how many were made in all, and how many different menu items
    final total = tallied.fold<int>(0, (sum, item) => sum + _qty(item));
    final kinds = tallied.length == 1
        ? '1 menu item'
        : '${tallied.length} menu items';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Today's tally", style: text.titleLarge),
              const SizedBox(height: 2),
              Text(
                tallied.isEmpty ? 'Nothing yet' : '$total tallied  ·  $kinds',
                key: const Key('tally_total'),
                style: text.bodySmall,
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: tallied.isEmpty
              ? _emptyList(context)
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: tallied.length,
                  separatorBuilder: (_, _) =>
                      const Divider(indent: 20, endIndent: 20),
                  itemBuilder: (_, i) => _listRow(tallied[i]),
                ),
        ),
      ],
    );
  }

  // shown on the right before anything is tallied
  Widget _emptyList(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long,
              size: 36,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 8),
            Text('Nothing tallied yet', style: text.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Tap a menu item on the left each time one is made.',
              textAlign: TextAlign.center,
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  // one line of today's list: the name, then - 2 + in a cream pill
  Widget _listRow(MenuItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('tally_minus_${item.id}'),
                  tooltip: 'Remove one',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.remove, size: 18),
                  onPressed: () => _remove(item),
                ),
                // fixed width so the pill doesnt jump when 9 becomes 10
                SizedBox(
                  width: 28,
                  child: Text(
                    '${_qty(item)}',
                    key: Key('tally_list_qty_${item.id}'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('tally_plus_${item.id}'),
                  tooltip: 'Add one',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: () => _add(item),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
