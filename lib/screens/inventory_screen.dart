import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Stock overview with platform, variant and seller-offer quantities
/// (`/api/inventory`).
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
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'In stock',
                  value: asInt(counts['in_stock']).toString(),
                  color: const Color(0xFF137A49),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: 'Low',
                  value: asInt(counts['low_stock']).toString(),
                  color: const Color(0xFF9A6700),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: 'Out',
                  value: asInt(counts['out_of_stock']).toString(),
                  color: const Color(0xFFB42318),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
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
          const SizedBox(height: 10),
          Text(
            '${visible.length} product${visible.length == 1 ? '' : 's'}',
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.search_off_rounded,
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
    final isVariantProduct = item['hasVariants'] == true;
    final variants = item['variants'] is List
        ? (item['variants'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final listings = item['listings'] is List
        ? (item['listings'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];

    final thresholdController = TextEditingController(
      text: asInt(item['lowStockThreshold']).toString(),
    );
    final rootQuantityController = TextEditingController(
      text: asInt(item['platformStock']).toString(),
    );
    final variantControllers = <String, TextEditingController>{
      for (final variant in variants)
        variant['variantId']?.toString() ?? '':
            TextEditingController(text: asInt(variant['quantity']).toString()),
    };
    final listingControllers = <String, TextEditingController>{};
    final listingVariantControllers = <String, Map<String, TextEditingController>>{};
    for (final listing in listings) {
      final listingId = listing['listingId']?.toString() ?? '';
      if (listingId.isEmpty) continue;
      final listingVariants = listing['variants'] is List
          ? (listing['variants'] as List).map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      if (listingVariants.isNotEmpty) {
        listingVariantControllers[listingId] = {
          for (final variant in listingVariants)
            if (variant['isActive'] != false)
              variant['variantId']?.toString() ?? '':
                  TextEditingController(
                    text: asInt(variant['quantity']).toString(),
                  ),
        };
      } else {
        listingControllers[listingId] = TextEditingController(
          text: asInt(listing['quantity']).toString(),
        );
      }
    }

    String? dialogError;
    bool saving = false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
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
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: thresholdController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Low-stock threshold',
                            helperText: 'Status is based on available units',
                          ),
                        ),
                        const SizedBox(height: 14),
                        _sectionTitle(
                          sheetContext,
                          'Platform stock',
                          isVariantProduct
                              ? 'Canonical variant quantities used by checkout.'
                              : 'Canonical product quantity used by checkout.',
                        ),
                        if (isVariantProduct)
                          for (final variant in variants)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          variant['label']?.toString() ?? 'Variant',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          [
                                            if ((variant['sku']?.toString() ?? '')
                                                .isNotEmpty)
                                              'SKU ${variant['sku']}',
                                            if (asInt(variant['reserved']) > 0)
                                              '${asInt(variant['reserved'])} reserved',
                                          ].join(' · '),
                                          style: TextStyle(
                                            color: Colors.blueGrey.shade600,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: 96,
                                    child: TextField(
                                      controller: variantControllers[
                                          variant['variantId']?.toString() ?? ''],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Qty',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                        else
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: SizedBox(
                              width: 140,
                              child: TextField(
                                controller: rootQuantityController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Quantity',
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        _sectionTitle(
                          sheetContext,
                          'Seller offers',
                          'Offer stock is independent from platform stock. Reserved units cannot be reduced.',
                        ),
                        if (listings.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'No seller offers for this product yet.',
                              style: TextStyle(
                                color: Colors.blueGrey.shade600,
                                fontSize: 12,
                              ),
                            ),
                          )
                        else
                          for (final listing in listings)
                            _listingEditor(
                              sheetContext,
                              listing,
                              listingControllers,
                              listingVariantControllers,
                            ),
                        if (dialogError != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            dialogError!,
                            style: TextStyle(
                              color: Theme.of(sheetContext).colorScheme.error,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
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
                                final threshold = int.tryParse(
                                  thresholdController.text.trim(),
                                );
                                if (threshold == null || threshold < 0) {
                                  setSheetState(
                                    () => dialogError =
                                        'Threshold must be a non-negative whole number.',
                                  );
                                  return;
                                }
                                final payload = <String, dynamic>{
                                  'lowStockThreshold': threshold,
                                };
                                if (isVariantProduct) {
                                  final rows = <Map<String, dynamic>>[];
                                  for (final variant in variants) {
                                    final id =
                                        variant['variantId']?.toString() ?? '';
                                    final value = int.tryParse(
                                      variantControllers[id]?.text.trim() ?? '',
                                    );
                                    if (value == null || value < 0) {
                                      setSheetState(
                                        () => dialogError =
                                            'Enter a valid quantity for ${variant['label'] ?? 'each variant'}.',
                                      );
                                      return;
                                    }
                                    if (value < asInt(variant['reserved'])) {
                                      setSheetState(
                                        () => dialogError =
                                            '${variant['label'] ?? 'Variant'} cannot be lower than its reserved units (${asInt(variant['reserved'])}).',
                                      );
                                      return;
                                    }
                                    rows.add({
                                      'variantId': id,
                                      'quantity': value,
                                    });
                                  }
                                  payload['variants'] = rows;
                                } else {
                                  final value = int.tryParse(
                                    rootQuantityController.text.trim(),
                                  );
                                  if (value == null || value < 0) {
                                    setSheetState(
                                      () => dialogError =
                                          'Platform quantity must be a non-negative whole number.',
                                    );
                                    return;
                                  }
                                  payload['quantity'] = value;
                                }
                                if (listings.isNotEmpty) {
                                  final rows = <Map<String, dynamic>>[];
                                  for (final listing in listings) {
                                    final listingId =
                                        listing['listingId']?.toString() ?? '';
                                    final listingVariants =
                                        listing['variants'] is List
                                            ? (listing['variants'] as List)
                                                  .map(asJsonMap)
                                                  .toList()
                                            : <Map<String, dynamic>>[];
                                    if (listingVariants.isNotEmpty) {
                                      final activeVariants = listingVariants
                                          .where(
                                            (variant) =>
                                                variant['isActive'] != false,
                                          )
                                          .toList();
                                      if (activeVariants.isEmpty) continue;
                                      final variantRows =
                                          <Map<String, dynamic>>[];
                                      for (final variant in activeVariants) {
                                        final id =
                                            variant['variantId']?.toString() ??
                                                '';
                                        final value = int.tryParse(
                                          listingVariantControllers[listingId]?[id]
                                                  ?.text
                                                  .trim() ??
                                              '',
                                        );
                                        if (value == null || value < 0) {
                                          setSheetState(
                                            () => dialogError =
                                                'Enter a valid offer quantity for ${listing['sellerName'] ?? 'a seller'}.',
                                          );
                                          return;
                                        }
                                        if (value <
                                            asInt(variant['reserved'])) {
                                          setSheetState(
                                            () => dialogError =
                                                'Offer stock cannot be lower than its reserved units (${asInt(variant['reserved'])}).',
                                          );
                                          return;
                                        }
                                        variantRows.add({
                                          'variantId': id,
                                          'quantity': value,
                                        });
                                      }
                                      rows.add({
                                        'listingId': listingId,
                                        'variants': variantRows,
                                      });
                                    } else {
                                      final value = int.tryParse(
                                        listingControllers[listingId]
                                                ?.text
                                                .trim() ??
                                            '',
                                      );
                                      if (value == null || value < 0) {
                                        setSheetState(
                                          () => dialogError =
                                              'Enter a valid offer quantity for ${listing['sellerName'] ?? 'a seller'}.',
                                        );
                                        return;
                                      }
                                      if (value < asInt(listing['reserved'])) {
                                        setSheetState(
                                          () => dialogError =
                                              'Offer stock cannot be lower than its reserved units (${asInt(listing['reserved'])}).',
                                        );
                                        return;
                                      }
                                      rows.add({
                                        'listingId': listingId,
                                        'quantity': value,
                                      });
                                    }
                                  }
                                  if (rows.isNotEmpty) {
                                    payload['listings'] = rows;
                                  }
                                }
                                setSheetState(() {
                                  saving = true;
                                  dialogError = null;
                                });
                                try {
                                  await widget.session.api.patch(
                                    '/api/inventory/${item['product_id']}',
                                    body: payload,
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
      ),
    );

    thresholdController.dispose();
    rootQuantityController.dispose();
    for (final controller in variantControllers.values) {
      controller.dispose();
    }
    for (final controller in listingControllers.values) {
      controller.dispose();
    }
    for (final controllers in listingVariantControllers.values) {
      for (final controller in controllers.values) {
        controller.dispose();
      }
    }
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Stock updated.')));
      await _load();
    }
  }

  Widget _sectionTitle(BuildContext context, String title, String hint) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 2),
        Text(
          hint,
          style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 11),
        ),
      ],
    ),
  );

  Widget _listingEditor(
    BuildContext context,
    Map<String, dynamic> listing,
    Map<String, TextEditingController> listingControllers,
    Map<String, Map<String, TextEditingController>> listingVariantControllers,
  ) {
    final listingId = listing['listingId']?.toString() ?? '';
    final listingVariants = listing['variants'] is List
        ? (listing['variants'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final isActive = listing['isActive'] == true;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.25,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  listing['sellerName']?.toString() ?? 'Seller',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              StatusPill(label: isActive ? 'active' : 'inactive'),
            ],
          ),
          if ((listing['sellerSku']?.toString() ?? '').isNotEmpty ||
              asInt(listing['reserved']) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                [
                  if ((listing['sellerSku']?.toString() ?? '').isNotEmpty)
                    'Seller SKU ${listing['sellerSku']}',
                  if (asInt(listing['reserved']) > 0)
                    '${asInt(listing['reserved'])} reserved',
                ].join(' · '),
                style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 11),
              ),
            ),
          if (listingVariants.isNotEmpty)
            for (final variant in listingVariants)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            variant['label']?.toString() ?? 'Variant',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          Text(
                            variant['isActive'] == false
                                ? 'Not offered'
                                : asInt(variant['reserved']) > 0
                                ? '${asInt(variant['reserved'])} reserved'
                                : 'Active variant',
                            style: TextStyle(
                              color: Colors.blueGrey.shade600,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 84,
                      child: variant['isActive'] == false
                          ? Text(
                              '${asInt(variant['quantity'])}',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: Colors.blueGrey.shade500,
                                fontSize: 13,
                              ),
                            )
                          : TextField(
                              controller: listingVariantControllers[listingId]?[
                                  variant['variantId']?.toString() ?? ''],
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(isDense: true),
                            ),
                    ),
                  ],
                ),
              )
          else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SizedBox(
                width: 120,
                child: TextField(
                  controller: listingControllers[listingId],
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Offer qty',
                    isDense: true,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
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
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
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
    final hasVariants = item['hasVariants'] == true;
    final listings = item['listingCount'] == null
        ? 0
        : asInt(item['listingCount']);
    final badges = <String>[
      if (hasVariants) '${item['variants'] is List ? (item['variants'] as List).length : 0} variants',
      if (listings > 0)
        '${asInt(item['activeListingCount'])}/$listings offers',
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item['productName']?.toString() ?? 'Product',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(label: status),
                ],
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
              if (badges.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final badge in badges)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.blueGrey.shade700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        '${asInt(item['availableQuantity'])} available',
                        '${asInt(item['stockQuantity'])} on hand',
                        'Platform ${asInt(item['platformStock'])}',
                        if (listings > 0) 'Offers ${asInt(item['listingStock'])}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
