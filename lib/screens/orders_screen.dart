import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import 'seller_orders_screen.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _orders = [];
  String? _error;
  bool _loading = true;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    if (_usesStoreOrders) {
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
      final query = <String, String>{'page': '1', 'limit': '30'};
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['search'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/orders', query: query),
      );
      final rows = response['orders'];
      if (!mounted) return;
      setState(() {
        _orders = rows is List ? rows.map(asJsonMap).toList() : [];
        _total = asInt(response['total']);
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load orders.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_usesStoreOrders) {
      return SellerOrdersScreen(session: widget.session);
    }
    if (_loading && _orders.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _orders.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Search order, customer or email',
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
                '$_total orders',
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
            child: _orders.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'No orders found',
                        message: 'New orders will show up here.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: _orders.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _OrderCard(
                      order: _orders[index],
                      onTap: () => _showOrder(context, _orders[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  bool get _usesStoreOrders =>
      widget.session.user?.role == 'seller' ||
      (widget.session.user?.role == 'admin' &&
          widget.session.sellerStoreId != null);

  void _showOrder(BuildContext context, Map<String, dynamic> order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _OrderDetails(order: order),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final Map<String, dynamic> order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final number = order['orderNumber']?.toString() ?? 'Order';
    final name = '${order['firstName'] ?? ''} ${order['lastName'] ?? ''}'
        .trim();
    final customer = name.isEmpty
        ? (order['email']?.toString() ?? 'Customer')
        : name;
    final status = order['orderStatus']?.toString() ?? 'pending';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '#$number',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  StatusPill(label: status),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                customer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.blueGrey.shade700, fontSize: 13),
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  Text(
                    formatDate(order['createdAt']),
                    style: TextStyle(
                      color: Colors.blueGrey.shade500,
                      fontSize: 11,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formatMoney(order['total']),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.blueGrey.shade400,
                    size: 20,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderDetails extends StatelessWidget {
  const _OrderDetails({required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final items = order['products'] is List
        ? order['products'] as List
        : const [];
    final fulfillments = order['sellerFulfillments'] is List
        ? order['sellerFulfillments'] as List
        : const [];
    final address = asJsonMap(order['shippingAddress']);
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
              'Order #${order['orderNumber'] ?? ''}',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusPill(
                  label: order['orderStatus']?.toString() ?? 'pending',
                ),
                StatusPill(
                  label: order['paymentStatus']?.toString() ?? 'unpaid',
                ),
              ],
            ),
            const SizedBox(height: 20),
            _DetailLine(label: 'Placed', value: formatDate(order['createdAt'])),
            _DetailLine(
              label: 'Customer',
              value:
                  '${order['firstName'] ?? ''} ${order['lastName'] ?? ''}'
                      .trim()
                      .isEmpty
                  ? (order['email']?.toString() ?? '—')
                  : '${order['firstName'] ?? ''} ${order['lastName'] ?? ''}'
                        .trim(),
            ),
            _DetailLine(
              label: 'Total',
              value: formatMoney(order['total']),
              emphasized: true,
            ),
            const SizedBox(height: 18),
            Text(
              'Items',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            if (items.isEmpty) const Text('No item details available.'),
            for (final value in items) ...[
              _DetailLine(
                label:
                    '${asJsonMap(value)['name'] ?? asJsonMap(value)['productName'] ?? 'Item'} × ${asJsonMap(value)['quantity'] ?? 1}',
                value: formatMoney(asJsonMap(value)['price']),
              ),
              if ((asJsonMap(value)['sellerName']?.toString() ?? '').isNotEmpty)
                _DetailLine(
                  label: 'Store',
                  value: asJsonMap(value)['sellerName'].toString(),
                ),
            ],
            if (fulfillments.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Store fulfillment',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              for (final value in fulfillments)
                _StoreFulfillmentCard(fulfillment: asJsonMap(value)),
            ],
            if (address.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Shipping address',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                [
                      address['addressLine1'],
                      address['city'],
                      address['region'],
                      address['country'],
                    ]
                    .where(
                      (part) =>
                          part != null && part.toString().trim().isNotEmpty,
                    )
                    .join(', '),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StoreFulfillmentCard extends StatelessWidget {
  const _StoreFulfillmentCard({required this.fulfillment});

  final Map<String, dynamic> fulfillment;

  @override
  Widget build(BuildContext context) {
    final instructions = fulfillment['deliveryInstructions']?.toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.storefront_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fulfillment['sellerName']?.toString() ?? 'Store',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                StatusPill(
                  label: fulfillment['status']?.toString() ?? 'pending',
                ),
              ],
            ),
            const SizedBox(height: 8),
            _DetailLine(
              label: 'COD status',
              value: fulfillment['codStatus']?.toString() ?? 'cash due',
            ),
            _DetailLine(
              label: 'Cash due',
              value: formatMoney(fulfillment['codAmount']),
            ),
            _DetailLine(
              label: 'Store delivery fee',
              value: formatMoney(fulfillment['deliveryFee']),
            ),
            if (asInt(fulfillment['deliveryEstimateDays']) > 0)
              _DetailLine(
                label: 'Delivery estimate',
                value: '${asInt(fulfillment['deliveryEstimateDays'])} days',
              ),
            if (instructions != null && instructions.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  instructions,
                  style: TextStyle(
                    color: Colors.blueGrey.shade700,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
