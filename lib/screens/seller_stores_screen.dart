import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Customer-facing label for a store status. Draft/pending stores have not
/// finished onboarding, so they read as "Setup incomplete" rather than the
/// internal status value.
String _sellerStatusLabel(dynamic rawStatus) {
  switch (rawStatus?.toString() ?? '') {
    case 'draft':
    case 'pending':
      return 'Setup incomplete';
    case 'approved':
      return 'Active';
    case 'suspended':
      return 'Suspended';
    case 'rejected':
      return 'Rejected';
    default:
      final value = rawStatus?.toString() ?? '';
      if (value.isEmpty) return 'Unknown';
      final words = value.replaceAll('_', ' ').split(' ');
      return words
          .map(
            (word) => word.isEmpty
                ? word
                : '${word[0].toUpperCase()}${word.substring(1)}',
          )
          .join(' ');
  }
}

String _storeFilterLabel(String value) {
  switch (value) {
    case 'all':
      return 'All';
    case 'active':
      return 'Active';
    case 'setup':
      return 'Setup incomplete';
    default:
      return 'Suspended';
  }
}

class SellerStoresScreen extends StatefulWidget {
  const SellerStoresScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SellerStoresScreen> createState() => _SellerStoresScreenState();
}

class _SellerStoresScreenState extends State<SellerStoresScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _stores = [];
  String _status = 'all';
  bool _loading = true;
  bool _creating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.session.api.get('/api/sellers/admin/stores');
      if (!mounted) return;
      setState(
        () => _stores = data is List ? data.map(asJsonMap).toList() : [],
      );
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load seller stores.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createStore() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create a store'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This creates a draft store owned by your admin account. Complete its business and shipping details before activating it.',
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 120,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Store name',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (value) =>
                  Navigator.of(dialogContext).pop(value.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Create draft store'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null) return;
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Store name must be at least 2 characters.'),
        ),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final created = asJsonMap(
        await widget.session.api.post(
          '/api/sellers/admin/stores',
          body: {'businessName': name},
        ),
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Draft store ${created['businessName'] ?? name} created.',
          ),
        ),
      );
      final id = created['_id']?.toString() ?? '';
      if (id.isNotEmpty) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                _SellerStoreDetailsPage(session: widget.session, sellerId: id),
          ),
        );
        if (mounted) await _load();
      }
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final stores = _stores.where((store) {
      final owner = asJsonMap(store['ownerUserId']);
      final matchesStatus = switch (_status) {
        'active' => store['status'] == 'approved',
        'setup' => const ['draft', 'pending'].contains(store['status']),
        'suspended' => store['status'] == 'suspended',
        _ => true,
      };
      final searchable = [
        store['businessName'],
        store['legalName'],
        store['email'],
        store['phone'],
        owner['name'],
        owner['email'],
      ].join(' ').toLowerCase();
      return matchesStatus && (query.isEmpty || searchable.contains(query));
    }).toList();

    if (_loading && _stores.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _stores.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          Text(
            'SELLER MANAGEMENT',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Seller stores',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _creating ? null : _createStore,
                icon: _creating
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_business_rounded, size: 18),
                label: Text(_creating ? 'Creating…' : 'Create store'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Create draft stores, review applications and suspend stores to hide their offers. Existing seller orders remain available to resolve.',
            style: TextStyle(color: Colors.blueGrey.shade600, height: 1.35),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search stores or owners',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            children: [
              for (final value in ['all', 'active', 'setup', 'suspended'])
                ChoiceChip(
                  label: Text(_storeFilterLabel(value)),
                  selected: _status == value,
                  onSelected: (_) => setState(() => _status = value),
                ),
            ],
          ),
          if (_loading) const LinearProgressIndicator(),
          if (stores.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.storefront_outlined,
                title: 'No stores found',
                message: 'Try a different search or status filter.',
              ),
            ),
          for (final store in stores) ...[
            _SellerStoreCard(
              store: store,
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _SellerStoreDetailsPage(
                      session: widget.session,
                      sellerId: store['_id']?.toString() ?? '',
                    ),
                  ),
                );
                if (mounted) await _load();
              },
            ),
            const SizedBox(height: 9),
          ],
        ],
      ),
    );
  }
}

class _SellerStoreCard extends StatelessWidget {
  const _SellerStoreCard({required this.store, required this.onTap});

