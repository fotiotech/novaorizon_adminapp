import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Stock overview with inline quantity adjustments (`/api/inventory`).
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _stats = {};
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
      final results = await Future.wait([
        widget.session.api.get('/api/inventory'),
        widget.session.api.get('/api/inventory/stats').catchError((_) => null),
      ]);
      final rawItems = results.first;
      final rawStats = results.last;
      if (!mounted) return;
      setState(() {
        _items = rawItems is List ? rawItems.map(asJsonMap).toList() : [];
        _stats = rawStats is Map ? asJsonMap(rawStats) : {};
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load inventory.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> get _statCounts {
    final stats = asJsonMap(_stats['stats']);
    return {
      'in_stock': asJsonMap(stats['in_stock'])['count'] ?? 0,
      'low_stock': asJsonMap(stats['low_stock'])['count'] ?? 0,
      'out_of_stock': asJsonMap(stats['out_of_stock'])['count'] ?? 0,
    };
  }

  List<Map<String, dynamic>> get _visibleItems {
    final query = _searchController.text.trim().toLowerCase();
    return _items.where((item) {
      final status = item['stockStatus']?.toString() ?? 'in_stock';
      if (_filter != 'all' && status != _filter) return false;
      if (query.isEmpty) return true;
      final name = item['productName']?.toString().toLowerCase() ?? '';
      final sku = item['sku']?.toString().toLowerCase() ?? '';
      return name.contains(query) || sku.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _items.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final counts = _statCounts;
    final visible = _visibleItems;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search product or SKU',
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
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'In stock',
                  value: asInt(counts['in_stock']).toString(),
                  color: const Color(0xFF137A49),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: 'Low',
                  value: asInt(counts['low_stock']).toString(),
                  color: const Color(0xFF9A6700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: 'Out',
                  value: asInt(counts['out_of_stock']).toString(),
                  color: const Color(0xFFB42318),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in const [
                ('all', 'All'),
                ('in_stock', 'In stock'),
                ('low_stock', 'Low stock'),
                ('out_of_stock', 'Out of stock'),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: _filter == entry.$1,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _filter = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '${visible.length} product${visible.length == 1 ? '' : 's'}',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No products match',
              message: 'Try a different search or filter.',
            )
          else
            for (final item in visible) ...[
              _InventoryRow(item: item, onTap: () => _adjust(item)),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Future<void> _adjust(Map<String, dynamic> item) async {
    final quantityController = TextEditingController(
      text: asInt(item['stockQuantity']).toString(),
    );
    final thresholdController = TextEditingController(
      text: asInt(item['lowStockThreshold']).toString(),
    );
    String? dialogError;
    bool saving = false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item['productName']?.toString() ?? 'Product',
                style: Theme.of(sheetContext).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              if ((item['sku']?.toString() ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'SKU ${item['sku']}',
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: quantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Stock quantity',
                        helperText: 'Used by checkout stock checks',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: thresholdController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Low-stock threshold',
                      ),
                    ),
                  ),
                ],
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: saving
                          ? null
                          : () => Navigator.of(sheetContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final quantity = int.tryParse(
                                quantityController.text.trim(),
                              );
                              final threshold = int.tryParse(
                                thresholdController.text.trim(),
                              );
                              if (quantity == null || quantity < 0) {
                                setSheetState(
                                  () => dialogError =
                                      'Return a non-negative stock quantity.',
                                );
                                return;
                              }
                              setSheetState(() {
                                saving = true;
                                dialogError = null;
                              });
                              try {
                                await widget.session.api.patch(
                                  '/api/inventory/${item['product_id']}',
                                  body: {
                                    'quantity': quantity,
                                    'lowStockThreshold': threshold ?? 10,
                                  },
                                );
                                if (!sheetContext.mounted) return;
                                Navigator.of(sheetContext).pop(true);
                              } on ApiException catch (exception) {
                                setSheetState(() {
                                  saving = false;
                                  dialogError = exception.message;
                                });
                              } catch (_) {
                                setSheetState(() {
                                  saving = false;
                                  dialogError =
                                      'Could not update stock. Try again.';
                                });
                              }
                            },
                      child: saving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save stock'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    quantityController.dispose();
    thresholdController.dispose();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Stock updated.')));
      await _load();
    }
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _InventoryRow extends StatelessWidget {
  const _InventoryRow({required this.item, required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = item['stockStatus']?.toString() ?? 'in_stock';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['productName']?.toString() ?? 'Product',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'SKU ${item['sku']?.toString().isEmpty == false ? item['sku'] : '—'}'
                      ' · threshold ${asInt(item['lowStockThreshold'])}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${asInt(item['stockQuantity'])} units',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  StatusPill(label: status),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
