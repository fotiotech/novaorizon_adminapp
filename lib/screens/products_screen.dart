import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'catalog_category_selection_screen.dart';
import 'catalog_product_form_screen.dart';
import 'seller_catalog_screen.dart';

/// Platform product catalog: filtered/paginated list plus per-product
/// management actions matching the web admin (status, stock, category, delete).
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filterCategories = [];
  String? _error;
  bool _loading = true;
  int _total = 0;
  int _page = 1;
  String _statusFilter = 'all';
  String _categoryFilter = '';

  @override
  void initState() {
    super.initState();
    if (_usesStoreCatalog) {
      _loading = false;
    } else {
      _loadFilterCategories();
      _load();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int get _totalPages {
    if (_total <= 0) return 1;
    return ((_total + _pageSize - 1) ~/ _pageSize).clamp(1, 1 << 31);
  }

  Future<void> _loadFilterCategories() async {
    try {
      final response = await widget.session.api.get(
        '/api/products/filter-categories',
      );
      if (!mounted) return;
      setState(() {
        _filterCategories = response is List
            ? response.map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } catch (_) {
      // Categories are an optional filter; the product list still works.
    }
  }

  Future<void> _load({bool resetPage = false}) async {
    if (resetPage) _page = 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page': '$_page',
        'pageSize': '$_pageSize',
        'sort': 'createdAt',
        'sortDir': 'desc',
      };
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['q'] = search;
      if (_statusFilter != 'all') query['status'] = _statusFilter;
      if (_categoryFilter.isNotEmpty) query['categoryId'] = _categoryFilter;
      final response = asJsonMap(
        await widget.session.api.get('/api/products', query: query),
      );
      final rows = response['products'];
      if (!mounted) return;
      setState(() {
        _products = rows is List ? rows.map(asJsonMap).toList() : [];
        _total = asInt(response['total']);
        final nextPage = asInt(response['page']);
        if (nextPage > 0) _page = nextPage;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load products.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openProductForm({Map<String, dynamic>? product}) async {
    String? initialCategoryId;
    if (product == null) {
      initialCategoryId = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) =>
              CatalogCategorySelectionScreen(session: widget.session),
        ),
      );
      if (!mounted || initialCategoryId == null) return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CatalogProductFormScreen(
          session: widget.session,
          product: product,
          initialCategoryId: initialCategoryId,
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_usesStoreCatalog) {
      return SellerCatalogScreen(session: widget.session);
    }
    if (_loading && _products.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _products.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final isFiltered =
        _searchController.text.trim().isNotEmpty ||
        _statusFilter != 'all' ||
        _categoryFilter.isNotEmpty;
    final rangeStart = (_page - 1) * _pageSize + 1;
    final rangeEnd = _page * _pageSize < _total ? _page * _pageSize : _total;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Product catalog',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _openProductForm(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(resetPage: true),
            decoration: InputDecoration(
              hintText: 'Search name, SKU or tags',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? IconButton(
                      onPressed: () => _load(resetPage: true),
                      tooltip: 'Search',
                      icon: const Icon(Icons.arrow_forward_rounded),
                    )
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        _load(resetPage: true);
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in const [
                  ('all', 'All status'),
                  ('active', 'Active'),
                  ('inactive', 'Inactive'),
                  ('draft', 'Draft'),
                ]) ...[
                  ChoiceChip(
                    label: Text(entry.$2),
                    showCheckmark: false,
                    selected: _statusFilter == entry.$1,
                    onSelected: (_) {
                      setState(() => _statusFilter = entry.$1);
                      _load(resetPage: true);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: DropdownButtonFormField<String>(
            initialValue: _categoryFilter,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Category',
              prefixIcon: Icon(Icons.category_outlined),
              isDense: true,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('All categories')),
              for (final category in _filterCategories)
                DropdownMenuItem(
                  value: category['id']?.toString() ?? '',
                  child: Text(
                    category['name']?.toString() ?? 'Category',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              setState(() => _categoryFilter = value ?? '');
              _load(resetPage: true);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Row(
            children: [
              Text(
                _total == 0
                    ? 'No products'
                    : '$rangeStart–$rangeEnd of $_total',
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
            child: _products.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      EmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: 'No products found',
                        message: isFiltered
                            ? 'Try a different search or filter.'
                            : 'Add your first product to get started.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    itemCount: _products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final product = _products[index];
                      return _ProductCard(
                        product: product,
                        onTap: () => _showProduct(product),
                      );
                    },
                  ),
          ),
        ),
        if (_totalPages > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _loading || _page <= 1
                      ? null
                      : () {
                          setState(() => _page -= 1);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                  label: const Text('Previous'),
                ),
                Expanded(
                  child: Text(
                    'Page $_page of $_totalPages',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _loading || _page >= _totalPages
                      ? null
                      : () {
                          setState(() => _page += 1);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                  label: const Text('Next'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _showProduct(Map<String, dynamic> product) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _ProductDetails(
        session: widget.session,
        product: product,
        onEdit: () {
          Navigator.of(sheetContext).pop();
          _openProductForm(product: product);
        },
        onChanged: (message) {
          Navigator.of(sheetContext).pop();
          _load();
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        },
      ),
    );
  }

  bool get _usesStoreCatalog =>
      widget.session.user?.role == 'seller' ||
      (widget.session.user?.role == 'admin' &&
          widget.session.sellerStoreId != null);
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onTap});

  final Map<String, dynamic> product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final images = product['images'];
    final imageUrl = images is List && images.isNotEmpty
        ? images.first?.toString()
        : null;
    final category = asJsonMap(product['categoryId'])['name']?.toString();
    final stock = asInt(product['quantity']);
    final threshold = asInt(product['lowStockThreshold']);
    final storeOfferCount = asInt(product['sellerOfferCount']);
    final hasVariants = product['hasVariants'] == true;
    final stockLabel = stock <= 0
        ? 'Out of stock'
        : (threshold > 0 && stock <= threshold)
        ? 'Low stock · $stock left'
        : '$stock in stock';
    final stockSummary = hasVariants && storeOfferCount > 0
        ? '$storeOfferCount store ${storeOfferCount == 1 ? 'offer' : 'offers'} · stock varies by variant'
        : '$stockLabel${storeOfferCount > 0 ? ' · $storeOfferCount store offers' : ''}';
    final isLow = stock <= 0 || (threshold > 0 && stock <= threshold);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 66,
                  height: 66,
                  color: const Color(0xFFF1F4F8),
                  child: imageUrl == null || imageUrl.isEmpty
                      ? const Icon(
                          Icons.inventory_2_outlined,
                          color: Color(0xFF8492A6),
                        )
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.inventory_2_outlined,
                            color: Color(0xFF8492A6),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name']?.toString() ?? 'Unnamed product',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'SKU ${product['sku']?.toString().isNotEmpty == true ? product['sku'] : '—'}${category == null ? '' : ' · $category'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            formatMoney(
                              product['price'] ?? product['listPrice'],
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        StatusPill(
                          label: product['status']?.toString() ?? 'draft',
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      stockSummary,
                      style: TextStyle(
                        color: isLow
                            ? const Color(0xFFB42318)
                            : Colors.blueGrey.shade500,
                        fontSize: 11,
                        fontWeight: isLow ? FontWeight.w700 : FontWeight.w500,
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

class _ProductDetails extends StatefulWidget {
  const _ProductDetails({
    required this.session,
    required this.product,
    required this.onEdit,
    required this.onChanged,
  });

  final AdminSession session;
  final Map<String, dynamic> product;
  final VoidCallback onEdit;
  final void Function(String message) onChanged;

  @override
  State<_ProductDetails> createState() => _ProductDetailsState();
}

class _ProductDetailsState extends State<_ProductDetails> {
  bool _busy = false;
  String? _error;

  String get _productId => widget.product['_id']?.toString() ?? '';

  Future<void> _run(
    Future<dynamic> Function() action,
    String successMessage,
  ) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      widget.onChanged(successMessage);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'The action failed. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _changeStatus() async {
    final current = widget.product['status']?.toString() ?? 'draft';
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Change product status'),
        children: [
          for (final status in ['active', 'inactive', 'draft'])
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(status),
              child: Row(
                children: [
                  StatusPill(label: status),
                  const SizedBox(width: 10),
                  if (status == current)
                    Text(
                      'current',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected == null || selected == current || !mounted) return;
    await _run(
      () => widget.session.api.patch(
        '/api/products/$_productId/status',
        body: {'status': selected},
      ),
      'Product marked $selected.',
    );
  }

  Future<void> _updateQuantity() async {
    if (widget.product['hasVariants'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This product has variants. Update variant stock from Inventory.',
          ),
        ),
      );
      return;
    }
    final controller = TextEditingController(
      text: asInt(widget.product['quantity']).toString(),
    );
    String? dialogError;
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Update stock quantity'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quantity',
                  helperText: 'Whole units available for sale',
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 6),
                Text(
                  dialogError!,
                  style: TextStyle(
                    color: Theme.of(dialogContext).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final quantity = int.tryParse(controller.text.trim());
                if (quantity == null || quantity < 0) {
                  setDialogState(
                    () => dialogError = 'Enter a non-negative whole number.',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(quantity.toString());
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    await _run(
      () => widget.session.api.patch(
        '/api/products/$_productId/quantity',
        body: {'quantity': int.parse(value)},
      ),
      'Stock updated to $value units.',
    );
  }

  Future<void> _changeCategory() async {
    final categoryId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CatalogCategorySelectionScreen(session: widget.session),
      ),
    );
    if (categoryId == null || !mounted) return;
    await _run(
      () => widget.session.api.patch(
        '/api/products/$_productId/category',
        body: {'categoryId': categoryId},
      ),
      'Product category updated.',
    );
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete product?'),
        content: const Text(
          'This removes the product from the platform catalog. Orders that '
          'already contain it keep their records. This cannot be undone.',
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
    await _run(
      () => widget.session.api.delete('/api/products/$_productId'),
      'Product deleted.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final images = product['images'];
    final imageUrl = images is List && images.isNotEmpty
        ? images.first?.toString()
        : null;
    final category =
        asJsonMap(product['categoryId'])['name']?.toString() ?? 'Uncategorized';
    final variants = product['variants'] is List
        ? (product['variants'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final hasVariants = product['hasVariants'] == true;
    final storeOffers = <Map<String, dynamic>>[];
    if (hasVariants) {
      final themes = product['variantThemes'] is List
          ? (product['variantThemes'] as List)
                .map((value) => value.toString())
                .toList()
          : <String>[];
      for (final variant in variants) {
        final variantOffers = variant['sellerOffers'];
        if (variantOffers is! List) continue;
        final variantLabel = themes
            .where(
              (key) =>
                  variant[key] != null && variant[key].toString().isNotEmpty,
            )
            .map((key) => '$key: ${variant[key]}')
            .join(' · ');
        for (final offer in variantOffers) {
          storeOffers.add({
            ...asJsonMap(offer),
            'variantLabel': variantLabel.isEmpty
                ? (variant['sku'] ?? variant['variantId'] ?? 'Variant')
                      .toString()
                : variantLabel,
          });
        }
      }
    } else {
      final offers = product['sellerOffers'];
      if (offers is List) storeOffers.addAll(offers.map(asJsonMap));
    }
    final stats = asJsonMap(product['stats']);
    final ratingCount = asInt(product['ratingCount']);
    final ratingAverage = asDouble(product['ratingAverage']);
    final badges = [
      if (product['isFeatured'] == true) 'Featured',
      if (product['isBestseller'] == true) 'Bestseller',
      if (product['isTrending'] == true) 'Trending',
      if (product['newArrival'] == true) 'New arrival',
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageUrl != null && imageUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(
                      color: Color(0xFFF1F4F8),
                      child: Center(
                        child: Icon(Icons.inventory_2_outlined, size: 40),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            Text(
              product['name']?.toString() ?? 'Product',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusPill(label: product['status']?.toString() ?? 'draft'),
                if (hasVariants) const StatusPill(label: 'variants'),
                for (final badge in badges) StatusPill(label: badge),
                if (ratingCount > 0)
                  StatusPill(
                    label:
                        '★ ${ratingAverage.toStringAsFixed(1)} ($ratingCount)',
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_busy)
              const Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: widget.onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _changeStatus,
                    icon: const Icon(Icons.toggle_on_outlined, size: 18),
                    label: const Text('Status'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _updateQuantity,
                    icon: const Icon(Icons.inventory_outlined, size: 18),
                    label: const Text('Stock'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _changeCategory,
                    icon: const Icon(Icons.category_outlined, size: 18),
                    label: const Text('Category'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Delete'),
                  ),
                ],
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            _DetailLine(
              label: 'Price',
              value: formatMoney(product['price'] ?? product['listPrice']),
            ),
            _DetailLine(label: 'SKU', value: product['sku']?.toString() ?? '—'),
            _DetailLine(label: 'Category', value: category),
            _DetailLine(
              label: 'Stock',
              value:
                  '${asInt(product['quantity'])} units (low-stock at ${asInt(product['lowStockThreshold'])})',
            ),
            if (stats.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Engagement',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              _DetailLine(
                label: 'Views',
                value: asInt(stats['views']).toString(),
              ),
              _DetailLine(
                label: 'Cart adds',
                value: asInt(stats['cartAdds']).toString(),
              ),
              _DetailLine(
                label: 'Purchases',
                value: asInt(stats['purchases']).toString(),
              ),
              _DetailLine(
                label: 'Revenue',
                value: formatMoney(stats['revenue']),
              ),
              if (stats['lastEventAt'] != null)
                _DetailLine(
                  label: 'Last event',
                  value: formatDate(stats['lastEventAt']),
                ),
            ],
            const SizedBox(height: 18),
            Text(
              'Store offers',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            if (storeOffers.isEmpty)
              Text(
                'No active store offers.',
                style: TextStyle(color: Colors.blueGrey.shade600),
              ),
            for (final offer in storeOffers)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.storefront_outlined),
                  title: Text(
                    offer['sellerName']?.toString() ?? 'Novaorizon store',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      if ((offer['variantLabel']?.toString() ?? '').isNotEmpty)
                        offer['variantLabel'].toString(),
                      '${asInt(offer['availableQuantity'])} available',
                      'Delivery ${asDouble(offer['deliveryFee']) <= 0 ? 'free' : formatMoney(offer['deliveryFee'])}',
                      if (asDouble(offer['freeDeliveryThreshold']) > 0)
                        'Free over ${formatMoney(offer['freeDeliveryThreshold'])}',
                      if (asInt(offer['estimatedDeliveryDays']) > 0)
                        '${asInt(offer['estimatedDeliveryDays'])} days',
                      if (offer['deliveryRegions'] is List &&
                          (offer['deliveryRegions'] as List).isNotEmpty)
                        'Regions: ${(offer['deliveryRegions'] as List).join(', ')}',
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Text(
                    formatMoney(offer['price']),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            _DetailLine(
              label: 'Added',
              value: formatDate(product['createdAt']),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: Colors.blueGrey.shade600),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