  final Map<String, dynamic> store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final owner = asJsonMap(store['ownerUserId']);
    final listings = asJsonMap(store['listingStats']);
    final orders = asJsonMap(store['orderStats']);
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            Icons.storefront_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          store['businessName']?.toString() ?? 'Store',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '${owner['name'] ?? store['legalName'] ?? 'Owner'} · ${store['email'] ?? ''}\n${asInt(listings['activeListingCount'])} active listings · ${asInt(orders['orderCount'])} orders · ${asInt(orders['openOrderCount'])} open',
            maxLines: 3,
          ),
        ),
        isThreeLine: true,
        trailing: StatusPill(label: _sellerStatusLabel(store['status'])),
      ),
    );
  }
}

class _SellerStoreDetailsPage extends StatefulWidget {
  const _SellerStoreDetailsPage({
    required this.session,
    required this.sellerId,
  });

  final AdminSession session;
  final String sellerId;

  @override
  State<_SellerStoreDetailsPage> createState() =>
      _SellerStoreDetailsPageState();
}

class _SellerStoreDetailsPageState extends State<_SellerStoreDetailsPage> {
  final _ownerEmailController = TextEditingController();
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ownerEmailController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.session.api.get(
        '/api/sellers/admin/stores/${Uri.encodeComponent(widget.sellerId)}',
      );
      if (mounted) setState(() => _data = asJsonMap(result));
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load store details.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editStore() async {
    final seller = asJsonMap(_data?['seller']);
    if (seller.isEmpty) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditStoreSheet(
        session: widget.session,
        sellerId: widget.sellerId,
        store: seller,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Store details updated.')));
      await _load();
    }
  }

