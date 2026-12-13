import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Dynamic catalog schema management: attribute sets, groups and definitions.
/// Category-to-set mappings still live in the web admin.
class AttributesScreen extends StatelessWidget {
  const AttributesScreen({super.key, required this.session});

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
              Tab(text: 'Sets'),
              Tab(text: 'Groups'),
              Tab(text: 'Attributes'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _SetsTab(session: session),
                _GroupsTab(session: session),
                _AttributesListTab(session: session),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _attributeTypes = [
  'text',
  'textarea',
  'number',
  'select',
  'multi-select',
  'radio',
  'checkbox',
  'boolean',
  'date',
  'color',
  'file',
  'url',
];

const _optionTypes = {'select', 'multi-select', 'radio', 'checkbox'};

/* ---------------------------------- sets ---------------------------------- */

class _SetsTab extends StatefulWidget {
  const _SetsTab({required this.session});

  final AdminSession session;

  @override
  State<_SetsTab> createState() => _SetsTabState();
}

class _SetsTabState extends State<_SetsTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _sets = [];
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
      final response = await widget.session.api.get('/api/attribute-sets');
      if (!mounted) return;
      setState(() {
        _sets = response is List
            ? response.map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load attribute sets.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleSets {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _sets;
    return _sets.where((set) {
      final title = set['title']?.toString().toLowerCase() ?? '';
      final code = set['code']?.toString().toLowerCase() ?? '';
      return title.contains(query) || code.contains(query);
    }).toList();
  }

  Future<void> _edit([Map<String, dynamic>? set]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _SetEditor(session: widget.session, set: set),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(set == null ? 'Set created.' : 'Set updated.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _sets.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _sets.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleSets;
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
                  decoration: const InputDecoration(
                    hintText: 'Search sets',
                    prefixIcon: Icon(Icons.search_rounded),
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${visible.length} of ${_sets.length} attribute sets',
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
                        icon: Icons.layers_outlined,
                        title: 'No attribute sets',
                        message: 'Sets group attributes for a category property, e.g. "Specifications".',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final set = visible[index];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: () => _edit(set),
                          title: Text(
                            set['title']?.toString() ?? 'Attribute set',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              set['code']?.toString() ?? '',
                              if ((set['description']?.toString() ?? '')
                                  .isNotEmpty)
                                set['description'].toString(),
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusPill(
                            label: set['isActive'] == false
                                ? 'inactive'
                                : 'active',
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

class _SetEditor extends StatefulWidget {
  const _SetEditor({required this.session, this.set});

  final AdminSession session;
  final Map<String, dynamic>? set;

  @override
  State<_SetEditor> createState() => _SetEditorState();
}

class _SetEditorState extends State<_SetEditor> {
  late final TextEditingController _title;
  late final TextEditingController _code;
  late final TextEditingController _description;
  late final TextEditingController _sortOrder;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final set = widget.set ?? {};
    _title = TextEditingController(text: set['title']?.toString() ?? '');
    _code = TextEditingController(text: set['code']?.toString() ?? '');
    _description = TextEditingController(
      text: set['description']?.toString() ?? '',
    );
    _sortOrder = TextEditingController(
      text: asInt(set['sortOrder']).toString(),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _code.dispose();
    _description.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final code = _code.text.trim();
    if (title.isEmpty || code.isEmpty) {
      setState(() => _error = 'Title and code are required.');
      return;
    }
    final body = {
      'title': title,
      'code': code,
      'description': _description.text.trim(),
      'sortOrder': int.tryParse(_sortOrder.text.trim()) ?? 0,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final setId = widget.set?['_id'];
      if (setId == null) {
        await widget.session.api.post('/api/attribute-sets', body: body);
      } else {
        await widget.session.api.patch(
          '/api/attribute-sets/$setId',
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
          _error = 'Could not save the attribute set.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final set = widget.set;
    if (set == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete attribute set?'),
        content: const Text(
          'Category property mappings that reference this set are removed. '
          'Attributes themselves are kept.',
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
      await widget.session.api.delete('/api/attribute-sets/${set['_id']}');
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
          _error = 'Could not delete the attribute set.';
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
                widget.set == null ? 'New attribute set' : 'Edit attribute set',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Code',
                  helperText: 'Unique, e.g. specifications',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _sortOrder,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Sort order'),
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
                  if (widget.set != null) ...[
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

/* --------------------------------- groups --------------------------------- */

class _GroupNode {
  const _GroupNode({required this.group, required this.depth});

  final Map<String, dynamic> group;
  final int depth;
}

List<_GroupNode> _flattenGroups(List<dynamic> tree) {
  final out = <_GroupNode>[];
  void walk(List<dynamic> nodes, int depth) {
    for (final raw in nodes) {
      final node = asJsonMap(raw);
      out.add(_GroupNode(group: node, depth: depth));
      final children = node['children'];
      if (children is List && children.isNotEmpty) {
        walk(children, depth + 1);
      }
    }
  }

  walk(tree, 0);
  return out;
}

class _GroupsTab extends StatefulWidget {
  const _GroupsTab({required this.session});

  final AdminSession session;

  @override
  State<_GroupsTab> createState() => _GroupsTabState();
}

class _GroupsTabState extends State<_GroupsTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _tree = [];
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
      final response = await widget.session.api.get('/api/attribute-groups');
      if (!mounted) return;
      setState(() {
        _tree = response is List
            ? response.map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load attribute groups.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_GroupNode> get _allNodes => _flattenGroups(_tree);

  List<_GroupNode> get _visibleNodes {
    final query = _searchController.text.trim().toLowerCase();
    final nodes = _allNodes;
    if (query.isEmpty) return nodes;
    return [
      for (final node in nodes)
        if ((node.group['name']?.toString().toLowerCase() ?? '').contains(
              query,
            ) ||
            (node.group['code']?.toString().toLowerCase() ?? '').contains(
              query,
            ))
          _GroupNode(group: node.group, depth: 0),
    ];
  }

  Future<void> _edit([Map<String, dynamic>? group]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _GroupEditor(session: widget.session, group: group, nodes: _allNodes),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(group == null ? 'Group created.' : 'Group updated.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _tree.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _tree.isEmpty) {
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
                  decoration: const InputDecoration(
                    hintText: 'Search groups',
                    prefixIcon: Icon(Icons.search_rounded),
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${_allNodes.length} attribute groups',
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
            child: nodes.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.account_tree_outlined,
                        title: 'No attribute groups',
                        message: 'Groups organise attributes inside a set, e.g. "Dimensions".',
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: nodes.length,
                    itemBuilder: (context, index) {
                      final node = nodes[index];
                      final group = node.group;
                      return Padding(
                        padding: EdgeInsets.only(left: node.depth * 14.0),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            dense: true,
                            onTap: () => _edit(group),
                            leading: Icon(
                              node.depth == 0
                                  ? Icons.folder_outlined
                                  : Icons.subdirectory_arrow_right_rounded,
                              size: 20,
                            ),
                            title: Text(
                              group['name']?.toString() ?? 'Group',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              [
                                group['code']?.toString() ?? '',
                                'sort ${asInt(group['sortOrder'])}',
                              ].join(' · '),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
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

class _GroupEditor extends StatefulWidget {
  const _GroupEditor({required this.session, required this.nodes, this.group});

  final AdminSession session;
  final List<_GroupNode> nodes;
  final Map<String, dynamic>? group;

  @override
  State<_GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends State<_GroupEditor> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _sortOrder;
  String _parentId = '';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final group = widget.group ?? {};
    _name = TextEditingController(text: group['name']?.toString() ?? '');
    _code = TextEditingController(text: group['code']?.toString() ?? '');
    _sortOrder = TextEditingController(
      text: asInt(group['sortOrder']).toString(),
    );
    _parentId = group['parentId']?.toString() ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  Set<String> get _excludedIds {
    final group = widget.group;
    if (group == null) return <String>{};
    final id = group['_id']?.toString() ?? '';
    final excluded = <String>{id};
    // Collect descendants from the flattened tree by walking parent links.
    for (final node in widget.nodes) {
      final parent = node.group['parentId']?.toString() ?? '';
      if (parent.isNotEmpty && excluded.contains(parent)) {
        excluded.add(node.group['_id']?.toString() ?? '');
      }
    }
    return excluded;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final code = _code.text.trim();
    if (name.isEmpty || code.isEmpty) {
      setState(() => _error = 'Name and code are required.');
      return;
    }
    final body = {
      'name': name,
      'code': code,
      'parentId': _parentId.isEmpty ? null : _parentId,
      'sortOrder': int.tryParse(_sortOrder.text.trim()) ?? 0,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final groupId = widget.group?['_id'];
      if (groupId == null) {
        await widget.session.api.post('/api/attribute-groups', body: body);
      } else {
        await widget.session.api.patch(
          '/api/attribute-groups/$groupId',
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
          _error = 'Could not save the group.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final group = widget.group;
    if (group == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete attribute group?'),
        content: const Text(
          'Child groups become root groups and category property mappings '
          'stop referencing it. This cannot be undone.',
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
      await widget.session.api.delete('/api/attribute-groups/${group['_id']}');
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
          _error = 'Could not delete the group.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final excluded = _excludedIds;
    final options = widget.nodes
        .where((node) => !excluded.contains(node.group['_id']?.toString()))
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
                widget.group == null
                    ? 'New attribute group'
                    : 'Edit attribute group',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Code'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _parentId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Parent group'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('No parent (root group)'),
                  ),
                  for (final node in options)
                    DropdownMenuItem(
                      value: node.group['_id']?.toString() ?? '',
                      child: Text(
                        '${'— ' * node.depth}${node.group['name'] ?? 'Group'}',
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
                controller: _sortOrder,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Sort order'),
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
                  if (widget.group != null) ...[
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

/* ------------------------------- attributes ------------------------------- */

class _AttributesListTab extends StatefulWidget {
  const _AttributesListTab({required this.session});

  final AdminSession session;

  @override
  State<_AttributesListTab> createState() => _AttributesListTabState();
}

class _AttributesListTabState extends State<_AttributesListTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _attributes = [];
  List<Map<String, dynamic>> _families = [];
  String _typeFilter = 'all';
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
        widget.session.api.get('/api/attributes'),
        widget.session.api.get('/api/unit-families'),
      ]);
      if (!mounted) return;
      setState(() {
        _attributes = results[0] is List
            ? (results[0] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
        _families = results[1] is List
            ? (results[1] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load attributes.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleAttributes {
    final query = _searchController.text.trim().toLowerCase();
    return _attributes.where((attribute) {
      final type = attribute['type']?.toString() ?? 'text';
      if (_typeFilter != 'all' && type != _typeFilter) return false;
      if (query.isEmpty) return true;
      final name = attribute['name']?.toString().toLowerCase() ?? '';
      final code = attribute['code']?.toString().toLowerCase() ?? '';
      return name.contains(query) || code.contains(query);
    }).toList();
  }

  Future<void> _edit([Map<String, dynamic>? attribute]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _AttributeEditor(
        session: widget.session,
        attribute: attribute,
        families: _families,
      ),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            attribute == null ? 'Attribute created.' : 'Attribute updated.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _attributes.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _attributes.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleAttributes;
    final types = _attributes
        .map((attribute) => attribute['type']?.toString() ?? '')
        .where((type) => type.isNotEmpty)
        .toSet()
        .toList();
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
                  decoration: const InputDecoration(
                    hintText: 'Search attributes',
                    prefixIcon: Icon(Icons.search_rounded),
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
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All types'),
                  showCheckmark: false,
                  selected: _typeFilter == 'all',
                  onSelected: (_) => setState(() => _typeFilter = 'all'),
                ),
                const SizedBox(width: 6),
                for (final type in types) ...[
                  ChoiceChip(
                    label: Text(type),
                    showCheckmark: false,
                    selected: _typeFilter == type,
                    onSelected: (_) => setState(() => _typeFilter = type),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${visible.length} of ${_attributes.length} attributes',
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
                        icon: Icons.tune_outlined,
                        title: 'No attributes',
                        message:
                            'Define attributes used by category properties.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final attribute = visible[index];
                      final family = asJsonMap(attribute['unitFamily']);
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: () => _edit(attribute),
                          title: Text(
                            attribute['name']?.toString() ?? 'Attribute',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              attribute['code']?.toString() ?? '',
                              if ((family['name']?.toString() ?? '').isNotEmpty)
                                'unit ${family['name']}',
                              if (attribute['option'] is List &&
                                  (attribute['option'] as List).isNotEmpty)
                                '${(attribute['option'] as List).length} options',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusPill(
                            label: attribute['type']?.toString() ?? 'text',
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

class _AttributeEditor extends StatefulWidget {
  const _AttributeEditor({
    required this.session,
    required this.families,
    this.attribute,
  });

  final AdminSession session;
  final List<Map<String, dynamic>> families;
  final Map<String, dynamic>? attribute;

  @override
  State<_AttributeEditor> createState() => _AttributeEditorState();
}

class _AttributeEditorState extends State<_AttributeEditor> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _sortOrder;
  late final TextEditingController _options;
  String _type = 'text';
  String _familyId = '';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final attribute = widget.attribute ?? {};
    _name = TextEditingController(text: attribute['name']?.toString() ?? '');
    _code = TextEditingController(text: attribute['code']?.toString() ?? '');
    _sortOrder = TextEditingController(
      text: asInt(attribute['sortOrder']).toString(),
    );
    final family = attribute['unitFamily'];
    _familyId = family is Map
        ? family['_id']?.toString() ?? ''
        : family?.toString() ?? '';
    _type = attribute['type']?.toString() ?? 'text';
    final options = attribute['option'];
    _options = TextEditingController(
      text: options is List ? options.join('\n') : '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _sortOrder.dispose();
    _options.dispose();
    super.dispose();
  }

  List<String> get _optionValues => _options.text
      .split(RegExp(r'[\n,]'))
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  Future<void> _save() async {
    final name = _name.text.trim();
    final code = _code.text.trim();
    if (name.isEmpty || code.isEmpty) {
      setState(() => _error = 'Name and code are required.');
      return;
    }
    final options = _optionTypes.contains(_type) ? _optionValues : <String>[];
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.attribute == null) {
        await widget.session.api.post(
          '/api/attributes',
          body: {
            'codes': [code],
            'names': [name],
            'type': [_type],
            'sort_orders': [int.tryParse(_sortOrder.text.trim()) ?? 0],
            'unitFamilies': [_familyId],
            'option': [options],
          },
        );
      } else {
        await widget.session.api.patch(
          '/api/attributes/${widget.attribute!['_id']}',
          body: {
            'code': code,
            'name': name,
            'type': _type,
            'unitFamily': _familyId,
            'option': options,
            'sort_order': int.tryParse(_sortOrder.text.trim()) ?? 0,
          },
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
          _error = 'Could not save the attribute.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final attribute = widget.attribute;
    if (attribute == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete attribute?'),
        content: const Text(
          'Category property mappings that reference this attribute are '
          'cleaned up. This cannot be undone.',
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
      await widget.session.api.delete('/api/attributes/${attribute['_id']}');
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
          _error = 'Could not delete the attribute.';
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
                widget.attribute == null ? 'New attribute' : 'Edit attribute',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Code',
                  helperText: 'Unique, used by product forms',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  for (final type in _attributeTypes)
                    DropdownMenuItem(value: type, child: Text(type)),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _type = value ?? 'text'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _familyId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Unit family (optional)',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('None')),
                  for (final family in widget.families)
                    DropdownMenuItem(
                      value: family['_id']?.toString() ?? '',
                      child: Text(
                        family['name']?.toString() ?? 'Family',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _familyId = value ?? ''),
              ),
              if (widget.attribute == null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _sortOrder,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Sort order'),
                ),
              ],
              if (_optionTypes.contains(_type)) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _options,
                  enabled: !_saving,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Options',
                    helperText: 'One option per line (or comma-separated)',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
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
                  if (widget.attribute != null) ...[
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
