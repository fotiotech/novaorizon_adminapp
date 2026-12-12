import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'seller_overview_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.session,
    required this.onNavigate,
    this.seller,
    this.onSellerChanged,
  });

  final AdminSession session;
  final ValueChanged<int> onNavigate;
  final Map<String, dynamic>? seller;
  final ValueChanged<Map<String, dynamic>?>? onSellerChanged;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.session.user?.role == 'admin' &&
        widget.session.sellerStoreId == null) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.session.api.get('/api/analytics/overview');
      if (!mounted) return;
      setState(() => _data = asJsonMap(result));
    } on ApiException catch (exception) {
      if (!mounted) return;
      setState(() => _error = exception.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the overview.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.user?.role == 'seller' ||
        widget.session.user?.role == 'customer' ||
        (widget.session.user?.role == 'admin' &&
            widget.session.sellerStoreId != null)) {
      return SellerOverviewScreen(
        session: widget.session,
        seller: widget.seller,
        onSellerChanged: widget.onSellerChanged ?? (_) {},
        onNavigate: widget.onNavigate,
      );
    }
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      return LoadError(message: _error!, onRetry: _load);
    }

    final data = _data ?? {};
    final users = asJsonMap(data['users']);
    final orders = asJsonMap(data['orders']);
    final products = asJsonMap(data['products']);
    final activity = data['recentActivity'] is List
        ? data['recentActivity'] as List
        : const [];
    final name = widget.session.user?.name?.trim();
    final firstName = (name?.isNotEmpty ?? false)
        ? name!.split(RegExp(r'\s+')).first
        : 'there';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Text(
            'Good to see you, $firstName',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
          ),
          const SizedBox(height: 4),
          Text(
            'Here’s what’s happening in your store.',
            style: TextStyle(color: Colors.blueGrey.shade600),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.receipt_long_rounded,
                  label: 'Orders',
                  value: asInt(orders['total']).toString(),
                  detail: '${asInt(orders['completed'])} completed',
                  tint: const Color(0xFFEAF2FF),
                  color: const Color(0xFF1769E0),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Revenue',
                  value: formatMoney(orders['revenue']),
                  detail: 'All-time',
                  tint: const Color(0xFFE8F6EE),
                  color: const Color(0xFF137A49),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.inventory_2_rounded,
                  label: 'Products',
                  value: asInt(products['total']).toString(),
                  detail: '${asInt(products['lowStock'])} low stock',
                  tint: const Color(0xFFFFF5D9),
                  color: const Color(0xFF9A6700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.people_alt_rounded,
                  label: 'Users',
                  value: asInt(users['total']).toString(),
                  detail: '${asInt(users['newThisMonth'])} new this month',
                  tint: const Color(0xFFF3EFFF),
                  color: const Color(0xFF6941C6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent activity',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (_loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (activity.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'You’re all caught up',
                message: 'New store activity will appear here.',
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < activity.length; i++) ...[
                    _ActivityRow(item: asJsonMap(activity[i])),
                    if (i < activity.length - 1)
                      const Divider(height: 1, indent: 62),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 28),
          Text(
            'Quick access',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _QuickLink(
                  icon: Icons.receipt_long_rounded,
                  title: 'View orders',
                  onTap: () => widget.onNavigate(1),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickLink(
                  icon: Icons.inventory_2_rounded,
                  title: 'View products',
                  onTap: () => widget.onNavigate(2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.tint,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String detail;
  final Color tint;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: color, size: 19),
            ),
            const SizedBox(height: 14),
            Text(
              label,
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final type = item['type']?.toString() ?? '';
    final icon = switch (type) {
      'order' => Icons.shopping_bag_outlined,
      'product' => Icons.inventory_2_outlined,
      _ => Icons.person_add_alt_1_outlined,
    };
    final tint = switch (type) {
      'order' => const Color(0xFFEAF2FF),
      'product' => const Color(0xFFFFF5D9),
      _ => const Color(0xFFF3EFFF),
    };
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: tint,
        child: Icon(icon, size: 19, color: const Color(0xFF475467)),
      ),
      title: Text(
        item['title']?.toString() ?? 'Activity',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        item['description']?.toString() ?? '',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
      ),
      trailing: Text(
        formatDate(item['time']),
        style: TextStyle(fontSize: 10, color: Colors.blueGrey.shade500),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 13),
            ],
          ),
        ),
      ),
    );
  }
}
