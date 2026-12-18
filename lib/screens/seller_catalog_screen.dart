import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'catalog_category_selection_screen.dart';
import 'catalog_product_form_screen.dart';

String _codeKey(Map<String, dynamic> field) =>
    field['formCode']?.toString() ?? _formCode(field['code']?.toString() ?? '');

dynamic _attributeValue(Map<String, dynamic> values, String code) =>
    values[code] ?? values[_formCode(code)];

String? _scalarId(dynamic value) {
  if (value is Map) {
    final map = asJsonMap(value);
    for (final key in const ['_id', 'id', 'value', 'categoryId', r'$oid']) {
      final nested = map[key];
      if (nested == null || identical(nested, value)) continue;
      final id = _scalarId(nested);
      if (id != null && id.isNotEmpty) return id;
    }
    return null;
  }
  final text = value?.toString();
  return text == null || text.isEmpty ? null : text;
}

bool _isEmptyPropertyValue(dynamic value) {
  if (value == null) return true;
  if (value is String) return value.trim().isEmpty;
  if (value is List) return value.isEmpty;
  if (value is Map) {
    final map = asJsonMap(value);
    if (map.containsKey('value')) return _isEmptyPropertyValue(map['value']);
    if (map.containsKey('_id') || map.containsKey('id')) return false;
    return map.isEmpty;
  }
  return false;
}

Map<String, dynamic> _codePair(
  List<Map<String, dynamic>> fields,
  Map<String, dynamic> values,
) {
  final typeField = fields.where(
    (field) => _codeKey(field).toLowerCase() == 'type',
  );
  final valueField = fields.where(
    (field) => _codeKey(field).toLowerCase() == 'value',
  );
  if (typeField.isEmpty || valueField.isEmpty) return {};
  final type = _attributeValue(values, _codeKey(typeField.first));
  final value = _attributeValue(values, _codeKey(valueField.first));
  return type == null || value == null || value.toString().trim().isEmpty
      ? {}
      : {'type': type, 'value': value.toString().trim()};
}

Map<String, dynamic> _offerValuesWithoutCore(Map<String, dynamic> values) =>
    Map<String, dynamic>.from(values)
      ..remove('price')
      ..remove('quantity')
      ..remove('sellerSku');

class SellerCatalogScreen extends StatefulWidget {
  const SellerCatalogScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SellerCatalogScreen> createState() => _SellerCatalogScreenState();
}

