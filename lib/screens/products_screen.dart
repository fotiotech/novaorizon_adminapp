import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'catalog_category_selection_screen.dart';
import 'catalog_product_form_screen.dart';
import 'seller_catalog_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _products = [];
  String? _error;
  bool _loading = true;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    if (_usesStoreCatalog) {
      _loading = false;
    } else {
      _load();
    }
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
      final query = <String, String>{
        'page': '1',
        'pageSize': '30',
        'sort': 'createdAt',
        'sortDir': 'desc',
      };
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['q'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/products', query: query),
      );
      final rows = response['products'];
      if (!mounted) return;
      setState(() {
        _products = rows is List ? rows.map(asJsonMap).toList() : [];
        _total = asInt(response['total']);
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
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
                label: const Text('New product'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Search name or SKU',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                onPressed: _load,
                tooltip: 'Search',
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Row(
            children: [
              Text(
                '$_total products',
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
                    children: const [
                      EmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: 'No products found',
                        message: 'Your product catalog will appear here.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: _products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _ProductCard(
                      product: _products[index],
                      onTap: () {
                        final product = _products[index];
                        showModalBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          isScrollControlled: true,
                          builder: (sheetContext) => _ProductDetails(
                            product: product,
                            onEdit: () {
                              Navigator.of(sheetContext).pop();
                              _openProductForm(product: product);
                            },
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ),
      ],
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
    final storeOfferCount = asInt(product['sellerOfferCount']);
    final hasVariants = product['hasVariants'] == true;
    final stockSummary = hasVariants && storeOfferCount > 0
        ? '$storeOfferCount store ${storeOfferCount == 1 ? 'offer' : 'offers'} · stock varies by variant'
        : '$stock in stock${storeOfferCount > 0 ? ' · $storeOfferCount store offers' : ''}';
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
                        color: stock <= 1
                            ? const Color(0xFFB42318)
                            : Colors.blueGrey.shade500,
                        fontSize: 11,
                        fontWeight: stock <= 1
                            ? FontWeight.w700
                            : FontWeight.w500,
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

class _ProductDetails extends StatelessWidget {
  const _ProductDetails({required this.product, required this.onEdit});

  final Map<String, dynamic> product;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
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
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit product'),
              ),
            ),
            StatusPill(label: product['status']?.toString() ?? 'draft'),
            const SizedBox(height: 16),
            _ProductDetailLine(
              label: 'Price',
              value: formatMoney(product['price'] ?? product['listPrice']),
            ),
            _ProductDetailLine(
              label: 'SKU',
              value: product['sku']?.toString() ?? '—',
            ),
            _ProductDetailLine(label: 'Category', value: category),
            _ProductDetailLine(
              label: 'Stock',
              value: '${asInt(product['quantity'])} units',
            ),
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
            _ProductDetailLine(
              label: 'Added',
              value: formatDate(product['createdAt']),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductDetailLine extends StatelessWidget {
  const _ProductDetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: Colors.blueGrey.shade600),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
