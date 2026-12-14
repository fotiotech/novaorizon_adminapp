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
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _orders = [];
  String _view = 'orders';
  String _refundStatus = 'all';
  String _orderStatusFilter = 'all';
  String _paymentStatusFilter = 'all';
  String? _error;
  bool _loading = true;
  int _total = 0;
  int _page = 1;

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

  int get _totalPages {
    if (_total <= 0) return 1;
    return ((_total + _pageSize - 1) ~/ _pageSize).clamp(1, 1 << 31);
  }

  bool get _canDeleteOrders => widget.session.user?.role == 'admin';

  Future<void> _load({bool resetPage = false}) async {
    if (resetPage) _page = 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{'page': '$_page', 'limit': '$_pageSize'};
      if (_view == 'refunds') {
        query['orderStatus'] = 'return_requested';
      } else if (_orderStatusFilter != 'all') {
        query['orderStatus'] = _orderStatusFilter;
      }
      if (_paymentStatusFilter != 'all') {
        query['paymentStatus'] = _paymentStatusFilter;
      }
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
        final currentPage = asInt(response['currentPage']);
        if (currentPage > 0) _page = currentPage;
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
    final visible = _view == 'orders'
        ? _orders
        : _orders
              .where(
                (order) =>
                    _refundStatus == 'all' ||
                    _refundStatusOf(order) == _refundStatus,
              )
              .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(resetPage: true),
            decoration: InputDecoration(
              hintText: _view == 'refunds'
                  ? 'Search return request or customer'
                  : 'Search order, customer or email',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                onPressed: () => _load(resetPage: true),
                tooltip: 'Search',
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Orders'),
                selected: _view == 'orders',
                onSelected: (_) {
                  if (_view == 'orders') return;
                  setState(() {
                    _view = 'orders';
                    _refundStatus = 'all';
                  });
                  _load(resetPage: true);
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Return requests'),
                selected: _view == 'refunds',
                onSelected: (_) {
                  if (_view == 'refunds') return;
                  setState(() {
                    _view = 'refunds';
                    _refundStatus = 'all';
                  });
                  _load(resetPage: true);
                },
              ),
            ],
          ),
        ),
        if (_view == 'orders')
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _orderStatusFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Order status',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final value in _orderStatusFilters)
                        DropdownMenuItem(
                          value: value,
                          child: Text(
                            value == 'all'
                                ? 'All statuses'
                                : _orderStatusLabel(value),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value == null || value == _orderStatusFilter) {
                              return;
                            }
                            setState(() => _orderStatusFilter = value);
                            _load(resetPage: true);
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _paymentStatusFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Payment status',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final value in _paymentStatusFilters)
                        DropdownMenuItem(
                          value: value,
                          child: Text(
                            value == 'all'
                                ? 'All payments'
                                : _orderStatusLabel(value),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value == null ||
                                value == _paymentStatusFilter) {
                              return;
                            }
                            setState(() => _paymentStatusFilter = value);
                            _load(resetPage: true);
                          },
                  ),
                ),
              ],
            ),
          ),
        if (_view == 'refunds')
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final value in const [
                    'all',
                    'pending',
                    'approved',
                    'rejected',
                  ])
                    ChoiceChip(
                      label: Text(
                        value == 'all'
                            ? 'All'
                            : value == 'pending'
                            ? 'Pending'
                            : value == 'approved'
                            ? 'Refund due'
                            : 'Rejected',
                      ),
                      selected: _refundStatus == value,
                      onSelected: (_) => setState(() => _refundStatus = value),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Row(
            children: [
              Text(
                _view == 'refunds'
                    ? '$_total return requests'
                    : '$_total orders',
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
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      EmptyState(
                        icon: _view == 'refunds'
                            ? Icons.replay_rounded
                            : Icons.receipt_long_outlined,
                        title: _view == 'refunds'
                            ? 'No return requests'
                            : 'No orders found',
                        message: _view == 'refunds'
                            ? 'Customer return requests will appear here.'
                            : 'New orders will show up here.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _view == 'refunds'
                        ? _ReturnCard(
                            order: visible[index],
                            onTap: () => _showOrder(context, visible[index]),
                          )
                        : _OrderCard(
                            order: visible[index],
                            onTap: () => _showOrder(context, visible[index]),
                          ),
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

  bool get _usesStoreOrders =>
      widget.session.user?.role == 'seller' ||
      (widget.session.user?.role == 'admin' &&
          widget.session.sellerStoreId != null);

  void _showOrder(BuildContext context, Map<String, dynamic> order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _OrderDetails(
        order: order,
        session: widget.session,
        canDelete: _canDeleteOrders,
        onDone: (message) {
          Navigator.of(sheetContext).pop();
          _load();
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        },
      ),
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

String _refundStatusOf(Map<String, dynamic> item) {
  final paymentStatus = item['paymentStatus']?.toString() ?? '';
  final returnStatus = item['returnStatus']?.toString() ?? '';
  if (paymentStatus == 'refunded' ||
      const [
        'approved_for_return',
        'items_verified',
        'refunded',
      ].contains(returnStatus)) {
    return 'approved';
  }
  final states = _sellerReturnStates(item);
  if (states.any(
    (value) => const [
      'approved_for_return',
      'seller_refund_due',
      'refunded',
    ].contains(value),
  )) {
    return 'approved';
  }
  if (states.isNotEmpty && states.every((value) => value == 'rejected')) {
    return 'rejected';
  }
  final orderStatus = item['orderStatus']?.toString() ?? '';
  final reason = item['returnReason']?.toString().toLowerCase() ?? '';
  if (const ['delivered', 'completed'].contains(orderStatus) &&
      reason.contains('rejected')) {
    return 'rejected';
  }
  return 'pending';
}

List<String> _sellerReturnStates(Map<String, dynamic> item) {
  final groups = item['sellerFulfillments'];
  if (groups is! List) return const [];
  return groups
      .map(asJsonMap)
      .map((group) => group['returnStatus']?.toString() ?? '')
      .where((value) => value.isNotEmpty)
      .toList();
}

String? _refundProgress(Map<String, dynamic> item) {
  final status = item['returnStatus']?.toString() ?? '';
  if (status == 'approved_for_return') {
    return 'Return approved · waiting for items to be verified';
  }
  if (status == 'items_verified') return 'Items verified · refund due';
  if (status == 'refunded') return 'Refund completed';
  final states = _sellerReturnStates(item);
  if (states.contains('seller_refund_due')) {
    return 'Items verified · refund due';
  }
  if (states.contains('approved_for_return')) {
    return 'Return approved · waiting for store to receive items';
  }
  if (states.contains('refunded')) return 'Refund completed';
  return null;
}

/// Return-request row used by the refunds view; tapping opens the shared order
/// sheet where approve / reject / verify-return actions live.
class _ReturnCard extends StatelessWidget {
  const _ReturnCard({required this.order, required this.onTap});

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
    final status = _refundStatusOf(order);
    final progress = _refundProgress(order);
    final reason = order['returnReason']?.toString() ?? '';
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
                  StatusPill(
                    label: status == 'approved' ? 'refund due' : status,
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                customer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.blueGrey.shade700, fontSize: 13),
              ),
              if (reason.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (progress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    progress,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: 11),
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

class _OrderDetails extends StatefulWidget {
  const _OrderDetails({
    required this.order,
    required this.session,
    required this.canDelete,
    required this.onDone,
  });

  final Map<String, dynamic> order;
  final AdminSession session;
  final bool canDelete;
  final void Function(String message) onDone;

  @override
  State<_OrderDetails> createState() => _OrderDetailsState();
}

class _OrderDetailsState extends State<_OrderDetails> {
  bool _busy = false;
  String? _error;

  Map<String, dynamic> get order => widget.order;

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
      widget.onDone(successMessage);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _error = exception.message;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'The action failed. Check your connection and try again.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _updateStatus() async {
    final orderNumber = order['orderNumber']?.toString() ?? '';
    final current = order['orderStatus']?.toString() ?? 'pending';
    final next = _orderTransitions[current] ?? const <String>[];
    if (next.isEmpty) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Update order status'),
        children: [
          for (final status in next)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(status),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    StatusPill(label: status),
                    const SizedBox(width: 10),
                    Text(_orderStatusLabel(status)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    await _run(
      () => widget.session.api.patch(
        '/api/orders/$orderNumber/status',
        body: {'orderStatus': selected},
      ),
      'Order marked ${_orderStatusLabel(selected).toLowerCase()}.',
    );
  }

  Future<void> _markPaymentReceived() async {
    final orderNumber = order['orderNumber']?.toString() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mark payment received?'),
        content: const Text(
          'Use this for cash/offline payments. The server will release stock '
          'for fulfilment and notify the customer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Mark paid'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.session.api.patch(
        '/api/orders/$orderNumber/status',
        body: {'paymentStatus': 'paid'},
      ),
      'Payment marked as received.',
    );
  }

  Future<void> _resolveReturn(String action) async {
    final orderNumber = order['orderNumber']?.toString() ?? '';
    final descriptions = {
      'approve':
          'Approve this return? Refund is arranged after the store '
          'receives and verifies the returned items.',
      'reject': 'Reject this return request? The order goes back to delivered.',
      'verify_return':
          'Confirm the returned items were received? The refund becomes due.',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          action == 'approve'
              ? 'Approve return'
              : action == 'reject'
              ? 'Reject return'
              : 'Verify returned items',
        ),
        content: Text(descriptions[action] ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.session.api.post(
        '/api/orders/$orderNumber/return/resolve',
        body: {'action': action},
      ),
      action == 'approve'
          ? 'Return approved.'
          : action == 'reject'
          ? 'Return rejected.'
          : 'Returned items verified.',
    );
  }

  Future<void> _deleteOrder() async {
    final orderNumber = order['orderNumber']?.toString() ?? '';
    if (orderNumber.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete order #$orderNumber?'),
        content: const Text(
          'This permanently removes the order and releases any reserved stock. '
          'It cannot be undone.',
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
            child: const Text('Delete order'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.session.api.delete(
        '/api/orders/${Uri.encodeComponent(orderNumber)}',
      ),
      'Order #$orderNumber deleted.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = order['products'] is List
        ? order['products'] as List
        : const [];
    final fulfillments = order['sellerFulfillments'] is List
        ? order['sellerFulfillments'] as List
        : const [];
    final address = asJsonMap(order['shippingAddress']);
    final orderStatus = order['orderStatus']?.toString() ?? 'pending';
    final paymentStatus = order['paymentStatus']?.toString() ?? 'unpaid';
    final returnStatus = order['returnStatus']?.toString() ?? '';
    final nextStatuses = _orderTransitions[orderStatus] ?? const <String>[];
    final canMarkPaid =
        !['paid', 'refunded'].contains(paymentStatus) &&
        !['cancelled', 'returned'].contains(orderStatus);
    final showReturnActions = orderStatus == 'return_requested';
    final showVerifyReturn = returnStatus == 'approved_for_return';
    final showDelete =
        widget.canDelete && (order['orderNumber']?.toString() ?? '').isNotEmpty;
    final hasActions =
        nextStatuses.isNotEmpty ||
        canMarkPaid ||
        showReturnActions ||
        showVerifyReturn ||
        showDelete;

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
                StatusPill(label: orderStatus),
                StatusPill(label: paymentStatus),
                if (returnStatus.isNotEmpty) StatusPill(label: returnStatus),
              ],
            ),
            if (hasActions) ...[
              const SizedBox(height: 18),
              Text(
                'Actions',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (_busy)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Updating…',
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (showVerifyReturn)
                      FilledButton.icon(
                        onPressed: () => _resolveReturn('verify_return'),
                        icon: const Icon(Icons.inventory_outlined, size: 18),
                        label: const Text('Verify returned items'),
                      ),
                    if (showReturnActions && !showVerifyReturn) ...[
                      FilledButton.icon(
                        onPressed: () => _resolveReturn('approve'),
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Approve return'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _resolveReturn('reject'),
                        icon: const Icon(Icons.cancel_outlined, size: 18),
                        label: const Text('Reject return'),
                      ),
                    ],
                    if (nextStatuses.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: _updateStatus,
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Update status'),
                      ),
                    if (canMarkPaid)
                      OutlinedButton.icon(
                        onPressed: _markPaymentReceived,
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: const Text('Mark payment received'),
                      ),
                    if (showDelete)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: _deleteOrder,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Delete order'),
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
            ],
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

const List<String> _orderStatusFilters = [
  'all',
  'pending',
  'confirmed',
  'processing',
  'shipped',
  'delivered',
  'return_requested',
  'returned',
  'cancelled',
];

const List<String> _paymentStatusFilters = [
  'all',
  'pending',
  'cod_pending',
  'partially_paid',
  'paid',
  'failed',
  'cancelled',
  'refunded',
];

const Map<String, List<String>> _orderTransitions = {
  'pending': ['confirmed', 'cancelled'],
  'confirmed': ['processing', 'cancelled'],
  'processing': ['shipped', 'cancelled'],
  'shipped': ['delivered'],
  'delivered': ['return_requested'],
  'return_requested': ['returned', 'delivered'],
  'returned': [],
  'cancelled': [],
};

String _orderStatusLabel(String status) {
  if (status.isEmpty) return 'Unknown';
  final words = status.replaceAll('_', ' ').split(' ');
  return words
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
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