  Future<void> _changeStatus(String status) async {
    if (status != 'approved' && status != 'suspended') return;
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          status == 'suspended' ? 'Suspend store?' : 'Reactivate store?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status == 'suspended'
                  ? 'Offers will be hidden and no new orders can be placed. Existing orders remain accessible.'
                  : 'Active listings will be visible to customers again.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Reason (required)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Keep status'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(status == 'suspended' ? 'Suspend' : 'Reactivate'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || note == null) return;
    if (note.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a reason with at least 3 characters.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.session.api.patch(
        '/api/sellers/admin/stores/${Uri.encodeComponent(widget.sellerId)}/status',
        body: {'status': status, 'note': note},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'suspended' ? 'Store suspended.' : 'Store reactivated.',
            ),
          ),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _transferOwner() async {
    final email = _ownerEmailController.text.trim().toLowerCase();
    if (email.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Transfer store ownership?'),
        content: Text(
          'The store, its listings, orders, and payout history will belong to the seller account $email.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Transfer store'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      await widget.session.api.patch(
        '/api/sellers/admin/stores/${Uri.encodeComponent(widget.sellerId)}/owner',
        body: {'email': email},
      );
      _ownerEmailController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Store ownership transferred.')),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancelFulfillment(Map<String, dynamic> order) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cancel order ${order['orderNumber']} fulfillment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This cancels only this store’s items and releases reserved stock.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Reason (required)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Keep order'),
          ),
          FilledButton.tonal(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Cancel fulfillment'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || note == null) return;
    if (note.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a reason with at least 3 characters.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.session.api.patch(
        '/api/sellers/admin/stores/${Uri.encodeComponent(widget.sellerId)}/orders/${Uri.encodeComponent(order['orderNumber'].toString())}/cancel',
        body: {'note': note},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Fulfillment cancelled and reserved stock released.'),
          ),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reconcilePayoutBatch(
    Map<String, dynamic> batch,
    String status,
  ) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Confirm payout batch $status?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Check the Monetbil dashboard before recording this result.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Reconciliation note',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text('Confirm $status'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || note == null || note.trim().length < 3) return;
    setState(() => _saving = true);
    try {
      await widget.session.api.patch(
        '/api/sellers/admin/payout-batches/${Uri.encodeComponent(batch['_id'].toString())}/reconcile',
        body: {'status': status, 'note': note.trim()},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payout batch confirmed $status.')),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null && _data == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t('screen.storeDetails'))),
        body: LoadError(message: _error!, onRetry: _load),
      );
    }
    final seller = asJsonMap(_data?['seller']);
    final owner = asJsonMap(seller['ownerUserId']);
    final listings = _data?['listings'] is List
        ? (_data!['listings'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final orders = _data?['orders'] is List
        ? (_data!['orders'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final payoutBatches = _data?['payoutBatches'] is List
        ? (_data!['payoutBatches'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final history = seller['statusHistory'] is List
        ? (seller['statusHistory'] as List)
              .map(asJsonMap)
              .toList()
              .reversed
              .toList()
        : <Map<String, dynamic>>[];
    final storeStatus = seller['status']?.toString() ?? 'draft';
    final suspended = storeStatus == 'suspended';
    final canChangeStatus =
        storeStatus == 'approved' || storeStatus == 'suspended';

    return Scaffold(
      appBar: AppBar(
        title: Text(seller['businessName']?.toString() ?? 'Store details'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            seller['legalName']?.toString() ??
                                'Legal business name',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        StatusPill(label: _sellerStatusLabel(storeStatus)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${owner['name'] ?? 'Owner'} · ${seller['email'] ?? owner['email'] ?? ''}',
                    ),
                    Text(
                      '${seller['phone'] ?? ''} · ${seller['pickupAddress']?['city'] ?? ''}, ${seller['pickupAddress']?['region'] ?? ''}',
                    ),
                    Text(
                      'Regions: ${(seller['deliveryRegions'] is List ? seller['deliveryRegions'] as List : const []).join(', ')}',
                    ),
                    if ((seller['statusNote']?.toString() ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Status note: ${seller['statusNote']}'),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _saving ? null : _editStore,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit store'),
                          ),
                        ),
                        if (canChangeStatus) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: _saving
                                  ? null
                                  : () => _changeStatus(
                                      suspended ? 'approved' : 'suspended',
                                    ),
                              icon: Icon(
                                suspended
                                    ? Icons.check_circle_outline
                                    : Icons.block_outlined,
                                size: 18,
                              ),
                              label: Text(
                                _saving
                                    ? 'Saving…'
                                    : suspended
                                    ? 'Reactivate store'
                                    : 'Suspend store',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (!canChangeStatus)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Complete the store setup and business details before it can be activated or suspended.',
                          style: TextStyle(
                            color: Colors.blueGrey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Transfer store ownership',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Assign this store to an existing seller account. Its listings, orders, and payout history stay with the store.',
                      style: TextStyle(color: Colors.blueGrey.shade600),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _ownerEmailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Seller account email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed:
                            _saving || _ownerEmailController.text.trim().isEmpty
                            ? null
                            : _transferOwner,
                        icon: const Icon(Icons.swap_horiz_rounded),
                        label: const Text('Transfer store'),
                      ),
                    ),
                    if (seller['ownerHistory'] is List &&
                        (seller['ownerHistory'] as List).isNotEmpty) ...[
                      const Divider(height: 24),
                      Text(
                        'Ownership history',
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      for (final event
                          in (seller['ownerHistory'] as List)
                              .map(asJsonMap)
                              .toList()
                              .reversed
                              .take(5))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            '${asJsonMap(event['fromUserId'])['email'] ?? 'Previous owner'} → ${asJsonMap(event['toUserId'])['email'] ?? 'New owner'} · ${event['at'] == null ? '' : DateTime.tryParse(event['at'].toString())?.toLocal().toString().split('.').first ?? ''}',
                            style: TextStyle(
                              color: Colors.blueGrey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _SectionTitle(title: 'Catalog listings (${listings.length})'),
            if (listings.isEmpty)
              const Card(child: ListTile(title: Text('No listings'))),
            for (final listing in listings) ...[
              Card(
                child: ListTile(
                  title: Text(
                    asJsonMap(listing['productId'])['name']?.toString() ??
                        'Catalog product',
                  ),
                  subtitle: Text(
                    'SKU ${listing['sellerSku'] ?? '—'} · ${asInt(listing['quantity'])} stock · ${asInt(listing['reserved'])} reserved',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatMoney(listing['price']),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      StatusPill(
                        label: listing['isActive'] == true
                            ? 'active'
                            : 'paused',
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _SectionTitle(title: 'Recent orders (${orders.length})'),
            if (orders.isEmpty)
              const Card(child: ListTile(title: Text('No seller orders'))),
            for (final order in orders) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      Builder(
                        builder: (context) {
                          final fulfillment = asJsonMap(order['fulfillment']);
                          final payment = asJsonMap(fulfillment['payment']);
                          final customer = asJsonMap(order['customer']);
                          final customerName =
                              '${customer['firstName'] ?? ''} ${customer['lastName'] ?? ''}'
                                  .trim();
                          final isCod =
                              (payment['method']?.toString() ?? '')
                                  .toLowerCase()
                                  .replaceAll(RegExp(r'[^a-z]'), '') ==
                              'cashondelivery';
                          final returnStatus = fulfillment['returnStatus']
                              ?.toString();
                          return Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Order ${order['orderNumber'] ?? ''}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            customerName.isEmpty
                                                ? 'Customer'
                                                : customerName,
                                            style: TextStyle(
                                              color: Colors.blueGrey.shade600,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusPill(
                                      label:
                                          fulfillment['status']?.toString() ??
                                          'unknown',
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${isCod ? 'COD amount' : 'Store allocation'} · ${formatMoney(payment['amount'] ?? fulfillment['codAmount'])}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Includes ${formatMoney(fulfillment['deliveryFee'])} delivery',
                                            style: TextStyle(
                                              color: Colors.blueGrey.shade600,
                                              fontSize: 12,
                                            ),
                                          ),
                                          if (!isCod &&
                                              payment['provider'] == 'monetbil')
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 5,
                                              ),
                                              child: Text(
                                                'Weekly payout · ${asJsonMap(payment['payout'])['status'] ?? 'not configured'}',
                                                style: TextStyle(
                                                  color:
                                                      Colors.blueGrey.shade600,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (returnStatus != null &&
                                        returnStatus != 'not_requested') ...[
                                      const SizedBox(width: 8),
                                      StatusPill(
                                        label: 'Return · $returnStatus',
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      if (order['orderStatus'] != 'cancelled' &&
                          [
                            'awaiting_seller_confirmation',
                            'accepted',
                            'preparing',
                            'ready_for_pickup',
                            'delivery_failed',
                          ].contains(asJsonMap(order['fulfillment'])['status']))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: OutlinedButton.icon(
                              onPressed: _saving
                                  ? null
                                  : () => _cancelFulfillment(order),
                              icon: const Icon(Icons.cancel_outlined),
                              label: const Text('Cancel fulfillment'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _SectionTitle(
              title: 'Weekly payout batches (${payoutBatches.length})',
            ),
            const Card(
              child: ListTile(
                leading: Icon(Icons.schedule_outlined),
                title: Text('Monday at 09:00 · Africa/Douala'),
                subtitle: Text(
                  'Allocations include delivery and stay on hold through the 15-business-day return window.',
                ),
              ),
            ),
            if (payoutBatches.isEmpty)
              const Card(child: ListTile(title: Text('No payout batches'))),
            for (final batch in payoutBatches) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Week of ${batch['periodKey'] ?? '—'}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusPill(
                            label: batch['status']?.toString() ?? 'queued',
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        formatMoney(batch['amount']),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${(batch['allocations'] is List ? (batch['allocations'] as List).length : 0)} orders · ${batch['processingNumber'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 11,
                        ),
                      ),
                      if ((batch['providerMessage']?.toString() ?? '')
                          .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            batch['providerMessage'].toString(),
                            style: TextStyle(
                              color: Colors.blueGrey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      if (['processing', 'unknown'].contains(batch['status']))
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: _saving
                                  ? null
                                  : () => _reconcilePayoutBatch(batch, 'paid'),
                              child: const Text('Confirm paid in Monetbil'),
                            ),
                            OutlinedButton(
                              onPressed: _saving
                                  ? null
                                  : () =>
                                        _reconcilePayoutBatch(batch, 'failed'),
                              child: const Text('Confirm failed in Monetbil'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _SectionTitle(title: 'Status history'),
            if (history.isEmpty)
              const Card(
                child: ListTile(title: Text('No status changes recorded')),
              ),
            for (final event in history) ...[
              Card(
                child: ListTile(
                  leading: Icon(
                    event['status'] == 'suspended'
                        ? Icons.block
                        : Icons.check_circle_outline,
                  ),
                  title: Text(
                    event['status'] == 'suspended' ? 'Suspended' : 'Activated',
                  ),
                  subtitle: Text(
                    [
                      event['note']?.toString() ?? '',
                      formatDate(event['at']),
                      'By ${asJsonMap(event['changedBy'])['name']?.toString() ?? asJsonMap(event['changedBy'])['email']?.toString() ?? (event['changedBy'] == null ? 'Automatic setup' : 'Recorded user')}',
                    ].join('\n'),
                  ),
                  isThreeLine: true,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EditStoreSheet extends StatefulWidget {
  const _EditStoreSheet({
    required this.session,
    required this.sellerId,
    required this.store,
  });

  final AdminSession session;
  final String sellerId;
  final Map<String, dynamic> store;

  @override
  State<_EditStoreSheet> createState() => _EditStoreSheetState();
}

class _EditStoreSheetState extends State<_EditStoreSheet> {
  late final Map<String, String> _initial;
  late final TextEditingController _businessName;
  late final TextEditingController _legalName;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _website;
  late final TextEditingController _registrationNumber;
  late final TextEditingController _street;
  late final TextEditingController _city;
  late final TextEditingController _region;
  late final TextEditingController _country;
  late final TextEditingController _deliveryRegions;
  late final TextEditingController _deliveryFee;
  late final TextEditingController _freeDeliveryThreshold;
  late final TextEditingController _estimatedDeliveryDays;
  late final TextEditingController _deliveryInstructions;

  bool _saving = false;
  String? _error;

  static String _text(dynamic value) => value?.toString() ?? '';

  static String _numberText(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    final number = double.tryParse(value.toString());
    if (number == null) return value.toString();
    return number == number.roundToDouble()
        ? number.toInt().toString()
        : number.toString();
  }

  @override
  void initState() {
    super.initState();
    final store = widget.store;
    final pickup = asJsonMap(store['pickupAddress']);
    final regions = store['deliveryRegions'] is List
        ? (store['deliveryRegions'] as List)
              .map((value) => value.toString())
              .where((value) => value.isNotEmpty)
              .join(', ')
        : '';
    _initial = {
      'businessName': _text(store['businessName']),
      'legalName': _text(store['legalName']),
      'email': _text(store['email']),
      'phone': _text(store['phone']),
      'website': _text(store['website']),
      'registrationNumber': _text(store['registrationNumber']),
      'street': _text(pickup['street']),
      'city': _text(pickup['city']),
      'region': _text(pickup['region']),
      'country': _text(pickup['country']),
      'deliveryRegions': regions,
      'deliveryFee': _numberText(store['deliveryFee'], fallback: '0'),
      'freeDeliveryThreshold': store['freeDeliveryThreshold'] == null
          ? ''
          : _numberText(store['freeDeliveryThreshold']),
      'estimatedDeliveryDays': _numberText(
        store['estimatedDeliveryDays'],
        fallback: '3',
      ),
      'deliveryInstructions': _text(store['deliveryInstructions']),
    };
    _businessName = TextEditingController(text: _initial['businessName']);
    _legalName = TextEditingController(text: _initial['legalName']);
    _email = TextEditingController(text: _initial['email']);
    _phone = TextEditingController(text: _initial['phone']);
    _website = TextEditingController(text: _initial['website']);
    _registrationNumber = TextEditingController(
      text: _initial['registrationNumber'],
    );
    _street = TextEditingController(text: _initial['street']);
    _city = TextEditingController(text: _initial['city']);
    _region = TextEditingController(text: _initial['region']);
    _country = TextEditingController(text: _initial['country']);
    _deliveryRegions = TextEditingController(text: _initial['deliveryRegions']);
    _deliveryFee = TextEditingController(text: _initial['deliveryFee']);
    _freeDeliveryThreshold = TextEditingController(
      text: _initial['freeDeliveryThreshold'],
    );
    _estimatedDeliveryDays = TextEditingController(
      text: _initial['estimatedDeliveryDays'],
    );
    _deliveryInstructions = TextEditingController(
      text: _initial['deliveryInstructions'],
    );
  }

  @override
  void dispose() {
    _businessName.dispose();
    _legalName.dispose();
    _email.dispose();
    _phone.dispose();
    _website.dispose();
    _registrationNumber.dispose();
    _street.dispose();
    _city.dispose();
    _region.dispose();
    _country.dispose();
    _deliveryRegions.dispose();
    _deliveryFee.dispose();
    _freeDeliveryThreshold.dispose();
    _estimatedDeliveryDays.dispose();
    _deliveryInstructions.dispose();
    super.dispose();
  }

  void _fail(String message) {
    setState(() => _error = message);
  }

  Map<String, dynamic>? _buildPayload() {
    final payload = <String, dynamic>{};

    void addText(
      String key,
      TextEditingController controller, {
      bool lowercase = false,
    }) {
      var value = controller.text.trim();
      if (lowercase) value = value.toLowerCase();
      if (value != _initial[key]) payload[key] = value;
    }

    final businessName = _businessName.text.trim();
    if (businessName != _initial['businessName']) {
      if (businessName.length < 2) {
        _fail('Store name must be at least 2 characters.');
        return null;
      }
      payload['businessName'] = businessName;
    }
    addText('legalName', _legalName);
    addText('email', _email, lowercase: true);
    addText('phone', _phone);
    addText('website', _website);
    addText('registrationNumber', _registrationNumber);

    final street = _street.text.trim();
    final city = _city.text.trim();
    final region = _region.text.trim();
    final country = _country.text.trim().toUpperCase();
    final pickupChanged =
        street != _initial['street'] ||
        city != _initial['city'] ||
        region != _initial['region'] ||
        country != _initial['country'];
    if (pickupChanged) {
      if (street.isEmpty ||
          city.isEmpty ||
          region.isEmpty ||
          country.length != 2) {
        _fail(
          'Complete the pickup address and use a two-letter country code, '
          'for example CM.',
        );
        return null;
      }
      payload['pickupAddress'] = {
        'street': street,
        'city': city,
        'region': region,
        'country': country,
      };
    }

    final regionsText = _deliveryRegions.text.trim();
    if (regionsText != _initial['deliveryRegions']) {
      final regions = regionsText
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList();
      if (regions.isEmpty) {
        _fail('Add at least one delivery region.');
        return null;
      }
      payload['deliveryRegions'] = regions;
    }

    final feeText = _deliveryFee.text.trim();
    if (feeText != _initial['deliveryFee']) {
      final fee = double.tryParse(feeText);
      if (fee == null || fee < 0) {
        _fail('Delivery fee must be zero or greater.');
        return null;
      }
      payload['deliveryFee'] = fee;
    }

    final thresholdText = _freeDeliveryThreshold.text.trim();
    if (thresholdText != _initial['freeDeliveryThreshold']) {
      if (thresholdText.isEmpty) {
        payload['freeDeliveryThreshold'] = null;
      } else {
        final threshold = double.tryParse(thresholdText);
        if (threshold == null || threshold < 0) {
          _fail('The free delivery threshold must be zero or greater.');
          return null;
        }
        payload['freeDeliveryThreshold'] = threshold;
      }
    }

    final daysText = _estimatedDeliveryDays.text.trim();
    if (daysText != _initial['estimatedDeliveryDays']) {
      final days = int.tryParse(daysText);
      if (days == null || days < 1 || days > 90) {
        _fail('Estimated delivery days must be between 1 and 90.');
        return null;
      }
      payload['estimatedDeliveryDays'] = days;
    }

    final instructions = _deliveryInstructions.text.trim();
    if (instructions != _initial['deliveryInstructions']) {
      payload['deliveryInstructions'] = instructions.isEmpty
          ? null
          : instructions;
    }

    if (payload.isEmpty) {
      _fail('No changes to save.');
      return null;
    }
    return payload;
  }

  Future<void> _save() async {
    if (_saving) return;
    final payload = _buildPayload();
    if (payload == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.patch(
        '/api/sellers/admin/stores/${Uri.encodeComponent(widget.sellerId)}',
        body: payload,
      );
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
          _error = 'Could not update the store details.';
        });
      }
    }
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 8),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w800),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    String? helper,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      enabled: !_saving,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          4,
          22,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Edit store',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Update the store’s business and pickup details. Changes are '
              'saved immediately.',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12.5),
            ),
            _sectionTitle('Business details'),
            _field(_businessName, 'Store name'),
            _field(_legalName, 'Legal business name'),
            _field(
              _email,
              'Contact email',
              keyboardType: TextInputType.emailAddress,
            ),
            _field(_phone, 'Phone', keyboardType: TextInputType.phone),
            _field(_website, 'Website'),
            _field(_registrationNumber, 'Registration number'),
            _sectionTitle('Pickup address'),
            _field(
              _street,
              'Street',
              helper: 'Required when any address field changes',
            ),
            _field(_city, 'City'),
            _field(_region, 'Region'),
            _field(
              _country,
              'Country code (2 letters)',
              keyboardType: TextInputType.text,
            ),
            _sectionTitle('Delivery'),
            _field(
              _deliveryRegions,
              'Delivery regions',
              helper: 'Comma separated, for example Littoral, Centre',
            ),
            Row(
              children: [
                Expanded(
                  child: _field(
                    _deliveryFee,
                    'Delivery fee (CFA)',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _field(
                    _freeDeliveryThreshold,
                    'Free delivery from',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            _field(
              _estimatedDeliveryDays,
              'Estimated delivery days',
              keyboardType: TextInputType.number,
            ),
            _field(_deliveryInstructions, 'Delivery instructions', maxLines: 3),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12.5,
                ),
              ),
            ],
            const SizedBox(height: 18),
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
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save changes'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 6, 2, 7),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
}
