import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Shared catalog and storefront content workspace for platform admins and
/// sellers. The selected store is carried by ApiClient on every request.
class StoreContentScreen extends StatefulWidget {
  const StoreContentScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<StoreContentScreen> createState() => _StoreContentScreenState();
}

class _StoreContentScreenState extends State<StoreContentScreen> {
  static const _commonPromotionRuleFields = <Map<String, dynamic>>[
    {'field': 'price', 'label': 'Price', 'type': 'number'},
    {'field': 'listPrice', 'label': 'List price', 'type': 'number'},
    {'field': 'tags', 'label': 'Tags', 'type': 'array'},
    {'field': 'ratingAverage', 'label': 'Rating average', 'type': 'number'},
    {'field': 'ratingCount', 'label': 'Rating count', 'type': 'number'},
    {'field': 'stats.views', 'label': 'Views', 'type': 'number'},
    {'field': 'stats.cartAdds', 'label': 'Cart adds', 'type': 'number'},
    {'field': 'stats.purchases', 'label': 'Purchases', 'type': 'number'},
    {'field': 'stats.likes', 'label': 'Likes', 'type': 'number'},
    {'field': 'stats.revenue', 'label': 'Revenue', 'type': 'number'},
    {'field': 'isFeatured', 'label': 'Featured', 'type': 'boolean'},
    {'field': 'isTrending', 'label': 'Trending', 'type': 'boolean'},
    {'field': 'isBestseller', 'label': 'Bestseller', 'type': 'boolean'},
    {'field': 'newArrival', 'label': 'New arrival', 'type': 'boolean'},
    {'field': 'status', 'label': 'Status', 'type': 'string'},
    {'field': 'name', 'label': 'Name', 'type': 'string'},
    {'field': 'categoryId', 'label': 'Category ID', 'type': 'string'},
    {
      'field': 'promotion.calculationType',
      'label': 'Promotion type',
      'type': 'string',
    },
    {'field': 'promotion.name', 'label': 'Promotion name', 'type': 'string'},
    {
      'field': 'promotion.propertyValues.percentage',
      'label': 'Discount percentage',
      'type': 'number',
    },
    {
      'field': 'promotion.propertyValues.amount',
      'label': 'Discount amount',
      'type': 'number',
    },
    {
      'field': 'promotion.propertyValues.buyQuantity',
      'label': 'Buy quantity',
      'type': 'number',
    },
    {
      'field': 'promotion.propertyValues.getQuantity',
      'label': 'Get quantity',
      'type': 'number',
    },
    {
      'field': 'promotion.propertyValues.bundleQuantity',
      'label': 'Bundle quantity',
      'type': 'number',
    },
    {
      'field': 'promotion.propertyValues.discountAmount',
      'label': 'Bundle discount amount',
      'type': 'number',
    },
  ];

  int _section = 0;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _collections = [];
  List<Map<String, dynamic>> _promotions = [];
  List<Map<String, dynamic>> _placements = [];
  List<Map<String, dynamic>> _collectionRuleAttributes = [];
  Map<String, dynamic> _collectionOptions = {};
  String _collectionTargetType = 'Product';
  List<Map<String, dynamic>> _calculationTypes = [];
  List<Map<String, dynamic>> _customerGroups = [];

