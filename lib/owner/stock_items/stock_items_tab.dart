import 'package:flutter/material.dart';

import '../../data/stock_item.dart';
import '../../data/stock_item_store.dart';
import '../../logic/units.dart';
import '../../theme/app_theme.dart';
import '../../widgets/category_title.dart';
import '../../widgets/stat_card.dart';
import 'archived_item_panel.dart';
import 'stock_item_form.dart';

// owner tab that lists every stock item in a table, grouped by category
// on top: summary cards (how many items, how many of each count type, how many no recipe uses)
// add item or tapping a row opens the form panel on the right
// the active / archived switch shows archived items, tapping one opens a read only panel with restore
class StockItemsTab extends StatefulWidget {
  const StockItemsTab({super.key, required this.store});

  final StockItemStore store;

  @override
  State<StockItemsTab> createState() => _StockItemsTabState();
}

class _StockItemsTabState extends State<StockItemsTab> {
  // null while still loading from the db
  List<StockItem>? _items;
  // categories already used, passed to the form for the chips
  List<String> _categories = [];
  // ids of the items an active recipe uses, the rest get the "Not in a recipe" mark
  Set<int> _inRecipes = {};

  // true while the form panel is showing
  bool _panelOpen = false;
  // the item being edited, null = adding a new one
  StockItem? _editing;
  // false = active items, true = archived items
  bool _showArchived = false;

  // the words typed in the search box, only filters the list, nothing is saved
  final TextEditingController _search = TextEditingController();

  // width of the form panel, the table gets the rest
  static const double _panelWidth = 340;
  // width of the search box on the title line, and on its own line when the header is narrow
  static const double _searchWidth = 200;
  static const double _searchWidthNarrow = 240;
  // a header narrower than this puts the search on its own line
  static const double _wideHeader = 700;

  // how wide each column is compared to the others (flex), header and rows use the same ones
  static const int _nameFlex = 5;
  static const int _typeFlex = 2;
  static const int _unitFlex = 1;
  static const int _containerFlex = 3;
  static const int _lowFlex = 3;

  // while the panel is open the table is too narrow for every column, so only name + unit show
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

  // reads the active (or archived) items, the categories and which items are in a recipe, then redraws
  // categories always come from active items, they are only for the form chips
  Future<void> _load() async {
    final items = await widget.store.list(archived: _showArchived);
    final categories = await widget.store.categories();
    final inRecipes = await widget.store.idsInRecipes();
    // mounted = the tab is still on screen (the owner could have locked while loading)
    if (!mounted) return;
    setState(() {
      _items = items;
      _categories = categories;
      _inRecipes = inRecipes;
    });
  }

  void _openAdd() {
    setState(() {
      _editing = null;
      _panelOpen = true;
    });
  }

