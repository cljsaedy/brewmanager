import 'package:flutter/material.dart';

import '../../data/menu_item.dart';
import '../../data/menu_item_store.dart';
import '../../data/recipe_store.dart';
import '../../data/stock_item_store.dart';
import '../../logic/formatting.dart';
import '../../theme/app_theme.dart';
import '../../widgets/category_title.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_chip.dart';
import 'archived_menu_panel.dart';
import 'menu_item_form.dart';

// owner tab that lists every menu item in a table, grouped by category
// on top: summary cards (how many items, how many have a recipe, no recipe yet, not compared)
// every size is its own menu item, like "Iced Americano (Large)" (rule 6)
// add item or tapping a row opens the form panel on the right
// the active / archived switch shows archived items, tapping one opens a read only panel with restore
class MenuTab extends StatefulWidget {
  const MenuTab({
    super.key,
    required this.store,
    required this.recipes,
    required this.stock,
  });

  final MenuItemStore store;
  final RecipeStore recipes;
  // the recipe editor picks from the active stock items
  final StockItemStore stock;

  @override
  State<MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<MenuTab> {
  // null while still loading from the db
  List<MenuItem>? _items;
  // active recipe lines per menu item id, items not in it have no recipe yet
  Map<int, List<RecipeLine>> _lines = {};
  // categories already used, passed to the form for the chips
  List<String> _categories = [];

  // true while the form panel is showing
  bool _panelOpen = false;
  // the item being edited, null = adding a new one
  MenuItem? _editing;
  // false = active items, true = archived items
  bool _showArchived = false;

  // the words typed in the search box, only filters the list, nothing is saved
  final TextEditingController _search = TextEditingController();

  // width of the form panel, same as the stock items tab
  static const double _panelWidth = 340;
  // width of the search box on the title line, and on its own line when the header is narrow
  static const double _searchWidth = 240;
  static const double _searchWidthNarrow = 260;
  // a header narrower than this puts the search on its own line
  static const double _wideHeader = 760;

  // how wide each column is compared to the others (flex), header and rows use the same ones
  static const int _nameFlex = 4;
  static const int _priceFlex = 1;
  static const int _recipeFlex = 6;

  // the space the row letter takes (letter square + gap), the column titles use it too
  static const double _iconSpace = 44;

  // how many ingredients the recipe column lists before it says "+2" for the rest
  static const int _shownLines = 3;

  // while the panel is open the table is too narrow, so the price column is hidden
  bool get _compact => _panelOpen;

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

  // reads the active (or archived) items, every active recipe line and the categories from the db, then redraws
  // categories always come from active items, they are only for the form chips
  Future<void> _load() async {
    final items = await widget.store.list(archived: _showArchived);
    final lines = await widget.recipes.allLines();
    final categories = await widget.store.categories();
    // mounted = the tab is still on screen (the owner could have locked while loading)
    if (!mounted) return;
    setState(() {
      _items = items;
      _lines = lines;
      _categories = categories;
    });
  }

  void _openAdd() {
    setState(() {
      _editing = null;
      _panelOpen = true;
    });
  }

  void _openEdit(MenuItem item) {
    setState(() {
      _editing = item;
      _panelOpen = true;
    });
  }

  void _closePanel() {
    setState(() {
      _panelOpen = false;
      _editing = null;
    });
  }

  // switching active / archived closes the panel and loads the other list
  void _setShowArchived(bool archived) {
    setState(() {
      _showArchived = archived;
      _panelOpen = false;
      _editing = null;
      // null = shows the loading circle until the other list is read
      _items = null;
    });
    _load();
  }

  // after a save, archive or restore: close the panel, show the message at the bottom, reload the list
  void _onFormDone(String message) {
    _closePanel();
    _showMessage(message);
    _load();
  }

  // after saving a new item: the panel stays open on it, so the owner can add its recipe next
  void _onSavedForRecipe(MenuItem saved, String message) {
    _openEdit(saved);
    _showMessage(message);
    _load();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    // the cards only count active items, so they are hidden in the archived view and while loading
    // also hidden while the panel is open, the cards get too narrow and the table needs the height
    final showCards =
        !_showArchived && !_compact && items != null && items.isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showCards) ...[_overview(items), const SizedBox(height: 12)],
              Expanded(child: _tableCard(context)),
            ],
          ),
        ),
        if (_panelOpen) ...[
          const SizedBox(width: 12),
          SizedBox(width: _panelWidth, child: _panel()),
        ],
      ],
    );
  }

  // 4 cards with plain counts of the active items, the search doesnt change them
  // every item is in exactly one of the last 3 cards, so they add up to the first one
  Widget _overview(List<MenuItem> items) {
    final notCompared = items.where((item) => item.noStock).length;
    final withRecipe = items
        .where((item) => !item.noStock && _lines.containsKey(item.id))
        .length;
    return StatRow(
      key: const Key('menu_overview'),
      cards: [
        StatCard(
          icon: Icons.restaurant_menu,
          title: 'Menu items',
          value: items.length,
        ),
        StatCard(
          icon: Icons.menu_book_outlined,
          title: 'With a recipe',
          value: withRecipe,
        ),
        StatCard(
          icon: Icons.error_outline,
          title: 'No recipe yet',
          value: items.length - withRecipe - notCompared,
        ),
        StatCard(
          icon: Icons.do_not_disturb_alt_outlined,
          title: 'Not compared',
          value: notCompared,
        ),
      ],
    );
  }

  // archived item = read only panel with restore, otherwise the add / edit form
  Widget _panel() {
    final editing = _editing;
    if (editing != null && editing.isArchived) {
      return ArchivedMenuPanel(
        // a new key per item = the panel starts fresh when another row is tapped
        key: ValueKey('archived-${editing.id}'),
        store: widget.store,
        item: editing,
        onDone: _onFormDone,
        onCancel: _closePanel,
      );
    }
    return MenuItemForm(
      // a new key per item = the form starts fresh when another row is tapped
      key: ValueKey(editing?.id ?? 'new'),
      store: widget.store,
      recipes: widget.recipes,
      stock: widget.stock,
      item: editing,
      categories: _categories,
      onDone: _onFormDone,
      onSavedForRecipe: _onSavedForRecipe,
      // recipes save right away, so only the table needs a redraw
      onRecipeChanged: _load,
      onCancel: _closePanel,
    );
  }

  // the items whose name, or the name of a stock item in their recipe, has the searched words in it
  // so typing "caramel" also finds every drink that uses caramel syrup
  List<MenuItem> _filtered(List<MenuItem> items) {
    final words = _search.text.trim().toLowerCase();
    if (words.isEmpty) return items;
    bool matches(MenuItem item) {
      if (item.name.toLowerCase().contains(words)) return true;
      final lines = _lines[item.id] ?? const <RecipeLine>[];
      return lines.any((line) => line.stockName.toLowerCase().contains(words));
    }

    return items.where(matches).toList();
  }

  Widget _tableCard(BuildContext context) {
    final items = _items;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, items),
          const SizedBox(height: 4),
          _columnTitles(),
          // Expanded = the list gets all the height left in the card and scrolls inside it
          Expanded(child: _body(context, items)),
        ],
      ),
    );
  }

  // loading circle, the empty message, "nothing found" or the table
  Widget _body(BuildContext context, List<MenuItem>? items) {
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return _emptyMessage(context);
    final shown = _filtered(items);
    if (shown.isEmpty) {
      return Center(
        child: Text(
          'No items match "${_search.text.trim()}".',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return _table(shown);
  }

  // title, item count, search, the active / archived switch, and the add button
  Widget _header(BuildContext context, List<MenuItem>? items) {
    final text = Theme.of(context).textTheme;
    final count = items?.length ?? 0;
    final countText = _showArchived
        ? '$count archived'
        : (count == 1 ? '1 menu item' : '$count menu items');

    // LayoutBuilder = gives the width the header gets
    // wide: the search sits on the title line, narrow (panel open, small tablet): on its own line under it
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= _wideHeader;
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Menu & Recipes', style: text.headlineSmall),
            const SizedBox(height: 2),
            Text(countText, style: text.bodySmall),
          ],
        );
        final titleLine = Row(
          children: [
            // wide: the title only takes its own width so the search sits right next to it,
            // then Spacer takes the empty middle and pushes the switch and add button to the right
            // narrow: the title takes the space left (Expanded) so it can wrap instead of running over
            if (wide) ...[
              title,
              const SizedBox(width: 24),
              SizedBox(width: _searchWidth, child: _searchBox()),
              const Spacer(),
            ] else
              Expanded(child: title),
            // the switch is hidden while the panel is open, the table is too narrow for it then
            if (!_compact) ...[
              const SizedBox(width: 10),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Active')),
                  ButtonSegment(value: true, label: Text('Archived')),
                ],
                selected: {_showArchived},
                onSelectionChanged: (picked) => _setShowArchived(picked.first),
              ),
            ],
            // archived items cant be added, only restored
            if (!_showArchived) ...[
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _openAdd,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add item'),
              ),
            ],
          ],
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleLine,
              if (!wide) ...[
                const SizedBox(height: 10),
                SizedBox(width: _searchWidthNarrow, child: _searchBox()),
              ],
            ],
          ),
        );
      },
    );
  }

  // finds items by name or by a stock item in their recipe, same look as the stock items search
  Widget _searchBox() {
    return TextField(
      key: const Key('menu_search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      // redraws the table on every letter
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Name or stock item',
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

  // the light cream strip with the column names
  Widget _columnTitles() {
    const style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textMuted,
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
      ),
      child: Row(
        children: [
          // the empty space over the row letters, so "Name" lines up with the names
          const SizedBox(width: _iconSpace),
          const Expanded(
            flex: _nameFlex,
            child: Text('Name', style: style),
          ),
          if (!_compact)
            const Expanded(
              flex: _priceFlex,
              child: Text('Price', style: style),
            ),
          // archived items have no active lines, every row would wrongly say no recipe yet
          if (!_showArchived)
            const Expanded(
              flex: _recipeFlex,
              child: Text('Recipe', style: style),
            ),
        ],
      ),
    );
  }

  // shown when there are no menu items yet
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
          Text(
            _showArchived ? 'No archived items' : 'No menu items yet',
            style: text.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            _showArchived
                ? 'Items you archive show up here, so you can restore them.'
                : 'Add what the cafe sells. Each size is its own item, '
                      'like "Iced Americano (Large)".',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }

  // the rows, with a category title (and how many items it has) above each group
  // items already come sorted by category, so a new title goes in whenever the category changes
  Widget _table(List<MenuItem> items) {
    // how many items each category has, counted first so the title can show it
    // lowercase so "Coffee" and "coffee" end up in one group
    final perCategory = <String, int>{};
    for (final item in items) {
      final category = item.category.toLowerCase();
      perCategory[category] = (perCategory[category] ?? 0) + 1;
    }

    final rows = <Widget>[];
    String? lastCategory;
    for (final item in items) {
      final category = item.category.toLowerCase();
      if (category != lastCategory) {
        rows.add(CategoryTitle(item.category, count: perCategory[category]));
        lastCategory = category;
      }
      rows.add(_row(item));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: rows,
    );
  }

  // one menu item row
  Widget _row(MenuItem item) {
    final price = item.priceHint;
    // the row being edited gets a cream background so the owner sees which one is open
    final selected = _panelOpen && _editing?.id == item.id;

    // Material + InkWell = tap ripple, tapping opens the edit panel
    return Material(
      color: selected ? AppColors.cream : Colors.transparent,
      child: InkWell(
        onTap: () => _openEdit(item),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              _letter(item, selected),
              const SizedBox(width: _iconSpace - 32),
              Expanded(
                flex: _nameFlex,
                child: Text(
                  item.name,
                  overflow: TextOverflow.ellipsis,
                  // archived names are a bit greyed so the view looks different
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: item.isArchived ? AppColors.textMuted : null,
                  ),
                ),
              ),
              if (!_compact)
                Expanded(
                  flex: _priceFlex,
                  // no currency sign, the price is only a hint for the tally
                  child: Text(price == null ? '—' : formatAmount(price)),
                ),
              if (!_showArchived)
                Expanded(flex: _recipeFlex, child: _recipeCell(item)),
            ],
          ),
        ),
      ),
    );
  }

  // the first letter of the name in a small cream square, so the rows are easy to scan
  // white when the row is selected (the row is cream then)
  Widget _letter(MenuItem item, bool selected) {
    final name = item.name.trim();
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? AppColors.card : AppColors.cream,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: item.isArchived ? AppColors.textMuted : AppColors.espresso,
        ),
      ),
    );
  }

  // what the recipe column says:
  // "Not compared" for no-stock items, an amber "No recipe yet" chip when it has no lines,
  // otherwise the stock items it uses with their amounts, like "Espresso beans 18 g · Whole milk 150 ml · +2"
  // (just "4 stock items" while the panel is open)
  Widget _recipeCell(MenuItem item) {
    if (item.noStock) {
      return const Text(
        'Not compared',
        style: TextStyle(color: AppColors.textMuted),
      );
    }
    final lines = _lines[item.id] ?? const <RecipeLine>[];
    if (lines.isEmpty) {
      // Align = the chip keeps its own width instead of stretching
      return const Align(
        alignment: Alignment.centerLeft,
        child: StatusChip(label: 'No recipe yet', tone: ChipTone.warn),
      );
    }
    // panel open = the column is too narrow for the list, the panel shows the full recipe anyway
    if (_compact) {
      return Text(
        lines.length == 1 ? '1 stock item' : '${lines.length} stock items',
      );
    }

    // only the first few fit, the rest are counted in a "+2" so the row stays one line
    final shown = lines.take(_shownLines);
    final more = lines.length - shown.length;
    final listText = shown
        .map((line) => '${line.stockName} ${line.shortAmountText}')
        .join('  ·  ');

    return Row(
      children: [
        // Flexible = a long list ends with "..." and still leaves room for the "+2"
        Flexible(
          child: Text(
            listText,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (more > 0) ...[
          const SizedBox(width: 8),
          Text(
            '+$more',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}
