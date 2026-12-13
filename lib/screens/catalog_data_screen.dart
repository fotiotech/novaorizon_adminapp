import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'category_property_screen.dart';

/// Catalog reference data management: category tree and brands.
/// Attribute-set editing stays in the web admin for now.
class CatalogDataScreen extends StatelessWidget {
  const CatalogDataScreen({super.key, required this.session});

  final AdminSession session;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            labelColor: Theme.of(context).colorScheme.primary,
            indicatorColor: Theme.of(context).colorScheme.primary,
            tabs: const [
              Tab(text: 'Categories'),
              Tab(text: 'Brands'),
              Tab(text: 'Units'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _CategoriesTab(session: session),
                _BrandsTab(session: session),
                _UnitsTab(session: session),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* -------------------------------- categories ------------------------------ */

class _CategoryNode {
  const _CategoryNode({required this.category, required this.depth});

  final Map<String, dynamic> category;
  final int depth;
}

String _idOf(Map<String, dynamic> value) => value['_id']?.toString() ?? '';

List<_CategoryNode> _flattenCategories(List<Map<String, dynamic>> rows) {
  final byParent = <String, List<Map<String, dynamic>>>{};
  final knownIds = rows.map(_idOf).toSet();
  for (final row in rows) {
    final parent = row['parentId']?.toString() ?? '';
    final key = knownIds.contains(parent) ? parent : '';
    byParent.putIfAbsent(key, () => []).add(row);
  }
  final out = <_CategoryNode>[];
  void walk(String parent, int depth) {
    for (final row in byParent[parent] ?? const []) {
      out.add(_CategoryNode(category: row, depth: depth));
      walk(_idOf(row), depth + 1);
    }
  }

  walk('', 0);
  return out;
}

Set<String> _descendantIds(List<Map<String, dynamic>> rows, String categoryId) {
  final result = <String>{};
  var frontier = {categoryId};
  while (frontier.isNotEmpty) {
    final next = <String>{};
    for (final row in rows) {
      final parent = row['parentId']?.toString() ?? '';
      if (frontier.contains(parent)) {
        final id = _idOf(row);
        if (result.add(id)) next.add(id);
      }
    }
    frontier = next;
  }
  return result;
}

class _CategoriesTab extends StatefulWidget {
  const _CategoriesTab({required this.session});

  final AdminSession session;

  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _rows = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.session.api.get('/api/categories/tree');
      final rows = response is List
          ? response.map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() => _rows = rows);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load categories.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_CategoryNode> get _visibleNodes {
    final all = _flattenCategories(_rows);
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return all;
    return [
      for (final node in all)
        if ((node.category['name']?.toString().toLowerCase() ?? '').contains(
              query,
            ) ||
            (node.category['slug']?.toString().toLowerCase() ?? '').contains(
              query,
            ))
          _CategoryNode(category: node.category, depth: 0),
    ];
  }

  Future<void> _openProperty(Map<String, dynamic> category) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            CategoryPropertyScreen(session: widget.session, category: category),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _edit([Map<String, dynamic>? category]) async {
    Map<String, dynamic>? full = category;
    if (category != null) {
      try {
        full = asJsonMap(
          await widget.session.api.get('/api/categories/${_idOf(category)}'),
        );
      } on ApiException catch (exception) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(exception.message)));
        }
        return;
      }
    }
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _CategoryEditor(session: widget.session, category: full, rows: _rows),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            full == null ? 'Category created.' : 'Category updated.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _rows.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _rows.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final nodes = _visibleNodes;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search categories',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: [
              Text(
                '${_rows.length} categories · ${_flattenCategories(_rows).where((node) => node.depth == 0).length} root',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: nodes.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.category_outlined,
                        title: 'No categories found',
                        message: 'Create the first root category.',
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: nodes.length,
                    itemBuilder: (context, index) {
                      final node = nodes[index];
                      final category = node.category;
                      final childCount = _rows
                          .where(
                            (row) =>
                                row['parentId']?.toString() == _idOf(category),
                          )
                          .length;
                      return Padding(
                        padding: EdgeInsets.only(left: node.depth * 14.0),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            dense: true,
                            onTap: () => _edit(category),
                            leading: Icon(
                              node.depth == 0
                                  ? Icons.folder_outlined
                                  : Icons.subdirectory_arrow_right_rounded,
                              size: 20,
                            ),
                            title: Text(
                              category['name']?.toString() ?? 'Category',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              [
                                category['slug']?.toString() ?? '',
                                if (childCount > 0) '$childCount child',
                              ].where((part) => part.isNotEmpty).join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Property mapping',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _openProperty(category),
                                  icon: const Icon(
                                    Icons.account_tree_outlined,
                                    size: 19,
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({
    required this.session,
    required this.category,
    required this.rows,
  });

  final AdminSession session;
  final Map<String, dynamic>? category;
  final List<Map<String, dynamic>> rows;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  String _parentId = '';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final category = widget.category ?? {};
    _name = TextEditingController(text: category['name']?.toString() ?? '');
    _description = TextEditingController(
      text: category['description']?.toString() ?? '',
    );
    _parentId = category['parentId']?.toString() ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Category name is required.');
      return;
    }
    final existing = widget.category;
    final body = <String, dynamic>{
      'name': name,
      'parentId': _parentId.isEmpty ? null : _parentId,
      'description': _description.text.trim(),
      'imageUrl': existing?['imageUrl'] is List
          ? existing!['imageUrl']
          : <String>[],
      'inheritProperty': existing?['inheritProperty'] == true,
    };
    final property = existing?['property'];
    if (property is Map) {
      body['propertyId'] = property['_id']?.toString();
    } else if (property != null) {
      body['propertyId'] = property.toString();
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (existing == null) {
        await widget.session.api.post('/api/categories', body: body);
      } else {
        await widget.session.api.patch(
          '/api/categories/${_idOf(existing)}',
          body: body,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the category.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final existing = widget.category;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category?'),
        content: const Text(
          'Child categories become root categories and products in this '
          'category become uncategorized. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.delete('/api/categories/${_idOf(existing)}');
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not delete the category.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.category;
    final excluded = existing == null
        ? const <String>{}
        : {_idOf(existing), ..._descendantIds(widget.rows, _idOf(existing))};
    final options = _flattenCategories(widget.rows)
        .where((node) => !excluded.contains(_idOf(node.category)))
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                existing == null ? 'New category' : 'Edit category',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _parentId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Parent category'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('No parent (root category)'),
                  ),
                  for (final node in options)
                    DropdownMenuItem(
                      value: _idOf(node.category),
                      child: Text(
                        '${'— ' * node.depth}${node.category['name'] ?? 'Category'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _parentId = value ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  if (existing != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: _saving ? null : _delete,
                      child: const Text('Delete'),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ---------------------------------- brands -------------------------------- */

class _BrandsTab extends StatefulWidget {
  const _BrandsTab({required this.session});

  final AdminSession session;

  @override
  State<_BrandsTab> createState() => _BrandsTabState();
}

class _BrandsTabState extends State<_BrandsTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _brands = [];
  String _filter = 'all';
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.session.api.get('/api/brands');
      final rows = response is List
          ? response.map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() => _brands = rows);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load brands.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleBrands {
    final query = _searchController.text.trim().toLowerCase();
    return _brands.where((brand) {
      final status = brand['status']?.toString() ?? 'active';
      if (_filter != 'all' && status != _filter) return false;
      if (query.isEmpty) return true;
      final name = brand['name']?.toString().toLowerCase() ?? '';
      final slug = brand['url_slug']?.toString().toLowerCase() ?? '';
      return name.contains(query) || slug.contains(query);
    }).toList();
  }

  Future<void> _edit([Map<String, dynamic>? brand]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _BrandEditor(session: widget.session, brand: brand),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(brand == null ? 'Brand created.' : 'Brand updated.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _brands.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _brands.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleBrands;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search brands',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              for (final entry in const [
                ('all', 'All'),
                ('active', 'Active'),
                ('inactive', 'Inactive'),
              ]) ...[
                ChoiceChip(
                  label: Text(entry.$2),
                  showCheckmark: false,
                  selected: _filter == entry.$1,
                  onSelected: (_) => setState(() => _filter = entry.$1),
                ),
                const SizedBox(width: 6),
              ],
              const Spacer(),
              if (_loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${visible.length} of ${_brands.length} brands',
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.sell_outlined,
                        title: 'No brands found',
                        message: 'Create a brand for products to reference.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final brand = visible[index];
                      final name = brand['name']?.toString() ?? 'Brand';
                      final logo = brand['logoUrl']?.toString() ?? '';
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: () => _edit(brand),
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            backgroundImage: logo.isNotEmpty
                                ? NetworkImage(logo)
                                : null,
                            child: logo.isEmpty
                                ? Text(
                                    name.substring(0, 1).toUpperCase(),
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  )
                                : null,
                          ),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            brand['url_slug']?.toString() ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusPill(
                            label: brand['status']?.toString() ?? 'active',
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _BrandEditor extends StatefulWidget {
  const _BrandEditor({required this.session, this.brand});

  final AdminSession session;
  final Map<String, dynamic>? brand;

  @override
  State<_BrandEditor> createState() => _BrandEditorState();
}

class _BrandEditorState extends State<_BrandEditor> {
  late final TextEditingController _name;
  late final TextEditingController _logoUrl;
  String _status = 'active';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final brand = widget.brand ?? {};
    _name = TextEditingController(text: brand['name']?.toString() ?? '');
    _logoUrl = TextEditingController(text: brand['logoUrl']?.toString() ?? '');
    _status = brand['status']?.toString() ?? 'active';
  }

  @override
  void dispose() {
    _name.dispose();
    _logoUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Brand name is required.');
      return;
    }
    final body = {
      'name': name,
      'logoUrl': _logoUrl.text.trim(),
      'status': _status,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final brandId = widget.brand?['_id'];
      if (brandId == null) {
        await widget.session.api.post('/api/brands', body: body);
      } else {
        await widget.session.api.patch('/api/brands/$brandId', body: body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the brand.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final brand = widget.brand;
    if (brand == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete brand?'),
        content: const Text(
          'Products keep existing but lose their brand reference. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.delete('/api/brands/${brand['_id']}');
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not delete the brand.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.brand == null ? 'New brand' : 'Edit brand',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _logoUrl,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Logo URL (optional)',
                  hintText: 'https://…',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text('Active', style: Theme.of(context).textTheme.titleSmall),
                  const Spacer(),
                  Switch(
                    value: _status == 'active',
                    onChanged: _saving
                        ? null
                        : (value) => setState(
                            () => _status = value ? 'active' : 'inactive',
                          ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  if (widget.brand != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: _saving ? null : _delete,
                      child: const Text('Delete'),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ---------------------------------- units --------------------------------- */

class _UnitsTab extends StatefulWidget {
  const _UnitsTab({required this.session});

  final AdminSession session;

  @override
  State<_UnitsTab> createState() => _UnitsTabState();
}

class _UnitsTabState extends State<_UnitsTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _units = [];
  List<Map<String, dynamic>> _families = [];
  String _familyFilter = '';
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.session.api.get('/api/units'),
        widget.session.api.get('/api/unit-families'),
      ]);
      if (!mounted) return;
      setState(() {
        _units = results[0] is List
            ? (results[0] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
        _families = results[1] is List
            ? (results[1] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load units.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _familyName(Map<String, dynamic> unit) {
    final family = unit['unitFamily'];
    if (family is Map) return family['name']?.toString() ?? '';
    for (final item in _families) {
      if (item['_id']?.toString() == family?.toString()) {
        return item['name']?.toString() ?? '';
      }
    }
    return '';
  }

  List<Map<String, dynamic>> get _visibleUnits {
    final query = _searchController.text.trim().toLowerCase();
    return _units.where((unit) {
      final family = unit['unitFamily'];
      final familyId = family is Map
          ? family['_id']?.toString()
          : family?.toString();
      if (_familyFilter.isNotEmpty && familyId != _familyFilter) return false;
      if (query.isEmpty) return true;
      final name = unit['name']?.toString().toLowerCase() ?? '';
      final symbol = unit['symbol']?.toString().toLowerCase() ?? '';
      return name.contains(query) ||
          symbol.contains(query) ||
          _familyName(unit).toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _manageFamilies() async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _FamiliesSheet(session: widget.session),
    );
    if (mounted) await _load();
  }

  Future<void> _edit([Map<String, dynamic>? unit]) async {
    if (unit == null && _families.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a unit family before adding units.'),
        ),
      );
      await _manageFamilies();
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _UnitEditor(session: widget.session, unit: unit, families: _families),
    );
    if (saved == true && mounted) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(unit == null ? 'Unit created.' : 'Unit updated.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _units.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _units.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleUnits;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _manageFamilies,
                  icon: const Icon(Icons.account_tree_outlined, size: 18),
                  label: Text('Families (${_families.length})'),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New unit'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search unit or symbol',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All families'),
                  showCheckmark: false,
                  selected: _familyFilter.isEmpty,
                  onSelected: (_) => setState(() => _familyFilter = ''),
                ),
                const SizedBox(width: 6),
                for (final family in _families) ...[
                  ChoiceChip(
                    label: Text(family['name']?.toString() ?? 'Family'),
                    showCheckmark: false,
                    selected: _familyFilter == family['_id']?.toString(),
                    onSelected: (_) => setState(
                      () => _familyFilter = family['_id']?.toString() ?? '',
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
          child: Row(
            children: [
              Text(
                '${visible.length} of ${_units.length} units',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.straighten_outlined,
                        title: 'No units found',
                        message: 'Create a unit family first, then add units like kg, g or piece.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final unit = visible[index];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          dense: true,
                          onTap: () => _edit(unit),
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Text(
                              unit['symbol']?.toString() ?? '?',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          title: Text(
                            unit['name']?.toString() ?? 'Unit',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              _familyName(unit),
                              'factor ${asDouble(unit['conversionFactor'])}',
                              if (unit['isBaseUnit'] == true) 'base unit',
                            ].where((part) => part.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _UnitEditor extends StatefulWidget {
  const _UnitEditor({required this.session, required this.families, this.unit});

  final AdminSession session;
  final List<Map<String, dynamic>> families;
  final Map<String, dynamic>? unit;

  @override
  State<_UnitEditor> createState() => _UnitEditorState();
}

class _UnitEditorState extends State<_UnitEditor> {
  late final TextEditingController _name;
  late final TextEditingController _symbol;
  late final TextEditingController _factor;
  String _familyId = '';
  bool _isBaseUnit = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final unit = widget.unit ?? {};
    _name = TextEditingController(text: unit['name']?.toString() ?? '');
    _symbol = TextEditingController(text: unit['symbol']?.toString() ?? '');
    _factor = TextEditingController(
      text: asDouble(unit['conversionFactor']).toString(),
    );
    _isBaseUnit = unit['isBaseUnit'] == true;
    final family = unit['unitFamily'];
    _familyId = family is Map
        ? family['_id']?.toString() ?? ''
        : family?.toString() ?? '';
    if (_familyId.isEmpty && widget.families.isNotEmpty) {
      _familyId = widget.families.first['_id']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _symbol.dispose();
    _factor.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final symbol = _symbol.text.trim();
    if (name.isEmpty || symbol.isEmpty || _familyId.isEmpty) {
      setState(() => _error = 'Name, symbol and family are required.');
      return;
    }
    final factor = double.tryParse(_factor.text.trim());
    if (factor == null || factor <= 0) {
      setState(() => _error = 'Conversion factor must be a positive number.');
      return;
    }
    final body = {
      'name': name,
      'symbol': symbol,
      'unitFamily': _familyId,
      'conversionFactor': factor,
      'isBaseUnit': _isBaseUnit,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final unitId = widget.unit?['_id'];
      if (unitId == null) {
        await widget.session.api.post('/api/units', body: body);
      } else {
        await widget.session.api.patch('/api/units/$unitId', body: body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the unit.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final unit = widget.unit;
    if (unit == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete unit?'),
        content: const Text(
          'Attributes that reference this unit lose the reference. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.delete('/api/units/${unit['_id']}');
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not delete the unit.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.unit == null ? 'New unit' : 'Edit unit',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _name,
                      enabled: !_saving,
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _symbol,
                      enabled: !_saving,
                      decoration: const InputDecoration(labelText: 'Symbol'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _familyId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Unit family'),
                items: [
                  for (final family in widget.families)
                    DropdownMenuItem(
                      value: family['_id']?.toString() ?? '',
                      child: Text(
                        '${family['name'] ?? 'Family'} (base ${family['baseUnit'] ?? '—'})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _familyId = value ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _factor,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Conversion factor',
                  helperText: 'How many base units this unit equals',
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isBaseUnit,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _isBaseUnit = value),
                title: const Text('Base unit'),
                subtitle: const Text('The reference unit for this family'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  if (widget.unit != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: _saving ? null : _delete,
                      child: const Text('Delete'),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ------------------------------ unit families ----------------------------- */

class _FamiliesSheet extends StatefulWidget {
  const _FamiliesSheet({required this.session});

  final AdminSession session;

  @override
  State<_FamiliesSheet> createState() => _FamiliesSheetState();
}

class _FamiliesSheetState extends State<_FamiliesSheet> {
  List<Map<String, dynamic>> _families = [];
  bool _loading = true;
  bool _changed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.session.api.get('/api/unit-families');
      if (!mounted) return;
      setState(() {
        _families = response is List
            ? response.map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load unit families.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? family]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          _FamilyEditor(session: widget.session, family: family),
    );
    if (saved == true && mounted) {
      _changed = true;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Unit families',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              )
            else if (_error != null)
              Padding(padding: const EdgeInsets.all(12), child: Text(_error!))
            else if (_families.isEmpty)
              const EmptyState(
                icon: Icons.account_tree_outlined,
                title: 'No unit families',
                message: 'Create a family like Weight or Length first.',
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _families.length,
                  itemBuilder: (context, index) {
                    final family = _families[index];
                    return Card(
                      child: ListTile(
                        dense: true,
                        onTap: () => _edit(family),
                        title: Text(
                          family['name']?.toString() ?? 'Family',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          [
                            'base ${family['baseUnit'] ?? '—'}',
                            if ((family['description']?.toString() ?? '')
                                .isNotEmpty)
                              family['description'].toString(),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(_changed),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FamilyEditor extends StatefulWidget {
  const _FamilyEditor({required this.session, this.family});

  final AdminSession session;
  final Map<String, dynamic>? family;

  @override
  State<_FamilyEditor> createState() => _FamilyEditorState();
}

class _FamilyEditorState extends State<_FamilyEditor> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _baseUnit;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final family = widget.family ?? {};
    _name = TextEditingController(text: family['name']?.toString() ?? '');
    _description = TextEditingController(
      text: family['description']?.toString() ?? '',
    );
    _baseUnit = TextEditingController(
      text: family['baseUnit']?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _baseUnit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final baseUnit = _baseUnit.text.trim();
    if (name.isEmpty || baseUnit.isEmpty) {
      setState(() => _error = 'Name and base unit are required.');
      return;
    }
    final body = {
      'name': name,
      'description': _description.text.trim(),
      'baseUnit': baseUnit,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final familyId = widget.family?['_id'];
      if (familyId == null) {
        await widget.session.api.post('/api/unit-families', body: body);
      } else {
        await widget.session.api.patch(
          '/api/unit-families/$familyId',
          body: body,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the unit family.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final family = widget.family;
    if (family == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete unit family?'),
        content: const Text(
          'All units in this family are deleted, and attributes referencing '
          'them lose the reference. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.delete('/api/unit-families/${family['_id']}');
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not delete the unit family.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.family == null ? 'New unit family' : 'Edit family'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _baseUnit,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Base unit',
                helperText: 'e.g. kg, m or piece',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _description,
              enabled: !_saving,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (widget.family != null) ...[
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _saving ? null : _delete,
            child: const Text('Delete'),
          ),
          const SizedBox(width: 4),
        ],
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