class _SellerCatalogScreenState extends State<SellerCatalogScreen> {
  final _catalogSearch = TextEditingController();
  final _listingSearch = TextEditingController();
  String _listingFilter = 'all';
  List<Map<String, dynamic>> _listings = [];
  List<Map<String, dynamic>> _searchResults = [];
  bool _searchLoading = false;
  bool _searchAttempted = false;
  String? _searchError;
  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _carriers = [];
  List<Map<String, dynamic>> _units = [];
  List<Map<String, dynamic>> _brandRequests = [];
  String? _error;
  bool _loading = true;
  String? _busyListing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _catalogSearch.dispose();
    _listingSearch.dispose();
    super.dispose();
  }

  /// Loads supplementary reference data (brands, categories, carriers, units)
  /// without failing the whole catalog when one lookup is unavailable — e.g.
  /// during a rollout where an older API still restricts one of them.
  Future<dynamic> _optional(Future<dynamic> future) async {
    try {
      return await future;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final listings = await widget.session.api.get('/api/sellers/me/listings');
      final values = await Future.wait([
        Future<dynamic>.value(listings),
        _optional(widget.session.api.get('/api/catalog/brands')),
        _optional(widget.session.api.get('/api/catalog/categories/tree')),
        _optional(widget.session.api.get('/api/sellers/me/brand-requests')),
        _optional(widget.session.api.get('/api/sellers/me/carriers')),
        _optional(widget.session.api.get('/api/units')),
      ]);
      if (!mounted) return;
      final brands = values[1] is List
          ? (values[1] as List)
                .map(asJsonMap)
                .where((brand) => brand['status'] == 'active')
                .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _listings = values[0] is List
            ? (values[0] as List).map(asJsonMap).toList()
            : [];
        _brands = brands;
        _categories = values[2] is List
            ? (values[2] as List).map(asJsonMap).toList()
            : [];
        _brandRequests = values[3] is List
            ? (values[3] as List).map(asJsonMap).toList()
            : [];
        _carriers = values[4] is List
            ? (values[4] as List).map(asJsonMap).toList()
            : [];
        _units = values[5] is List
            ? (values[5] as List).map(asJsonMap).toList()
            : [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load your seller catalog.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _searchCatalog({bool silent = false}) async {
    final query = _catalogSearch.text.trim();
    if (query.length < 2) {
      if (silent) return;
      setState(() {
        _searchResults = [];
        _searchAttempted = false;
        _searchError = null;
      });
      _message('Type at least 2 characters to search the catalog.');
      return;
    }
    setState(() {
      _searchLoading = true;
      _searchError = null;
      _searchAttempted = true;
      _searchResults = [];
    });
    try {
      final response = await widget.session.api.get(
        '/api/sellers/me/catalog/search',
        query: {'q': query},
      );
      if (!mounted) return;
      setState(() {
        _searchResults = response is List
            ? response.map(asJsonMap).toList()
            : <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _searchError = exception.message;
          _searchResults = [];
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _searchError = 'Could not search the catalog.';
          _searchResults = [];
        });
      }
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  Future<void> _refreshCatalog() async {
    await _load();
    if (mounted && _catalogSearch.text.trim().length >= 2) {
      await _searchCatalog(silent: true);
    }
  }

  Future<void> _openCatalogSearchResult(Map<String, dynamic> entry) async {
    final product = asJsonMap(entry['product']);
    if ((product['_id']?.toString() ?? '').isEmpty) return;
    final reviewStatus =
        (entry['reviewStatus'] ?? product['reviewStatus'] ?? 'approved')
            .toString();
    final own = entry['createdByCurrentStore'] == true;
    if (own && reviewStatus == 'changes_requested') {
      final result = await Navigator.of(context).push<dynamic>(
        MaterialPageRoute(
          builder: (_) => CatalogProductFormScreen(
            session: widget.session,
            product: product,
            mode: CatalogProductFormMode.sellerEditOwn,
          ),
        ),
      );
      if (!mounted) return;
      if (result != null && result != false) {
        _message('Product details sent to the admin for review.');
        await _refreshCatalog();
      }
      return;
    }
    await _openProductForm({
      ...entry,
      'found': true,
      'product': product,
      'listing': asJsonMap(entry['listing']),
    });
  }

  Future<void> _suggestProductEdit(Map<String, dynamic> entry) async {
    final product = asJsonMap(entry['product']);
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (_) => CatalogProductFormScreen(
          session: widget.session,
          product: product,
          mode: CatalogProductFormMode.sellerEditRequest,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null && result != false) {
      _message('Product edit request sent to the admin.');
      await _refreshCatalog();
    }
  }

  Future<void> _openProductForm(Map<String, dynamic> lookup) async {
    if (lookup['found'] != true) {
      final initialCategoryId = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => CatalogCategorySelectionScreen(
            session: widget.session,
            sellerMode: true,
          ),
        ),
      );
      if (!mounted || initialCategoryId == null) return;
      // Step 1: create the master catalog product with the shared admin
      // product form. No store offer fields are shown there.
      final created = await Navigator.of(context).push<dynamic>(
        MaterialPageRoute(
          builder: (_) => CatalogProductFormScreen(
            session: widget.session,
            initialCategoryId: initialCategoryId,
            mode: CatalogProductFormMode.sellerCreate,
          ),
        ),
      );
      if (!mounted || created is! String || created.isEmpty) return;
      // Step 2: the master product now exists; open the dedicated "Your
      // offer" form for the store-specific isOffer fields.
      try {
        final contextData = asJsonMap(
          await widget.session.api.get(
            '/api/sellers/me/catalog/products/${Uri.encodeComponent(created)}',
          ),
        );
        if (!mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _SellerProductForm(
              session: widget.session,
              brands: _brands,
              categories: _categories,
              carriers: _carriers,
              units: _units,
              lookup: {
                ...contextData,
                'found': true,
                'product': asJsonMap(contextData['product']),
                'listing': asJsonMap(contextData['listing']),
                'alreadyListed': contextData['alreadyListed'] == true,
              },
              barcode: '',
              barcodeType: 'EAN',
              initialCategoryId: initialCategoryId,
              offerOnly: true,
            ),
          ),
        );
      } on ApiException catch (exception) {
        _message(exception.message);
      }
      if (mounted) await _refreshCatalog();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _SellerProductForm(
          session: widget.session,
          brands: _brands,
          categories: _categories,
          carriers: _carriers,
          units: _units,
          lookup: lookup,
          barcode: '',
          barcodeType: 'EAN',
          initialCategoryId: null,
          offerOnly: true,
        ),
      ),
    );
    if (mounted) await _refreshCatalog();
  }

  Future<void> _editListing(Map<String, dynamic> listing) async {
    var product = asJsonMap(listing['productId']);
    final productId = product['_id']?.toString() ?? '';
    if (productId.isEmpty) {
      _message(
        'The shared product could not be loaded. Refresh your listings.',
      );
      return;
    }
    var currentListing = listing;
    var createdByCurrentStore = listing['createdByCurrentStore'] == true;
    var canList = true;
    var canEditProduct = false;
    var reviewStatus = product['reviewStatus']?.toString() ?? '';
    var reviewNote = product['reviewNote']?.toString() ?? '';
    Map<String, dynamic> editRequest = {};
    try {
      // Load the full catalog product and this store's offer. The offer form
      // only edits isOffer fields; master product fields are managed by the
      // shared admin product form.
      final context = asJsonMap(
        await widget.session.api.get(
          '/api/sellers/me/catalog/products/${Uri.encodeComponent(productId)}',
        ),
      );
      if (context['product'] is Map) {
        product = asJsonMap(context['product']);
      }
      if (context['listing'] is Map && (context['listing'] as Map).isNotEmpty) {
        currentListing = asJsonMap(context['listing']);
      }
      canList = context['canList'] != false || currentListing.isNotEmpty;
      if (context.containsKey('createdByCurrentStore')) {
        createdByCurrentStore = context['createdByCurrentStore'] == true;
      }
      canEditProduct = context['canEditProduct'] == true;
      reviewStatus = context['reviewStatus']?.toString() ?? reviewStatus;
      reviewNote = context['reviewNote']?.toString() ?? reviewNote;
    } on ApiException {
      // Keep the catalog usable with the compact listing payload if the
      // detail lookup fails.
    }
    if (!createdByCurrentStore) {
      try {
        final requestContext = asJsonMap(
          await widget.session.api.get(
            '/api/sellers/me/catalog/products/${Uri.encodeComponent(productId)}/edit-request',
          ),
        );
        editRequest = asJsonMap(requestContext['request']);
      } on ApiException {
        // Keep store offer management usable if the shared product cannot be requested.
      }
    }
    await _openProductForm(
      {
        'found': true,
        'product': product,
        'listing': currentListing,
        'alreadyListed': true,
        'canList': canList,
        'createdByCurrentStore': createdByCurrentStore,
        'canEditProduct': canEditProduct,
        'reviewStatus': reviewStatus,
        'reviewNote': reviewNote,
        'editRequest': editRequest,
      },
    );
  }

  Future<void> _toggleListing(Map<String, dynamic> listing) async {
    final id = listing['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyListing = id);
    try {
      await widget.session.api.patch(
        '/api/sellers/me/listings/${Uri.encodeComponent(id)}',
        body: {'isActive': listing['isActive'] != true},
      );
      await _load();
    } on ApiException catch (exception) {
      _message(exception.message);
    } finally {
      if (mounted) setState(() => _busyListing = null);
    }
  }

  Future<void> _requestBrand() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _BrandRequestDialog(),
    );
    if (result == null) return;
    try {
      final response = asJsonMap(
        await widget.session.api.post(
          '/api/sellers/me/brand-requests',
          body: result,
        ),
      );
      _message(
        response['alreadyExists'] == true
            ? 'This brand is already approved and can be selected in product creation.'
            : 'Brand request sent for review.',
      );
      await _load();
    } on ApiException catch (exception) {
      _message(exception.message);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  List<Map<String, dynamic>> get _visibleListings {
    final query = _listingSearch.text.trim().toLowerCase();
    return _listings.where((listing) {
      final active = listing['isActive'] == true;
      if (_listingFilter == 'active' && !active) return false;
      if (_listingFilter == 'inactive' && active) return false;
      if (query.isEmpty) return true;
      final product = asJsonMap(listing['productId']);
      final name = product['name']?.toString().toLowerCase() ?? '';
      final sku = [
        listing['sellerSku']?.toString() ?? '',
        product['sku']?.toString() ?? '',
      ].join(' ').toLowerCase();
      final brand =
          asJsonMap(product['brand'])['name']?.toString().toLowerCase() ?? '';
      return name.contains(query) ||
          sku.contains(query) ||
          brand.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _listings.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _listings.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: _refreshCatalog,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            'CATALOG',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Products & your offers',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Create or edit the shared catalog product with the admin product form, then add your store offer separately using the category properties marked as offer fields. Product identity stays shared; prices, stock, and offer attributes belong to your store.',
            style: TextStyle(color: Colors.blueGrey.shade600, height: 1.4),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.travel_explore_rounded,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Find a catalog product',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Search by name, barcode, product code, SKU, MPN, or model.',
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _catalogSearch,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _searchCatalog(),
                    decoration: InputDecoration(
                      hintText: 'Name, barcode, SKU, MPN, or model',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _catalogSearch.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _catalogSearch.clear();
                                setState(() {
                                  _searchResults = [];
                                  _searchAttempted = false;
                                  _searchError = null;
                                });
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              _searchLoading ||
                                  _catalogSearch.text.trim().length < 2
                              ? null
                              : _searchCatalog,
                          icon: _searchLoading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.search_rounded),
                          label: Text(_searchLoading ? 'Searching…' : 'Search'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openProductForm({'found': false}),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Create product'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_searchLoading || _searchAttempted) ...[
            const SizedBox(height: 16),
            Text(
              _searchLoading
                  ? 'Searching catalog…'
                  : 'Search results (${_searchResults.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            if (_searchLoading)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (_searchError != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _searchError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: _searchCatalog,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (_searchResults.isEmpty)
              const Card(
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching product',
                  message:
                      'Search by name, barcode, product code, SKU, MPN, or model. Create a new catalog product if it does not exist yet.',
                ),
              )
            else
              for (final entry in _searchResults) ...[
                _CatalogSearchResultCard(
                  entry: entry,
                  onPrimary: () => _openCatalogSearchResult(entry),
                  onSuggestEdit: () => _suggestProductEdit(entry),
                ),
                const SizedBox(height: 8),
              ],
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Your listings (${_visibleListings.length})',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (_loading)
                const SizedBox.square(
                  dimension: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _listingSearch,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search listings',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _listingSearch.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _listingSearch.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final entry in const [
                ('all', 'All'),
                ('active', 'Active'),
                ('inactive', 'Inactive'),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  showCheckmark: false,
                  selected: _listingFilter == entry.$1,
                  onSelected: (_) => setState(() => _listingFilter = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_listings.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No listings yet',
                message: 'Create a catalog product first, then add and manage your store offer here.',
              ),
            )
          else if (_visibleListings.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No listings match',
                message: 'Try a different search or status filter.',
              ),
            ),
          for (final listing in _visibleListings) ...[
            _SellerListingCard(
              listing: listing,
              busy: _busyListing == listing['_id']?.toString(),
              onEdit: () => _editListing(listing),
              onToggle: () => _toggleListing(listing),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Brand requests',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton.filledTonal(
                onPressed: _requestBrand,
                tooltip: 'Request brand approval',
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          if (_brandRequests.isEmpty)
            const Text(
              'No brand requests yet.',
              style: TextStyle(color: Color(0xFF718096), fontSize: 13),
            )
          else
            for (final request in _brandRequests)
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.sell_outlined),
                  title: Text(request['brandName']?.toString() ?? 'Brand'),
                  subtitle: request['statusNote'] == null
                      ? null
                      : Text(request['statusNote'].toString()),
                  trailing: StatusPill(
                    label: request['status']?.toString() ?? 'pending',
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _CatalogSearchResultCard extends StatelessWidget {
  const _CatalogSearchResultCard({
    required this.entry,
    required this.onPrimary,
    required this.onSuggestEdit,
  });

  final Map<String, dynamic> entry;
  final VoidCallback onPrimary;
  final VoidCallback onSuggestEdit;

  String _code(Map<String, dynamic> product) {
    final productCode = product['productCode'];
    if (productCode is Map) {
      final value = asJsonMap(productCode)['value']?.toString() ?? '';
      if (value.isNotEmpty) return value;
    } else if (productCode != null && productCode.toString().isNotEmpty) {
      return productCode.toString();
    }
    final attributes = asJsonMap(product['attributes']);
    for (final key in const [
      'mpn',
      'model',
      'modelNumber',
      'manufacturerPartNumber',
    ]) {
      final value = attributes[key]?.toString() ?? '';
      if (value.isNotEmpty) return value;
    }
    return (product['normalizedBarcode'] ?? product['sku'] ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final product = asJsonMap(entry['product']);
    final reviewStatus =
        (entry['reviewStatus'] ?? product['reviewStatus'] ?? 'approved')
            .toString();
    final own = entry['createdByCurrentStore'] == true;
    final awaitingApproval = reviewStatus == 'pending_review';
    final editRequested = own && reviewStatus == 'changes_requested';
    final editRequest = asJsonMap(entry['editRequest']);
    final editRequestStatus = editRequest['status']?.toString() ?? '';
    final alreadyListed = entry['alreadyListed'] == true;
    final canList = entry['canList'] != false;
    final offerDisabled =
        (awaitingApproval && !own) || (!canList && !editRequested);
    final primaryLabel = editRequested
        ? 'Update product details'
        : awaitingApproval && !own
        ? 'Awaiting approval'
        : awaitingApproval && own
        ? (alreadyListed ? 'Manage your offer' : 'Add your offer')
        : !canList
        ? 'Product unavailable'
        : alreadyListed
        ? 'Manage your offer'
        : 'List this product';
    final brand =
        asJsonMap(product['brand'])['name']?.toString() ??
        product['brandName']?.toString() ??
        '';
    final category =
        asJsonMap(product['categoryId'])['name']?.toString() ??
        product['categoryName']?.toString() ??
        '';
    final code = _code(product);
    final meta = [
      brand,
      category,
      if (code.isNotEmpty) 'Code $code',
    ].where((part) => part.isNotEmpty).join(' · ');
    final images = product['images'];
    final image = images is List && images.isNotEmpty
        ? images.first.toString()
        : '';
    final chips = <Widget>[
      if (own)
        _chip(
          'Created by your store',
          const Color(0xFFE8F1FF),
          const Color(0xFF1D4ED8),
        ),
      if (alreadyListed)
        _chip(
          'Your listing',
          const Color(0xFFEDF2F7),
          const Color(0xFF334155),
        ),
      if (awaitingApproval)
        _chip(
          'Awaiting approval',
          const Color(0xFFFFF4D6),
          const Color(0xFF92400E),
        ),
      if (editRequested)
        _chip(
          'Changes requested',
          const Color(0xFFFFE8D6),
          const Color(0xFF9A3412),
        ),
      if (editRequestStatus == 'pending_review')
        _chip(
          'Edit request pending',
          const Color(0xFFE0F2FE),
          const Color(0xFF075985),
        ),
      if (editRequestStatus == 'changes_requested')
        _chip(
          'Admin requested changes',
          const Color(0xFFFFE8D6),
          const Color(0xFF9A3412),
        ),
    ];
    final suggestLabel = editRequestStatus == 'pending_review'
        ? 'Edit request pending'
        : editRequestStatus == 'changes_requested'
        ? 'Revise edit request'
        : 'Suggest an edit';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: image.isNotEmpty
                        ? Image.network(
                            image,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                              child: const Icon(
                                Icons.inventory_2_outlined,
                                size: 20,
                              ),
                            ),
                          )
                        : Container(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                            child: const Icon(
                              Icons.inventory_2_outlined,
                              size: 20,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product['name']?.toString() ?? 'Unnamed product',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          meta,
                          style: TextStyle(
                            color: Colors.blueGrey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: chips),
            ],
            if (own &&
                reviewStatus == 'changes_requested' &&
                (product['reviewNote']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Admin note: ${product['reviewNote']}',
                style: TextStyle(
                  color: Colors.deepOrange.shade800,
                  fontSize: 12,
                ),
              ),
            ],
            if (!own &&
                (editRequest['reviewNote']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Admin note: ${editRequest['reviewNote']}',
                style: TextStyle(
                  color: Colors.deepOrange.shade800,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonalIcon(
                  onPressed: offerDisabled ? null : onPrimary,
                  icon: Icon(
                    editRequested
                        ? Icons.edit_note_rounded
                        : alreadyListed
                        ? Icons.tune_rounded
                        : Icons.add_rounded,
                    size: 18,
                  ),
                  label: Text(primaryLabel),
                ),
                if (!own)
                  TextButton.icon(
                    onPressed: editRequestStatus == 'pending_review'
                        ? null
                        : onSuggestEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(suggestLabel),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, Color background, Color foreground) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
    ),
  );
}

class _SellerListingCard extends StatelessWidget {
  const _SellerListingCard({
    required this.listing,
    required this.busy,
    required this.onEdit,
    required this.onToggle,
  });

  final Map<String, dynamic> listing;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final product = asJsonMap(listing['productId']);
    final variants = listing['variants'] is List
        ? listing['variants'] as List
        : const [];
    final reviewStatus = product['reviewStatus']?.toString() ?? 'approved';
    final stock = variants.isNotEmpty
        ? '${variants.length} variant offer(s)'
        : '${formatMoney(listing['price'])} · ${asInt(listing['quantity']) - asInt(listing['reserved'])} available';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.inventory_2_outlined, size: 20),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    product['name']?.toString() ?? 'Catalog product',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                StatusPill(
                  label: listing['isActive'] == true ? 'active' : 'inactive',
                ),
              ],
            ),
            if (reviewStatus == 'pending_review' ||
                reviewStatus == 'changes_requested') ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (reviewStatus == 'pending_review'
                          ? Colors.amber
                          : Colors.deepOrange)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  reviewStatus == 'pending_review'
                      ? 'Awaiting admin approval'
                      : 'Admin requested changes',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: reviewStatus == 'pending_review'
                        ? Colors.amber.shade900
                        : Colors.deepOrange.shade800,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              stock,
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Manage offer'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: busy ? null : onToggle,
                  child: busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(listing['isActive'] == true ? 'Pause' : 'Resume'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandRequestDialog extends StatefulWidget {
  const _BrandRequestDialog();

  @override
  State<_BrandRequestDialog> createState() => _BrandRequestDialogState();
}

class _BrandRequestDialogState extends State<_BrandRequestDialog> {
  final _name = TextEditingController();
  final _website = TextEditingController();
  final _evidence = TextEditingController();
  final _message = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _website.dispose();
    _evidence.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Request a brand'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Brand name'),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _website,
            decoration: const InputDecoration(
              labelText: 'Brand website (optional)',
            ),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _evidence,
            decoration: const InputDecoration(
              labelText: 'Evidence URL (optional)',
            ),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _message,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Additional information (optional)',
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_name.text.trim().isEmpty) return;
          Navigator.pop(context, {
            'brandName': _name.text.trim(),
            'website': _website.text.trim(),
            'evidenceUrl': _evidence.text.trim(),
            'message': _message.text.trim(),
          });
        },
        child: const Text('Send request'),
      ),
    ],
  );
}

List<Map<String, dynamic>> _flattenCategories(List<Map<String, dynamic>> rows) {
  final results = <Map<String, dynamic>>[];
  void walk(List<Map<String, dynamic>> values, int depth) {
    for (final category in values) {
      results.add({...category, '_depth': depth});
      final children = category['children'] is List
          ? (category['children'] as List).map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      walk(children, depth + 1);
    }
  }

  if (rows.any((row) => row.containsKey('children'))) {
    walk(rows, 0);
  } else {
    final byParent = <String, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      byParent
          .putIfAbsent(row['parentId']?.toString() ?? '', () => [])
          .add(row);
    }
    void walkFlat(String parent, int depth) {
      for (final row in byParent[parent] ?? const []) {
        results.add({...row, '_depth': depth});
        walkFlat(row['_id']?.toString() ?? '', depth + 1);
      }
    }

    walkFlat('', 0);
  }
  return results;
}

String _formCode(String code) => code.replaceAllMapped(
  RegExp(r'_([a-z])'),
  (match) => match.group(1)!.toUpperCase(),
);

List<Map<String, dynamic>> _flattenSchema(dynamic data) {
  final fields = <Map<String, dynamic>>[];
  if (data is! List) return fields;
  void walk(dynamic nodes, int setIndex, String setTitle) {
    if (nodes is! List) return;
    for (final raw in nodes) {
      final group = asJsonMap(raw);
      final groupCode = group['code']?.toString() ?? '';
      final attributes = group['attributes'];
      if (attributes is List) {
        for (final value in attributes) {
          final field = asJsonMap(value);
          fields.add({
            ...field,
            'groupCode': groupCode,
            'formCode': _formCode(field['code']?.toString() ?? ''),
            '_setIndex': setIndex,
            '_setTitle': setTitle,
          });
        }
      }
      walk(group['children'], setIndex, setTitle);
    }
  }

  for (var index = 0; index < data.length; index++) {
    final set = asJsonMap(data[index]);
    walk(set['groups'], index, set['title']?.toString() ?? 'Product details');
  }
  return fields;
}

bool _isCodeField(Map<String, dynamic> field) =>
    (field['groupCode']?.toString().toLowerCase() ?? '') == 'productcode';

bool _isRelationshipTypeField(Map<String, dynamic> field) {
  final code = _codeKey(field).toLowerCase();
  return code == 'relationshiptype' || code == 'relationtype';
}

bool _isCoreField(Map<String, dynamic> field) =>
    const {'variants'}.contains(field['formCode'] ?? field['code']);

bool _isVariantGroupField(Map<String, dynamic> field) => const {
  'variantthemes',
  'variantfields',
  'variants',
}.contains(field['groupCode']?.toString().toLowerCase() ?? '');

String _variantLabel(Map<String, dynamic> variant) {
  final ignored = {
    '_id',
    'variantId',
    'sku',
    'price',
    'quantity',
    'reserved',
    'images',
    'productCode',
    'normalizedBarcode',
    'lowStockThreshold',
  };
  final values = variant.entries
      .where(
        (entry) =>
            !ignored.contains(entry.key) &&
            entry.value != null &&
            entry.value.toString().isNotEmpty,
      )
      .map((entry) => entry.value.toString())
      .toList();
  return values.isEmpty
      ? (variant['sku']?.toString() ??
            variant['variantId']?.toString() ??
            'Variant')
      : values.join(' / ');
}

Map<String, dynamic> _newVariantRow() => {
  'variantId': 'variant-${DateTime.now().microsecondsSinceEpoch}',
  'selected': true,
  'attributes': <String, dynamic>{},
  'offerAttributes': <String, dynamic>{},
};

class _SellerProductForm extends StatefulWidget {
  const _SellerProductForm({
    required this.session,
    required this.brands,
    required this.categories,
    required this.carriers,
    required this.units,
    required this.lookup,
    required this.barcode,
    required this.barcodeType,
    required this.initialCategoryId,
    this.offerOnly = false,
  });

  final AdminSession session;
  final List<Map<String, dynamic>> brands;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> carriers;
  final List<Map<String, dynamic>> units;
  final Map<String, dynamic> lookup;
  final String barcode;
  final String barcodeType;
  final String? initialCategoryId;

  /// Dedicated "Your offer" form: master product fields are never rendered or
  /// edited here; only category properties marked as offer fields are shown.
  final bool offerOnly;

  @override
  State<_SellerProductForm> createState() => _SellerProductFormState();
}

class _SellerProductFormState extends State<_SellerProductForm> {
  final _formKey = GlobalKey<FormState>();
  final String _uploadInstanceId =
      'seller-catalog-${DateTime.now().microsecondsSinceEpoch}';
  Map<String, dynamic> _lookup = {};
  List<Map<String, dynamic>> _fields = [];
  final Set<String> _perVariantFieldCodes = {};
  List<Map<String, dynamic>> _attributeSets = [];
  Map<String, dynamic> _productValues = {};
  List<Map<String, dynamic>> _editVariants = [];
  Map<String, dynamic> _offerValues = {};
  final Map<String, List<String>> _axisValues = {};
  final Map<String, Map<String, dynamic>> _variantOffers = {};
  final Set<String> _protectedVariantIds = {};
  List<Map<String, dynamic>> _newVariants = [];
  String? _categoryId;
  int _formStep = 0;
  bool _hasVariants = false;
  bool _schemaLoading = false;
  bool _saving = false;
  bool _requestingSharedEdit = false;
  String _editRequestStatus = '';
  String _editRequestNote = '';

  bool get _found => _lookup['found'] == true;
  Map<String, dynamic> get _product => asJsonMap(_lookup['product']);
  Map<String, dynamic> get _listing => asJsonMap(_lookup['listing']);
  List<Map<String, dynamic>> get _productVariants =>
      _product['variants'] is List
      ? (_product['variants'] as List).map(asJsonMap).toList()
      : <Map<String, dynamic>>[];
  List<dynamic> get _relationshipOptions {
    for (final field in _fields) {
      final code = _codeKey(field).toLowerCase();
      if (code == 'relationshiptype' || code == 'relationtype') {
        final options = field['options'] ?? field['values'] ?? field['choices'];
        return options is List ? options : const <dynamic>[];
      }
    }
    return const <dynamic>[];
  }

  List<Map<String, dynamic>> get _offerFields => _fields
      .where((field) => field['isOffer'] == true && !_isCoreField(field))
      .toList();
  List<Map<String, dynamic>> get _masterFields =>
      _fields.where(_isSharedProductField).toList();
  List<Map<String, dynamic>> get _candidateVariantAttributeFields => _fields
      .where(
        (field) =>
            !_isCoreField(field) &&
            field['isOffer'] != true &&
            field['isVariantAttribute'] == true &&
            field['isVariant'] != true &&
            !_isCodeField(field) &&
            (field['groupCode']?.toString().toLowerCase() ?? '') != 'inventory',
      )
      .toList();

  bool _isPerVariantSelectedField(Map<String, dynamic> field) {
    final groupCode = field['groupCode']?.toString().toLowerCase() ?? '';
    if (field['isVariant'] == true ||
        _isCodeField(field) ||
        groupCode == 'inventory') {
      return true;
    }
    return field['isVariantAttribute'] == true &&
        _perVariantFieldCodes.contains(_codeKey(field));
  }

  List<Map<String, dynamic>> get _newVariantFields => _hasVariants
      ? _fields
            .where(
              (field) =>
                  !_isCoreField(field) &&
                  field['isOffer'] != true &&
                  _isPerVariantSelectedField(field),
            )
            .toList()
      : <Map<String, dynamic>>[];

  void _toggleSellerVariantField(String code, bool perVariant) {
    setState(() {
      if (perVariant) {
        _perVariantFieldCodes.add(code);
        return;
      }
      _perVariantFieldCodes.remove(code);
      final first = _firstVariantAttributes();
      if (first == null) return;
      final value = first[code] ?? first[_formCode(code)];
      if (value != null) _productValues[code] = value;
    });
  }

  /// First variant row available for value promotion; new products use the
  /// generated rows, existing products use their saved master variants.
  Map<String, dynamic>? _firstVariantAttributes() {
    for (final row in _newVariants) {
      final attributes = asJsonMap(row['attributes']);
      if (attributes.isNotEmpty) return attributes;
    }
    for (final row in _editVariants) {
      final attributes = row['attributes'] is Map
          ? asJsonMap(row['attributes'])
          : row;
      if (attributes.isNotEmpty) return attributes;
    }
    return null;
  }

  /// Flagged attributes that are currently kept at product level.
  Set<String> _sharedCandidateCodesForWrite() =>
      _candidateVariantAttributeFields
          .map(_codeKey)
          .where((code) => !_perVariantFieldCodes.contains(code))
          .toSet();

  /// Default every flagged attribute to per-variant, then trust saved variant
  /// rows: a code absent from every row was saved as a shared product field.
  void _applyPerVariantSelection(List<Map<String, dynamic>> fields) {
    final candidates = fields.where(
      (field) =>
          !_isCoreField(field) &&
          field['isOffer'] != true &&
          field['isVariantAttribute'] == true &&
          field['isVariant'] != true &&
          !_isCodeField(field) &&
          (field['groupCode']?.toString().toLowerCase() ?? '') != 'inventory',
    );
    _perVariantFieldCodes
      ..clear()
      ..addAll(candidates.map(_codeKey));
    if (_editVariants.isEmpty) return;
    for (final code in List<String>.from(_perVariantFieldCodes)) {
      final formCode = _formCode(code);
      final used = _editVariants.any(
        (row) =>
            !_isEmptyPropertyValue(row[code]) ||
            !_isEmptyPropertyValue(row[formCode]),
      );
      if (!used) _perVariantFieldCodes.remove(code);
    }
  }

  List<Map<String, dynamic>> get _editVariantFields => _fields
      .where(
        (field) =>
            field['isOffer'] != true &&
            !_isCoreField(field) &&
            _isPerVariantSelectedField(field),
      )
      .toList();
  List<Map<String, dynamic>> get _variantAxes => _fields
      .where((field) => field['isVariant'] == true && field['isOffer'] != true)
      .toList();
  List<Map<String, dynamic>> get _rootOfferFields => _offerFields
      .where((field) => !_hasVariants || field['isVariantAttribute'] != true)
      .toList();
  List<Map<String, dynamic>> get _variantOfferFields => _hasVariants
      ? _offerFields
            .where((field) => field['isVariantAttribute'] == true)
            .toList()
      : <Map<String, dynamic>>[];

  bool _isSharedProductField(Map<String, dynamic> field) {
    final code = _codeKey(field).toLowerCase();
    if (field['isOffer'] == true ||
        code == 'relationshiptype' ||
        code == 'relationtype' ||
        _isCoreField(field) ||
        _isVariantGroupField(field)) {
      return false;
    }
    if (!_hasVariants) return true;
    return !_isPerVariantSelectedField(field) && !_isVariantGroupField(field);
  }

  List<Map<String, dynamic>> _sharedFieldsForSet(int index) => _fields
      .where(
        (field) =>
            field['_setIndex'] == index &&
            (_isSharedProductField(field) ||
                (_found &&
                    !_requestingSharedEdit &&
                    _isRelationshipTypeField(field))),
      )
      .toList();

  List<int> get _sharedSetIndices => widget.offerOnly
      ? const <int>[]
      : [
          for (var index = 0; index < _attributeSets.length; index++)
            if ((_found && !_requestingSharedEdit)
                ? !(_hasVariants &&
                      (_attributeSets[index]['code']?.toString().toLowerCase() ??
                              '') ==
                          'inventory')
                : _sharedFieldsForSet(index).isNotEmpty)
              index,
        ];

  List<List<Map<String, dynamic>>> get _sharedSetSteps => [
    for (final index in _sharedSetIndices) _sharedFieldsForSet(index),
  ];

  bool get _isWizardFlow => true;

  int get _offerStepIndex => _sharedSetSteps.length + (_hasVariants ? 1 : 0);

  int get _wizardStepCount {
    final count =
        _sharedSetSteps.length +
        (_hasVariants ? 1 : 0) +
        (_requestingSharedEdit ? 0 : 1);
    return count > 0 ? count : 1;
  }

  bool get _isVariantWizardStep =>
      _hasVariants && _formStep == _sharedSetSteps.length;

  bool get _isOfferWizardStep =>
      !_requestingSharedEdit && _formStep == _offerStepIndex;

  List<Map<String, dynamic>> get _currentSharedStepFields =>
      _formStep < _sharedSetSteps.length
      ? _sharedSetSteps[_formStep]
      : <Map<String, dynamic>>[];

  String get _currentWizardStepTitle {
    if (_formStep < _sharedSetSteps.length) {
      return _attributeSets[_sharedSetIndices[_formStep]]['title']
              ?.toString() ??
          'Product details';
    }
    if (_isVariantWizardStep) return 'Variants';
    return _requestingSharedEdit ? 'Review changes' : 'Your store offer';
  }

  @override
  void initState() {
    super.initState();
    _lookup = Map<String, dynamic>.from(widget.lookup);
    _categoryId = widget.initialCategoryId;
    if (_categoryId != null) _productValues['categoryId'] = _categoryId;
    final product = _product;
    final listing = _listing;
    _hasVariants = product['hasVariants'] == true;
    _editVariants = _productVariants
        .map((variant) => Map<String, dynamic>.from(variant))
        .toList();
    if (_found) {
      final editRequest = asJsonMap(_lookup['editRequest']);
      _editRequestStatus = editRequest['status']?.toString() ?? '';
      _editRequestNote = editRequest['reviewNote']?.toString() ?? '';
      if (_editRequestStatus.isEmpty) {
        _editRequestStatus = _lookup['reviewStatus']?.toString() ?? '';
      }
      if (_editRequestStatus.isEmpty) {
        _editRequestStatus = product['reviewStatus']?.toString() ?? '';
      }
      if (_editRequestNote.isEmpty) {
        _editRequestNote = _lookup['reviewNote']?.toString() ?? '';
      }
      if (_editRequestNote.isEmpty) {
        _editRequestNote = product['reviewNote']?.toString() ?? '';
      }
      final category = product['categoryId'];
      _categoryId = category is Map
          ? asJsonMap(category)['_id']?.toString()
          : category?.toString();
      _offerValues = Map<String, dynamic>.from(
        asJsonMap(listing['attributes']),
      );
      _offerValues.addAll({
        'price': listing['price']?.toString() ?? '',
        'quantity': listing['quantity']?.toString() ?? '',
        'sellerSku': listing['sellerSku']?.toString() ?? '',
      });
      final saved = <String, Map<String, dynamic>>{};
      if (listing['variants'] is List) {
        for (final raw in listing['variants'] as List) {
          final entry = asJsonMap(raw);
          saved[entry['variantId']?.toString() ?? ''] = entry;
        }
      }
      for (final variant in _productVariants) {
        final id =
            variant['variantId']?.toString() ??
            variant['_id']?.toString() ??
            variant['sku']?.toString() ??
            '';
        final value = saved[id] ?? const <String, dynamic>{};
        final hasSavedOffer = saved.containsKey(id);
        final reserved = asInt(value['reserved']);
        if (hasSavedOffer && value['isActive'] != false && reserved > 0) {
          _protectedVariantIds.add(id);
        }
        _variantOffers[id] = {
          'selected': hasSavedOffer ? value['isActive'] != false : false,
          'price': value['price']?.toString() ?? '',
          'quantity': value['quantity']?.toString() ?? '',
          'sku': value['sku']?.toString() ?? '',
          'attributes': {
            ...asJsonMap(value['attributes']),
            'price': value['price']?.toString() ?? '',
            'quantity': value['quantity']?.toString() ?? '',
            'sellerSku': value['sku']?.toString() ?? '',
          },
        };
      }
    }
    _loadSchema(_categoryId);
  }

  Future<void> _loadSchema(String? categoryId) async {
    if (categoryId == null || categoryId.isEmpty) {
      setState(() => _fields = []);
      return;
    }
    setState(() => _schemaLoading = true);
    try {
      final data = await widget.session.api.get(
        '/api/sellers/me/catalog/schema/${Uri.encodeComponent(categoryId)}',
      );
      final fields = _flattenSchema(data);
      final sets = data is List
          ? data.map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      sets.sort((left, right) {
        final order = (num.tryParse(left['sortOrder']?.toString() ?? '') ?? 0)
            .compareTo(num.tryParse(right['sortOrder']?.toString() ?? '') ?? 0);
        if (order != 0) return order;
        final leftId = left['id']?.toString() ?? left['_id']?.toString() ?? '';
        final rightId =
            right['id']?.toString() ?? right['_id']?.toString() ?? '';
        return leftId.compareTo(rightId);
      });
      if (mounted) {
        setState(() {
          _fields = fields;
          _attributeSets = sets;
          _formStep = 0;
          if (!_found) {
            for (final field in fields) {
              final key = field['formCode']?.toString() ?? '';
              if (key.isEmpty) continue;
              if (field['type']?.toString().toLowerCase() == 'category' &&
                  field['isRequired'] == true &&
                  (_productValues[key] == null ||
                      _productValues[key].toString().isEmpty)) {
                _productValues[key] = _categoryId;
              }
              if (_isCodeField(field) &&
                  key.toLowerCase() == 'value' &&
                  widget.barcode.isNotEmpty &&
                  (_productValues[key] == null ||
                      _productValues[key].toString().isEmpty)) {
                _productValues[key] = widget.barcode;
              }
              if (_isCodeField(field) &&
                  key.toLowerCase() == 'type' &&
                  widget.barcode.isNotEmpty &&
                  (_productValues[key] == null ||
                      _productValues[key].toString().isEmpty)) {
                _productValues[key] = widget.barcodeType;
              }
            }
          }
          if (_found) {
            final product = _product;
            final editRequest = asJsonMap(_lookup['editRequest']);
            final requestedChanges = asJsonMap(editRequest['changes']);
            final productAttributes = asJsonMap(product['attributes']);
            if (requestedChanges['variants'] is List) {
              _editVariants = (requestedChanges['variants'] as List)
                  .map(
                    (variant) => Map<String, dynamic>.from(asJsonMap(variant)),
                  )
                  .toList();
            } else {
              _editVariants = _productVariants
                  .map((variant) => Map<String, dynamic>.from(variant))
                  .toList();
            }
            // Saved variants decide which flagged attributes really vary;
            // everything else is product-level and stays shared.
            _applyPerVariantSelection(fields);
            final values = <String, dynamic>{};
            for (final field in fields) {
              if (field['isOffer'] == true ||
                  (_hasVariants && _isPerVariantSelectedField(field))) {
                continue;
              }
              final key = field['formCode']?.toString() ?? '';
              final code = field['code']?.toString() ?? '';
              if (key.isEmpty) continue;
              final proposed = requestedChanges.containsKey(key)
                  ? requestedChanges[key]
                  : requestedChanges[code];
              final current =
                  product[key] ?? product[code] ?? productAttributes[key];
              if (proposed != null) {
                values[key] = proposed;
              } else if (current != null) {
                values[key] = current;
              }
            }
            _productValues = values;
          }
          // New products start with every flagged attribute per-variant.
          _applyPerVariantSelection(fields);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _fields = []);
    } finally {
      if (mounted) setState(() => _schemaLoading = false);
    }
  }

  void _toggleVariants(bool enabled) {
    if (_found) return;
    if (!enabled && _newVariants.isNotEmpty) {
      _productValues.addAll(asJsonMap(_newVariants.first['attributes']));
      _offerValues.addAll(asJsonMap(_newVariants.first['offerAttributes']));
    }
    setState(() {
      _hasVariants = enabled;
      _formStep = 0;
      if (enabled) {
        for (final axis in _variantAxes) {
          final code = _codeKey(axis);
          final raw = _productValues[code];
          if (raw != null && raw.toString().isNotEmpty) {
            _axisValues[code] = raw is List
                ? raw.map((value) => value.toString()).toList()
                : [raw.toString()];
          }
        }
        _syncNewVariants();
      } else {
        _newVariants = [];
        _axisValues.clear();
      }
    });
  }

  List<Map<String, String>> _variantCombinations() {
    if (_variantAxes.isEmpty) return const [{}];
    var rows = <Map<String, String>>[{}];
    for (final axis in _variantAxes) {
      final code = _codeKey(axis);
      final values = _axisValues[code] ?? const <String>[];
      if (values.isEmpty) return const [];
      rows = [
        for (final row in rows)
          for (final value in values) {...row, code: value},
      ];
      if (rows.length > 100) return rows.take(100).toList();
    }
    return rows;
  }

  String _axisKey(Map<String, dynamic> values) => _variantAxes
      .map((axis) => values[_codeKey(axis)]?.toString() ?? '')
      .join('\u001f');

  void _syncNewVariants() {
    final previous = {
      for (final row in _newVariants)
        _axisKey(asJsonMap(row['attributes'])): row,
    };
    _newVariants = _variantCombinations().map((combination) {
      final old = previous[_axisKey(combination)];
      final row = old == null
          ? _newVariantRow()
          : Map<String, dynamic>.from(old);
      final attributes = {...asJsonMap(row['attributes']), ...combination};
      for (final field in _newVariantFields) {
        final code = _codeKey(field);
        if (attributes[code] == null && _productValues[code] != null) {
          attributes[code] = _productValues[code];
        }
      }
      row['attributes'] = attributes;
      final offer = asJsonMap(row['offerAttributes']);
      for (final field in _variantOfferFields) {
        final code = _codeKey(field);
        if (offer[code] == null && _offerValues[code] != null) {
          offer[code] = _offerValues[code];
        }
      }
      row['offerAttributes'] = offer;
      return row;
    }).toList();
  }

  void _copyFirstNewVariantDetails() {
    if (_newVariants.length < 2 || _newVariantFields.isEmpty) return;
    final first = asJsonMap(_newVariants.first['attributes']);
    setState(() {
      for (var index = 1; index < _newVariants.length; index++) {
        final attributes = Map<String, dynamic>.from(
          asJsonMap(_newVariants[index]['attributes']),
        );
        for (final field in _newVariantFields) {
          final code = _codeKey(field);
          if (first.containsKey(code)) attributes[code] = first[code];
        }
        _newVariants[index] = {
          ..._newVariants[index],
          'attributes': attributes,
        };
      }
    });
    _message(
      'Copied the first variant details to ${_newVariants.length - 1} variants.',
    );
  }

  void _copyFirstNewVariantOffer() {
    final selected = _newVariants
        .where((variant) => variant['selected'] != false)
        .toList();
    if (selected.length < 2 || _variantOfferFields.isEmpty) return;
    final first = asJsonMap(selected.first['offerAttributes']);
    setState(() {
      for (final variant in selected.skip(1)) {
        final index = _newVariants.indexOf(variant);
        if (index < 0) continue;
        final offer = Map<String, dynamic>.from(
          asJsonMap(variant['offerAttributes']),
        );
        for (final field in _variantOfferFields) {
          final code = _codeKey(field);
          if (first.containsKey(code)) offer[code] = first[code];
        }
        _newVariants[index] = {...variant, 'offerAttributes': offer};
      }
    });
    _message(
      'Copied the first variant offer to ${selected.length - 1} variants.',
    );
  }

  void _copyFirstExistingVariantOffer() {
    final selected = _productVariants
        .where(
          (variant) =>
              _variantOffers[_variantIdentity(variant)]?['selected'] == true,
        )
        .toList();
    if (selected.length < 2 || _variantOfferFields.isEmpty) return;
    final first = asJsonMap(
      _variantOffers[_variantIdentity(selected.first)]?['attributes'],
    );
    setState(() {
      for (final variant in selected.skip(1)) {
        final id = _variantIdentity(variant);
        final offer = _variantOffers[id] ?? const <String, dynamic>{};
        final attributes = Map<String, dynamic>.from(
          asJsonMap(offer['attributes']),
        );
        for (final field in _variantOfferFields) {
          final code = _codeKey(field);
          if (first.containsKey(code)) attributes[code] = first[code];
        }
        _variantOffers[id] = {...offer, 'attributes': attributes};
      }
    });
    _message(
      'Copied the first variant offer to ${selected.length - 1} variants.',
    );
  }

  Widget _variantAxisSelector(Map<String, dynamic> field) {
    final code = _codeKey(field);
    final values = _axisValues[code] ?? const <String>[];
    final options = field['options'] is List
        ? (field['options'] as List).map((value) => value.toString()).toList()
        : <String>[];
    if (options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          key: ValueKey('axis-$code'),
          initialValue: values.join(', '),
          decoration: InputDecoration(
            labelText: '${field['name'] ?? code} values',
            hintText: 'Separate values with commas',
          ),
          onChanged: (raw) => setState(() {
            _axisValues[code] = raw
                .split(',')
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toSet()
                .toList();
            _syncNewVariants();
          }),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${field['name'] ?? code}${field['isRequired'] == true ? ' *' : ''}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children: [
              for (final option in options)
                FilterChip(
                  label: Text(option),
                  selected: values.contains(option),
                  onSelected: (selected) => setState(() {
                    final next = values.toSet();
                    if (selected) {
                      next.add(option);
                    } else {
                      next.remove(option);
                    }
                    _axisValues[code] = next.toList();
                    _syncNewVariants();
                  }),
                ),
              for (final customValue in values.where(
                (value) => !options.contains(value),
              ))
                InputChip(
                  label: Text(customValue),
                  onDeleted: () => setState(() {
                    _axisValues[code] = values
                        .where((value) => value != customValue)
                        .toList();
                    _syncNewVariants();
                  }),
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add value'),
                onPressed: () => _addSellerAxisValue(
                  code,
                  field['name']?.toString() ?? code,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _addSellerAxisValue(String code, String label) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Add $label value'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Value'),
          onSubmitted: (text) => Navigator.of(dialogContext).pop(text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty || !mounted) return;
    setState(() {
      final next = List<String>.from(_axisValues[code] ?? const <String>[]);
      if (!next.contains(trimmed)) next.add(trimmed);
      _axisValues[code] = next;
      _syncNewVariants();
    });
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  List<String> _missingRequiredLabels(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> fields,
  ) => [
    for (final field in fields)
      if (field['isRequired'] == true &&
          _isEmptyPropertyValue(_attributeValue(values, _codeKey(field))))
        (field['name'] ?? _codeKey(field)).toString(),
  ];

  ({int total, int complete, List<String> missing}) _requiredProgress(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> fields,
  ) {
    final required = fields
        .where((field) => field['isRequired'] == true)
        .toList();
    final missing = _missingRequiredLabels(values, required);
    return (
      total: required.length,
      complete: required.length - missing.length,
      missing: missing,
    );
  }

  Widget _requiredProgressBanner({
    required String label,
    required int total,
    required int complete,
    required List<String> missing,
  }) {
    if (total <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$complete/$total $label',
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Missing: ${missing.take(4).join(', ')}'
                '${missing.length > 4 ? '…' : ''}',
                style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rootOfferProgressBanner() {
    final progress = _requiredProgress(_offerValues, _rootOfferFields);
    return _requiredProgressBanner(
      label: 'required offer fields',
      total: progress.total,
      complete: progress.complete,
      missing: progress.missing,
    );
  }

  void _advanceWizard() {
    if (!_validateWizardStep()) return;
    if (_formStep < _wizardStepCount - 1) {
      setState(() => _formStep++);
    }
  }

  bool _validateWizardStep() {
    if (!(_formKey.currentState?.validate() ?? true)) return false;
    if (_formStep < _sharedSetSteps.length) {
      if (_found && !_requestingSharedEdit) return true;
      final missing = _currentSharedStepFields.where((field) {
        if (field['isRequired'] != true) return false;
        final code = _codeKey(field);
        return _isEmptyPropertyValue(_attributeValue(_productValues, code));
      }).toList();
      if (missing.isNotEmpty) {
        _message(
          'Complete required fields: ${missing.map((field) => field['name'] ?? field['code']).join(', ')}.',
        );
        return false;
      }
      return true;
    }
    if (_isVariantWizardStep) {
      if (!_found) {
        final combinations = _variantCombinations();
        if (combinations.isEmpty) {
          _message('Choose at least one value for each variant option.');
          return false;
        }
        for (var index = 0; index < _newVariants.length; index++) {
          final attributes = asJsonMap(_newVariants[index]['attributes']);
          final missing = _newVariantFields.where((field) {
            if (field['isRequired'] != true) return false;
            return _isEmptyPropertyValue(
              _attributeValue(attributes, _codeKey(field)),
            );
          }).toList();
          if (missing.isNotEmpty) {
            _message(
              'Complete ${missing.first['name'] ?? missing.first['code']} for every variant.',
            );
            return false;
          }
        }
      } else if (!_requestingSharedEdit) {
        if (!_productVariants.any(
          (variant) =>
              _variantOffers[_variantIdentity(variant)]?['selected'] == true,
        )) {
          _message('Select at least one variant for your store offer.');
          return false;
        }
      } else {
        for (final variant in _editVariants) {
          final missing = _editVariantFields.where((field) {
            if (field['isRequired'] != true) return false;
            return _isEmptyPropertyValue(
              _attributeValue(variant, _codeKey(field)),
            );
          }).toList();
          if (missing.isNotEmpty) {
            _message(
              'Complete ${missing.first['name'] ?? missing.first['code']} for every variant.',
            );
            return false;
          }
        }
      }
      return true;
    }
    if (_isOfferWizardStep) {
      final missingRoot = _rootOfferFields.where((field) {
        if (field['isRequired'] != true) return false;
        return _isEmptyPropertyValue(
          _attributeValue(_offerValues, _codeKey(field)),
        );
      }).toList();
      if (missingRoot.isNotEmpty) {
        _message(
          'Complete required offer fields: ${missingRoot.map((field) => field['name'] ?? field['code']).join(', ')}.',
        );
        return false;
      }
      if (_hasVariants && !_found) {
        final selected = _newVariants.where(
          (variant) => variant['selected'] == true,
        );
        if (selected.isEmpty) {
          _message('Select at least one variant for your store offer.');
          return false;
        }
        for (final variant in selected) {
          final values = asJsonMap(variant['offerAttributes']);
          final missing = _variantOfferFields.where((field) {
            if (field['isRequired'] != true) return false;
            return _isEmptyPropertyValue(
              _attributeValue(values, _codeKey(field)),
            );
          }).toList();
          if (missing.isNotEmpty) {
            _message(
              'Complete ${missing.first['name'] ?? missing.first['code']} for every offered variant.',
            );
            return false;
          }
        }
      } else if (_hasVariants && _found) {
        final selected = _productVariants.where(
          (variant) =>
              _variantOffers[_variantIdentity(variant)]?['selected'] == true,
        );
        if (selected.isEmpty) {
          _message('Select at least one variant for your store offer.');
          return false;
        }
        for (final variant in selected) {
          final attributes = asJsonMap(
            _variantOffers[_variantIdentity(variant)]?['attributes'],
          );
          final missing = _variantOfferFields.where((field) {
            if (field['isRequired'] != true) return false;
            return _isEmptyPropertyValue(
              _attributeValue(attributes, _codeKey(field)),
            );
          }).toList();
          if (missing.isNotEmpty) {
            _message(
              'Complete ${missing.first['name'] ?? missing.first['code']} for every offered variant.',
            );
            return false;
          }
        }
      }
    }
    return true;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isWizardFlow && !_validateWizardStep()) return;
    if (_found &&
        _requestingSharedEdit &&
        _editRequestStatus == 'pending_review') {
      return;
    }
    if (_found && _lookup['canList'] == false) return;
    final rootPrice =
        double.tryParse(
          _attributeValue(_offerValues, 'price')?.toString() ?? '',
        ) ??
        0;
    final rootQuantity =
        int.tryParse(
          _attributeValue(_offerValues, 'quantity')?.toString() ?? '',
        ) ??
        -1;
    final hasConfiguredPrice = _offerFields.any(
      (field) => _codeKey(field).toLowerCase() == 'price',
    );
    final hasConfiguredQuantity = _offerFields.any(
      (field) => _codeKey(field).toLowerCase() == 'quantity',
    );
    if (!_requestingSharedEdit &&
        (!hasConfiguredPrice || !hasConfiguredQuantity)) {
      _message(
        'Configure price and stock as category properties with the isOffer flag before publishing a store offer.',
      );
      return;
    }
    if (!_found && !_requestingSharedEdit) {
      final name = _attributeValue(_productValues, 'name')?.toString().trim();
      final brandId = _scalarId(
        _attributeValue(_productValues, 'brand') ??
            _attributeValue(_productValues, 'brandId'),
      );
      if (name == null || name.isEmpty || brandId == null) {
        _message(
          'Complete the category-defined product name and brand fields.',
        );
        return;
      }
    }
    if (!_requestingSharedEdit &&
        !_hasVariants &&
        (rootPrice <= 0 || rootQuantity < 0)) {
      _message(
        'Enter a positive offer price and a non-negative whole-number stock quantity.',
      );
      return;
    }
    if (!_requestingSharedEdit && _hasVariants) {
      final selectedOfferRows = _found
          ? _variantOffers.entries
                .where((entry) => entry.value['selected'] == true)
                .map((entry) => asJsonMap(entry.value['attributes']))
                .toList()
          : _newVariants
                .where((variant) => variant['selected'] == true)
                .map((variant) => asJsonMap(variant['offerAttributes']))
                .toList();
      if (selectedOfferRows.isEmpty) {
        _message('Select at least one variant for your store offer.');
        return;
      }
      for (final raw in selectedOfferRows) {
        final merged = {..._offerValues, ...raw};
        final price = double.tryParse(merged['price']?.toString() ?? '') ?? 0;
        final quantity =
            int.tryParse(merged['quantity']?.toString() ?? '') ?? -1;
        if (price <= 0 || quantity < 0) {
          _message(
            'Each selected variant needs a positive price and valid stock quantity.',
          );
          return;
        }
      }
    }
    setState(() => _saving = true);
    try {
      final productCodeFields = _fields.where(_isCodeField).toList();
      final rootProductCode = _codePair(productCodeFields, _productValues);
      final rootSellerSku =
          _attributeValue(_offerValues, 'sellerSku')?.toString().trim() ?? '';
      if (_found && _requestingSharedEdit) {
        final sharedCandidateCodes = _sharedCandidateCodesForWrite();
        final variants = _hasVariants
            ? _editVariants.map((variant) {
                final next = Map<String, dynamic>.from(variant);
                for (final code in sharedCandidateCodes) {
                  next.remove(code);
                  next.remove(_formCode(code));
                }
                return next;
              }).toList()
            : null;
        final changes = <String, dynamic>{
          'hasVariants': _hasVariants,
          if (_hasVariants) 'variants': variants,
          if (!_hasVariants && rootProductCode.isNotEmpty)
            'productCode': rootProductCode,
          ..._productValues,
        };
        final productId = _product['_id']?.toString() ?? '';
        if (_lookup['createdByCurrentStore'] == true) {
          // Products introduced by this store: saving the shared fields sends
          // the product back to the admin review queue through the seller
          // catalog-product endpoint.
          await widget.session.api.patch(
            '/api/sellers/me/catalog-products/${Uri.encodeComponent(productId)}',
            body: {...changes, 'categoryId': _categoryId},
          );
        } else {
          await widget.session.api.post(
            '/api/sellers/me/catalog/products/${Uri.encodeComponent(productId)}/edit-request',
            body: {'changes': changes},
          );
        }
      } else if (_found) {
        final variants = _hasVariants
            ? _variantOffers.entries
                  .where((entry) => entry.value['selected'] == true)
                  .map((entry) {
                    final attributes = asJsonMap(entry.value['attributes']);
                    final merged = {..._offerValues, ...attributes};
                    return {
                      'variantId': entry.key,
                      'price':
                          double.tryParse(merged['price']?.toString() ?? '') ??
                          0,
                      'quantity':
                          int.tryParse(merged['quantity']?.toString() ?? '') ??
                          0,
                      'sku': merged['sellerSku'] ?? '',
                      'attributes': _offerValuesWithoutCore(attributes),
                    };
                  })
                  .toList()
            : null;
        await widget.session.api.post(
          '/api/sellers/me/listings',
          body: {
            'productId': _product['_id']?.toString(),
            'price': rootPrice,
            'quantity': rootQuantity,
            'sellerSku': rootSellerSku,
            'attributes': _offerValuesWithoutCore(_offerValues),
            'variants': ?variants,
          },
        );
      } else {
        final sharedCandidateCodes = _sharedCandidateCodesForWrite();
        final variants = _hasVariants
            ? _newVariants.map((variant) {
                final attributes = Map<String, dynamic>.from(
                  asJsonMap(variant['attributes']),
                );
                for (final code in sharedCandidateCodes) {
                  attributes.remove(code);
                }
                final productCode = _codePair(productCodeFields, attributes);
                return {
                  'variantId': variant['variantId'],
                  'attributes': attributes,
                  if (productCode.isNotEmpty) 'productCode': productCode,
                };
              }).toList()
            : null;
        final variantOffers = _hasVariants
            ? _newVariants.where((variant) => variant['selected'] == true).map((
                variant,
              ) {
                final values = asJsonMap(variant['offerAttributes']);
                final merged = {..._offerValues, ...values};
                return {
                  'variantId': variant['variantId'],
                  'price':
                      double.tryParse(merged['price']?.toString() ?? '') ?? 0,
                  'quantity':
                      int.tryParse(merged['quantity']?.toString() ?? '') ?? 0,
                  'sellerSku': merged['sellerSku']?.toString().trim() ?? '',
                  'attributes': _offerValuesWithoutCore(values),
                };
              }).toList()
            : null;
        final name =
            _attributeValue(_productValues, 'name')?.toString().trim() ?? '';
        final brandId = _scalarId(
          _attributeValue(_productValues, 'brand') ??
              _attributeValue(_productValues, 'brandId'),
        );
        final imagesValue = _attributeValue(_productValues, 'images');
        await widget.session.api.post(
          '/api/sellers/me/catalog-products',
          body: {
            if (!_hasVariants && rootProductCode.isNotEmpty)
              'productCode': rootProductCode,
            'name': name,
            'description': _attributeValue(_productValues, 'description') ?? '',
            'shortDescription':
                _attributeValue(_productValues, 'shortDescription') ?? '',
            'brandId': brandId,
            'categoryId': _categoryId,
            'images': imagesValue is List ? imagesValue : const <String>[],
            'hasVariants': _hasVariants,
            'productAttributes': _productValues,
            'variants': variants,
            'variantOffers': variantOffers,
            'offerAttributes': _offerValuesWithoutCore(_offerValues),
            if (!_hasVariants) 'price': rootPrice,
            if (!_hasVariants) 'quantity': rootQuantity,
            if (!_hasVariants) 'sellerSku': rootSellerSku,
          },
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _found && _requestingSharedEdit
                  ? (_lookup['createdByCurrentStore'] == true
                        ? 'Product details sent to the admin for review.'
                        : 'Product edit request sent to the admin.')
                  : _found
                  ? 'Your store offer was saved.'
                  : 'Product and store offer created.',
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } on ApiException catch (exception) {
      final match = asJsonMap(exception.data);
      if (!_found && match['product'] is Map) {
        _applyMatch(match);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(exception.message)));
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _applyMatch(Map<String, dynamic> match) {
    setState(() {
      _lookup = {
        'found': true,
        'product': match['product'],
        'listing': match['listing'],
        'alreadyListed': match['alreadyListed'] == true,
        'createdByCurrentStore': match['createdByCurrentStore'] == true,
        'editRequest': match['editRequest'],
        'canList':
            match['canList'] ??
            asJsonMap(match['product'])['status'] == 'active',
      };
      _formStep = 0;
      _hasVariants = asJsonMap(match['product'])['hasVariants'] == true;
      _offerValues = Map<String, dynamic>.from(
        asJsonMap(asJsonMap(match['listing'])['attributes']),
      );
      _offerValues.addAll({
        'price': asJsonMap(match['listing'])['price']?.toString() ?? '',
        'quantity': asJsonMap(match['listing'])['quantity']?.toString() ?? '',
        'sellerSku': asJsonMap(match['listing'])['sellerSku']?.toString() ?? '',
      });
      _variantOffers.clear();
      _protectedVariantIds.clear();
      final listing = asJsonMap(match['listing']);
      final saved = <String, Map<String, dynamic>>{};
      if (listing['variants'] is List) {
        for (final raw in listing['variants'] as List) {
          final item = asJsonMap(raw);
          saved[item['variantId']?.toString() ?? ''] = item;
        }
      }
      for (final variant
          in asJsonMap(match['product'])['variants'] as List? ?? const []) {
        final row = asJsonMap(variant);
        final id =
            row['variantId']?.toString() ??
            row['_id']?.toString() ??
            row['sku']?.toString() ??
            '';
        final item = saved[id] ?? const <String, dynamic>{};
        final hasSavedOffer = saved.containsKey(id);
        final reserved = asInt(item['reserved']);
        if (hasSavedOffer && item['isActive'] != false && reserved > 0) {
          _protectedVariantIds.add(id);
        }
        _variantOffers[id] = {
          'selected': hasSavedOffer ? item['isActive'] != false : false,
          'price': item['price']?.toString() ?? '',
          'quantity': item['quantity']?.toString() ?? '',
          'sku': item['sku']?.toString() ?? '',
          'attributes': {
            ...asJsonMap(item['attributes']),
            'price': item['price']?.toString() ?? '',
            'quantity': item['quantity']?.toString() ?? '',
            'sellerSku': item['sku']?.toString() ?? '',
          },
        };
      }
      final product = asJsonMap(match['product']);
      final category = product['categoryId'];
      _categoryId = category is Map
          ? asJsonMap(category)['_id']?.toString()
          : category?.toString();
      _offerValues.addAll({
        'price': listing['price']?.toString() ?? '',
        'quantity': listing['quantity']?.toString() ?? '',
        'sellerSku': listing['sellerSku']?.toString() ?? '',
      });
    });
    _loadSchema(_categoryId);
  }

  Future<void> _openSellerProductEditor(CatalogProductFormMode mode) async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (_) => CatalogProductFormScreen(
          session: widget.session,
          product: _product,
          mode: mode,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null && result != false) {
      // The shared product changed (or a correction was submitted); return to
      // the catalog so it reloads fresh product state.
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = !_found || _lookup['canList'] != false;
    final hasVariantConfig =
        _variantAxes.isNotEmpty ||
        _candidateVariantAttributeFields.isNotEmpty ||
        _newVariantFields.isNotEmpty ||
        _variantOfferFields.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.offerOnly
              ? 'Your offer'
              : _requestingSharedEdit
              ? 'Suggest product correction'
              : _found
              ? 'Product & store offer'
              : 'New product & offer',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
          children: [
            Text(
              widget.offerOnly
                  ? 'Product details come from the shared catalog product. This form only manages the category properties marked as your store offer fields.'
                  : _requestingSharedEdit
                  ? 'Suggest changes to the category-defined shared product details for admin review.'
                  : _found
                  ? 'Shared product information comes from its category. Your store manages fields marked as seller offers.'
                  : 'Choose the category-defined product details and complete fields marked as your store offer.',
              style: TextStyle(color: Colors.blueGrey.shade600, height: 1.4),
            ),
            if (widget.offerOnly) ...[
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(
                    _product['name']?.toString() ?? 'Catalog product',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    [
                      asJsonMap(_product['brand'])['name']?.toString(),
                      asJsonMap(_product['categoryId'])['name']?.toString(),
                      if (_lookup['reviewStatus'] == 'pending_review')
                        'Awaiting admin approval',
                      if (_lookup['reviewStatus'] == 'changes_requested')
                        'Changes requested',
                    ].whereType<String>().where((part) => part.isNotEmpty).join(' · '),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_isWizardFlow) ...[
              _wizardProgressCard(),
              const SizedBox(height: 8),
            ],
            if (_found) ...[
              if (widget.offerOnly) ...[
                if (_lookup['createdByCurrentStore'] != true)
                  OutlinedButton.icon(
                    onPressed: _editRequestStatus == 'pending_review'
                        ? null
                        : () => _openSellerProductEditor(
                            CatalogProductFormMode.sellerEditRequest,
                          ),
                    icon: const Icon(Icons.edit_note_rounded),
                    label: Text(
                      _editRequestStatus == 'pending_review'
                          ? 'Edit request pending admin review'
                          : _editRequestStatus == 'changes_requested'
                          ? 'Revise your edit request'
                          : 'Suggest a product edit',
                    ),
                  ),
                if (_lookup['createdByCurrentStore'] == true &&
                    (_lookup['canEditProduct'] == true ||
                        _editRequestStatus == 'changes_requested'))
                  OutlinedButton.icon(
                    onPressed: () => _openSellerProductEditor(
                      CatalogProductFormMode.sellerEditOwn,
                    ),
                    icon: const Icon(Icons.edit_note_rounded),
                    label: const Text('Update product details'),
                  ),
              ] else ...[
                if (!_requestingSharedEdit &&
                    _lookup['createdByCurrentStore'] != true)
                  OutlinedButton.icon(
                    onPressed: _editRequestStatus == 'pending_review'
                        ? null
                        : () => setState(() {
                            _requestingSharedEdit = true;
                            _formStep = 0;
                          }),
                    icon: const Icon(Icons.edit_note_rounded),
                    label: Text(
                      _editRequestStatus == 'pending_review'
                          ? 'Edit request pending admin review'
                          : _editRequestStatus == 'changes_requested'
                          ? 'Revise your edit request'
                          : 'Suggest a product edit',
                    ),
                  ),
                if (!_requestingSharedEdit &&
                    _lookup['createdByCurrentStore'] == true &&
                    (_lookup['canEditProduct'] == true ||
                        _editRequestStatus == 'changes_requested'))
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _requestingSharedEdit = true;
                      _formStep = 0;
                    }),
                    icon: const Icon(Icons.edit_note_rounded),
                    label: const Text('Update product details'),
                  ),
              ],
              if (!widget.offerOnly && _requestingSharedEdit) ...[
                if (_editRequestStatus == 'pending_review')
                  const Card(
                    color: Color(0xFFEAF3FF),
                    child: ListTile(
                      leading: Icon(Icons.schedule_rounded),
                      title: Text('Request awaiting review'),
                      subtitle: Text(
                        'You can submit a revision if the admin requests changes.',
                      ),
                    ),
                  ),
                if (_editRequestStatus == 'changes_requested' &&
                    _editRequestNote.isNotEmpty)
                  Card(
                    color: const Color(0xFFFFF5D9),
                    child: ListTile(
                      leading: const Icon(Icons.edit_note_rounded),
                      title: const Text('Admin requested changes'),
                      subtitle: Text(_editRequestNote),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _requestingSharedEdit = false;
                    _formStep = 0;
                  }),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Back to store offer'),
                ),
                if (_schemaLoading)
                  const LinearProgressIndicator()
                else if (_formStep < _sharedSetSteps.length)
                  _categorySetStep(
                    title: _currentWizardStepTitle,
                    fields: _currentSharedStepFields,
                    values: _productValues,
                    onChanged: (key, value) =>
                        setState(() => _productValues[key] = value),
                  )
                else if (_isVariantWizardStep)
                  _editVariantsStep()
                else if (_masterFields.isEmpty && _editVariantFields.isEmpty)
                  const EmptyState(
                    icon: Icons.tune_rounded,
                    title: 'No editable shared properties',
                    message: 'There are no category-defined shared fields to suggest for this product.',
                  ),
              ] else if (_schemaLoading)
                const LinearProgressIndicator()
              else if (_formStep < _sharedSetSteps.length)
                _categoryReadOnlySetStep(fields: _currentSharedStepFields)
              else if (_isVariantWizardStep)
                _existingVariantSelectionStep()
              else if (_isOfferWizardStep) ...[
                if (_rootOfferFields.isNotEmpty) ...[
                  _rootOfferProgressBanner(),
                  _categoryPropertyGroups(
                    title: 'Your store offer details',
                    fields: _rootOfferFields,
                    values: _offerValues,
                    onChanged: (key, value) =>
                        setState(() => _offerValues[key] = value),
                    instanceKey: 'root-offer',
                  ),
                ],
                if (_hasVariants) _existingVariantOffersSection(),
                if (_offerFields.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline_rounded),
                      title: Text('No seller offer fields configured'),
                      subtitle: Text(
                        'Configure price and stock as category properties with the isOffer flag before sellers can publish this product.',
                      ),
                    ),
                  ),
              ],
              if (!active)
                const Card(
                  color: Color(0xFFFFF5D9),
                  child: ListTile(
                    leading: Icon(Icons.info_outline_rounded),
                    title: Text('This catalog product is inactive.'),
                    subtitle: Text('It cannot be listed right now.'),
                  ),
                ),
            ] else ...[
              if (_selectedCategoryName != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.category_outlined),
                  title: const Text('Selected category'),
                  subtitle: Text(_selectedCategoryName!),
                ),
              if (hasVariantConfig)
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  value: _hasVariants,
                  onChanged: _toggleVariants,
                  title: const Text('This product has variants'),
                  subtitle: const Text(
                    'Variant options and fields follow this category’s property flags.',
                  ),
                ),
              if (_schemaLoading)
                const LinearProgressIndicator()
              else if (_formStep < _sharedSetSteps.length)
                _categorySetStep(
                  title: _currentWizardStepTitle,
                  fields: _currentSharedStepFields,
                  values: _productValues,
                  onChanged: (key, value) =>
                      setState(() => _productValues[key] = value),
                )
              else if (_isVariantWizardStep)
                _newVariantsSection()
              else if (_isOfferWizardStep) ...[
                if (_rootOfferFields.isNotEmpty) ...[
                  _rootOfferProgressBanner(),
                  _categoryPropertyGroups(
                    title: 'Your store offer details',
                    fields: _rootOfferFields,
                    values: _offerValues,
                    onChanged: (key, value) =>
                        setState(() => _offerValues[key] = value),
                    instanceKey: 'root-offer',
                  ),
                ],
                if (_hasVariants && _variantOfferFields.isNotEmpty)
                  _newVariantOffersSection(),
                if (_offerFields.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline_rounded),
                      title: Text('No seller offer fields configured'),
                      subtitle: Text(
                        'Configure price and stock as category properties with the isOffer flag before sellers can publish this product.',
                      ),
                    ),
                  ),
              ],
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 8, 18, 14),
        child: _buildFormActions(active),
      ),
    );
  }

  Widget _wizardProgressCard() {
    final progress = (_formStep + 1) / _wizardStepCount;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _currentWizardStepTitle,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  'Step ${_formStep + 1} of $_wizardStepCount',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: progress),
          ],
        ),
      ),
    );
  }

  Widget _categorySetStep({
    required String title,
    required List<Map<String, dynamic>> fields,
    required Map<String, dynamic> values,
    required void Function(String, dynamic) onChanged,
  }) {
    final setIndex = _sharedSetIndices[_formStep];
    final set = setIndex < _attributeSets.length
        ? _attributeSets[setIndex]
        : <String, dynamic>{};
    final groups = set['groups'] is List
        ? (set['groups'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final requiredFields = fields
        .where((field) => field['isRequired'] == true)
        .toList();
    final missingRequired = requiredFields
        .where(
          (field) =>
              _isEmptyPropertyValue(_attributeValue(values, _codeKey(field))),
        )
        .toList();
    final filledRequired = requiredFields.length - missingRequired.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hasVariants)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Variant-specific fields are collected in the Variants step.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (requiredFields.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: filledRequired / requiredFields.length,
                          minHeight: 6,
                          backgroundColor: Colors.blueGrey.withValues(
                            alpha: 0.12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '$filledRequired/${requiredFields.length} required',
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                if (missingRequired.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Missing: ${missingRequired.take(4).map((field) => field['name'] ?? _codeKey(field)).join(', ')}'
                      '${missingRequired.length > 4 ? '…' : ''}',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        for (final group in groups)
          _renderCategoryGroup(
            group,
            setIndex: setIndex,
            setTitle: title,
            allowedFields: fields,
            values: values,
            onChanged: onChanged,
            instanceKey: 'product-set-$setIndex',
          ),
        if (fields.isEmpty)
          const EmptyState(
            icon: Icons.checklist_rounded,
            title: 'No shared fields in this step',
            message: 'This set contains only variant or store offer fields.',
          ),
      ],
    );
  }

  Widget _categoryReadOnlySetStep({
    required List<Map<String, dynamic>> fields,
  }) {
    final setIndex = _sharedSetIndices[_formStep];
    final set = _attributeSets[setIndex];
    final groups = set['groups'] is List
        ? (set['groups'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final values = {
      ...asJsonMap(_product['attributes']),
      ...asJsonMap(_product['productAttributes']),
      ..._product,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups)
          _renderReadOnlyCategoryGroup(
            group,
            setIndex: setIndex,
            allowedFields: fields,
            values: values,
            instanceKey: 'shared-product-$setIndex',
          ),
        if (fields.isEmpty)
          const EmptyState(
            icon: Icons.checklist_rounded,
            title: 'No shared fields in this step',
            message: 'This category step has no shared fields to review. Your store offer fields are available in the offer step.',
          ),
      ],
    );
  }

  Widget _renderReadOnlyCategoryGroup(
    Map<String, dynamic> rawGroup, {
    required int setIndex,
    required List<Map<String, dynamic>> allowedFields,
    required Map<String, dynamic> values,
    required String instanceKey,
  }) {
    final groupCode = rawGroup['code']?.toString() ?? '';
    final fields = rawGroup['attributes'] is List
        ? (rawGroup['attributes'] as List)
              .map((raw) {
                final field = asJsonMap(raw);
                return {
                  ...field,
                  'groupCode': groupCode,
                  'formCode': _formCode(field['code']?.toString() ?? ''),
                  '_setIndex': setIndex,
                };
              })
              .where(
                (candidate) => allowedFields.any(
                  (allowed) =>
                      allowed['groupCode'] == candidate['groupCode'] &&
                      _codeKey(allowed) == _codeKey(candidate),
                ),
              )
              .toList()
        : <Map<String, dynamic>>[];
    final childGroups = rawGroup['children'] is List
        ? (rawGroup['children'] as List)
              .map(asJsonMap)
              .where(
                (child) => _categoryGroupHasAllowedFields(
                  child,
                  setIndex: setIndex,
                  allowedFields: allowedFields,
                ),
              )
              .toList()
        : <Map<String, dynamic>>[];
    if (fields.isEmpty && childGroups.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              rawGroup['name']?.toString() ?? 'Product details',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if ((rawGroup['description']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  rawGroup['description'].toString(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            for (final field in fields)
              _InfoLine(
                label: field['name']?.toString() ?? _codeKey(field),
                value: _formatPropertyValue(
                  _readOnlyPropertyValue(values, field),
                  field: field,
                ),
              ),
            for (final child in childGroups)
              _renderReadOnlyCategoryGroup(
                child,
                setIndex: setIndex,
                allowedFields: allowedFields,
                values: values,
                instanceKey: instanceKey,
              ),
          ],
        ),
      ),
    );
  }

  dynamic _readOnlyPropertyValue(
    Map<String, dynamic> values,
    Map<String, dynamic> field,
  ) {
    final code = _codeKey(field);
    if (_isCodeField(field)) {
      final codePair = asJsonMap(values['productCode']);
      if (codePair[code] != null) return codePair[code];
    }
    return values[code] ?? values[field['code']?.toString()];
  }

  String _formatPropertyValue(dynamic value, {Map<String, dynamic>? field}) {
    if (value == null || value == '') return '—';
    if (value is List) {
      return value
          .map((item) => _formatPropertyValue(item, field: field))
          .join(', ');
    }
    if (value is Map) {
      final map = asJsonMap(value);
      final name = map['name'] ?? map['label'];
      if (name != null) return name.toString();
      if (map.containsKey('value')) {
        final reference = _resolvePropertyReference(map['value'], field);
        if (reference != null) return reference;
        final raw = map['value']?.toString() ?? '';
        final unit = map['unit']?.toString() ?? '';
        return unit.isEmpty ? raw : '$raw $unit';
      }
      final reference = _resolvePropertyReference(map, field);
      if (reference != null) return reference;
      return map.values
          .map((item) => _formatPropertyValue(item, field: field))
          .join(' · ');
    }
    final reference = _resolvePropertyReference(value, field);
    if (reference != null) return reference;
    return value.toString();
  }

  String? _resolvePropertyReference(
    dynamic value,
    Map<String, dynamic>? field,
  ) {
    if (field == null) return null;
    final code = _codeKey(field).toLowerCase();
    final type = field['type']?.toString().toLowerCase() ?? '';
    final options = switch (code) {
      'brand' || 'brandid' => widget.brands,
      'carrier' || 'carrierid' => widget.carriers,
      _ when type == 'category' || code == 'category' || code == 'categoryid' =>
        widget.categories,
      _ => const <Map<String, dynamic>>[],
    };
    if (options.isEmpty) return null;
    final id = _scalarId(value);
    if (id == null || id.isEmpty) return null;
    for (final option in options) {
      final optionId =
          option['_id']?.toString() ?? option['id']?.toString() ?? '';
      if (optionId == id) {
        return option['name']?.toString() ?? option['label']?.toString();
      }
    }
    return null;
  }

  Widget _categoryPropertyGroups({
    required String title,
    required List<Map<String, dynamic>> fields,
    required Map<String, dynamic> values,
    required void Function(String, dynamic) onChanged,
    required String instanceKey,
  }) {
    final groups = <Widget>[];
    for (var setIndex = 0; setIndex < _attributeSets.length; setIndex++) {
      final setFields = fields
          .where((field) => field['_setIndex'] == setIndex)
          .toList();
      if (setFields.isEmpty) continue;
      final set = _attributeSets[setIndex];
      final roots = set['groups'] is List
          ? (set['groups'] as List).map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      for (final group in roots) {
        groups.add(
          _renderCategoryGroup(
            group,
            setIndex: setIndex,
            setTitle: set['title']?.toString() ?? 'Product details',
            allowedFields: setFields,
            values: values,
            onChanged: onChanged,
            instanceKey: instanceKey,
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        ...groups,
      ],
    );
  }

  Widget _renderCategoryGroup(
    Map<String, dynamic> rawGroup, {
    required int setIndex,
    required String setTitle,
    required List<Map<String, dynamic>> allowedFields,
    required Map<String, dynamic> values,
    required void Function(String, dynamic) onChanged,
    required String instanceKey,
  }) {
    final groupCode = rawGroup['code']?.toString() ?? '';
    final groupFields = rawGroup['attributes'] is List
        ? (rawGroup['attributes'] as List)
              .map((raw) {
                final field = asJsonMap(raw);
                return {
                  ...field,
                  'groupCode': groupCode,
                  'formCode': _formCode(field['code']?.toString() ?? ''),
                  '_setIndex': setIndex,
                  '_setTitle': setTitle,
                };
              })
              .where(
                (candidate) => allowedFields.any(
                  (allowed) =>
                      allowed['_setIndex'] == candidate['_setIndex'] &&
                      allowed['groupCode'] == candidate['groupCode'] &&
                      _codeKey(allowed) == _codeKey(candidate),
                ),
              )
              .toList()
        : <Map<String, dynamic>>[];
    final childGroups = rawGroup['children'] is List
        ? (rawGroup['children'] as List)
              .map(asJsonMap)
              .where(
                (child) => _categoryGroupHasAllowedFields(
                  child,
                  setIndex: setIndex,
                  allowedFields: allowedFields,
                ),
              )
              .toList()
        : <Map<String, dynamic>>[];
    final children = childGroups
        .map(
          (child) => _renderCategoryGroup(
            child,
            setIndex: setIndex,
            setTitle: setTitle,
            allowedFields: allowedFields,
            values: values,
            onChanged: onChanged,
            instanceKey: instanceKey,
          ),
        )
        .toList();
    if (groupFields.isEmpty && children.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      key: ValueKey(
        '$instanceKey-$setIndex-$groupCode-${rawGroup['name'] ?? ''}',
      ),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              rawGroup['name']?.toString() ?? 'Product details',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if ((rawGroup['description']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  rawGroup['description'].toString(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            for (final field in groupFields) ...[
              CategoryFieldInput(
                key: ValueKey(
                  '$instanceKey-$setIndex-$groupCode-${_codeKey(field)}',
                ),
                session: widget.session,
                field: {...field, 'code': _codeKey(field)},
                value: values[_codeKey(field)],
                brands: widget.brands,
                carriers: widget.carriers,
                categories: widget.categories,
                units: widget.units,
                instanceId: _uploadInstanceId,
                relationshipOptions: _relationshipOptions,
                sellerMode: true,
                onChanged: (value) => onChanged(_codeKey(field), value),
              ),
              const SizedBox(height: 10),
            ],
            ...children,
          ],
        ),
      ),
    );
  }

  bool _categoryGroupHasAllowedFields(
    Map<String, dynamic> group, {
    required int setIndex,
    required List<Map<String, dynamic>> allowedFields,
  }) {
    final groupCode = group['code']?.toString() ?? '';
    final rawFields = group['attributes'] is List
        ? (group['attributes'] as List).map(asJsonMap)
        : const <Map<String, dynamic>>[];
    for (final field in rawFields) {
      final code = _formCode(field['code']?.toString() ?? '');
      if (allowedFields.any(
        (allowed) =>
            allowed['_setIndex'] == setIndex &&
            allowed['groupCode'] == groupCode &&
            _codeKey(allowed) == code,
      )) {
        return true;
      }
    }
    final children = group['children'];
    if (children is List) {
      for (final child in children) {
        if (_categoryGroupHasAllowedFields(
          asJsonMap(child),
          setIndex: setIndex,
          allowedFields: allowedFields,
        )) {
          return true;
        }
      }
    }
    return false;
  }

  Widget _editVariantsStep() {
    var totalChecks = 0;
    final missingAll = <String>[];
    for (final variant in _editVariants) {
      final progress = _requiredProgress(variant, _editVariantFields);
      totalChecks += progress.total;
      missingAll.addAll(progress.missing);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Master variants',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        _requiredProgressBanner(
          label: 'required variant fields',
          total: totalChecks,
          complete: totalChecks - missingAll.length,
          missing: missingAll,
        ),
        ?_perVariantSelectorCard(
          marginTop: 8,
          enabled: _editRequestStatus != 'pending_review',
        ),
        for (var index = 0; index < _editVariants.length; index++)
          Card(
            margin: const EdgeInsets.only(top: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _variantLabel(_editVariants[index]),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (_editVariantFields.isNotEmpty)
                    _categoryPropertyGroups(
                      title: 'Shared variant details',
                      fields: _editVariantFields,
                      values: _editVariants[index],
                      onChanged: (key, value) => setState(() {
                        _editVariants[index] = {
                          ..._editVariants[index],
                          key: value,
                        };
                      }),
                      instanceKey:
                          'edit-variant-${_editVariants[index]['variantId'] ?? index}',
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _variantIdentity(Map<String, dynamic> variant) =>
      variant['variantId']?.toString() ??
      variant['_id']?.toString() ??
      variant['sku']?.toString() ??
      '';

  Widget _existingVariantSelectionStep() {
    if (_productVariants.isEmpty) {
      return const EmptyState(
        icon: Icons.view_module_outlined,
        title: 'No master variants',
        message: 'This product has no variants available to offer.',
      );
    }
    final selectedCount = _productVariants
        .where(
          (variant) =>
              _variantOffers[_variantIdentity(variant)]?['selected'] == true,
        )
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Choose which variants your store will offer.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '$selectedCount/${_productVariants.length} variants selected',
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (var index = 0; index < _productVariants.length; index++)
          Builder(
            builder: (context) {
              final variant = _productVariants[index];
              final id = _variantIdentity(variant);
              final offer = _variantOffers[id] ?? const <String, dynamic>{};
              final selected = offer['selected'] == true;
              final protected = _protectedVariantIds.contains(id);
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _variantLabel(variant),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (variant['productCode'] is Map)
                        Text(
                          'Code ${asJsonMap(variant['productCode'])['value'] ?? ''}',
                          style: TextStyle(
                            color: Colors.blueGrey.shade600,
                            fontSize: 11,
                          ),
                        ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: selected,
                        onChanged: protected
                            ? null
                            : (next) => setState(() {
                                _variantOffers[id] = {
                                  ...offer,
                                  'selected': next == true,
                                };
                              }),
                        title: const Text('Offer this variant'),
                        subtitle: protected
                            ? const Text(
                                'This variant has open orders and must remain offered.',
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _existingVariantOffersSection() {
    final selected = _productVariants.where((variant) {
      return _variantOffers[_variantIdentity(variant)]?['selected'] == true;
    }).toList();
    var totalChecks = 0;
    final missingAll = <String>[];
    for (final variant in selected) {
      final attributes = asJsonMap(
        _variantOffers[_variantIdentity(variant)]?['attributes'],
      );
      final progress = _requiredProgress(attributes, _variantOfferFields);
      totalChecks += progress.total;
      missingAll.addAll(progress.missing);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(
            'Your offer for each selected variant',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        _requiredProgressBanner(
          label: 'required variant offer fields',
          total: totalChecks,
          complete: totalChecks - missingAll.length,
          missing: missingAll,
        ),
        if (selected.length > 1 && _variantOfferFields.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _copyFirstExistingVariantOffer,
              icon: const Icon(Icons.content_copy_rounded, size: 16),
              label: Text(
                'Copy first variant offer to all selected (${selected.length})',
              ),
            ),
          ),
        if (selected.isEmpty)
          const EmptyState(
            icon: Icons.checklist_rounded,
            title: 'No variants selected',
            message: 'Go back to Variants and choose at least one to offer.',
          ),
        for (final variant in selected)
          Builder(
            builder: (context) {
              final id = _variantIdentity(variant);
              final offer = _variantOffers[id] ?? const <String, dynamic>{};
              final attributes = asJsonMap(offer['attributes']);
              final missing = _missingRequiredLabels(
                attributes,
                _variantOfferFields,
              );
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _variantLabel(variant),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (missing.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Missing: ${missing.take(3).join(', ')}',
                            style: TextStyle(
                              color: Colors.blueGrey.shade500,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      if (_variantOfferFields.isNotEmpty)
                        _categoryPropertyGroups(
                          title: 'Store offer attributes',
                          fields: _variantOfferFields,
                          values: attributes,
                          onChanged: (key, value) => setState(() {
                            _variantOffers[id] = {
                              ...offer,
                              'attributes': {...attributes, key: value},
                            };
                          }),
                          instanceKey: 'existing-offer-$id',
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _newVariantOffersSection() {
    final selected = _newVariants
        .where((variant) => variant['selected'] != false)
        .toList();
    var totalChecks = 0;
    final missingAll = <String>[];
    for (final variant in selected) {
      final progress = _requiredProgress(
        asJsonMap(variant['offerAttributes']),
        _variantOfferFields,
      );
      totalChecks += progress.total;
      missingAll.addAll(progress.missing);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(
            'Your offer for each variant',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        _requiredProgressBanner(
          label: 'required variant offer fields',
          total: totalChecks,
          complete: totalChecks - missingAll.length,
          missing: missingAll,
        ),
        if (selected.length > 1 && _variantOfferFields.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _copyFirstNewVariantOffer,
              icon: const Icon(Icons.content_copy_rounded, size: 16),
              label: Text(
                'Copy first variant offer to all (${selected.length})',
              ),
            ),
          ),
        for (var index = 0; index < _newVariants.length; index++)
          Card(
            margin: const EdgeInsets.only(top: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _variantLabel(asJsonMap(_newVariants[index]['attributes'])),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _newVariants[index]['selected'] != false,
                    title: const Text('Offer this variant in my store'),
                    onChanged: (selected) => setState(() {
                      _newVariants[index] = {
                        ..._newVariants[index],
                        'selected': selected == true,
                      };
                    }),
                  ),
                  if (_newVariants[index]['selected'] != false &&
                      _variantOfferFields.isNotEmpty)
                    _categoryPropertyGroups(
                      title: 'Store offer attributes',
                      fields: _variantOfferFields,
                      values: asJsonMap(_newVariants[index]['offerAttributes']),
                      onChanged: (key, value) => setState(() {
                        final variant = _newVariants[index];
                        _newVariants[index] = {
                          ...variant,
                          'offerAttributes': {
                            ...asJsonMap(variant['offerAttributes']),
                            key: value,
                          },
                        };
                      }),
                      instanceKey:
                          'variant-offer-${_newVariants[index]['variantId']}',
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFormActions(bool active) {
    final blocked =
        _saving ||
        _schemaLoading ||
        !active ||
        (_requestingSharedEdit && _editRequestStatus == 'pending_review');
    if (_isWizardFlow) {
      final isLast = _formStep >= _wizardStepCount - 1;
      return Row(
        children: [
          if (_formStep > 0)
            OutlinedButton.icon(
              onPressed: _saving ? null : () => setState(() => _formStep--),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Back'),
            )
          else
            OutlinedButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: blocked
                  ? null
                  : isLast
                  ? _submit
                  : _advanceWizard,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      isLast
                          ? Icons.check_rounded
                          : Icons.arrow_forward_rounded,
                    ),
              label: Text(
                _saving
                    ? 'Saving…'
                    : isLast
                    ? _requestingSharedEdit
                          ? (_lookup['createdByCurrentStore'] == true
                                ? (_editRequestStatus == 'changes_requested'
                                      ? 'Resubmit updates'
                                      : 'Submit updates for review')
                                : _editRequestStatus == 'changes_requested'
                                ? 'Resubmit edit request'
                                : 'Send edit request')
                          : _found
                          ? (_lookup['alreadyListed'] == true
                                ? 'Save offer'
                                : 'List this product')
                          : 'Create product & offer'
                    : 'Continue',
              ),
            ),
          ),
        ],
      );
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: blocked ? null : _submit,
        icon: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.save_rounded),
        label: Text(
          _saving
              ? 'Saving…'
              : _requestingSharedEdit
              ? (_lookup['createdByCurrentStore'] == true
                    ? 'Submit updates for review'
                    : _editRequestStatus == 'changes_requested'
                    ? 'Resubmit edit request'
                    : 'Send edit request for review')
              : _lookup['alreadyListed'] == true
              ? 'Save product & offer'
              : 'List this product',
        ),
      ),
    );
  }

  String? get _selectedCategoryName {
    final id = _categoryId;
    if (id == null) return null;
    for (final category in _flattenCategories(widget.categories)) {
      if (category['_id']?.toString() == id) {
        return category['name']?.toString();
      }
    }
    return null;
  }

  /// "Fields per variant" picker shared by the create wizard and the
  /// edit-request variants step.
  Widget? _perVariantSelectorCard({
    double marginTop = 10,
    bool enabled = true,
  }) {
    if (_candidateVariantAttributeFields.isEmpty) return null;
    final axisNames = _variantAxes
        .map((axis) => axis['name']?.toString() ?? _codeKey(axis))
        .join(', ');
    return Card(
      margin: EdgeInsets.only(top: marginTop),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fields per variant',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            Text(
              'Choose which flagged attributes change per combination. Unselected attributes are saved once on the product and stay identical across variants.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final field in _candidateVariantAttributeFields)
                  FilterChip(
                    label: Text(
                      field['name']?.toString() ?? _codeKey(field),
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _perVariantFieldCodes.contains(_codeKey(field)),
                    onSelected: enabled
                        ? (selected) => _toggleSellerVariantField(
                            _codeKey(field),
                            selected,
                          )
                        : null,
                  ),
              ],
            ),
            if (axisNames.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Variant axes are always per variant: $axisNames.',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _newVariantsSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Card(
        margin: const EdgeInsets.only(top: 14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Variant options',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              Text(
                'Choose values for category properties marked as variant axes. The app builds the variant rows from those choices.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              for (final axis in _variantAxes) _variantAxisSelector(axis),
              if (_variantAxes.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'This category has per-variant properties but no variant axes. One variant row will be used.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
      ?_perVariantSelectorCard(),
      if (_variantCombinations().isEmpty)
        const EmptyState(
          icon: Icons.view_module_outlined,
          title: 'Choose variant values',
          message:
              'Select at least one value for each category variant option.',
        ),
      if (_variantCombinations().length >= 100)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'Showing the first 100 combinations. Reduce the selected options if you need fewer rows.',
          ),
        ),
      if (_newVariants.length > 1 && _newVariantFields.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _copyFirstNewVariantDetails,
            icon: const Icon(Icons.content_copy_rounded, size: 16),
            label: Text(
              'Copy first variant details to all (${_newVariants.length})',
            ),
          ),
        ),
      for (var index = 0; index < _newVariants.length; index++)
        Card(
          key: ValueKey(_newVariants[index]['variantId']),
          margin: const EdgeInsets.only(bottom: 9),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _variantLabel(asJsonMap(_newVariants[index]['attributes'])),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (_newVariantFields.isNotEmpty)
                  _categoryPropertyGroups(
                    title: 'Variant details',
                    fields: _newVariantFields,
                    values: asJsonMap(_newVariants[index]['attributes']),
                    onChanged: (key, value) => setState(() {
                      final variant = _newVariants[index];
                      _newVariants[index] = {
                        ...variant,
                        'attributes': {
                          ...asJsonMap(variant['attributes']),
                          key: value,
                        },
                      };
                    }),
                    instanceKey: 'variant-${_newVariants[index]['variantId']}',
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
