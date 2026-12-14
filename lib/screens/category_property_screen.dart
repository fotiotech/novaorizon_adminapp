import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Maps attribute sets/groups/attributes onto a category's dynamic product
/// schema. Category-property mappings are what the product forms read.
class CategoryPropertyScreen extends StatefulWidget {
  const CategoryPropertyScreen({
    super.key,
    required this.session,
    required this.category,
  });

  final AdminSession session;
  final Map<String, dynamic> category;

  @override
  State<CategoryPropertyScreen> createState() => _CategoryPropertyScreenState();
}

class _GroupNode {
  const _GroupNode({required this.group, required this.depth});

  final Map<String, dynamic> group;
  final int depth;
}

const _flagLabels = <String, String>{
  'isRequired': 'Required',
  'isHighlight': 'Highlight',
  'isVariant': 'Variant',
  'isVariantAttribute': 'Variant attr',
  'isOffer': 'Store offer',
};

class _CategoryPropertyScreenState extends State<CategoryPropertyScreen> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _description;

  List<Map<String, dynamic>> _sets = [];
  List<_GroupNode> _groupNodes = [];
  List<Map<String, dynamic>> _attributes = [];
  List<Map<String, dynamic>> _mappings = [];

  String? _propertyId;
  bool _readOnly = false;
  String? _error;
  bool _loading = true;
  bool _saving = false;

  String get _categoryId => widget.category['_id']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _code = TextEditingController();
    _description = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        widget.session.api.get('/api/categories/$_categoryId'),
        widget.session.api.get('/api/attribute-sets'),
        widget.session.api.get('/api/attribute-groups'),
        widget.session.api.get('/api/attributes'),
      ]);
      final category = asJsonMap(results[0]);
      var property = category['property'];
      if (property is String && property.isNotEmpty) {
        property = asJsonMap(
          await widget.session.api.get(
            '/api/category-properties',
            query: {'id': property},
          ),
        );
      }
      final propertyMap = property is Map ? asJsonMap(property) : null;
      if (!mounted) return;
      setState(() {
        _sets = results[1] is List
            ? (results[1] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
        _attributes = results[3] is List
            ? (results[3] as List).map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
        _groupNodes = _flattenGroups(results[2]);
        _readOnly = propertyMap?['readOnly'] == true;
        _propertyId = propertyMap?['_id']?.toString();
        _name.text = propertyMap?['name']?.toString() ?? '';
        _code.text = propertyMap?['code']?.toString() ?? '';
        _description.text = propertyMap?['description']?.toString() ?? '';
        _mappings = _normalizeMappings(propertyMap?['mappings']);
        if (_code.text.isEmpty) {
          final slug = widget.category['slug']?.toString() ?? '';
          _code.text = slug.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '-');
        }
        if (_name.text.isEmpty) {
          _name.text =
              '${widget.category['name']?.toString() ?? 'Category'} properties';
        }
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load the category property.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _normalizeMappings(dynamic raw) {
    if (raw is! List) return [];
    return raw.map((value) {
      final mapping = asJsonMap(value);
      final groups = mapping['groups'] is List
          ? (mapping['groups'] as List).map((group) {
              final groupMap = asJsonMap(group);
              final attributes = groupMap['attributes'] is List
                  ? (groupMap['attributes'] as List).map((attribute) {
                      final attr = asJsonMap(attribute);
                      return <String, dynamic>{
                        'attribute': attr['attribute']?.toString() ?? '',
                        for (final key in _flagLabels.keys)
                          key: attr[key] == true,
                      };
                    }).toList()
                  : <Map<String, dynamic>>[];
              return <String, dynamic>{
                'group': groupMap['group']?.toString() ?? '',
                'attributes': attributes,
              };
            }).toList()
          : <Map<String, dynamic>>[];
      return <String, dynamic>{
        'set': mapping['set']?.toString() ?? '',
        'groups': groups,
      };
    }).toList();
  }

  List<_GroupNode> _flattenGroups(dynamic tree) {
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

    if (tree is List) walk(tree, 0);
    return out;
  }

  List<Map<String, dynamic>> get _cleanMappings {
    final cleaned = <Map<String, dynamic>>[];
    for (final mapping in _mappings) {
      final setId = mapping['set']?.toString() ?? '';
      if (setId.isEmpty) continue;
      final groups = <Map<String, dynamic>>[];
      for (final raw in (mapping['groups'] as List? ?? const [])) {
        final group = asJsonMap(raw);
        final groupId = group['group']?.toString() ?? '';
        if (groupId.isEmpty) continue;
        final attributes = <Map<String, dynamic>>[];
        for (final rawAttribute in (group['attributes'] as List? ?? const [])) {
          final attribute = asJsonMap(rawAttribute);
          final attributeId = attribute['attribute']?.toString() ?? '';
          if (attributeId.isEmpty) continue;
          attributes.add({
            'attribute': attributeId,
            for (final key in _flagLabels.keys) key: attribute[key] == true,
          });
        }
        if (attributes.isEmpty) continue;
        groups.add({'group': groupId, 'attributes': attributes});
      }
      if (groups.isEmpty) continue;
      cleaned.add({'set': setId, 'groups': groups});
    }
    return cleaned;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final code = _code.text.trim();
    if (name.isEmpty || code.isEmpty) {
      setState(() => _error = 'Name and code are required.');
      return;
    }
    final mappings = _cleanMappings;
    if (mappings.isEmpty) {
      setState(
        () => _error =
            'Add at least one set, group and attribute mapping before saving.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final payload = {
        'code': code,
        'name': name,
        'description': _description.text.trim(),
        'mappings': mappings,
      };
      if (_propertyId == null) {
        final created = asJsonMap(
          await widget.session.api.post(
            '/api/category-properties',
            body: payload,
          ),
        );
        final newId = created['_id']?.toString();
        if (newId == null || newId.isEmpty) {
          throw const ApiException(
            'The server did not return the property id.',
          );
        }
        await widget.session.api.patch(
          '/api/categories/$_categoryId/property',
          body: {'propertyId': newId},
        );
        _propertyId = newId;
      } else {
        await widget.session.api.patch(
          '/api/category-properties/$_propertyId',
          body: payload,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Category property saved.')));
      setState(() => _saving = false);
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
          _error = 'Could not save the category property.';
        });
      }
    }
  }

  Future<void> _deleteProperty() async {
    final propertyId = _propertyId;
    if (propertyId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category property?'),
        content: const Text(
          'The category is unassigned from this property and the product form '
          'schema resets for it. Inherited system properties are managed '
          'automatically by their ancestors.',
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
      await widget.session.api.delete('/api/category-properties/$propertyId');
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
          _error = 'Could not delete the category property.';
        });
      }
    }
  }

  DropdownButtonFormField<String> _dropdown({
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String> onChanged,
  }) {
    final hasValue = items.any((item) => item.value == value);
    return DropdownButtonFormField<String>(
      initialValue: hasValue
          ? value
          : (items.isEmpty ? null : items.first.value),
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: items,
      onChanged: _readOnly || _saving ? null : (next) => onChanged(next ?? ''),
    );
  }

  List<DropdownMenuItem<String>> get _setItems => [
    const DropdownMenuItem(value: '', child: Text('Choose set')),
    for (final set in _sets)
      DropdownMenuItem(
        value: set['_id']?.toString() ?? '',
        child: Text(
          set['title']?.toString() ?? 'Set',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];

  List<DropdownMenuItem<String>> get _groupItems => [
    const DropdownMenuItem(value: '', child: Text('Choose group')),
    for (final node in _groupNodes)
      DropdownMenuItem(
        value: node.group['_id']?.toString() ?? '',
        child: Text(
          '${'— ' * node.depth}${node.group['name'] ?? 'Group'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];

  List<DropdownMenuItem<String>> get _attributeItems => [
    const DropdownMenuItem(value: '', child: Text('Choose attribute')),
    for (final attribute in _attributes)
      DropdownMenuItem(
        value: attribute['_id']?.toString() ?? '',
        child: Text(
          '${attribute['name'] ?? 'Attribute'} (${attribute['code'] ?? ''})',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.categoryProperty')),
        actions: [
          if (!_readOnly && _propertyId != null)
            IconButton(
              tooltip: 'Delete property',
              onPressed: _saving ? null : _deleteProperty,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _mappings.isEmpty && _sets.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final categoryName = widget.category['name']?.toString() ?? 'Category';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(
          categoryName,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Defines the dynamic product-form schema for this category.',
          style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12.5),
        ),
        if (_readOnly)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF9A6700).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'This property is inherited and system-managed. It is regenerated '
                'automatically when the ancestor category changes, so it is read-only.',
                style: TextStyle(color: Color(0xFF9A6700), fontSize: 12.5),
              ),
            ),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          enabled: !_readOnly && !_saving,
          decoration: const InputDecoration(labelText: 'Property name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _code,
          enabled: !_readOnly && !_saving,
          decoration: const InputDecoration(
            labelText: 'Code',
            helperText: 'Unique, e.g. electronics-properties',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          enabled: !_readOnly && !_saving,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Description (optional)',
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              'Mappings',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            if (!_readOnly)
              TextButton.icon(
                onPressed: _saving
                    ? null
                    : () => setState(
                        () => _mappings.add({
                          'set': '',
                          'groups': <Map<String, dynamic>>[],
                        }),
                      ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add set'),
              ),
          ],
        ),
        if (_mappings.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No mappings yet. Add a set and select the groups/attributes '
              'that products in this category should expose.',
              style: TextStyle(color: Colors.blueGrey.shade600),
            ),
          ),
        for (var setIndex = 0; setIndex < _mappings.length; setIndex += 1)
          _mappingCard(context, setIndex),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 20),
        if (!_readOnly)
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(_saving ? 'Saving…' : 'Save property'),
          ),
      ],
    );
  }

  Widget _mappingCard(BuildContext context, int setIndex) {
    final mapping = _mappings[setIndex];
    final groups = (mapping['groups'] as List).cast<Map<String, dynamic>>();
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _dropdown(
                    label: 'Attribute set',
                    value: mapping['set']?.toString() ?? '',
                    items: _setItems,
                    onChanged: (value) =>
                        setState(() => mapping['set'] = value),
                  ),
                ),
                if (!_readOnly)
                  IconButton(
                    tooltip: 'Remove set',
                    onPressed: _saving
                        ? null
                        : () => setState(() => _mappings.removeAt(setIndex)),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
            for (
              var groupIndex = 0;
              groupIndex < groups.length;
              groupIndex += 1
            )
              _groupBlock(context, groups, groupIndex),
            if (!_readOnly)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(
                          () => groups.add({
                            'group': '',
                            'attributes': <Map<String, dynamic>>[],
                          }),
                        ),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add group'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _groupBlock(
    BuildContext context,
    List<Map<String, dynamic>> groups,
    int groupIndex,
  ) {
    final group = groups[groupIndex];
    final attributes = (group['attributes'] as List)
        .cast<Map<String, dynamic>>();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _dropdown(
                  label: 'Group',
                  value: group['group']?.toString() ?? '',
                  items: _groupItems,
                  onChanged: (value) => setState(() => group['group'] = value),
                ),
              ),
              if (!_readOnly)
                IconButton(
                  tooltip: 'Remove group',
                  onPressed: _saving
                      ? null
                      : () => setState(() => groups.removeAt(groupIndex)),
                  icon: const Icon(Icons.close_rounded, size: 16),
                ),
            ],
          ),
          for (final attribute in attributes)
            _attributeBlock(context, group, attribute),
          if (!_readOnly)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving
                    ? null
                    : () => setState(
                        () => attributes.add({
                          'attribute': '',
                          for (final key in _flagLabels.keys) key: false,
                        }),
                      ),
                icon: const Icon(Icons.add_rounded, size: 14),
                label: const Text(
                  'Add attribute',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _attributeBlock(
    BuildContext context,
    Map<String, dynamic> group,
    Map<String, dynamic> attribute,
  ) {
    final attributes = (group['attributes'] as List)
        .cast<Map<String, dynamic>>();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _dropdown(
                  label: 'Attribute',
                  value: attribute['attribute']?.toString() ?? '',
                  items: _attributeItems,
                  onChanged: (value) =>
                      setState(() => attribute['attribute'] = value),
                ),
              ),
              if (!_readOnly)
                IconButton(
                  tooltip: 'Remove attribute',
                  onPressed: _saving
                      ? null
                      : () => setState(() => attributes.remove(attribute)),
                  icon: const Icon(Icons.close_rounded, size: 16),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              for (final entry in _flagLabels.entries)
                FilterChip(
                  label: Text(
                    entry.value,
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                  selected: attribute[entry.key] == true,
                  onSelected: _readOnly || _saving
                      ? null
                      : (selected) =>
                            setState(() => attribute[entry.key] = selected),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
