import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

class CatalogCategorySelectionScreen extends StatefulWidget {
  const CatalogCategorySelectionScreen({
    super.key,
    required this.session,
    this.sellerMode = false,
    this.initialCategoryId,
  });

  final AdminSession session;
  final bool sellerMode;
  final String? initialCategoryId;

  @override
  State<CatalogCategorySelectionScreen> createState() =>
      _CatalogCategorySelectionScreenState();
}

class _CatalogCategorySelectionScreenState
    extends State<CatalogCategorySelectionScreen> {
  List<Map<String, dynamic>> _categories = [];
  List<String> _browsePath = [];
  String _query = '';
  String? _selectedId;
  String? _error;
  bool _loading = true;

  List<Map<String, dynamic>> _maps(dynamic value) =>
      value is List ? value.map(asJsonMap).toList() : <Map<String, dynamic>>[];

  String _id(Map<String, dynamic> category) =>
      category['_id']?.toString() ?? category['id']?.toString() ?? '';

  String _parentId(Map<String, dynamic> category) =>
      (category['parentId'] ?? category['parent_id'])?.toString() ?? '';

  List<Map<String, dynamic>> get _roots =>
      _categories.where((category) => _parentId(category).isEmpty).toList();

  Map<String, Map<String, dynamic>> get _categoriesById => {
    for (final category in _categories)
      if (_id(category).isNotEmpty) _id(category): category,
  };

  Map<String, int> get _childrenCount {
    final result = <String, int>{};
    for (final category in _categories) {
      final parentId = _parentId(category);
      if (parentId.isNotEmpty) {
        result.update(parentId, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    return result;
  }

  List<Map<String, dynamic>> get _browsePathItems => [
    for (final id in _browsePath)
      if (_categoriesById[id] != null) _categoriesById[id]!,
  ];

  List<String> _ancestorPath(String id) {
    final byId = _categoriesById;
    final path = <String>[];
    final seen = <String>{};
    String? current = id;
    while (current != null && current.isNotEmpty && seen.add(current)) {
      path.insert(0, current);
      final parent = byId[current];
      current = parent == null || _parentId(parent).isEmpty
          ? null
          : _parentId(parent);
    }
    return path;
  }

  String? get _currentParentId => _browsePath.isEmpty ? null : _browsePath.last;

  bool get _isSearching => _query.trim().isNotEmpty;

  List<Map<String, dynamic>> get _displayItems {
    final query = _query.trim().toLowerCase();
    final rows = _isSearching
        ? _categories
              .where(
                (category) =>
                    category['name']?.toString().toLowerCase().contains(
                      query,
                    ) ==
                    true,
              )
              .toList()
        : _categories.where((category) {
            final parentId = _parentId(category);
            return _currentParentId == null
                ? parentId.isEmpty
                : parentId == _currentParentId;
          }).toList();
    rows.sort((a, b) => _name(a).compareTo(_name(b)));
    return rows;
  }

  String _name(Map<String, dynamic> category) =>
      category['name']?.toString() ?? 'Unnamed category';

  String? _parentName(Map<String, dynamic> category) {
    final parentId = _parentId(category);
    if (parentId.isEmpty) return null;
    final parent = _categoriesById[parentId];
    return parent == null ? null : _name(parent);
  }

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialCategoryId;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final categories = _maps(
        await widget.session.api.get(
          widget.sellerMode
              ? '/api/catalog/categories/tree'
              : '/api/categories/tree',
        ),
      );
      if (!mounted) return;
      final byId = {
        for (final category in categories)
          if (_id(category).isNotEmpty) _id(category): category,
      };
      List<String> path = [];
      final initialId = widget.initialCategoryId;
      if (initialId != null && byId.containsKey(initialId)) {
        final seen = <String>{};
        String? current = initialId;
        while (current != null && current.isNotEmpty && seen.add(current)) {
          path.insert(0, current);
          final node = byId[current];
          final parentId = node == null
              ? ''
              : (node['parentId'] ?? node['parent_id'])?.toString() ?? '';
          current = parentId.isEmpty ? null : parentId;
        }
        if (path.isNotEmpty) path = path.sublist(0, path.length - 1);
      } else {
        final roots = categories
            .where(
              (category) =>
                  ((category['parentId'] ?? category['parent_id'])
                              ?.toString() ??
                          '')
                      .isEmpty,
            )
            .toList();
        if (roots.length == 1) {
          path = [_id(roots.first)];
        } else {
          final allRoot = roots.where((category) {
            final name = _name(category).trim().toLowerCase();
            return name == 'all category' || name == 'all categories';
          });
          if (allRoot.isNotEmpty) path = [_id(allRoot.first)];
        }
      }
      setState(() {
        _categories = categories;
        _selectedId = initialId != null && byId.containsKey(initialId)
            ? initialId
            : null;
        _browsePath = path;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load categories.';
          _loading = false;
        });
      }
    }
  }

  void _select(Map<String, dynamic> category) {
    final id = _id(category);
    if (id.isEmpty) return;
    setState(() => _selectedId = id);
    Navigator.of(context).pop(id);
  }

  void _open(Map<String, dynamic> category) {
    final id = _id(category);
    if (id.isEmpty) return;
    setState(() {
      _browsePath = _isSearching ? _ancestorPath(id) : [..._browsePath, id];
      _query = '';
    });
  }

  void _selectBreadcrumb(int index) {
    setState(() {
      _browsePath = index < 0 ? [] : _browsePath.take(index + 1).toList();
      _query = '';
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedId = null;
      _browsePath = [];
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedId == null ? null : _categoriesById[_selectedId];
    final roots = _roots;
    final showHomeCrumb = roots.length > 1;
    final breadcrumbs = <({int index, String name})>[];
    if (showHomeCrumb) {
      breadcrumbs.add((index: -1, name: 'All categories'));
    }
    for (var index = 0; index < _browsePathItems.length; index++) {
      breadcrumbs.add((index: index, name: _name(_browsePathItems[index])));
    }
    final items = _displayItems;
    final childrenCount = _childrenCount;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(t('screen.selectCategory'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(message: _error!, onRetry: _load)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.category_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text(
                        'Choose a category',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Its category property defines the product form.',
                      ),
                      trailing: selected == null
                          ? null
                          : TextButton.icon(
                              onPressed: _clearSelection,
                              icon: const Icon(Icons.close_rounded, size: 18),
                              label: const Text('Clear'),
                            ),
                    ),
                    if (breadcrumbs.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: theme.dividerColor),
                            bottom: BorderSide(color: theme.dividerColor),
                          ),
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 2,
                          children: [
                            for (
                              var index = 0;
                              index < breadcrumbs.length;
                              index++
                            ) ...[
                              if (index > 0)
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              if (index == breadcrumbs.length - 1)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Text(
                                    breadcrumbs[index].name,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                )
                              else
                                TextButton(
                                  onPressed: () => _selectBreadcrumb(
                                    breadcrumbs[index].index,
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(breadcrumbs[index].name),
                                ),
                            ],
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: _isSearching
                              ? 'Searching all categories…'
                              : 'Search categories…',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    Divider(height: 1, color: theme.dividerColor),
                    Expanded(
                      child: items.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.search_off_rounded,
                                      size: 38,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _isSearching
                                          ? 'No matches'
                                          : _browsePath.isEmpty
                                          ? 'No categories'
                                          : 'No subcategories',
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _isSearching
                                          ? 'Try a different search term.'
                                          : 'There are no categories at this level.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(8),
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 4),
                              itemBuilder: (context, index) {
                                final category = items[index];
                                final id = _id(category);
                                final isSelected = id == _selectedId;
                                final hasChildren =
                                    (childrenCount[id] ?? 0) > 0;
                                final parentName = _isSearching
                                    ? _parentName(category)
                                    : null;
                                return Material(
                                  color: isSelected
                                      ? theme.colorScheme.primaryContainer
                                            .withValues(alpha: .48)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _select(category),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? theme.colorScheme.primary
                                                        .withValues(alpha: .12)
                                                  : theme
                                                        .colorScheme
                                                        .surfaceContainerHighest,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Icon(
                                              isSelected
                                                  ? Icons.check_rounded
                                                  : Icons.category_outlined,
                                              color: isSelected
                                                  ? theme.colorScheme.primary
                                                  : theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                              size: 19,
                                            ),
                                          ),
                                          const SizedBox(width: 11),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _name(category),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                                if (_isSearching &&
                                                    parentName != null)
                                                  Text(
                                                    'in $parentName',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  )
                                                else if ((category['slug'] ??
                                                            category['url_slug'])
                                                        ?.toString()
                                                        .isNotEmpty ==
                                                    true)
                                                  Text(
                                                    (category['slug'] ??
                                                            category['url_slug'])
                                                        .toString(),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (isSelected && !hasChildren)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 5,
                                              ),
                                              child: Text(
                                                'Selected',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .primary,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          if (hasChildren)
                                            IconButton(
                                              tooltip: 'Open subcategories',
                                              onPressed: () => _open(category),
                                              icon: const Icon(
                                                Icons.chevron_right_rounded,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    Divider(height: 1, color: theme.dividerColor),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected == null
                                ? Icons.info_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: selected == null
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              selected == null
                                  ? 'Select a category to load its attributes'
                                  : 'Selected: ${_name(selected)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Text(
                            '${items.length} ${items.length == 1 ? 'category' : 'categories'}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
