import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../widgets/admin_widgets.dart';
import 'seller_onboarding_screen.dart';

class SellerOverviewScreen extends StatefulWidget {
  const SellerOverviewScreen({
    super.key,
    required this.session,
    required this.seller,
    required this.onSellerChanged,
    required this.onNavigate,
  });

  final AdminSession session;
  final Map<String, dynamic>? seller;
  final ValueChanged<Map<String, dynamic>?> onSellerChanged;
  final ValueChanged<int> onNavigate;

  @override
  State<SellerOverviewScreen> createState() => _SellerOverviewScreenState();
}

class _SellerOverviewScreenState extends State<SellerOverviewScreen> {
  List<Map<String, dynamic>> _listings = [];
  List<Map<String, dynamic>> _orders = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void didUpdateWidget(covariant SellerOverviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seller?['status'] != widget.seller?['status']) _loadSummary();
  }

  Future<void> _loadSummary() async {
    final status = widget.seller?['status'];
    if (status != 'approved' && status != 'suspended') return;
    setState(() => _loading = true);
    try {
      final results = status == 'suspended'
          ? <dynamic>[
              <dynamic>[],
              await widget.session.api.get('/api/sellers/me/orders'),
            ]
          : await Future.wait([
              widget.session.api.get('/api/sellers/me/listings'),
              widget.session.api.get('/api/sellers/me/orders'),
            ]);
      if (!mounted) return;
      setState(() {
        _listings = results[0] is List
            ? (results[0] as List).map(asJsonMap).toList()
            : [];
        _orders = results[1] is List
            ? (results[1] as List).map(asJsonMap).toList()
            : [];
      });
    } catch (_) {
      // The overview remains useful even when a summary request fails.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleOnboarded() async {
    await widget.session.refreshUser();
    try {
      final storeId =
          widget.seller?['_id']?.toString() ?? widget.session.sellerStoreId;
      final seller = asJsonMap(
        await widget.session.api.get(
          '/api/sellers/me',
          query: {
            if (storeId != null && storeId.isNotEmpty) 'storeId': storeId,
          },
        ),
      );
      if (seller.isNotEmpty) widget.onSellerChanged(seller);
    } catch (_) {
      // The parent reloads the workspace context on its next navigation.
    }
  }

  @override
  Widget build(BuildContext context) {
    final seller = widget.seller;
    if (seller == null ||
        seller['status'] == 'draft' ||
        seller['status'] == 'rejected') {
      // Self-serve onboarding is always the 3-step flow (account → store →
      // payment), embedded in the Home tab instead of the legacy one-page
      // seller application form.
      return SellerOnboardingScreen(
        session: widget.session,
        embedded: true,
        onCompleted: _handleOnboarded,
      );
    }
    if (seller['status'] == 'pending') {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          const _PageHeading(
            eyebrow: 'Sell on Novaorizon',
            title: 'Activating your seller access',
            subtitle: 'Your store setup is complete. Seller tools are activating now.',
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.hourglass_top_rounded),
              title: Text(seller['businessName']?.toString() ?? 'Seller store'),
              subtitle: const Text('Seller accounts are free during launch.'),
              trailing: const StatusPill(label: 'activating'),
            ),
          ),
        ],
      );
    }

    if (seller['status'] == 'suspended') {
      final openOrders = _orders.where((order) {
        final status = asJsonMap(order['fulfillment'])['status']?.toString();
        return !['delivered', 'cancelled'].contains(status);
      }).length;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          _PageHeading(
            eyebrow: 'Store suspended',
            title: seller['businessName']?.toString() ?? 'Seller store',
            subtitle: seller['statusNote']?.toString() ?? 'Your store cannot create listings or receive new orders. Existing orders remain available for resolution.',
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Resolve existing orders'),
                  subtitle: Text(
                    '$openOrders open fulfillments · ${_orders.length} total',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => widget.onNavigate(1),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.visibility_off_outlined),
                  title: Text('Store offers are hidden'),
                  subtitle: Text(
                    'New listings and orders are disabled while this store is suspended.',
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final openOrders = _orders.where((order) {
      final status = asJsonMap(order['fulfillment'])['status']?.toString();
      return !['delivered', 'cancelled'].contains(status);
    }).length;
    final activeListings = _listings
        .where((listing) => listing['isActive'] == true)
        .length;
    return RefreshIndicator(
      onRefresh: _loadSummary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          _PageHeading(
            eyebrow: 'Seller overview',
            title: 'Welcome, ${seller['businessName'] ?? 'Store'}',
            subtitle: 'Your store coordinates delivery and collects cash on delivery directly from customers.',
          ),
          if (_loading) const LinearProgressIndicator(),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Active listings',
                  value: '$activeListings',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: 'Seller orders',
                  value: '${_orders.length}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _StatCard(label: 'Open fulfillments', value: '$openOrders'),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: const Text('Manage catalog & offers'),
                  subtitle: const Text(
                    'Create products and manage your store listings.',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => widget.onNavigate(1),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Fulfill seller orders'),
                  subtitle: const Text(
                    'Accept deliveries and record collected COD.',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => widget.onNavigate(2),
                ),
              ],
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
                    'Your delivery terms',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '${(seller['deliveryRegions'] as List? ?? []).join(', ')} · ${formatMoney(seller['deliveryFee'])} delivery',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow.toUpperCase(),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(color: Colors.blueGrey.shade600, height: 1.4),
        ),
      ],
    ),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );
}
