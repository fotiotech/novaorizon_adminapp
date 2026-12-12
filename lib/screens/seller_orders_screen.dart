import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

class SellerOrdersScreen extends StatefulWidget {
  const SellerOrdersScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SellerOrdersScreen> createState() => _SellerOrdersScreenState();
}

class _SellerOrdersScreenState extends State<SellerOrdersScreen> {
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _batches = [];
  Map<String, dynamic> _payoutDetails = {};
  bool _monetbilEnabled = false;
  bool _savingPayoutDetails = false;
  String? _error;
  bool _loading = true;
  String? _busyOrder;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.session.api.get('/api/sellers/me/orders'),
        widget.session.api.get('/api/sellers/me/payout-batches'),
        widget.session.api.get('/api/sellers/me/payout-details'),
      ]);
      final data = results[0];
      final batchResult = asJsonMap(results[1]);
      final payoutResult = asJsonMap(results[2]);
      if (!mounted) return;
      setState(() {
        _orders = data is List ? data.map(asJsonMap).toList() : [];
        final batches = batchResult['batches'];
        _batches = batches is List ? batches.map(asJsonMap).toList() : [];
        _payoutDetails = asJsonMap(payoutResult['payoutDetails']);
        _monetbilEnabled = payoutResult['monetbilEnabled'] == true;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load seller orders.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _update(Map<String, dynamic> order, String status) async {
    if (status == 'cancelled') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel this delivery?'),
          content: const Text(
            'The customer will not owe cash for your store’s items.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep order'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel delivery'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final orderNumber = order['orderNumber']?.toString() ?? '';
    setState(() => _busyOrder = orderNumber);
    try {
      await widget.session.api.patch(
        '/api/sellers/me/orders/${Uri.encodeComponent(orderNumber)}/fulfillment',
        body: {'status': status, 'codCollected': status == 'delivered'},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'delivered'
                  ? 'Delivery and COD collection recorded.'
                  : 'Seller order updated.',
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
      if (mounted) setState(() => _busyOrder = null);
    }
  }

  Future<void> _recordCashRefund(Map<String, dynamic> order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record COD refund?'),
        content: const Text(
          'The returned items were already received and verified. Confirm that your store has now paid the COD cash refund to the customer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cash returned'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final orderNumber = order['orderNumber']?.toString() ?? '';
    setState(() => _busyOrder = orderNumber);
    try {
      await widget.session.api.patch(
        '/api/sellers/me/orders/${Uri.encodeComponent(orderNumber)}/fulfillment',
        body: {
          'codRefunded': true,
          'note': 'Store confirmed COD cash refund after receiving and verifying the returned items.',
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Cash refund recorded.')));
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _busyOrder = null);
    }
  }

  Future<void> _verifyReturnedItems(Map<String, dynamic> order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Verify returned items?'),
        content: const Text(
          'Confirm that your store has received and checked the returned items. The COD refund becomes due after verification.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Verify items'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final orderNumber = order['orderNumber']?.toString() ?? '';
    setState(() => _busyOrder = orderNumber);
    try {
      await widget.session.api.patch(
        '/api/sellers/me/orders/${Uri.encodeComponent(orderNumber)}/fulfillment',
        body: {
          'returnItemsVerified': true,
          'note': 'Store received and verified the returned items.',
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Items verified. The COD refund is now due.'),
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
      if (mounted) setState(() => _busyOrder = null);
    }
  }

  Future<void> _editPayoutDetails() async {
    final beneficiary = TextEditingController(
      text: _payoutDetails['beneficiaryName']?.toString() ?? '',
    );
    final phone = TextEditingController(
      text: _payoutDetails['phone']?.toString() ?? '',
    );
    var operator =
        _payoutDetails['operator']?.toString() ?? 'CM_MTNMOBILEMONEY';
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Store payout details'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: beneficiary,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Account holder name',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile Money phone',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: operator,
                decoration: const InputDecoration(labelText: 'Operator'),
                items: const [
                  DropdownMenuItem(
                    value: 'CM_MTNMOBILEMONEY',
                    child: Text('MTN Mobile Money'),
                  ),
                  DropdownMenuItem(
                    value: 'CM_ORANGEMONEY',
                    child: Text('Orange Money'),
                  ),
                  DropdownMenuItem(
                    value: 'CM_EUMM',
                    child: Text('Express Union Mobile Money'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => operator = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'beneficiaryName': beneficiary.text.trim(),
                'phone': phone.text.trim(),
                'operator': operator,
              }),
              child: const Text('Save details'),
            ),
          ],
        ),
      ),
    );
    beneficiary.dispose();
    phone.dispose();
    if (!mounted || values == null) return;
    setState(() => _savingPayoutDetails = true);
    try {
      final result = await widget.session.api.patch(
        '/api/sellers/me/payout-details',
        body: values,
      );
      if (mounted) {
        setState(() {
          _payoutDetails = asJsonMap(asJsonMap(result)['payoutDetails']);
          _monetbilEnabled = asJsonMap(result)['monetbilEnabled'] == true;
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Payout details saved.')));
      }
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _savingPayoutDetails = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final payoutName = _payoutDetails['beneficiaryName']?.toString() ?? '';
    final payoutPhone = _payoutDetails['phone']?.toString() ?? '';
    final payoutOperator = _payoutDetails['operator']?.toString() ?? '';
    if (_loading && _orders.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _orders.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FULFILLMENT',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Seller orders',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Manage the items assigned to your store. Arrange delivery and collect cash on delivery directly from customers. Online allocations include delivery and are paid in weekly batches after the return window.',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Store payout details',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton(
                        onPressed: _savingPayoutDetails
                            ? null
                            : _editPayoutDetails,
                        child: Text(_savingPayoutDetails ? 'Saving…' : 'Edit'),
                      ),
                    ],
                  ),
                  Text(
                    payoutName.isNotEmpty
                        ? '$payoutName · $payoutPhone · $payoutOperator'
                        : 'Add a Mobile Money recipient for future online payout batches.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _monetbilEnabled
                          ? const Color(0xFFE8F6EE)
                          : const Color(0xFFFFF5D9),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _monetbilEnabled
                              ? Icons.check_circle
                              : Icons.pause_circle_outline,
                          size: 14,
                          color: _monetbilEnabled
                              ? const Color(0xFF137A49)
                              : const Color(0xFF9A6700),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _monetbilEnabled
                              ? 'Monetbil transfers enabled'
                              : 'Monetbil transfers disabled',
                          style: TextStyle(
                            color: _monetbilEnabled
                                ? const Color(0xFF137A49)
                                : const Color(0xFF9A6700),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Weekly payout batches',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Monday at 09:00 · eligible allocations include delivery and wait through the 15-business-day return window.',
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                    ),
                  ),
                  if (_batches.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('No payout batches yet.'),
                    ),
                  for (final batch in _batches.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('Week of ${batch['periodKey'] ?? '—'}'),
                      subtitle: Text(
                        '${formatMoney(batch['amount'])} · ${(batch['allocations'] is List ? (batch['allocations'] as List).length : 0)} orders · ${batch['processingNumber'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: StatusPill(
                        label: batch['status']?.toString() ?? 'queued',
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_orders.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No seller orders yet',
                message: 'Orders assigned to your store will appear here.',
              ),
            ),
          for (final order in _orders) ...[
            _SellerOrderCard(
              order: order,
              busy: _busyOrder == order['orderNumber']?.toString(),
              onUpdate: (status) => _update(order, status),
              onRefund: () => _recordCashRefund(order),
              onVerifyReturn: () => _verifyReturnedItems(order),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _SellerOrderCard extends StatelessWidget {
  const _SellerOrderCard({
    required this.order,
    required this.busy,
    required this.onUpdate,
    required this.onRefund,
    required this.onVerifyReturn,
  });

  final Map<String, dynamic> order;
  final bool busy;
  final ValueChanged<String> onUpdate;
  final VoidCallback onRefund;
  final VoidCallback onVerifyReturn;

  @override
  Widget build(BuildContext context) {
    final fulfillment = asJsonMap(order['fulfillment']);
    final customer = asJsonMap(order['customer']);
    final address = asJsonMap(order['deliveryAddress']);
    final payment = asJsonMap(fulfillment['payment']);
    final payout = asJsonMap(payment['payout']);
    final isCod =
        (payment['method']?.toString() ??
                order['paymentMethod']?.toString() ??
                '')
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z]'), '') ==
        'cashondelivery';
    final status = fulfillment['status']?.toString() ?? 'unknown';
    final next = order['orderStatus'] == 'cancelled'
        ? null
        : switch (status) {
            'awaiting_seller_confirmation' => ('Accept order', 'accepted'),
            'accepted' => ('Start preparing', 'preparing'),
            'preparing' => ('Ready for delivery', 'ready_for_pickup'),
            'ready_for_pickup' => ('Start delivery', 'out_for_delivery'),
            'out_for_delivery' => ('Delivered · record COD', 'delivered'),
            'delivery_failed' => ('Retry delivery', 'out_for_delivery'),
            _ => null,
          };
    final items = order['items'] is List
        ? (order['items'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order ${order['orderNumber'] ?? ''}',
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${customer['firstName'] ?? ''} ${customer['lastName'] ?? ''}'
                                .trim()
                                .isEmpty
                            ? 'Customer'
                            : '${customer['firstName'] ?? ''} ${customer['lastName'] ?? ''}'
                                  .trim(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        customer['phone']?.toString() ??
                            'No delivery phone supplied',
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: status),
              ],
            ),
            const SizedBox(height: 12),
            if ((fulfillment['returnStatus']?.toString() ?? 'not_requested') !=
                'not_requested') ...[
              Row(
                children: [
                  const Text('Return status: '),
                  StatusPill(
                    label: fulfillment['returnStatus']?.toString() ?? 'unknown',
                  ),
                ],
              ),
              if ((fulfillment['returnStatusNote']?.toString() ?? '')
                  .isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    'Return note: ${fulfillment['returnStatusNote']}',
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            Text(
              '${isCod ? 'Collect' : 'Store allocation'} ${formatMoney(payment['amount'] ?? fulfillment['codAmount'])}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            Text(
              'Includes ${formatMoney(fulfillment['deliveryFee'])} delivery · ${asInt(fulfillment['estimateDays'])} day estimate',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
            ),
            if (!isCod && payment['provider'] == 'monetbil')
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  'Weekly payout · ${payout['status'] ?? 'not configured'} · held through the return window',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 12,
                  ),
                ),
              ),
            if (status == 'awaiting_seller_confirmation' &&
                fulfillment['confirmationDeadline'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Confirm by ${DateTime.tryParse(fulfillment['confirmationDeadline'].toString())?.toLocal().toString() ?? ''}',
                  style: const TextStyle(
                    color: Color(0xFF9A6700),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (status == 'delivery_failed')
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Cash was not collected. Retry delivery or cancel this fulfillment.',
                  style: TextStyle(color: Color(0xFFB42318), fontSize: 12),
                ),
              ),
            const Divider(height: 22),
            Text(
              'YOUR ITEMS',
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 6),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${asInt(item['quantity'])} × ${item['name'] ?? 'Item'}${(item['variantLabel']?.toString() ?? '').isEmpty ? '' : ' · ${item['variantLabel']}'}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Text(
                      formatMoney(item['price']),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Text(
              'DELIVERY ADDRESS',
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              [
                    address['addressLine1'],
                    address['city'],
                    address['region'],
                    address['country'],
                  ]
                  .where(
                    (part) => part != null && part.toString().trim().isNotEmpty,
                  )
                  .join(', '),
              style: const TextStyle(fontSize: 13),
            ),
            if ((fulfillment['statusNote']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Note: ${fulfillment['statusNote']}',
                style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
              ),
            ],
            if (next != null ||
                fulfillment['returnStatus'] == 'approved_for_return' ||
                fulfillment['returnStatus'] == 'seller_refund_due' ||
                (order['orderStatus'] != 'cancelled' &&
                    [
                      'awaiting_seller_confirmation',
                      'accepted',
                      'preparing',
                      'ready_for_pickup',
                      'delivery_failed',
                    ].contains(status))) ...[
              const SizedBox(height: 13),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (next != null)
                    FilledButton(
                      onPressed: busy ? null : () => onUpdate(next.$2),
                      child: busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(next.$1),
                    ),
                  if (isCod &&
                      fulfillment['returnStatus'] == 'seller_refund_due' &&
                      fulfillment['returnItemsVerifiedAt'] != null)
                    FilledButton.tonal(
                      onPressed: busy ? null : onRefund,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Record COD refund'),
                    ),
                  if (fulfillment['returnStatus'] == 'approved_for_return' ||
                      (fulfillment['returnStatus'] == 'seller_refund_due' &&
                          fulfillment['returnItemsVerifiedAt'] == null))
                    FilledButton.tonal(
                      onPressed: busy ? null : onVerifyReturn,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Verify returned items'),
                    ),
                  if (order['orderStatus'] != 'cancelled' &&
                      status == 'out_for_delivery')
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => onUpdate('delivery_failed'),
                      child: const Text('Delivery failed'),
                    ),
                  if (order['orderStatus'] != 'cancelled' &&
                      [
                        'awaiting_seller_confirmation',
                        'accepted',
                        'preparing',
                        'ready_for_pickup',
                        'delivery_failed',
                      ].contains(status))
                    OutlinedButton(
                      onPressed: busy ? null : () => onUpdate('cancelled'),
                      child: const Text('Cancel delivery'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