  bool get _hasStore =>
      widget.session.sellerStoreId?.trim().isNotEmpty ?? false;
  bool get _canSelectCollectionTarget =>
      widget.session.user?.role == 'admin' && !_hasStore;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StoreContentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.sellerStoreId != widget.session.sellerStoreId) {
      if (_hasStore) _collectionTargetType = 'Product';
      _load();
    }
  }

  List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is List) return value.map(asJsonMap).toList();
    if (value is Map) {
      final nested = value['data'];
      if (nested is List) return nested.map(asJsonMap).toList();
    }
    return [];
  }

  String _camel(String code) => code.replaceAllMapped(
    RegExp(r'_([a-z])'),
    (match) => match.group(1)!.toUpperCase(),
  );

  List<Map<String, dynamic>> _categoryPromotionRuleFields(
    List<Map<String, dynamic>> sets,
  ) {
    final fields = <Map<String, dynamic>>[];
    void walk(Map<String, dynamic> group) {
      for (final attribute in _maps(group['attributes'])) {
        final code = _camel(attribute['code']?.toString() ?? '');
        // Seller offer values live on the store listing, not the shared
        // product document being evaluated by promotion rules.
        if (code.isEmpty || attribute['isOffer'] == true) continue;
        final rawType = (attribute['type']?.toString().toLowerCase() ?? '')
            .replaceAll('_', '-');
        final type = switch (rawType) {
          'number' || 'numeric' || 'decimal' => 'number',
          'boolean' || 'bool' || 'checkbox' => 'boolean',
          'multi-select' || 'multiselect' || 'array' => 'array',
          'select' || 'radio' => 'select',
          _ => 'string',
        };
        fields.add({
          'field': 'attributes.$code',
          'label':
              '${attribute['name'] ?? code} · ${group['name'] ?? 'Category'}',
          'type': type,
          'options':
              attribute['options'] ??
              attribute['values'] ??
              attribute['choices'],
        });
      }
      for (final child in _maps(group['children'])) {
        walk(child);
      }
    }

    for (final set in sets) {
      for (final group in _maps(set['groups'])) {
        walk(group);
      }
    }
    final byPath = <String, Map<String, dynamic>>{};
    for (final field in fields) {
      byPath.putIfAbsent(field['field']!, () => field);
    }
    return byPath.values.toList();
  }

  Map<String, dynamic>? _promotionRuleField(
    String field,
    List<Map<String, dynamic>> categoryFields,
  ) {
    for (final option in _commonPromotionRuleFields) {
      if (option['field'] == field) return option;
    }
    for (final option in categoryFields) {
      if (option['field'] == field) return option;
    }
    return null;
  }

  List<String> _ruleOperators(Map<String, dynamic>? field) {
    switch (field?['type']) {
      case 'number':
        return const [
          '\$eq',
          '\$ne',
          '\$gt',
          '\$gte',
          '\$lt',
          '\$lte',
          '\$in',
          '\$nin',
          '\$exists',
        ];
      case 'boolean':
        return const ['\$eq', '\$ne', '\$exists'];
      case 'array':
        return const ['\$contains', '\$in', '\$nin', '\$exists'];
      default:
        return const [
          '\$eq',
          '\$ne',
          '\$contains',
          '\$in',
          '\$nin',
          '\$exists',
        ];
    }
  }

  bool _usesCategoryAttributeRule(
    List<Map<String, dynamic>> rules,
    Map<String, dynamic>? category,
  ) =>
      category != null &&
      rules.any(
        (rule) => (rule['field']?.toString() ?? '').startsWith('attributes.'),
      );

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final responses = await Future.wait<dynamic>([
        widget.session.api.get(
          '/api/collections',
          query: {'targetType': _collectionTargetType},
        ),
        widget.session.api.get('/api/promotions'),
        widget.session.api.get(
          '/api/collections/options',
          query: {'targetType': _collectionTargetType},
        ),
        widget.session.api.get('/api/promotions/options'),
        if (_hasStore)
          widget.session.api.get(
            '/api/blocks',
            query: const {'location': 'Store'},
          ),
      ]);
      if (!mounted) return;
      setState(() {
        _collections = _maps(responses[0]);
        _promotions = _maps(responses[1]);
        _collectionRuleAttributes = _maps(
          asJsonMap(responses[2])['attributes'],
        );
        _collectionOptions = asJsonMap(responses[2]);
        _calculationTypes = _maps(asJsonMap(responses[3])['calculationTypes']);
        _customerGroups = _maps(asJsonMap(responses[3])['customerGroups']);
        _placements = _hasStore ? _maps(responses[4]) : [];
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<List<Map<String, dynamic>>?> _chooseProducts({
    required String title,
    List<Map<String, dynamic>> selected = const [],
    String targetType = 'Product',
  }) async {
    final selectedById = <String, Map<String, dynamic>>{
      for (final item in selected)
        if ((item['_id']?.toString() ?? '').isNotEmpty)
          item['_id'].toString(): item,
    };
    final queryController = TextEditingController();
    Timer? debounce;
    List<Map<String, dynamic>> results = [];
    bool searching = false;
    String? searchError;

    Future<void> search(
      BuildContext sheetContext,
      String value,
      StateSetter setSheetState,
    ) async {
      final term = value.trim();
      if (term.length < 2) {
        setSheetState(() {
          results = [];
          searching = false;
          searchError = null;
        });
        return;
      }
      setSheetState(() {
        searching = true;
        searchError = null;
      });
      try {
        final response = await widget.session.api.get(
          '/api/collections/available-items',
          query: {'targetType': targetType, 'search': term},
        );
        if (!sheetContext.mounted) return;
        final next = _maps(response);
        setSheetState(() => results = next);
      } on ApiException catch (error) {
        if (!sheetContext.mounted) return;
        setSheetState(() => searchError = error.message);
      } finally {
        if (sheetContext.mounted) setSheetState(() => searching = false);
      }
    }

    final result = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: queryController,
                    autofocus: true,
                    onChanged: (value) {
                      debounce?.cancel();
                      debounce = Timer(
                        const Duration(milliseconds: 350),
                        () => search(context, value, setSheetState),
                      );
                    },
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: targetType == 'Product'
                          ? 'Search product name or code'
                          : 'Search by name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                if (selectedById.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: selectedById.entries
                          .map(
                            (entry) => InputChip(
                              label: Text(
                                entry.value['name']?.toString() ?? 'Product',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onDeleted: () => setSheetState(
                                () => selectedById.remove(entry.key),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: searchError != null
                      ? Center(child: Text(searchError!))
                      : searching
                      ? const Center(child: CircularProgressIndicator())
                      : queryController.text.trim().length < 2
                      ? Center(
                          child: Text(
                            'Enter at least 2 characters to search this store’s catalog.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        )
                      : results.isEmpty
                      ? const Center(child: Text('No matching products found.'))
                      : ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (context, index) {
                            final item = results[index];
                            final id = item['_id']?.toString() ?? '';
                            final image = item['imageUrl']?.toString();
                            return CheckboxListTile(
                              value: selectedById.containsKey(id),
                              secondary: image == null || image.isEmpty
                                  ? const CircleAvatar(
                                      child: Icon(Icons.inventory_2_outlined),
                                    )
                                  : CircleAvatar(
                                      backgroundImage: NetworkImage(image),
                                    ),
                              title: Text(
                                item['name']?.toString() ?? 'Product',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onChanged: (checked) => setSheetState(() {
                                if (checked == true && id.isNotEmpty) {
                                  selectedById[id] = item;
                                } else {
                                  selectedById.remove(id);
                                }
                              }),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(
                      sheetContext,
                      selectedById.values.toList(),
                    ),
                    child: Text('Use ${selectedById.length} products'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    debounce?.cancel();
    queryController.dispose();
    return result;
  }

  Future<Map<String, dynamic>?> _chooseReference(String type) async {
    final queryController = TextEditingController();
    Timer? debounce;
    List<Map<String, dynamic>> results = [];
    bool searching = false;
    String? error;

    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> search(String value) async {
            final term = value.trim();
            if (term.length < 2) {
              setSheetState(() {
                results = [];
                searching = false;
                error = null;
              });
              return;
            }
            setSheetState(() {
              searching = true;
              error = null;
            });
            try {
              final response = await widget.session.api.get(
                '/api/collections/ref-options/${Uri.encodeComponent(type)}',
                query: {'search': term},
              );
              if (!sheetContext.mounted) return;
              setSheetState(() => results = _maps(response));
            } on ApiException catch (exception) {
              if (!sheetContext.mounted) return;
              setSheetState(() => error = exception.message);
            } finally {
              if (sheetContext.mounted) {
                setSheetState(() => searching = false);
              }
            }
          }

          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .72,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Choose $type',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: queryController,
                      autofocus: true,
                      onChanged: (value) {
                        debounce?.cancel();
                        debounce = Timer(
                          const Duration(milliseconds: 350),
                          () => search(value),
                        );
                      },
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search_rounded),
                        hintText: 'Search by name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: error != null
                        ? Center(child: Text(error!))
                        : searching
                        ? const Center(child: CircularProgressIndicator())
                        : queryController.text.trim().length < 2
                        ? const Center(
                            child: Text('Enter at least 2 characters.'),
                          )
                        : ListView.builder(
                            itemCount: results.length,
                            itemBuilder: (context, index) {
                              final item = results[index];
                              return ListTile(
                                leading: Icon(
                                  type == 'Category'
                                      ? Icons.category_outlined
                                      : Icons.collections_bookmark_outlined,
                                ),
                                title: Text(item['name']?.toString() ?? type),
                                onTap: () => Navigator.pop(sheetContext, item),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    debounce?.cancel();
    queryController.dispose();
    return selected;
  }

  Future<List<Map<String, dynamic>>> _hydrateContentRefs(
    String targetType,
    dynamic raw,
  ) async {
    if (raw is! List || raw.isEmpty) return [];
    final populated = raw.whereType<Map>().map(asJsonMap).toList();
    if (populated.length == raw.length &&
        populated.every((item) => item['name'] != null)) {
      return populated;
    }
    final ids = raw
        .map(
          (item) => item is Map
              ? (asJsonMap(item)['_id'] ?? asJsonMap(item)['refId'])
              : item,
        )
        .where((value) => value != null)
        .map((value) => value.toString())
        .where((value) => value.isNotEmpty)
        .toList();
    if (ids.isEmpty) return populated;
    final response = await widget.session.api.get(
      '/api/collections/available-items',
      query: {'targetType': targetType, 'ids': ids.join(',')},
    );
    return _maps(response);
  }

  Widget _collectionRuleEditor({
    required int index,
    required Map<String, dynamic> rule,
    required ValueChanged<Map<String, dynamic>> onChanged,
    required VoidCallback onRemove,
  }) {
    Map<String, dynamic>? attribute;
    for (final option in _collectionRuleAttributes) {
      if (option['value'] == rule['attribute']) {
        attribute = option;
        break;
      }
    }
    final valueType = attribute?['valueType']?.toString();
    final isReference = (attribute?['ref']?.toString().isNotEmpty ?? false);
    final operators = valueType == 'boolean'
        ? const ['\$eq', '\$ne']
        : const [
            '\$in',
            '\$nin',
            '\$eq',
            '\$ne',
            '\$lt',
            '\$lte',
            '\$gt',
            '\$gte',
          ];
    final operator = operators.contains(rule['operator'])
        ? rule['operator'].toString()
        : operators.first;
    final rawValue = rule['value'];

    Widget ruleValue() {
      if (isReference) {
        final name = rule['_displayValue']?.toString();
        return OutlinedButton.icon(
          onPressed: () async {
            final selected = await _chooseReference(
              attribute!['ref'].toString(),
            );
            if (selected != null) {
              onChanged({
                ...rule,
                'value': selected['_id'].toString(),
                '_displayValue': selected['name']?.toString() ?? 'Selected',
              });
            }
          },
          icon: const Icon(Icons.search_rounded),
          label: Text(
            name ?? 'Choose ${attribute!['ref']}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      }
      if (valueType == 'boolean') {
        return DropdownButtonFormField<String>(
          initialValue: rawValue?.toString(),
          decoration: const InputDecoration(labelText: 'Value'),
          items: const [
            DropdownMenuItem(value: 'true', child: Text('True')),
            DropdownMenuItem(value: 'false', child: Text('False')),
          ],
          onChanged: (next) => onChanged({...rule, 'value': next ?? ''}),
        );
      }
      final numeric = valueType == 'number';
      return TextFormField(
        key: ValueKey('collection-rule-$index-${rule['attribute']}-$operator'),
        initialValue: rawValue?.toString() ?? '',
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: 'Value',
          hintText: const {'\$in', '\$nin'}.contains(operator)
              ? 'Comma-separated values'
              : valueType == 'date'
              ? 'YYYY-MM-DD'
              : 'Enter a value',
          isDense: true,
        ),
        onChanged: (next) => onChanged({...rule, 'value': next}),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              initialValue: attribute == null
                  ? null
                  : rule['attribute']?.toString(),
              decoration: InputDecoration(
                labelText: 'Rule ${index + 1} · product field',
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Choose a field'),
                ),
                for (final option in _collectionRuleAttributes)
                  DropdownMenuItem<String>(
                    value: option['value']?.toString(),
                    child: Text(
                      option['label']?.toString() ?? option['value'].toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (next) => onChanged({
                ...rule,
                'attribute': next ?? '',
                'operator': '\$eq',
                'value': '',
                '_displayValue': '',
              }),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: operator,
                    decoration: const InputDecoration(
                      labelText: 'Condition',
                      isDense: true,
                    ),
                    items: operators
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (next) {
                      if (next != null) onChanged({...rule, 'operator': next});
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: ruleValue()),
                IconButton(
                  tooltip: 'Remove rule',
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCollection() => _collectionForm();

  Future<void> _editCollection(Map<String, dynamic> row) async {
    final id = row['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      final existing = asJsonMap(
        await widget.session.api.get('/api/collections/$id'),
      );
      await _collectionForm(existing: existing);
    } on ApiException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _collectionForm({Map<String, dynamic>? existing}) async {
    final id = existing?['_id']?.toString();
    final targetType =
        existing?['targetType']?.toString() ?? _collectionTargetType;
    final targetSingular =
        _collectionOptions['singular']?.toString() ?? targetType;
    final targetLabel =
        _collectionOptions['label']?.toString() ?? '${targetType}s';
    final supportsManual = _collectionOptions['supportsManual'] != false;
    final supportsRule = _collectionOptions['supportsRule'] != false;
    final name = TextEditingController(
      text: existing?['name']?.toString() ?? '',
    );
    final description = TextEditingController(
      text: existing?['description']?.toString() ?? '',
    );
    final imageUrl = TextEditingController(
      text: existing?['imageUrl']?.toString() ?? '',
    );
    final order = TextEditingController(
      text: (existing?['order'] ?? 0).toString(),
    );
    final ctaText = TextEditingController(
      text: existing?['ctaText']?.toString() ?? '',
    );
    final ctaLink = TextEditingController(
      text: existing?['ctaLink']?.toString() ?? '',
    );
    final existingSort = asJsonMap(existing?['sort']);
    List<Map<String, dynamic>> products = _maps(existing?['items']);
    List<Map<String, dynamic>> rules = _maps(existing?['rules']);
    if (rules.isEmpty) {
      rules = [
        {'attribute': '', 'operator': '\$eq', 'value': ''},
      ];
    }
    String collectionType = existing?['type']?.toString() ?? 'manual';
    String status = existing?['status']?.toString() ?? 'active';
    String sortField = existingSort['field']?.toString() ?? '';
    String sortDirection = existingSort['direction']?.toString() ?? 'asc';
    String ctaStyle = existing?['ctaStyle']?.toString() ?? 'none';
    String recommendationType =
        existing?['recommendationType']?.toString() ?? '';
    final recommendationLimit = TextEditingController(
      text: (existing?['recommendationLimit'] ?? 10).toString(),
    );
    final recommendationTypes =
        (_collectionOptions['recommendationTypes'] as List? ?? const [])
            .map((value) => value.toString())
            .toList();
    final supportsRecommendation =
        _collectionOptions['supportsRecommendation'] == true &&
        recommendationTypes.isNotEmpty;
    if ((collectionType == 'recommendation' && !supportsRecommendation) ||
        (collectionType == 'rule' && !supportsRule) ||
        (collectionType == 'manual' && !supportsManual)) {
      collectionType = supportsManual ? 'manual' : 'rule';
    }
    for (var index = 0; index < rules.length; index++) {
      final rule = rules[index];
      final attribute = _collectionRuleAttributes
          .cast<Map<String, dynamic>>()
          .firstWhere(
            (option) => option['value'] == rule['attribute'],
            orElse: () => <String, dynamic>{},
          );
      if (attribute['ref'] == null || rule['value'] is List) continue;
      try {
        final options = await _hydrateContentRefs(attribute['ref'].toString(), [
          rule['value'],
        ]);
        if (options.isNotEmpty) {
          rules[index] = {
            ...rule,
            '_displayValue': options.first['name']?.toString(),
          };
        }
      } on ApiException {
        // Keep the reference ID available if its label cannot be loaded.
      }
    }
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            id == null
                ? 'Create $targetSingular collection'
                : 'Edit $targetSingular collection',
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  TextField(
                    controller: imageUrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Image URL (optional)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Content type',
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(targetLabel),
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: collectionType,
                    decoration: const InputDecoration(
                      labelText: 'How should items be selected?',
                    ),
                    items: [
                      if (supportsManual)
                        DropdownMenuItem(
                          value: 'manual',
                          child: Text('Choose $targetLabel manually'),
                        ),
                      if (supportsRule)
                        DropdownMenuItem(
                          value: 'rule',
                          child: Text('Match $targetSingular rules'),
                        ),
                      if (supportsRecommendation)
                        const DropdownMenuItem(
                          value: 'recommendation',
                          child: Text('Personalized recommendations'),
                        ),
                    ],
                    onChanged: (next) {
                      if (next != null) {
                        setDialogState(() => collectionType = next);
                      }
                    },
                  ),
                  if (collectionType == 'manual') ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final result = await _chooseProducts(
                          title: 'Choose $targetLabel',
                          selected: products,
                          targetType: targetType,
                        );
                        if (result != null) {
                          setDialogState(() => products = result);
                        }
                      },
                      icon: const Icon(Icons.search_rounded),
                      label: Text('${products.length} $targetLabel selected'),
                    ),
                    if (products.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 6,
                          children: products
                              .map(
                                (item) => InputChip(
                                  label: Text(
                                    item['name']?.toString() ?? targetSingular,
                                  ),
                                  onDeleted: () => setDialogState(
                                    () => products.removeWhere(
                                      (entry) => entry['_id'] == item['_id'],
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                  ] else if (collectionType == 'rule') ...[
                    if (_collectionRuleAttributes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Rule fields could not be loaded.'),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$targetLabel must match every rule',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add rule',
                          onPressed: () => setDialogState(() {
                            rules.add({
                              'attribute': '',
                              'operator': '\$eq',
                              'value': '',
                            });
                          }),
                          icon: const Icon(Icons.add_circle_outline_rounded),
                        ),
                      ],
                    ),
                    for (var index = 0; index < rules.length; index++)
                      _collectionRuleEditor(
                        index: index,
                        rule: rules[index],
                        onChanged: (next) => setDialogState(() {
                          rules[index] = next;
                        }),
                        onRemove: () => setDialogState(() {
                          if (rules.length > 1) rules.removeAt(index);
                        }),
                      ),
                  ],
                  if (collectionType == 'recommendation') ...[
                    DropdownButtonFormField<String>(
                      initialValue:
                          recommendationTypes.contains(recommendationType)
                          ? recommendationType
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Recommendation type',
                      ),
                      items: recommendationTypes
                          .map(
                            (type) => DropdownMenuItem(
                              value: type,
                              child: Text(
                                type == 'recentlyViewed'
                                    ? 'Recently viewed'
                                    : 'Personalized',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => recommendationType = value);
                        }
                      },
                    ),
                    TextField(
                      controller: recommendationLimit,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Recommendation limit (1–100)',
                      ),
                    ),
                    if (recommendationType.isNotEmpty)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Recommendations resolve for the signed-in shopper.',
                        ),
                      ),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(
                        value: 'inactive',
                        child: Text('Inactive'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => status = value);
                    },
                  ),
                  TextField(
                    controller: order,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Sort order'),
                  ),
                  if (collectionType != 'recommendation') ...[
                    DropdownButtonFormField<String>(
                      initialValue:
                          _collectionRuleAttributes.any(
                            (option) => option['value'] == sortField,
                          )
                          ? sortField
                          : '',
                      decoration: const InputDecoration(
                        labelText: 'Sort resolved items by',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Default order'),
                        ),
                        for (final option in _collectionRuleAttributes)
                          DropdownMenuItem(
                            value: option['value']?.toString(),
                            child: Text(option['label']?.toString() ?? ''),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => sortField = value);
                        }
                      },
                    ),
                    if (sortField.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: sortDirection,
                        decoration: const InputDecoration(
                          labelText: 'Sort direction',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'asc',
                            child: Text('Ascending'),
                          ),
                          DropdownMenuItem(
                            value: 'desc',
                            child: Text('Descending'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => sortDirection = value);
                          }
                        },
                      ),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: ctaStyle,
                    decoration: const InputDecoration(
                      labelText: 'Collection CTA',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'none', child: Text('No CTA')),
                      DropdownMenuItem(value: 'link', child: Text('Text link')),
                      DropdownMenuItem(value: 'button', child: Text('Button')),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => ctaStyle = value);
                    },
                  ),
                  if (ctaStyle != 'none') ...[
                    TextField(
                      controller: ctaText,
                      decoration: const InputDecoration(labelText: 'CTA label'),
                    ),
                    TextField(
                      controller: ctaLink,
                      decoration: const InputDecoration(labelText: 'CTA link'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(id == null ? 'Create' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      final completeRules = rules.asMap().entries.map((entry) {
        final rule = entry.value;
        final operator = rule['operator']?.toString() ?? '\$eq';
        final attribute = _collectionRuleAttributes
            .cast<Map<String, dynamic>>()
            .firstWhere(
              (option) => option['value'] == rule['attribute'],
              orElse: () => <String, dynamic>{},
            );
        dynamic value = rule['value'];
        if (const {'\$in', '\$nin'}.contains(operator) && value is String) {
          final parts = value
              .split(',')
              .map((part) => part.trim())
              .where((part) => part.isNotEmpty)
              .toList();
          value = parts;
        }
        if (attribute['valueType'] == 'number') {
          if (value is List) {
            value = value
                .map((part) => num.tryParse(part.toString()) ?? part)
                .toList();
          } else {
            value = num.tryParse(value.toString()) ?? value;
          }
        } else if (attribute['valueType'] == 'boolean' && value is String) {
          value = value == 'true';
        }
        return {
          'attribute': rule['attribute'],
          'operator': operator,
          'value': value,
          'position': entry.key,
        };
      }).toList();
      final rulesValid =
          completeRules.isNotEmpty &&
          completeRules.every(
            (rule) =>
                (rule['attribute']?.toString().isNotEmpty ?? false) &&
                (rule['value'] != null &&
                    (rule['value'] is! String ||
                        (rule['value'] as String).trim().isNotEmpty) &&
                    (rule['value'] is! List ||
                        (rule['value'] as List).isNotEmpty)),
          );
      final recommendationCount =
          int.tryParse(recommendationLimit.text.trim()) ?? 0;
      if (name.text.trim().length < 2 ||
          (collectionType == 'manual' && products.isEmpty) ||
          (collectionType == 'rule' && !rulesValid) ||
          (collectionType == 'recommendation' &&
              (!recommendationTypes.contains(recommendationType) ||
                  recommendationCount < 1 ||
                  recommendationCount > 100)) ||
          (ctaStyle != 'none' && ctaLink.text.trim().isEmpty)) {
        _message(
          collectionType == 'manual'
              ? 'Add a name and at least one $targetSingular.'
              : collectionType == 'rule'
              ? 'Add a name and complete every $targetSingular rule.'
              : 'Choose a recommendation type and limit between 1 and 100.',
        );
      } else {
        try {
          final body = <String, dynamic>{
            'name': name.text.trim(),
            'description': description.text.trim(),
            'imageUrl': imageUrl.text.trim(),
            'targetType': targetType,
            'type': collectionType,
            'status': status,
            'order': int.tryParse(order.text.trim()) ?? 0,
            'sort': sortField.isNotEmpty && collectionType != 'recommendation'
                ? {'field': sortField, 'direction': sortDirection}
                : null,
            'items': collectionType == 'manual'
                ? products.map((item) => item['_id'].toString()).toList()
                : <String>[],
            'rules': collectionType == 'rule' ? completeRules : <dynamic>[],
            'recommendationType': collectionType == 'recommendation'
                ? recommendationType
                : '',
            'recommendationLimit': recommendationCount > 0
                ? recommendationCount
                : 10,
            'ctaStyle': ctaStyle,
            'ctaText': ctaStyle == 'none' ? '' : ctaText.text.trim(),
            'ctaLink': ctaStyle == 'none' ? '' : ctaLink.text.trim(),
          };
          if (id == null) {
            await widget.session.api.post('/api/collections', body: body);
          } else {
            await widget.session.api.patch('/api/collections/$id', body: body);
          }
          await _load();
          _message(id == null ? 'Collection created.' : 'Collection updated.');
        } on ApiException catch (error) {
          _message(error.message);
        }
      }
    }
    name.dispose();
    description.dispose();
    imageUrl.dispose();
    order.dispose();
    ctaText.dispose();
    ctaLink.dispose();
    recommendationLimit.dispose();
  }

  Widget _promotionRuleEditor({
    required int index,
    required Map<String, dynamic> rule,
    required List<Map<String, dynamic>> categoryFields,
    required ValueChanged<Map<String, dynamic>> onChanged,
    required VoidCallback onRemove,
  }) {
    final fieldOptions = [..._commonPromotionRuleFields, ...categoryFields];
    final fieldCode = rule['field']?.toString() ?? '';
    final field = _promotionRuleField(fieldCode, categoryFields);
    final operators = _ruleOperators(field);
    final currentOperator = operators.contains(rule['operator'])
        ? rule['operator'].toString()
        : operators.first;
    final value = rule['value'];

    Widget valueInput() {
      if (currentOperator == '\$exists' || field?['type'] == 'boolean') {
        final boolValue = value == true || value?.toString() == 'true';
        if (currentOperator == '\$exists') {
          return DropdownButtonFormField<bool>(
            initialValue: boolValue,
            decoration: const InputDecoration(labelText: 'Presence'),
            items: const [
              DropdownMenuItem(value: true, child: Text('Exists')),
              DropdownMenuItem(value: false, child: Text('Does not exist')),
            ],
            onChanged: (next) => onChanged({...rule, 'value': next}),
          );
        }
        return DropdownButtonFormField<bool>(
          initialValue: boolValue,
          decoration: const InputDecoration(labelText: 'Value'),
          items: const [
            DropdownMenuItem(value: true, child: Text('True')),
            DropdownMenuItem(value: false, child: Text('False')),
          ],
          onChanged: (next) => onChanged({...rule, 'value': next}),
        );
      }
      final options = field?['options'] is List
          ? (field!['options'] as List)
                .map((option) => option.toString())
                .where((option) => option.isNotEmpty)
                .toSet()
                .toList()
          : <String>[];
      if (field?['type'] == 'select' &&
          options.isNotEmpty &&
          !const {'\$in', '\$nin'}.contains(currentOperator)) {
        final currentValue = value?.toString();
        return DropdownButtonFormField<String>(
          initialValue: options.contains(currentValue) ? currentValue : null,
          decoration: const InputDecoration(labelText: 'Value'),
          items: options
              .map(
                (option) => DropdownMenuItem(
                  value: option,
                  child: Text(option, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (next) => onChanged({...rule, 'value': next ?? ''}),
        );
      }
      final numeric =
          field?['type'] == 'number' &&
          !const {'\$in', '\$nin'}.contains(currentOperator);
      return TextFormField(
        key: ValueKey('promotion-rule-$index-$fieldCode-$currentOperator'),
        initialValue: value?.toString() ?? '',
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: 'Value',
          hintText: const {'\$in', '\$nin'}.contains(currentOperator)
              ? 'Comma-separated values'
              : 'Enter a value',
          isDense: true,
        ),
        onChanged: (next) => onChanged({
          ...rule,
          'value': numeric ? num.tryParse(next) ?? next : next,
        }),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              initialValue:
                  fieldCode.isEmpty ||
                      !fieldOptions.any(
                        (option) => option['field'] == fieldCode,
                      )
                  ? null
                  : fieldCode,
              decoration: InputDecoration(
                labelText: 'Rule ${index + 1} · product field',
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Choose a field'),
                ),
                for (final option in fieldOptions)
                  DropdownMenuItem<String>(
                    value: option['field'],
                    child: Text(
                      option['label'] ?? option['field'] ?? '',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (next) {
                final nextField = _promotionRuleField(
                  next ?? '',
                  categoryFields,
                );
                final nextOperators = _ruleOperators(nextField);
                onChanged({
                  ...rule,
                  'field': next ?? '',
                  'operator': nextOperators.first,
                  'value': nextField?['type'] == 'boolean' ? true : '',
                });
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: currentOperator,
                    decoration: const InputDecoration(
                      labelText: 'Condition',
                      isDense: true,
                    ),
                    items: operators
                        .map(
                          (operator) => DropdownMenuItem(
                            value: operator,
                            child: Text(operator),
                          ),
                        )
                        .toList(),
                    onChanged: (next) {
                      if (next == null) return;
                      onChanged({
                        ...rule,
                        'operator': next,
                        'value': next == '\$exists' ? true : (value ?? ''),
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: valueInput()),
                IconButton(
                  tooltip: 'Remove rule',
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createPromotion() => _promotionForm();

  Future<void> _editPromotion(Map<String, dynamic> row) async {
    final id = row['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      final existing = asJsonMap(
        await widget.session.api.get('/api/promotions/$id'),
      );
      await _promotionForm(existing: existing);
    } on ApiException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _promotionForm({Map<String, dynamic>? existing}) async {
    final existingId = existing?['_id']?.toString();
    final existingScope = asJsonMap(existing?['scope']);
    final existingValues = asJsonMap(existing?['propertyValues']);
    final existingType =
        asJsonMap(existing?['promotionType'])['calculationType']?.toString() ??
        'percentage';
    final name = TextEditingController(
      text: existing?['name']?.toString() ?? '',
    );
    final description = TextEditingController(
      text: existing?['description']?.toString() ?? '',
    );
    final code = TextEditingController(
      text: existing?['code']?.toString() ?? '',
    );
    final calculationValueControllers = <String, TextEditingController>{
      'percentage': TextEditingController(
        text: existingValues['percentage']?.toString() ?? '10',
      ),
    };
    final calculationProductSelections = <String, List<Map<String, dynamic>>>{};
    final calculationBooleanValues = <String, bool>{};
    for (final entry in existingValues.entries) {
      if (entry.value is List) continue;
      calculationValueControllers.putIfAbsent(
        entry.key,
        () => TextEditingController(text: entry.value?.toString() ?? ''),
      );
    }
    for (final type in _calculationTypes) {
      if (type['value']?.toString() != existingType) continue;
      for (final field in _maps(type['fields'])) {
        if (field['productPicker'] == true &&
            existingValues[field['code']] is List) {
          calculationProductSelections[field['code']
              .toString()] = await _hydrateContentRefs(
            'Product',
            existingValues[field['code']],
          );
        }
      }
    }
    String calculationType = existingType;
    String scopeAppliesTo = existingScope['appliesTo']?.toString() ?? 'all';
    String ruleMatch = existingScope['match']?.toString() ?? 'all';
    final existingStart = DateTime.tryParse(
      existing?['startDate']?.toString() ?? '',
    );
    final existingEnd = DateTime.tryParse(
      existing?['endDate']?.toString() ?? '',
    );
    DateTime start = existingStart ?? DateTime.now();
    DateTime end = existingEnd ?? DateTime.now().add(const Duration(days: 7));
    List<Map<String, dynamic>> products = await _hydrateContentRefs(
      'Product',
      existingScope['productIds'],
    );
    List<Map<String, dynamic>> excludedProducts = await _hydrateContentRefs(
      'Product',
      existingScope['excludeProductIds'],
    );
    List<Map<String, dynamic>> categories = await _hydrateContentRefs(
      'Category',
      existingScope['categoryIds'],
    );
    List<Map<String, dynamic>> brands = await _hydrateContentRefs(
      'Brand',
      existingScope['brandIds'],
    );
    List<Map<String, dynamic>> collections = await _hydrateContentRefs(
      'Collection',
      existingScope['collectionIds'],
    );
    Map<String, dynamic>? ruleCategory;
    List<Map<String, dynamic>> categoryRuleFields = [];
    List<Map<String, dynamic>> rules = _maps(existingScope['rules']);
    Map<String, dynamic>? rulePreview;
    bool loadingRuleFields = false;
    bool previewingRules = false;
    String? ruleFieldError;
    if (rules.any(
      (rule) => (rule['field']?.toString() ?? '').startsWith('attributes.'),
    )) {
      final categoryCondition = rules.cast<Map<String, dynamic>?>().firstWhere(
        (rule) => rule?['field'] == 'categoryId',
        orElse: () => null,
      );
      final categoryIds = await _hydrateContentRefs(
        'Category',
        categoryCondition == null ? [] : [categoryCondition['value']],
      );
      if (categoryIds.isNotEmpty) {
        ruleCategory = categoryIds.first;
        try {
          final response = await widget.session.api.get(
            '/api/categories/${Uri.encodeComponent(ruleCategory['_id'].toString())}/attribute-sets',
          );
          categoryRuleFields = _categoryPromotionRuleFields(_maps(response));
        } on ApiException catch (error) {
          ruleFieldError = error.message;
        }
      }
    }
    bool allCustomers =
        asJsonMap(existing?['customerEligibility'])['allCustomers'] != false;
    final minOrderAmount = TextEditingController(
      text: (asJsonMap(existing?['customerEligibility'])['minOrderAmount'] ?? 0)
          .toString(),
    );
    List<String> customerGroupIds = _maps(
      asJsonMap(existing?['customerEligibility'])['customerGroupIds'],
    ).map((group) => group['_id'].toString()).toList();
    if (customerGroupIds.isEmpty &&
        asJsonMap(existing?['customerEligibility'])['customerGroupIds']
            is List) {
      customerGroupIds =
          (asJsonMap(existing?['customerEligibility'])['customerGroupIds']
                  as List)
              .map((value) => value.toString())
              .toList();
    }
    final usage = asJsonMap(existing?['usageLimits']);
    final totalUses = TextEditingController(
      text: usage['totalUses']?.toString() ?? '',
    );
    final perCustomer = TextEditingController(
      text: usage['perCustomer']?.toString() ?? '',
    );
    final perOrder = TextEditingController(
      text: (usage['perOrder'] ?? 1).toString(),
    );
    bool stackable = existing?['stackable'] == true;
    List<String> exclusiveWith = _maps(existing?['exclusiveWith'])
        .map((promotion) => promotion['_id'].toString())
        .toList();
    if (exclusiveWith.isEmpty && existing?['exclusiveWith'] is List) {
      exclusiveWith = (existing!['exclusiveWith'] as List)
          .map(
            (value) => value is Map
                ? asJsonMap(value)['_id'].toString()
                : value.toString(),
          )
          .toList();
    }
    bool promotionActive = existing?['isActive'] != false;

    List<Map<String, dynamic>> activeCalculationFields() {
      for (final type in _calculationTypes) {
        if (type['value']?.toString() == calculationType) {
          return _maps(type['fields']);
        }
      }
      return [];
    }

    TextEditingController calculationController(Map<String, dynamic> field) {
      final fieldCode = field['code']?.toString() ?? '';
      return calculationValueControllers.putIfAbsent(
        fieldCode,
        () => TextEditingController(
          text: field['defaultValue']?.toString() ?? '',
        ),
      );
    }

    Map<String, dynamic> calculationPropertyValues() {
      final values = <String, dynamic>{};
      for (final field in activeCalculationFields()) {
        final fieldCode = field['code']?.toString() ?? '';
        if (fieldCode.isEmpty) continue;
        if (field['productPicker'] == true) {
          values[fieldCode] = (calculationProductSelections[fieldCode] ?? [])
              .map((product) => product['_id'].toString())
              .toList();
        } else if (field['type'] == 'boolean' || field['type'] == 'checkbox') {
          values[fieldCode] =
              calculationBooleanValues[fieldCode] ??
              field['defaultValue'] == true;
        } else {
          final raw =
              calculationValueControllers[fieldCode]?.text.trim() ??
              field['defaultValue']?.toString() ??
              '';
          if (raw.isEmpty) continue;
          values[fieldCode] = field['type'] == 'number'
              ? num.tryParse(raw) ?? raw
              : raw;
        }
      }
      return values;
    }

    String? calculationValidationError() {
      for (final field in activeCalculationFields()) {
        final fieldCode = field['code']?.toString() ?? '';
        if (fieldCode.isEmpty) continue;
        dynamic value;
        if (field['productPicker'] == true) {
          value = calculationProductSelections[fieldCode] ?? [];
        } else if (field['type'] == 'boolean' || field['type'] == 'checkbox') {
          value =
              calculationBooleanValues[fieldCode] ??
              field['defaultValue'] == true;
        } else {
          final raw =
              calculationValueControllers[fieldCode]?.text.trim() ??
              field['defaultValue']?.toString() ??
              '';
          value = field['type'] == 'number' && raw.isNotEmpty
              ? num.tryParse(raw)
              : raw;
        }
        final required = field['isRequired'] == true;
        final isEmpty =
            value == null ||
            (value is String && value.trim().isEmpty) ||
            (value is List && value.isEmpty);
        if (required && isEmpty) {
          return '${field['name'] ?? fieldCode} is required.';
        }
        if (isEmpty || field['type'] != 'number') continue;
        if (value is! num) {
          return '${field['name'] ?? fieldCode} must be a number.';
        }
        final validation = asJsonMap(field['validation']);
        final min = num.tryParse(validation['min']?.toString() ?? '');
        final max = num.tryParse(validation['max']?.toString() ?? '');
        if (min != null && value < min) {
          return '${field['name'] ?? fieldCode} must be at least $min.';
        }
        if (max != null && value > max) {
          return '${field['name'] ?? fieldCode} must be at most $max.';
        }
      }
      return null;
    }

    Widget calculationField(
      Map<String, dynamic> field,
      StateSetter setDialogState,
    ) {
      final fieldCode = field['code']?.toString() ?? '';
      final fieldName = field['name']?.toString() ?? fieldCode;
      final helpText = field['helpText']?.toString();
      if (field['productPicker'] == true) {
        final selected = calculationProductSelections[fieldCode] ?? [];
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final result = await _chooseProducts(
                    title: fieldName,
                    selected: selected,
                  );
                  if (result != null) {
                    setDialogState(
                      () => calculationProductSelections[fieldCode] = result,
                    );
                  }
                },
                icon: const Icon(Icons.search_rounded),
                label: Text('$fieldName · ${selected.length} selected'),
              ),
              if (helpText != null && helpText.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    helpText,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (selected.isNotEmpty)
                Wrap(
                  spacing: 6,
                  children: selected
                      .map(
                        (product) => InputChip(
                          label: Text(product['name']?.toString() ?? 'Product'),
                          onDeleted: () => setDialogState(
                            () => selected.removeWhere(
                              (item) => item['_id'] == product['_id'],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
        );
      }
      if (field['type'] == 'boolean' || field['type'] == 'checkbox') {
        return SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(fieldName),
          subtitle: helpText == null ? null : Text(helpText),
          value:
              calculationBooleanValues[fieldCode] ??
              field['defaultValue'] == true,
          onChanged: (next) =>
              setDialogState(() => calculationBooleanValues[fieldCode] = next),
        );
      }
      if (field['type'] == 'select' || field['type'] == 'radio') {
        final options = field['options'] is List
            ? (field['options'] as List).map((item) => item.toString()).toList()
            : <String>[];
        final controller = calculationController(field);
        return DropdownButtonFormField<String>(
          initialValue: options.contains(controller.text)
              ? controller.text
              : null,
          decoration: InputDecoration(
            labelText: fieldName,
            helperText: helpText,
          ),
          items: options
              .map(
                (option) =>
                    DropdownMenuItem(value: option, child: Text(option)),
              )
              .toList(),
          onChanged: (next) => controller.text = next ?? '',
        );
      }
      final numeric = field['type'] == 'number';
      final validation = asJsonMap(field['validation']);
      final min = validation['min']?.toString();
      final max = validation['max']?.toString();
      return TextField(
        controller: calculationController(field),
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: fieldName,
          helperText:
              helpText ??
              (numeric && (min != null || max != null)
                  ? 'Allowed range: ${min ?? 'any'}–${max ?? 'any'}'
                  : null),
        ),
      );
    }

    if (_calculationTypes.isNotEmpty &&
        !_calculationTypes.any(
          (type) => type['value']?.toString() == calculationType,
        )) {
      calculationType = _calculationTypes.first['value']?.toString() ?? '';
    }

    List<Map<String, dynamic>> effectiveRules() {
      final selectedRules = rules
          .where((rule) => (rule['field']?.toString() ?? '').isNotEmpty)
          .map(
            (rule) => {
              'field': rule['field'],
              'operator': rule['operator'] ?? '\$eq',
              'value': rule['value'],
            },
          )
          .toList();
      if (_usesCategoryAttributeRule(rules, ruleCategory)) {
        return [
          if (!selectedRules.any((rule) => rule['field'] == 'categoryId'))
            {
              'field': 'categoryId',
              'operator': '\$eq',
              'value': ruleCategory!['_id'].toString(),
            },
          ...selectedRules,
        ];
      }
      return selectedRules;
    }

    String effectiveRuleMatch() =>
        _usesCategoryAttributeRule(rules, ruleCategory) ? 'all' : ruleMatch;

    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existingId == null ? 'Create promotion' : 'Edit promotion',
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  TextField(
                    controller: description,
                    maxLines: 2,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue:
                        _calculationTypes.any(
                          (type) =>
                              type['value']?.toString() == calculationType,
                        )
                        ? calculationType
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Promotion type',
                    ),
                    items: _calculationTypes
                        .map(
                          (type) => DropdownMenuItem<String>(
                            value: type['value']?.toString(),
                            child: Text(
                              type['label']?.toString() ??
                                  type['value']?.toString() ??
                                  'Promotion',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _calculationTypes.isEmpty
                        ? null
                        : (next) {
                            if (next != null) {
                              setDialogState(() => calculationType = next);
                            }
                          },
                  ),
                  if (_calculationTypes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Text('Promotion options could not be loaded.'),
                    ),
                  for (final field in activeCalculationFields())
                    calculationField(field, setDialogState),
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'Coupon code (optional)',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: scopeAppliesTo,
                    decoration: const InputDecoration(
                      labelText: 'Eligible products',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text('All products in this workspace'),
                      ),
                      DropdownMenuItem(
                        value: 'selected',
                        child: Text('Selected products and rules'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => scopeAppliesTo = value);
                      }
                    },
                  ),
                  if (scopeAppliesTo == 'selected') ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Select products, category, brand, collection, or product rules. These methods can be combined.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final result = await _chooseProducts(
                          title: 'Choose promotion products',
                          selected: products,
                        );
                        if (result != null) {
                          setDialogState(() => products = result);
                        }
                      },
                      icon: const Icon(Icons.search_rounded),
                      label: Text('Products · ${products.length} selected'),
                    ),
                    if (products.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        children: products
                            .map(
                              (item) => InputChip(
                                label: Text(
                                  item['name']?.toString() ?? 'Product',
                                ),
                                onDeleted: () => setDialogState(
                                  () => products.removeWhere(
                                    (entry) => entry['_id'] == item['_id'],
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final result = await _chooseProducts(
                          title: 'Exclude products from this promotion',
                          selected: excludedProducts,
                        );
                        if (result != null) {
                          setDialogState(() => excludedProducts = result);
                        }
                      },
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      label: Text(
                        'Exclude products · ${excludedProducts.length}',
                      ),
                    ),
                    if (excludedProducts.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        children: excludedProducts
                            .map(
                              (item) => InputChip(
                                label: Text(
                                  item['name']?.toString() ?? 'Product',
                                ),
                                onDeleted: () => setDialogState(
                                  () => excludedProducts.removeWhere(
                                    (entry) => entry['_id'] == item['_id'],
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final entry in [
                          ('Category', categories),
                          ('Brand', brands),
                          ('Collection', collections),
                        ])
                          OutlinedButton.icon(
                            onPressed: () async {
                              final result = await _chooseReference(entry.$1);
                              if (result != null &&
                                  !entry.$2.any(
                                    (item) => item['_id'] == result['_id'],
                                  )) {
                                setDialogState(() => entry.$2.add(result));
                              }
                            },
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text('Add ${entry.$1.toLowerCase()}'),
                          ),
                      ],
                    ),
                    for (final entry in [
                      ('Categories', categories),
                      ('Brands', brands),
                      ('Collections', collections),
                    ])
                      if (entry.$2.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 6,
                            children: entry.$2
                                .map(
                                  (item) => InputChip(
                                    label: Text(
                                      item['name']?.toString() ?? entry.$1,
                                    ),
                                    onDeleted: () => setDialogState(
                                      () => entry.$2.remove(item),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                    const Divider(height: 24),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Product rules',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        DropdownButton<String>(
                          value: _usesCategoryAttributeRule(rules, ruleCategory)
                              ? 'all'
                              : ruleMatch,
                          underline: const SizedBox.shrink(),
                          items: [
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('Match all'),
                            ),
                            DropdownMenuItem(
                              value: 'any',
                              enabled: !_usesCategoryAttributeRule(
                                rules,
                                ruleCategory,
                              ),
                              child: Text('Match any'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null &&
                                !(value == 'any' &&
                                    _usesCategoryAttributeRule(
                                      rules,
                                      ruleCategory,
                                    ))) {
                              setDialogState(() => ruleMatch = value);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Add product rule',
                          onPressed: () => setDialogState(() {
                            rules.add({
                              'field': '',
                              'operator': '\$eq',
                              'value': '',
                            });
                            rulePreview = null;
                          }),
                          icon: const Icon(Icons.add_circle_outline_rounded),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: loadingRuleFields
                          ? null
                          : () async {
                              final selected = await _chooseReference(
                                'Category',
                              );
                              if (selected == null) return;
                              setDialogState(() {
                                ruleCategory = selected;
                                loadingRuleFields = true;
                                categoryRuleFields = [];
                                ruleFieldError = null;
                              });
                              try {
                                final response = await widget.session.api.get(
                                  '/api/categories/${Uri.encodeComponent(selected['_id'].toString())}/attribute-sets',
                                );
                                if (!context.mounted) return;
                                setDialogState(
                                  () => categoryRuleFields =
                                      _categoryPromotionRuleFields(
                                        _maps(response),
                                      ),
                                );
                              } on ApiException catch (error) {
                                if (context.mounted) {
                                  setDialogState(
                                    () => ruleFieldError = error.message,
                                  );
                                }
                              } finally {
                                if (context.mounted) {
                                  setDialogState(
                                    () => loadingRuleFields = false,
                                  );
                                }
                              }
                            },
                      icon: loadingRuleFields
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.category_outlined),
                      label: Text(
                        ruleCategory == null
                            ? 'Load category attributes for rules'
                            : 'Attributes: ${ruleCategory!['name']}',
                      ),
                    ),
                    if (ruleFieldError != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          ruleFieldError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (_usesCategoryAttributeRule(rules, ruleCategory))
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Category property rules are constrained to ${ruleCategory!['name']} and must match all conditions.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    for (var index = 0; index < rules.length; index++)
                      _promotionRuleEditor(
                        index: index,
                        rule: rules[index],
                        categoryFields: categoryRuleFields,
                        onChanged: (next) => setDialogState(() {
                          rules[index] = next;
                          if (_usesCategoryAttributeRule(rules, ruleCategory)) {
                            ruleMatch = 'all';
                          }
                          rulePreview = null;
                        }),
                        onRemove: () => setDialogState(() {
                          rules.removeAt(index);
                          rulePreview = null;
                        }),
                      ),
                    if (rules.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed:
                              previewingRules ||
                                  rules.isEmpty ||
                                  rules.any(
                                    (rule) =>
                                        (rule['field']?.toString() ?? '')
                                            .isEmpty ||
                                        (rule['operator'] != '\$exists' &&
                                            (rule['value'] == null ||
                                                rule['value']
                                                    .toString()
                                                    .trim()
                                                    .isEmpty)),
                                  )
                              ? null
                              : () async {
                                  setDialogState(() {
                                    previewingRules = true;
                                    rulePreview = null;
                                  });
                                  try {
                                    final response = asJsonMap(
                                      await widget.session.api.post(
                                        '/api/promotions/preview',
                                        body: {
                                          'rules': effectiveRules(),
                                          'match': effectiveRuleMatch(),
                                          'promotion': {
                                            'name': name.text.trim(),
                                            'promotionType': {
                                              'calculationType':
                                                  calculationType,
                                            },
                                            'propertyValues':
                                                calculationPropertyValues(),
                                          },
                                        },
                                      ),
                                    );
                                    if (context.mounted) {
                                      setDialogState(
                                        () => rulePreview = response,
                                      );
                                    }
                                  } on ApiException catch (error) {
                                    if (context.mounted) {
                                      setDialogState(
                                        () => ruleFieldError = error.message,
                                      );
                                    }
                                  } finally {
                                    if (context.mounted) {
                                      setDialogState(
                                        () => previewingRules = false,
                                      );
                                    }
                                  }
                                },
                          icon: const Icon(Icons.visibility_outlined),
                          label: Text(
                            previewingRules
                                ? 'Checking…'
                                : 'Preview rule matches',
                          ),
                        ),
                      ),
                    if (rulePreview != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '${rulePreview!['count'] ?? 0} matching products${(rulePreview!['sample'] is List && (rulePreview!['sample'] as List).isNotEmpty) ? ' · ${(rulePreview!['sample'] as List).whereType<Map>().map((item) => item['name']).take(3).join(', ')}' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                  ],
                  const Divider(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Customer eligibility and usage',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available to all customers'),
                    value: allCustomers,
                    onChanged: (value) => setDialogState(() {
                      allCustomers = value;
                    }),
                  ),
                  if (!allCustomers) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Eligible customer groups',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      children: _customerGroups.map((group) {
                        final groupId = group['value']?.toString() ?? '';
                        final selected = customerGroupIds.contains(groupId);
                        return FilterChip(
                          label: Text(group['label']?.toString() ?? 'Group'),
                          selected: selected,
                          onSelected: groupId.isEmpty
                              ? null
                              : (checked) => setDialogState(() {
                                  if (checked) {
                                    customerGroupIds.add(groupId);
                                  } else {
                                    customerGroupIds.remove(groupId);
                                  }
                                }),
                        );
                      }).toList(),
                    ),
                  ],
                  TextField(
                    controller: minOrderAmount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Minimum order amount (optional)',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: totalUses,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Total uses (optional)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: perCustomer,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Uses per customer',
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: perOrder,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Uses per order',
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Can be combined with other promotions'),
                    value: stackable,
                    onChanged: (value) =>
                        setDialogState(() => stackable = value),
                  ),
                  if (_promotions.any(
                    (promotion) => promotion['_id']?.toString() != existingId,
                  )) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Do not combine with',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      children: _promotions
                          .where(
                            (promotion) =>
                                promotion['_id']?.toString() != existingId,
                          )
                          .map((promotion) {
                            final promotionId =
                                promotion['_id']?.toString() ?? '';
                            return FilterChip(
                              label: Text(
                                promotion['name']?.toString() ?? 'Promotion',
                              ),
                              selected: exclusiveWith.contains(promotionId),
                              onSelected: promotionId.isEmpty
                                  ? null
                                  : (selected) => setDialogState(() {
                                      if (selected) {
                                        exclusiveWith.add(promotionId);
                                      } else {
                                        exclusiveWith.remove(promotionId);
                                      }
                                    }),
                            );
                          })
                          .toList(),
                    ),
                  ],
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Promotion active'),
                    value: promotionActive,
                    onChanged: (value) =>
                        setDialogState(() => promotionActive = value),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final next = await showDatePicker(
                              context: context,
                              initialDate: start,
                              firstDate: start.isBefore(DateTime.now())
                                  ? start
                                  : DateTime.now().subtract(
                                      const Duration(days: 1),
                                    ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 730),
                              ),
                            );
                            if (next != null) {
                              setDialogState(() => start = next);
                              if (!end.isAfter(start)) {
                                setDialogState(
                                  () =>
                                      end = start.add(const Duration(days: 1)),
                                );
                              }
                            }
                          },
                          child: Text('Starts ${_date(start)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final next = await showDatePicker(
                              context: context,
                              initialDate: end.isAfter(start)
                                  ? end
                                  : start.add(const Duration(days: 1)),
                              firstDate: start.add(const Duration(days: 1)),
                              lastDate: DateTime.now().add(
                                const Duration(days: 1095),
                              ),
                            );
                            if (next != null) {
                              setDialogState(() => end = next);
                            }
                          },
                          child: Text('Ends ${_date(end)}'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(existingId == null ? 'Create' : 'Save changes'),
            ),
          ],
        ),
      ),
    );

    final calculationError = calculationValidationError();
    final submittedRules = effectiveRules();
    final hasRuleWithoutValue = submittedRules.any(
      (rule) =>
          rule['operator'] != '\$exists' &&
          (rule['value'] == null || rule['value'].toString().trim().isEmpty),
    );
    final hasTarget =
        products.isNotEmpty ||
        categories.isNotEmpty ||
        brands.isNotEmpty ||
        collections.isNotEmpty;
    final minimumAmount = num.tryParse(minOrderAmount.text.trim());
    final totalUseLimit = int.tryParse(totalUses.text.trim());
    final perCustomerLimit = int.tryParse(perCustomer.text.trim());
    final perOrderLimit = int.tryParse(perOrder.text.trim());
    final customerEligibilityValid =
        allCustomers || customerGroupIds.isNotEmpty;
    final usageLimitsValid =
        (minOrderAmount.text.trim().isEmpty ||
            (minimumAmount != null && minimumAmount >= 0)) &&
        (totalUses.text.trim().isEmpty ||
            (totalUseLimit != null && totalUseLimit > 0)) &&
        (perCustomer.text.trim().isEmpty ||
            (perCustomerLimit != null && perCustomerLimit > 0)) &&
        perOrderLimit != null &&
        perOrderLimit > 0;
    if (accepted == true) {
      if (_calculationTypes.isEmpty ||
          name.text.trim().length < 2 ||
          calculationError != null ||
          !customerEligibilityValid ||
          !usageLimitsValid ||
          (scopeAppliesTo == 'selected' &&
              (!hasTarget && submittedRules.isEmpty ||
                  rules.any(
                    (rule) => (rule['field']?.toString() ?? '').isEmpty,
                  ) ||
                  hasRuleWithoutValue))) {
        _message(
          _calculationTypes.isEmpty
              ? 'Promotion options could not be loaded. Refresh and try again.'
              : calculationError ??
                    (!customerEligibilityValid
                        ? 'Choose at least one customer group or make this promotion available to everyone.'
                        : !usageLimitsValid
                        ? 'Check the minimum amount and usage limits.'
                        : 'Complete the name. A selected scope needs a product, target, or complete product rule.'),
        );
      } else {
        try {
          final body = <String, dynamic>{
            'name': name.text.trim(),
            'description': description.text.trim(),
            'code': code.text.trim().toUpperCase(),
            'calculationType': calculationType,
            'propertyValues': calculationPropertyValues(),
            'startDate': DateTime(
              start.year,
              start.month,
              start.day,
            ).toUtc().toIso8601String(),
            'endDate': DateTime(
              end.year,
              end.month,
              end.day,
              23,
              59,
              59,
            ).toUtc().toIso8601String(),
            'isActive': promotionActive,
            'scope': {
              'appliesTo': scopeAppliesTo,
              'match': effectiveRuleMatch(),
              'rules': scopeAppliesTo == 'selected'
                  ? submittedRules
                  : <dynamic>[],
              'productIds': scopeAppliesTo == 'selected'
                  ? products.map((item) => item['_id'].toString()).toList()
                  : <String>[],
              'categoryIds': scopeAppliesTo == 'selected'
                  ? categories.map((item) => item['_id'].toString()).toList()
                  : <String>[],
              'brandIds': scopeAppliesTo == 'selected'
                  ? brands.map((item) => item['_id'].toString()).toList()
                  : <String>[],
              'collectionIds': scopeAppliesTo == 'selected'
                  ? collections.map((item) => item['_id'].toString()).toList()
                  : <String>[],
              'excludeProductIds': scopeAppliesTo == 'selected'
                  ? excludedProducts
                        .map((item) => item['_id'].toString())
                        .toList()
                  : <String>[],
            },
            'customerEligibility': {
              'allCustomers': allCustomers,
              'customerGroupIds': allCustomers ? <String>[] : customerGroupIds,
              'minOrderAmount': minimumAmount ?? 0,
            },
            'usageLimits': {
              'totalUses': totalUseLimit,
              'perCustomer': perCustomerLimit,
              'perOrder': perOrderLimit,
            },
            'stackable': stackable,
            'exclusiveWith': exclusiveWith,
          };
          if (existingId == null) {
            await widget.session.api.post('/api/promotions', body: body);
          } else {
            await widget.session.api.patch(
              '/api/promotions/$existingId',
              body: body,
            );
          }
          await _load();
          _message(
            existingId == null ? 'Promotion created.' : 'Promotion updated.',
          );
        } on ApiException catch (error) {
          _message(error.message);
        }
      }
    }
    name.dispose();
    description.dispose();
    for (final controller in calculationValueControllers.values) {
      controller.dispose();
    }
    code.dispose();
    minOrderAmount.dispose();
    totalUses.dispose();
    perCustomer.dispose();
    perOrder.dispose();
  }

  Future<void> _createPlacement() => _placementForm();

  Future<void> _editPlacement(Map<String, dynamic> row) async {
    final id = row['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      final existing = asJsonMap(
        await widget.session.api.get('/api/blocks/$id'),
      );
      await _placementForm(existing: existing);
    } on ApiException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _placementForm({Map<String, dynamic>? existing}) async {
    if (!_hasStore) {
      _message('Select a store workspace before adding a store placement.');
      return;
    }
    final id = existing?['_id']?.toString();
    final existingSource = asJsonMap(existing?['source']);
    final presentation = asJsonMap(existing?['presentation']);
    final commonStyle = asJsonMap(presentation['common']);
    final displayStyle = asJsonMap(presentation['display']);
    final sourceStyle = asJsonMap(presentation['source']);
    final headingData = asJsonMap(existing?['heading']);
    final ctaData = asJsonMap(existing?['cta']);
    final name = TextEditingController(
      text: existing?['name']?.toString() ?? '',
    );
    final heading = TextEditingController(
      text: headingData['title']?.toString() ?? '',
    );
    final subtitle = TextEditingController(
      text: headingData['subtitle']?.toString() ?? '',
    );
    final limit = TextEditingController(
      text: (existing?['limit'] ?? 12).toString(),
    );
    final order = TextEditingController(
      text: (existing?['order'] ?? 0).toString(),
    );
    final ctaText = TextEditingController(
      text: ctaData['text']?.toString() ?? '',
    );
    final ctaLink = TextEditingController(
      text: ctaData['link']?.toString() ?? '',
    );
    String sourceType = existingSource['type']?.toString() ?? 'collection';
    String display = existing?['display']?.toString() ?? 'carousel';
    String status = existing?['status']?.toString() ?? 'active';
    String promotionMode =
        existingSource['promotionMode']?.toString() ?? 'products';
    String ctaStyle = ctaData['style']?.toString() ?? 'none';
    String theme = commonStyle['theme']?.toString() ?? 'inherit';
    String animation = commonStyle['animation']?.toString() ?? 'fade';
    String cardShape = displayStyle['cardShape']?.toString() ?? 'default';
    String cardRatio = displayStyle['cardRatio']?.toString() ?? '1:1';
    String cardSize = displayStyle['cardSize']?.toString() ?? 'md';
    String titlePosition = displayStyle['titlePosition']?.toString() ?? 'below';
    String imagePosition =
        displayStyle['imagePosition']?.toString() ?? 'center';
    String alignment = displayStyle['alignment']?.toString() ?? 'start';
    String collectionCountPosition =
        sourceStyle['countPosition']?.toString() ?? 'subline';
    String promotionBadgeStyle =
        sourceStyle['badgeStyle']?.toString() ?? 'default';
    final gap = TextEditingController(
      text: (commonStyle['gap'] ?? 16).toString(),
    );
    final columns = TextEditingController(
      text: (displayStyle['columns'] ?? 4).toString(),
    );
    final backgroundColor = TextEditingController(
      text: commonStyle['backgroundColor']?.toString() ?? '',
    );
    final textColor = TextEditingController(
      text: commonStyle['textColor']?.toString() ?? '',
    );
    bool showHeading = headingData['showHeading'] != false;
    bool borderless = displayStyle['borderless'] == true;
    bool rounded = displayStyle['rounded'] != false;
    bool shadow = displayStyle['shadow'] == true;
    bool showDescription = sourceStyle['showDescription'] != false;
    bool showItemCount = sourceStyle['showItemCount'] == true;
    bool showPromotionCode = sourceStyle['showCode'] != false;
    Map<String, dynamic>? source;
    if (sourceType != 'manual') {
      final targetType = switch (sourceType) {
        'collection' => 'Collection',
        'category' => 'Category',
        _ => 'Promotion',
      };
      final sourceId = existingSource['${sourceType}Id'];
      final resolved = await _hydrateContentRefs(targetType, [sourceId]);
      if (resolved.isNotEmpty) source = resolved.first;
    }
    final rawManualItems = existingSource['items'] is List
        ? (existingSource['items'] as List)
        : const <dynamic>[];
    List<Map<String, dynamic>> products = await _hydrateContentRefs(
      'Product',
      rawManualItems
          .where(
            (item) => item is Map && asJsonMap(item)['refModel'] == 'Product',
          )
          .toList(),
    );
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            id == null ? 'Add store placement' : 'Edit store placement',
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Placement name',
                    ),
                  ),
                  TextField(
                    controller: heading,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Storefront heading (optional)',
                    ),
                  ),
                  TextField(
                    controller: subtitle,
                    maxLength: 180,
                    decoration: const InputDecoration(
                      labelText: 'Subtitle (optional)',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: sourceType,
                    decoration: const InputDecoration(
                      labelText: 'Content source',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'collection',
                        child: Text('Collection'),
                      ),
                      DropdownMenuItem(
                        value: 'category',
                        child: Text('Category'),
                      ),
                      DropdownMenuItem(
                        value: 'promotion',
                        child: Text('Promotion'),
                      ),
                      DropdownMenuItem(
                        value: 'manual',
                        child: Text('Search products manually'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() {
                        sourceType = value;
                        source = null;
                        products = [];
                      });
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: display,
                    decoration: const InputDecoration(labelText: 'Layout'),
                    items: const [
                      DropdownMenuItem(
                        value: 'carousel',
                        child: Text('Carousel'),
                      ),
                      DropdownMenuItem(value: 'grid', child: Text('Grid')),
                      DropdownMenuItem(
                        value: 'carousel-tabs',
                        child: Text('Carousel with tabs'),
                      ),
                      DropdownMenuItem(value: 'list', child: Text('List')),
                      DropdownMenuItem(value: 'hero', child: Text('Hero')),
                      DropdownMenuItem(value: 'slides', child: Text('Slides')),
                      DropdownMenuItem(value: 'bento', child: Text('Bento')),
                      DropdownMenuItem(
                        value: 'masonry',
                        child: Text('Masonry'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => display = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  if (sourceType == 'manual')
                    OutlinedButton.icon(
                      onPressed: () async {
                        final result = await _chooseProducts(
                          title: 'Choose placement products',
                          selected: products,
                        );
                        if (result != null) {
                          setDialogState(() => products = result);
                        }
                      },
                      icon: const Icon(Icons.search_rounded),
                      label: Text('${products.length} products selected'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () async {
                        final type = switch (sourceType) {
                          'collection' => 'Collection',
                          'category' => 'Category',
                          _ => 'Promotion',
                        };
                        final result = await _chooseReference(type);
                        if (result != null) {
                          setDialogState(() => source = result);
                        }
                      },
                      icon: const Icon(Icons.search_rounded),
                      label: Text(
                        source?['name']?.toString() ??
                            'Search and choose ${sourceType.toLowerCase()}',
                      ),
                    ),
                  if (sourceType == 'promotion')
                    DropdownButtonFormField<String>(
                      initialValue: promotionMode,
                      decoration: const InputDecoration(
                        labelText: 'Promotion display mode',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'products',
                          child: Text('Promotion products'),
                        ),
                        DropdownMenuItem(
                          value: 'self',
                          child: Text('Promotion card'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => promotionMode = value);
                        }
                      },
                    ),
                  TextField(
                    controller: limit,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Item limit (1–60)',
                    ),
                  ),
                  TextField(
                    controller: order,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Sort order'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(
                        value: 'inactive',
                        child: Text('Inactive'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => status = value);
                    },
                  ),
                  const Divider(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Layout and appearance',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: theme,
                    decoration: const InputDecoration(labelText: 'Theme'),
                    items: const [
                      DropdownMenuItem(
                        value: 'inherit',
                        child: Text('Inherit storefront'),
                      ),
                      DropdownMenuItem(value: 'light', child: Text('Light')),
                      DropdownMenuItem(value: 'dark', child: Text('Dark')),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => theme = value);
                    },
                  ),
                  if (display == 'grid' || display == 'masonry')
                    TextField(
                      controller: columns,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Columns (1–6)',
                      ),
                    ),
                  TextField(
                    controller: gap,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Gap (0–64 px)',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: cardShape,
                    decoration: const InputDecoration(labelText: 'Card shape'),
                    items: const [
                      DropdownMenuItem(
                        value: 'default',
                        child: Text('Default'),
                      ),
                      DropdownMenuItem(value: 'circle', child: Text('Circle')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => cardShape = value);
                      }
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: cardRatio,
                    decoration: const InputDecoration(
                      labelText: 'Card image ratio',
                    ),
                    items: const [
                      DropdownMenuItem(value: '1:1', child: Text('Square')),
                      DropdownMenuItem(value: '4:5', child: Text('Portrait')),
                      DropdownMenuItem(value: '4:3', child: Text('Landscape')),
                      DropdownMenuItem(value: '16:9', child: Text('Wide')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => cardRatio = value);
                      }
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: cardSize,
                    decoration: const InputDecoration(labelText: 'Card size'),
                    items: const [
                      DropdownMenuItem(value: 'sm', child: Text('Small')),
                      DropdownMenuItem(value: 'md', child: Text('Medium')),
                      DropdownMenuItem(value: 'lg', child: Text('Large')),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => cardSize = value);
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: titlePosition,
                    decoration: const InputDecoration(
                      labelText: 'Title position',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'below',
                        child: Text('Below image'),
                      ),
                      DropdownMenuItem(
                        value: 'overlay-bottom',
                        child: Text('Image bottom'),
                      ),
                      DropdownMenuItem(
                        value: 'overlay-top',
                        child: Text('Image top'),
                      ),
                      DropdownMenuItem(value: 'hidden', child: Text('Hidden')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => titlePosition = value);
                      }
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: imagePosition,
                    decoration: const InputDecoration(
                      labelText: 'Image position',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'center', child: Text('Center')),
                      DropdownMenuItem(value: 'top', child: Text('Top')),
                      DropdownMenuItem(value: 'bottom', child: Text('Bottom')),
                      DropdownMenuItem(value: 'left', child: Text('Left')),
                      DropdownMenuItem(value: 'right', child: Text('Right')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => imagePosition = value);
                      }
                    },
                  ),
                  for (final toggle in [
                    (
                      'Borderless cards',
                      borderless,
                      (bool value) => borderless = value,
                    ),
                    ('Rounded cards', rounded, (bool value) => rounded = value),
                    ('Card shadow', shadow, (bool value) => shadow = value),
                    (
                      'Show heading',
                      showHeading,
                      (bool value) => showHeading = value,
                    ),
                  ])
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(toggle.$1),
                      value: toggle.$2,
                      onChanged: (value) =>
                          setDialogState(() => toggle.$3(value)),
                    ),
                  TextField(
                    controller: backgroundColor,
                    decoration: const InputDecoration(
                      labelText: 'Background color (optional)',
                    ),
                  ),
                  TextField(
                    controller: textColor,
                    decoration: const InputDecoration(
                      labelText: 'Text color (optional)',
                    ),
                  ),
                  if (sourceType == 'collection')
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show collection item count'),
                      value: showItemCount,
                      onChanged: (value) =>
                          setDialogState(() => showItemCount = value),
                    ),
                  if (sourceType == 'promotion') ...[
                    DropdownButtonFormField<String>(
                      initialValue: promotionBadgeStyle,
                      decoration: const InputDecoration(
                        labelText: 'Promotion badge style',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'default',
                          child: Text('Default'),
                        ),
                        DropdownMenuItem(
                          value: 'code',
                          child: Text('Coupon code'),
                        ),
                        DropdownMenuItem(
                          value: 'countdown',
                          child: Text('Countdown'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => promotionBadgeStyle = value);
                        }
                      },
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show coupon code'),
                      value: showPromotionCode,
                      onChanged: (value) =>
                          setDialogState(() => showPromotionCode = value),
                    ),
                  ],
                  if (sourceType == 'manual')
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show product descriptions'),
                      value: showDescription,
                      onChanged: (value) =>
                          setDialogState(() => showDescription = value),
                    ),
                  const Divider(height: 24),
                  DropdownButtonFormField<String>(
                    initialValue: ctaStyle,
                    decoration: const InputDecoration(
                      labelText: 'Call to action',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'none', child: Text('No CTA')),
                      DropdownMenuItem(value: 'link', child: Text('Text link')),
                      DropdownMenuItem(value: 'button', child: Text('Button')),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => ctaStyle = value);
                    },
                  ),
                  if (ctaStyle != 'none') ...[
                    TextField(
                      controller: ctaText,
                      decoration: const InputDecoration(labelText: 'CTA label'),
                    ),
                    TextField(
                      controller: ctaLink,
                      decoration: const InputDecoration(labelText: 'CTA link'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(id == null ? 'Publish placement' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      final validSource = sourceType == 'manual'
          ? products.isNotEmpty
          : (source?['_id']?.toString().isNotEmpty ?? false);
      if (name.text.trim().length < 2 || !validSource) {
        _message('Give the placement a name and choose its content source.');
      } else {
        final payloadSource = <String, dynamic>{'type': sourceType};
        if (sourceType == 'manual') {
          payloadSource['items'] = products
              .map(
                (product) => {
                  'refModel': 'Product',
                  'refId': product['_id'].toString(),
                },
              )
              .toList();
        } else {
          final key = switch (sourceType) {
            'collection' => 'collectionId',
            'category' => 'categoryId',
            _ => 'promotionId',
          };
          payloadSource[key] = source!['_id'].toString();
          if (sourceType == 'promotion') {
            payloadSource['promotionMode'] = promotionMode;
          }
        }
        final parsedLimit = int.tryParse(limit.text.trim()) ?? 12;
        final parsedOrder = int.tryParse(order.text.trim()) ?? 0;
        final parsedColumns = int.tryParse(columns.text.trim()) ?? 4;
        final parsedGap = int.tryParse(gap.text.trim()) ?? 16;
        try {
          final body = <String, dynamic>{
            'name': name.text.trim(),
            'location': 'Store',
            'display': display,
            'source': payloadSource,
            'heading': {
              'title': heading.text.trim(),
              'subtitle': subtitle.text.trim(),
              'showHeading': showHeading,
            },
            'limit': parsedLimit.clamp(1, 60),
            'status': status,
            'order': parsedOrder < 0 ? 0 : parsedOrder,
            'cta': {
              'text': ctaStyle == 'none' ? '' : ctaText.text.trim(),
              'link': ctaStyle == 'none' ? '' : ctaLink.text.trim(),
              'style': ctaStyle,
            },
            'presentation': {
              'common': {
                'theme': theme,
                'gap': parsedGap.clamp(0, 64),
                'animation': animation,
                'backgroundColor': backgroundColor.text.trim(),
                'textColor': textColor.text.trim(),
              },
              'display': {
                'columns': parsedColumns.clamp(1, 6),
                'cardShape': cardShape,
                'cardRatio': cardRatio,
                'cardSize': cardSize,
                'titlePosition': titlePosition,
                'imagePosition': imagePosition,
                'alignment': alignment,
                'borderless': borderless,
                'rounded': rounded,
                'shadow': shadow,
              },
              'source': {
                if (sourceType == 'manual') ...{
                  'cardVariant': 'card',
                  'showDescription': showDescription,
                },
                if (sourceType == 'collection') ...{
                  'showItemCount': showItemCount,
                  'countPosition': collectionCountPosition,
                },
                if (sourceType == 'promotion') ...{
                  'badgeStyle': promotionBadgeStyle,
                  'showCode': showPromotionCode,
                },
              },
            },
          };
          if (id == null) {
            await widget.session.api.post('/api/blocks', body: body);
          } else {
            await widget.session.api.patch('/api/blocks/$id', body: body);
          }
          await _load();
          _message(
            id == null ? 'Placement added to the store.' : 'Placement updated.',
          );
        } on ApiException catch (error) {
          _message(error.message);
        }
      }
    }
    name.dispose();
    heading.dispose();
    subtitle.dispose();
    limit.dispose();
    order.dispose();
    ctaText.dispose();
    ctaLink.dispose();
    gap.dispose();
    columns.dispose();
    backgroundColor.dispose();
    textColor.dispose();
  }

  String _date(DateTime date) => '${date.day}/${date.month}/${date.year}';

  Future<void> _delete(String kind, Map<String, dynamic> item) async {
    final id = item['_id']?.toString();
    if (id == null || id.isEmpty) return;
    final endpoint = switch (kind) {
      'collections' => '/api/collections/$id',
      'promotions' => '/api/promotions/$id',
      _ => '/api/blocks/$id',
    };
    try {
      await widget.session.api.delete(endpoint);
      await _load();
      _message('Removed successfully.');
    } on ApiException catch (error) {
      _message(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final sections = [
      ('Collections', Icons.collections_bookmark_outlined),
      ('Promotions', Icons.local_offer_outlined),
      ('Store placements', Icons.view_carousel_outlined),
    ];
    final rows = switch (_section) {
      0 => _collections,
      1 => _promotions,
      _ => _placements,
    };
    final canCreatePlacement = _section != 2 || _hasStore;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
        children: [
          Text(
            'Store content',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          Text(
            _hasStore
                ? 'Curate this store’s catalog and the content customers see on its profile.'
                : 'Manage platform collections and promotions. Select a store to manage its placements.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    avatar: Icon(sections[i].$2, size: 18),
                    label: Text(sections[i].$1),
                    selected: _section == i,
                    onSelected: (_) => setState(() => _section = i),
                  ),
                ],
              ],
            ),
          ),
          if (_section == 0 && _canSelectCollectionTarget) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _collectionTargetType,
              decoration: const InputDecoration(
                labelText: 'Collection content type',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'Product', child: Text('Products')),
                DropdownMenuItem(value: 'Category', child: Text('Categories')),
                DropdownMenuItem(value: 'Brand', child: Text('Brands')),
                DropdownMenuItem(value: 'Promotion', child: Text('Promotions')),
                DropdownMenuItem(
                  value: 'Collection',
                  child: Text('Collections'),
                ),
              ],
              onChanged: (value) {
                if (value == null || value == _collectionTargetType) return;
                setState(() => _collectionTargetType = value);
                _load();
              },
            ),
          ],
          if (_section == 2 && !_hasStore)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.storefront_outlined,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Choose a store workspace from the top bar to manage its placements.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  sections[_section].$1,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.icon(
                onPressed: !canCreatePlacement
                    ? null
                    : _loading
                    ? null
                    : switch (_section) {
                        0 => _createCollection,
                        1 => _createPromotion,
                        _ => _createPlacement,
                      },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            LoadError(message: _error!, onRetry: _load),
          ],
          if (_loading && rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (rows.isEmpty && !(_section == 2 && !_hasStore))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  _section == 2
                      ? 'No content placements yet. Add a placement to feature a collection, category, promotion, or searched products on the store profile.'
                      : 'No ${sections[_section].$1.toLowerCase()} yet.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            )
          else
            ...rows.map((item) => _itemCard(item, _section)),
        ],
      ),
    );
  }

  Widget _itemCard(Map<String, dynamic> item, int section) {
    final colorScheme = Theme.of(context).colorScheme;
    final title = item['name']?.toString() ?? 'Content';
    final subtitle = switch (section) {
      0 =>
        '${item['targetType'] ?? 'Product'} · ${item['type'] ?? 'manual'} collection · ${item['status'] ?? 'active'}',
      1 =>
        '${asJsonMap(item['promotionType'])['calculationType'] ?? 'Promotion'}${(item['code']?.toString() ?? '').isEmpty ? '' : ' · ${item['code']}'}',
      _ =>
        '${item['display'] ?? 'carousel'} · ${item['source'] is Map ? asJsonMap(item['source'])['type'] ?? 'content' : 'content'}',
    };
    final icon = switch (section) {
      0 => Icons.collections_bookmark_outlined,
      1 => Icons.local_offer_outlined,
      _ => Icons.view_carousel_outlined,
    };
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colorScheme.primaryContainer,
          child: Icon(icon, color: colorScheme.primary),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Edit $title',
              onPressed: () => switch (section) {
                0 => _editCollection(item),
                1 => _editPromotion(item),
                _ => _editPlacement(item),
              },
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Delete $title',
              onPressed: () => _delete(
                section == 0
                    ? 'collections'
                    : section == 1
                    ? 'promotions'
                    : 'blocks',
                item,
              ),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