  void _openEdit(StockItem item) {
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    _load();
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
  Widget _overview(List<StockItem> items) {
    final containers = items
        .where((item) => item.countType == CountType.container)
        .length;
    final notInRecipe = items
        .where((item) => !_inRecipes.contains(item.id))
        .length;
    return StatRow(
      key: const Key('stock_overview'),
      cards: [
        StatCard(
          icon: Icons.inventory_2_outlined,
          title: 'Stock items',
          value: items.length,
        ),
        StatCard(
          // a lidded box = "container" in general, the drop stays only for ml rows
          icon: Icons.takeout_dining_outlined,
          title: 'Container items',
          value: containers,
        ),
        StatCard(
          icon: Icons.numbers,
          title: 'Number items',
          value: items.length - containers,
        ),
        StatCard(
          icon: Icons.menu_book_outlined,
          title: 'Not in a recipe',
          value: notInRecipe,
        ),
      ],
    );
  }

  // archived item = read only panel with restore, otherwise the add / edit form
  Widget _panel() {
    final editing = _editing;
    if (editing != null && editing.isArchived) {
      return ArchivedItemPanel(
        // a new key per item = the panel starts fresh when another row is tapped
        key: ValueKey('archived-${editing.id}'),
        store: widget.store,
        item: editing,
        onDone: _onFormDone,
        onCancel: _closePanel,
      );
    }
    return StockItemForm(
      // a new key per item = the form starts fresh when another row is tapped
      key: ValueKey(editing?.id ?? 'new'),
      store: widget.store,
      item: editing,
      categories: _categories,
      onDone: _onFormDone,
      onCancel: _closePanel,
    );
  }

  // the items whose name has the searched words in it, ignoring case
  List<StockItem> _filtered(List<StockItem> items) {
    final words = _search.text.trim().toLowerCase();
    if (words.isEmpty) return items;
    return [
      for (final item in items)
        if (item.name.toLowerCase().contains(words)) item,
    ];
  }

  Widget _tableCard(BuildContext context) {
    final items = _items;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, items),
          const SizedBox(height: 4),
          _columnTitles(context),
          // Expanded = the list gets all the height left in the card and scrolls inside it
          Expanded(child: _body(context, items)),
        ],
      ),
    );
  }

  // loading circle, the empty message, "nothing found" or the table
  Widget _body(BuildContext context, List<StockItem>? items) {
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
  Widget _header(BuildContext context, List<StockItem>? items) {
    final text = Theme.of(context).textTheme;
    final count = items?.length ?? 0;
    final countText = _showArchived
        ? '$count archived'
        : (count == 1 ? '1 item' : '$count items');

    // LayoutBuilder = gives the width the header gets
    // wide: the search sits on the title line, narrow (panel open, small tablet): on its own line under it
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= _wideHeader;
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Stock Items', style: text.headlineSmall),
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

  // finds items by name, same look as the search on the count tab
  Widget _searchBox() {
    return TextField(
      key: const Key('stock_search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      // redraws the table on every letter
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Search name',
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
  Widget _columnTitles(BuildContext context) {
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
          // the empty space over the row icons, so "Name" lines up with the names
          const SizedBox(width: _iconSpace),
          const Expanded(
            flex: _nameFlex,
            child: Text('Name', style: style),
          ),
          if (!_compact)
            const Expanded(
              flex: _typeFlex,
              child: Text('Count type', style: style),
            ),
          const Expanded(
            flex: _unitFlex,
            child: Text('Unit', style: style),
          ),
          if (!_compact) ...const [
            Expanded(
              flex: _containerFlex,
              child: Text('Container', style: style),
            ),
            Expanded(
              flex: _lowFlex,
              child: Text('Low-stock level', style: style),
            ),
          ],
        ],
      ),
    );
  }

  // shown when there are no stock items yet
  Widget _emptyMessage(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 40,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 10),
          Text(
            _showArchived ? 'No archived items' : 'No stock items yet',
            style: text.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            _showArchived
                ? 'Items you archive show up here, so you can restore them.'
                : 'Add the things your cafe counts, like milk, syrups and cups.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }

  // the rows, with a category title (and how many items it has) above each group
  // items already come sorted by category, so a new title goes in whenever the category changes
  Widget _table(List<StockItem> items) {
    // how many items each category has, counted first so the title can show it
    // lowercase so "Syrups" and "syrups" end up in one group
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

  // the space the row icon takes (icon square + gap), the column titles use it too
  static const double _iconSpace = 44;

  // a small icon that tells what kind of item it is without reading the columns
  // number = counted in pieces, container = by what it holds: ml (drop), g (scale), pcs (a stack)
  static IconData _iconOf(StockItem item) {
    if (item.countType == CountType.number) return Icons.numbers;
    return switch (item.baseUnit) {
      BaseUnit.ml => Icons.water_drop_outlined,
      BaseUnit.g => Icons.scale_outlined,
      BaseUnit.pcs => Icons.layers_outlined,
    };
  }

  // one stock item row
  Widget _row(StockItem item) {
    final unit = item.baseUnit.name;
    final isContainer = item.countType == CountType.container;
    // 'container' when the owner left the container name empty
    final label = item.containerName;

    // container column in the unit the owner typed, like "bottle · 2 L", number items have no container
    final container = isContainer ? '$label · ${item.sizeText}' : '—';

    // low-stock level the way the owner typed it, like "1 bottle", "1 kg" or "5 packs"
    final low = item.lowText;

    // the row being edited gets a cream background so the owner sees which one is open
    final selected = _panelOpen && _editing?.id == item.id;
    // only a mark, not a warning: some items (gloves, napkins) are never in a recipe on purpose
    final noRecipe = !item.isArchived && !_inRecipes.contains(item.id);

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
              _icon(item, selected),
              const SizedBox(width: _iconSpace - 32),
              Expanded(
                flex: _nameFlex,
                child: Row(
                  children: [
                    // Flexible = a long name ends with "..." and still leaves room for the mark
                    Flexible(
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
                    if (noRecipe && !_compact) ...[
                      const SizedBox(width: 8),
                      const Text(
                        'Not in a recipe',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!_compact)
                Expanded(
                  flex: _typeFlex,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _typeChip(isContainer),
                  ),
                ),
              Expanded(flex: _unitFlex, child: Text(unit)),
              if (!_compact) ...[
                Expanded(
                  flex: _containerFlex,
                  child: Text(container, overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  flex: _lowFlex,
                  child: Text(low, overflow: TextOverflow.ellipsis),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // the icon in a small cream square, white when the row is selected (the row is cream then)
  Widget _icon(StockItem item, bool selected) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: selected ? AppColors.card : AppColors.cream,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        _iconOf(item),
        size: 18,
        color: item.isArchived ? AppColors.textMuted : AppColors.espresso,
      ),
    );
  }

  // "Container" or "Number" in a small outlined pill, so the column is easy to scan
  Widget _typeChip(bool isContainer) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isContainer ? 'Container' : 'Number',
        style: const TextStyle(fontSize: 12, color: AppColors.textMain),
      ),
    );
  }
}
