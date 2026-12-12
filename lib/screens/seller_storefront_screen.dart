import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

class SellerStorefrontScreen extends StatefulWidget {
  const SellerStorefrontScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SellerStorefrontScreen> createState() => _SellerStorefrontScreenState();
}

class _SellerStorefrontScreenState extends State<SellerStorefrontScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _collections = [];
  List<Map<String, dynamic>> _promotions = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = asJsonMap(
        await widget.session.api.get('/api/sellers/me/storefront'),
      );
      if (!mounted) return;
      setState(() {
        _products = _maps(data['products']);
        _collections = _maps(data['collections']);
        _promotions = _maps(data['promotions']);
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _maps(dynamic value) =>
      value is List ? value.map(asJsonMap).toList() : <Map<String, dynamic>>[];

  Future<List<String>?> _selectProducts({
    List<String> selected = const [],
  }) async {
    if (_products.isEmpty) {
      _message(
        'List a product in your catalog before adding storefront content.',
      );
      return null;
    }
    final draft = selected.toSet();
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Choose listed products',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _products.length,
                    itemBuilder: (context, index) {
                      final product = _products[index];
                      final id = product['_id']?.toString() ?? '';
                      return CheckboxListTile(
                        value: draft.contains(id),
                        title: Text(
                          product['name']?.toString() ?? 'Product',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${(int.tryParse(product['price']?.toString() ?? '') ?? 0)} CFA',
                        ),
                        onChanged: (checked) => setSheetState(() {
                          if (checked == true) {
                            draft.add(id);
                          } else {
                            draft.remove(id);
                          }
                        }),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () =>
                          Navigator.pop(sheetContext, draft.toList()),
                      child: Text('Use ${draft.length} products'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _createCollection() async {
    final name = TextEditingController();
    final description = TextEditingController();
    List<String> selected = [];
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('New collection'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Collection name',
                  ),
                ),
                TextField(
                  controller: description,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final value = await _selectProducts(selected: selected);
                    if (value != null) setDialogState(() => selected = value);
                  },
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text('${selected.length} products selected'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (result != true) {
      name.dispose();
      description.dispose();
      return;
    }
    try {
      await widget.session.api.post(
        '/api/sellers/me/storefront/collections',
        body: {
          'name': name.text.trim(),
          'description': description.text.trim(),
          'productIds': selected,
        },
      );
      await _load();
      _message('Collection created.');
    } on ApiException catch (error) {
      _message(error.message);
    } finally {
      name.dispose();
      description.dispose();
    }
  }

  Future<void> _createPromotion() async {
    final name = TextEditingController();
    final description = TextEditingController();
    final value = TextEditingController(text: '10');
    final code = TextEditingController();
    String type = 'percentage';
    DateTime start = DateTime.now();
    DateTime end = DateTime.now().add(const Duration(days: 7));
    List<String> selected = [];
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('New promotion'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Promotion name',
                    ),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(
                      labelText: 'Discount type',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'percentage',
                        child: Text('Percentage off'),
                      ),
                      DropdownMenuItem(
                        value: 'fixed_amount',
                        child: Text('Amount off (CFA)'),
                      ),
                    ],
                    onChanged: (next) {
                      if (next != null) setDialogState(() => type = next);
                    },
                  ),
                  TextField(
                    controller: value,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Discount value',
                    ),
                  ),
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'Promo code (optional)',
                    ),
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
                              firstDate: DateTime.now().subtract(
                                const Duration(days: 1),
                              ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365),
                              ),
                            );
                            if (next != null) {
                              setDialogState(() => start = next);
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
                              initialDate: end,
                              firstDate: start.add(const Duration(days: 1)),
                              lastDate: DateTime.now().add(
                                const Duration(days: 730),
                              ),
                            );
                            if (next != null) setDialogState(() => end = next);
                          },
                          child: Text('Ends ${_date(end)}'),
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final next = await _selectProducts(selected: selected);
                      if (next != null) setDialogState(() => selected = next);
                    },
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: Text('${selected.length} products selected'),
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
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (result != true) {
      name.dispose();
      description.dispose();
      value.dispose();
      code.dispose();
      return;
    }
    try {
      await widget.session.api.post(
        '/api/sellers/me/storefront/promotions',
        body: {
          'name': name.text.trim(),
          'description': description.text.trim(),
          'calculationType': type,
          'value': num.tryParse(value.text) ?? 0,
          'code': code.text.trim().toUpperCase(),
          'startDate': start.toUtc().toIso8601String(),
          'endDate': end.toUtc().toIso8601String(),
          'productIds': selected,
        },
      );
      await _load();
      _message('Promotion created.');
    } on ApiException catch (error) {
      _message(error.message);
    } finally {
      name.dispose();
      description.dispose();
      value.dispose();
      code.dispose();
    }
  }

  Future<void> _delete(String kind, Map<String, dynamic> item) async {
    try {
      final id = Uri.encodeComponent(item['_id'].toString());
      await widget.session.api.delete('/api/sellers/me/storefront/$kind/$id');
      await _load();
      _message(
        kind == 'collections' ? 'Collection removed.' : 'Promotion ended.',
      );
    } on ApiException catch (error) {
      _message(error.message);
    }
  }

  String _date(DateTime value) => '${value.day}/${value.month}/${value.year}';

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: _loading && _products.isEmpty && _error == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
              children: [
                Text(
                  'Storefront',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                Text(
                  'Curate listed products and create promotions for this store.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  LoadError(message: _error!, onRetry: _load),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _createCollection,
                        icon: const Icon(Icons.collections_bookmark_outlined),
                        label: const Text('Collection'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _createPromotion,
                        icon: const Icon(Icons.local_offer_outlined),
                        label: const Text('Promotion'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _section('Collections', _collections, 'collections'),
                const SizedBox(height: 20),
                _section('Promotions', _promotions, 'promotions'),
              ],
            ),
    );
  }

  Widget _section(
    String title,
    List<Map<String, dynamic>> items,
    String kind,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      if (items.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'No ${title.toLowerCase()} yet.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        )
      else
        ...items.map(
          (item) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(item['name']?.toString() ?? title),
              subtitle: Text(
                kind == 'collections'
                    ? '${(item['items'] as List?)?.length ?? 0} products · ${item['status'] ?? 'active'}'
                    : '${item['promotionType']?['name'] ?? 'Promotion'}${item['code'] == null ? ' · Automatic' : ' · ${item['code']}'}',
              ),
              trailing: IconButton(
                tooltip: kind == 'collections'
                    ? 'Delete collection'
                    : 'End promotion',
                onPressed: () => _delete(kind, item),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ),
          ),
        ),
    ],
  );
}
