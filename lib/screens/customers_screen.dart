import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Admin customer directory (`/api/customers`) with a read-only detail sheet.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _customers = [];
  String? _error;
  bool _loading = true;
  int _total = 0;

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
      final query = <String, String>{'page': '1', 'limit': '40'};
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['search'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/customers', query: query),
      );
      final rows = response['customers'];
      if (!mounted) return;
      setState(() {
        _customers = rows is List ? rows.map(asJsonMap).toList() : [];
        _total = asInt(response['total']);
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load customers.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _customers.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _customers.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Search name or email',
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
                '$_total customers',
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
            child: _customers.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.people_outline,
                        title: 'No customers found',
                        message:
                            'Customers appear here after their first order.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: _customers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final customer = _customers[index];
                      return _CustomerCard(
                        customer: customer,
                        onTap: () => _showCustomer(customer),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  void _showCustomer(Map<String, dynamic> customer) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _CustomerDetails(session: widget.session, customer: customer),
    );
  }
}

String _customerName(Map<String, dynamic> customer) {
  final billing = asJsonMap(customer['billingAddress']);
  final name = '${billing['firstName'] ?? ''} ${billing['lastName'] ?? ''}'
      .trim();
  return name.isEmpty ? 'Customer' : name;
}

String _customerEmail(Map<String, dynamic> customer) {
  final billing = asJsonMap(customer['billingAddress']);
  final email =
      (customer['userId'] is Map
          ? asJsonMap(customer['userId'])['email']
          : null) ??
      billing['email'];
  return email?.toString() ?? '';
}

String _customerPhone(Map<String, dynamic> customer) {
  final billing = asJsonMap(customer['billingAddress']);
  final phone =
      (customer['userId'] is Map
          ? asJsonMap(customer['userId'])['phone']
          : null) ??
      billing['phone'];
  if (phone is Map) {
    return phone['e164']?.toString() ?? phone['number']?.toString() ?? '';
  }
  return phone?.toString() ?? '';
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.customer, required this.onTap});

  final Map<String, dynamic> customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = _customerName(customer);
    final email = _customerEmail(customer);
    final phone = _customerPhone(customer);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  name.substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    if (phone.isNotEmpty)
                      Text(
                        phone,
                        style: TextStyle(
                          color: Colors.blueGrey.shade500,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                formatDate(customer['createdAt']),
                style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerDetails extends StatefulWidget {
  const _CustomerDetails({required this.session, required this.customer});

  final AdminSession session;
  final Map<String, dynamic> customer;

  @override
  State<_CustomerDetails> createState() => _CustomerDetailsState();
}

class _CustomerDetailsState extends State<_CustomerDetails> {
  Map<String, dynamic>? _detail;
  String? _error;
  bool _loading = true;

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
      final id = widget.customer['_id']?.toString() ?? '';
      final result = asJsonMap(
        await widget.session.api.get('/api/customers/$id'),
      );
      if (!mounted) return;
      setState(() => _detail = result);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load customer details.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _customerName(widget.customer),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              Column(
                children: [
                  Text(_error!),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: const Text('Try again'),
                  ),
                ],
              )
            else
              ..._detailWidgets(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _detailWidgets(BuildContext context) {
    final detail = _detail ?? {};
    final user = asJsonMap(detail['user']);
    final billing = asJsonMap(detail['billingAddress']);
    final shipping = asJsonMap(detail['shippingAddress']);
    final addresses = (detail['addresses'] is List)
        ? (detail['addresses'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final paymentMethods = (detail['paymentMethods'] is List)
        ? (detail['paymentMethods'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final orders = (detail['orders'] is List)
        ? (detail['orders'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];

    final email = user['email']?.toString() ?? _customerEmail(widget.customer);
    final phone = () {
      final raw = user['phone'];
      if (raw is Map) {
        return raw['e164']?.toString() ?? raw['number']?.toString() ?? '';
      }
      return raw?.toString() ?? _customerPhone(widget.customer);
    }();

    return [
      _DetailRow(label: 'Email', value: email.isEmpty ? '—' : email),
      if (phone.isNotEmpty) _DetailRow(label: 'Phone', value: phone),
      _DetailRow(
        label: 'Joined',
        value: formatDate(widget.customer['createdAt']),
      ),
      if ((user['status']?.toString() ?? '').isNotEmpty)
        _DetailRow(label: 'Account status', value: user['status'].toString()),
      _DetailRow(label: 'Wallet', value: formatMoney(user['walletBalance'])),
      _DetailRow(
        label: 'Loyalty points',
        value: asInt(asJsonMap(user['loyalty'])['points']).toString(),
      ),
      _DetailRow(
        label: 'Saved addresses',
        value: addresses.isEmpty
            ? 'None'
            : addresses
                  .map(
                    (address) => [
                      address['label'],
                      address['addressLine1'] ?? address['street'],
                      address['city'],
                    ].where((part) => part != null).join(', '),
                  )
                  .join('\n'),
      ),
      _DetailRow(
        label: 'Payment methods',
        value: paymentMethods.isEmpty
            ? 'None'
            : paymentMethods
                  .map(
                    (method) =>
                        '${method['type'] ?? method['methodType'] ?? 'Method'}'
                        '${(method['isDefault'] == true) ? ' · default' : ''}',
                  )
                  .join('\n'),
      ),
      if (billing.isNotEmpty)
        _DetailRow(
          label: 'Billing',
          value: [billing['address'], billing['city'], billing['country']]
              .where((part) => part != null && part.toString().isNotEmpty)
              .join(', '),
        ),
      if (shipping.isNotEmpty)
        _DetailRow(
          label: 'Shipping',
          value:
              [
                    shipping['street'],
                    shipping['city'],
                    shipping['region'],
                    shipping['country'],
                  ]
                  .where((part) => part != null && part.toString().isNotEmpty)
                  .join(', '),
        ),
      const SizedBox(height: 14),
      Text(
        'Recent orders (${orders.length})',
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      if (orders.isEmpty)
        const Text('No orders yet.')
      else
        for (final order in orders)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '#${order['orderNumber']} · ${formatDate(order['createdAt'])}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                StatusPill(
                  label: order['orderStatus']?.toString() ?? 'pending',
                ),
                const SizedBox(width: 8),
                Text(
                  formatMoney(order['total']),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
    ];
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
