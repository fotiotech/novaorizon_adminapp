import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'category_property_screen.dart';

/// Web-admin-style category browsing: drill-down breadcrumbs, product/child
/// counts, image management, add-child, property mapping and delete actions.
class CategoriesTab extends StatefulWidget {
  const CategoriesTab({super.key, required this.session});

  final AdminSession session;

  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _productCounts = {};
  final List<String> _browsePath = [];
  bool _didAutoEnterRoot = false;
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
      final results = await Future.wait<dynamic>([
        widget.session.api.get('/api/categories/tree'),
        widget.session.api
            .get('/api/products/category-counts')
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      setState(() {
        _rows = results[0] is List
            ? (results[0] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
        _productCounts = results[1] is Map
            ? asJsonMap(results[1])
            : <String, dynamic>{};
        if (!_didAutoEnterRoot) {
          _didAutoEnterRoot = true;
          final root = _rows.where((row) {
            if (_parentId(row).isNotEmpty) return false;
            return _isSyntheticRootName(row['name']?.toString() ?? '');
          }).firstOrNull;
          if (root != null) _browsePath.add(_idOf(root));
        }
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load categories.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _idOf(Map<String, dynamic> row) => row['_id']?.toString() ?? '';
  String _parentId(Map<String, dynamic> row) =>
      row['parentId']?.toString() ?? '';
  bool _isSyntheticRootName(String name) {
    final normalized = name.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    return normalized == 'all category' || normalized == 'all categories';
  }

  Map<String, Map<String, dynamic>> get _byId => {
    for (final row in _rows)
      if (_idOf(row).isNotEmpty) _idOf(row): row,
  };

  List<Map<String, dynamic>> _childrenOf(String parentId) =>
      _rows.where((row) => _parentId(row) == parentId).toList()..sort(
        (a, b) => (a['name']?.toString() ?? '').toLowerCase().compareTo(
          (b['name']?.toString() ?? '').toLowerCase(),
        ),
      );

  int _childCount(Map<String, dynamic> row) =>
      _rows.where((candidate) => _parentId(candidate) == _idOf(row)).length;

  int _productCount(Map<String, dynamic> row) =>
      asInt(_productCounts[_idOf(row)]);

  String? get _currentParentId => _browsePath.isEmpty ? null : _browsePath.last;

  bool get _isSearching => _searchController.text.trim().isNotEmpty;

  List<Map<String, dynamic>> get _visibleRows {
    if (_isSearching) {
      final query = _searchController.text.trim().toLowerCase();
      return _rows.where((row) {
        if (_isSyntheticRootName(row['name']?.toString() ?? '')) {
          return false;
        }
        final name = row['name']?.toString().toLowerCase() ?? '';
        final slug = row['slug']?.toString().toLowerCase() ?? '';
        return name.contains(query) || slug.contains(query);
      }).toList()..sort(
        (a, b) => (a['name']?.toString() ?? '').toLowerCase().compareTo(
          (b['name']?.toString() ?? '').toLowerCase(),
        ),
      );
    }
    final parentId = _currentParentId ?? '';
    return _childrenOf(parentId);
  }

  List<({String id, String name})> get _breadcrumbs {
    final crumbs = <({String id, String name})>[];
    for (final id in _browsePath) {
      final row = _byId[id];
      crumbs.add((id: id, name: row?['name']?.toString() ?? 'Category'));
    }
    return crumbs;
  }

  void _navigateTo(int index) {
    setState(() {
      if (index < 0) {
        _browsePath.clear();
      } else if (index < _browsePath.length) {
        _browsePath.removeRange(index + 1, _browsePath.length);
      }
    });
  }

  void _open(Map<String, dynamic> row) {
    if (_childCount(row) > 0) {
      setState(() => _browsePath.add(_idOf(row)));
      return;
    }
    _edit(row);
  }

  Future<void> _edit(
    Map<String, dynamic>? row, {
    String? initialParentId,
  }) async {
    Map<String, dynamic>? full = row;
    if (row != null) {
      try {
        full = asJsonMap(
          await widget.session.api.get('/api/categories/${_idOf(row)}'),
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
      builder: (sheetContext) => _CategoryEditor(
        session: widget.session,
        category: full,
        rows: _rows,
        initialParentId: initialParentId,
      ),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            row == null ? 'Category created.' : 'Category updated.',
          ),
        ),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text(
          '"${row['name'] ?? 'This category'}" will be removed. Child '
          'categories become root categories and its products become '
          'uncategorized.',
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
    try {
      await widget.session.api.delete('/api/categories/${_idOf(row)}');
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Category deleted.')));
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    }
  }

  Future<void> _openProperty(Map<String, dynamic> row) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            CategoryPropertyScreen(session: widget.session, category: row),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _showActions(Map<String, dynamic> row) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit category'),
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Add child category'),
              onTap: () => Navigator.of(sheetContext).pop('child'),
            ),
            ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Property mapping'),
              onTap: () => Navigator.of(sheetContext).pop('property'),
            ),
            if (_childCount(row) > 0)
              ListTile(
                leading: const Icon(Icons.folder_open_outlined),
                title: const Text('Browse children'),
                onTap: () => Navigator.of(sheetContext).pop('open'),
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete category',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await _edit(row);
      case 'child':
        await _edit(null, initialParentId: _idOf(row));
      case 'property':
        await _openProperty(row);
      case 'open':
        _open(row);
      case 'delete':
        await _delete(row);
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
    final visible = _visibleRows;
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
                onPressed: () => _edit(null),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        if (!_isSearching)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _BreadcrumbChip(
                    label: 'All categories',
                    active: _browsePath.isEmpty,
                    onTap: () => _navigateTo(-1),
                  ),
                  for (var index = 0; index < _breadcrumbs.length; index++) ...[
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: Colors.blueGrey,
                    ),
                    _BreadcrumbChip(
                      label: _breadcrumbs[index].name,
                      active: index == _breadcrumbs.length - 1,
                      onTap: () => _navigateTo(index),
                    ),
                  ],
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Row(
            children: [
              Text(
                _isSearching
                    ? '${visible.length} results of ${_rows.length}'
                    : '${visible.length} categories in '
                          '${_browsePath.isEmpty ? 'root' : 'this level'}'
                          ' · ${_rows.length} total',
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
                    children: [
                      EmptyState(
                        icon: Icons.category_outlined,
                        title: _isSearching
                            ? 'No categories match'
                            : 'No categories here',
                        message: _isSearching
                            ? 'Try a different search term.'
                            : 'Create a category to organise products.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final row = visible[index];
                      return _CategoryRowCard(
                        row: row,
                        productCount: _productCount(row),
                        childCount: _childCount(row),
                        showParent: _isSearching,
                        parentName: _isSearching
                            ? (_byId[_parentId(row)] ??
                                      const <String, dynamic>{})['name']
                                  ?.toString()
                            : null,
                        onTap: () => _open(row),
                        onActions: () => _showActions(row),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _BreadcrumbChip extends StatelessWidget {
  const _BreadcrumbChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            color: active
                ? Theme.of(context).colorScheme.primary
                : Colors.blueGrey.shade600,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }
}

class _CategoryRowCard extends StatelessWidget {
  const _CategoryRowCard({
    required this.row,
    required this.productCount,
    required this.childCount,
    required this.showParent,
    required this.parentName,
    required this.onTap,
    required this.onActions,
  });

  final Map<String, dynamic> row;
  final int productCount;
  final int childCount;
  final bool showParent;
  final String? parentName;
  final VoidCallback onTap;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final images = row['imageUrl'];
    final imageUrl = images is List && images.isNotEmpty
        ? images.first?.toString()
        : null;
    final property = asJsonMap(row['property']);
    final inherited = row['inheritProperty'] == true;
    final name = row['name']?.toString() ?? 'Category';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 54,
                  height: 54,
                  color: const Color(0xFFF1F4F8),
                  child: imageUrl == null || imageUrl.isEmpty
                      ? const Icon(
                          Icons.folder_outlined,
                          color: Color(0xFF8492A6),
                        )
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.folder_outlined,
                            color: Color(0xFF8492A6),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (property.isNotEmpty || inherited) ...[
                          const SizedBox(width: 6),
                          StatusPill(
                            label: inherited ? 'inherited' : 'property',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (showParent && (parentName ?? '').isNotEmpty)
                          parentName!,
                        row['slug']?.toString() ?? '',
                      ].where((part) => part.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$productCount product${productCount == 1 ? '' : 's'}'
                      ' · $childCount subcategor${childCount == 1 ? 'y' : 'ies'}',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Category actions',
                onPressed: onActions,
                icon: const Icon(Icons.more_vert_rounded, size: 20),
              ),
              Icon(
                childCount > 0
                    ? Icons.chevron_right_rounded
                    : Icons.edit_note_rounded,
                size: 18,
                color: Colors.blueGrey.shade400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* --------------------------------- editor --------------------------------- */

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({
    required this.session,
    required this.category,
    required this.rows,
    this.initialParentId,
  });

  final AdminSession session;
  final Map<String, dynamic>? category;
  final List<Map<String, dynamic>> rows;
  final String? initialParentId;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  final _imagePicker = ImagePicker();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final List<String> _images;
  String _parentId = '';
  bool _inheritProperty = false;
  bool _saving = false;
  bool _uploadingImage = false;
  String? _error;
  String? _uploadError;

  String get _categoryId => widget.category?['_id']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    final category = widget.category ?? {};
    _name = TextEditingController(text: category['name']?.toString() ?? '');
    _description = TextEditingController(
      text: category['description']?.toString() ?? '',
    );
    _parentId =
        category['parentId']?.toString() ?? widget.initialParentId ?? '';
    _inheritProperty = category['inheritProperty'] == true;
    _images = category['imageUrl'] is List
        ? (category['imageUrl'] as List)
              .map((item) => item.toString())
              .where((item) => item.isNotEmpty)
              .toList()
        : <String>[];
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  String _idOfRow(Map<String, dynamic> row) => row['_id']?.toString() ?? '';

  Set<String> get _excludedIds {
    if (widget.category == null) return <String>{};
    final excluded = <String>{_categoryId};
    var frontier = {_categoryId};
    while (frontier.isNotEmpty) {
      final next = <String>{};
      for (final row in widget.rows) {
        if (frontier.contains(row['parentId']?.toString() ?? '')) {
          final id = _idOfRow(row);
          if (excluded.add(id)) next.add(id);
        }
      }
      frontier = next;
    }
    return excluded;
  }

  List<({Map<String, dynamic> row, int depth})> get _parentOptions {
    final excluded = _excludedIds;
    final byParent = <String, List<Map<String, dynamic>>>{};
    for (final row in widget.rows) {
      final parent = row['parentId']?.toString() ?? '';
      byParent.putIfAbsent(parent, () => []).add(row);
    }
    final out = <({Map<String, dynamic> row, int depth})>[];
    void walk(String parent, int depth) {
      for (final row in byParent[parent] ?? const []) {
        if (!excluded.contains(_idOfRow(row))) {
          out.add((row: row, depth: depth));
        }
        walk(_idOfRow(row), depth + 1);
      }
    }

    walk('', 0);
    return out;
  }

  Future<void> _pickImage() async {
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2200,
        maxHeight: 2200,
      );
      if (file == null || !mounted) return;
      setState(() {
        _uploadingImage = true;
        _uploadError = null;
      });
      final result = asJsonMap(
        await widget.session.api.uploadFile(
          await file.readAsBytes(),
          filename: file.name,
          instanceId: 'adminapp-${DateTime.now().microsecondsSinceEpoch}',
          subfolder: 'categories',
        ),
      );
      final url = result['url']?.toString() ?? '';
      if (url.isEmpty) {
        throw const ApiException(
          'Upload response did not include an image URL.',
        );
      }
      if (!mounted) return;
      setState(() => _images.add(url));
    } on ApiException catch (exception) {
      if (mounted) setState(() => _uploadError = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _uploadError = 'Could not upload this image.');
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Category name is required.');
      return;
    }
    final body = <String, dynamic>{
      'name': name,
      'parentId': _parentId.isEmpty ? null : _parentId,
      'description': _description.text.trim(),
      'imageUrl': _images,
      'inheritProperty': _parentId.isNotEmpty && _inheritProperty,
    };
    final property = widget.category?['property'];
    final propertyId = property is Map
        ? property['_id']?.toString()
        : property?.toString();
    if (propertyId != null && propertyId.isNotEmpty) {
      body['propertyId'] = propertyId;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.category == null) {
        await widget.session.api.post('/api/categories', body: body);
      } else {
        await widget.session.api.patch(
          '/api/categories/$_categoryId',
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
    if (widget.category == null) return;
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
      await widget.session.api.delete('/api/categories/$_categoryId');
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.category != null;
    final options = _parentOptions;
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
                existing ? 'Edit category' : 'New category',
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
                  for (final option in options)
                    DropdownMenuItem(
                      value: _idOfRow(option.row),
                      child: Text(
                        '${'— ' * option.depth}${option.row['name'] ?? 'Category'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _parentId = value ?? ''),
              ),
              if (_parentId.isNotEmpty)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _inheritProperty,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _inheritProperty = value),
                  title: const Text('Inherit property from parent'),
                  subtitle: const Text(
                    'Merges ancestor properties; own assignments still win.',
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Images',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: _saving || _uploadingImage ? null : _pickImage,
                    icon: _uploadingImage
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 18,
                          ),
                    label: Text(_uploadingImage ? 'Uploading…' : 'Add image'),
                  ),
                ],
              ),
              if (_images.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final url in _images)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              url,
                              width: 76,
                              height: 76,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 76,
                                height: 76,
                                color: const Color(0xFFF1F4F8),
                                child: const Icon(Icons.image_outlined),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: InkWell(
                              onTap: _saving
                                  ? null
                                  : () => setState(() => _images.remove(url)),
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              if (_uploadError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _uploadError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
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
                  if (existing) ...[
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
