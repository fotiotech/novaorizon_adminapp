import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final seller = widget.seller;
    if (seller == null ||
        seller['status'] == 'draft' ||
        seller['status'] == 'rejected') {
      return _SellerApplicationForm(
        session: widget.session,
        seller: seller,
        onSaved: widget.onSellerChanged,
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

class _SellerApplicationForm extends StatefulWidget {
  const _SellerApplicationForm({
    required this.session,
    required this.seller,
    required this.onSaved,
  });

  final AdminSession session;
  final Map<String, dynamic>? seller;
  final ValueChanged<Map<String, dynamic>?> onSaved;

  @override
  State<_SellerApplicationForm> createState() => _SellerApplicationFormState();
}

class _SellerApplicationFormState extends State<_SellerApplicationForm> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final seller = widget.seller ?? const <String, dynamic>{};
    final address = asJsonMap(seller['pickupAddress']);
    _controllers = {
      'businessName': TextEditingController(
        text: seller['businessName']?.toString() ?? '',
      ),
      'legalName': TextEditingController(
        text: seller['legalName']?.toString() ?? '',
      ),
      'email': TextEditingController(
        text: seller['email']?.toString() ?? widget.session.user?.email ?? '',
      ),
      'phone': TextEditingController(text: seller['phone']?.toString() ?? ''),
      'website': TextEditingController(
        text: seller['website']?.toString() ?? '',
      ),
      'registrationNumber': TextEditingController(
        text: seller['registrationNumber']?.toString() ?? '',
      ),
      'street': TextEditingController(
        text: address['street']?.toString() ?? '',
      ),
      'city': TextEditingController(text: address['city']?.toString() ?? ''),
      'region': TextEditingController(
        text: address['region']?.toString() ?? '',
      ),
      'country': TextEditingController(
        text: address['country']?.toString() ?? 'CM',
      ),
      'deliveryRegions': TextEditingController(
        text: (seller['deliveryRegions'] as List? ?? const []).join(', '),
      ),
      'deliveryFee': TextEditingController(
        text: seller['deliveryFee']?.toString() ?? '0',
      ),
      'freeDeliveryThreshold': TextEditingController(
        text: seller['freeDeliveryThreshold']?.toString() ?? '',
      ),
      'estimatedDeliveryDays': TextEditingController(
        text: seller['estimatedDeliveryDays']?.toString() ?? '3',
      ),
      'deliveryInstructions': TextEditingController(
        text: seller['deliveryInstructions']?.toString() ?? '',
      ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String value(String key) => _controllers[key]!.text.trim();

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final response = await widget.session.api.post(
        '/api/sellers/apply',
        body: {
          'businessName': value('businessName'),
          'legalName': value('legalName'),
          'email': value('email'),
          'phone': value('phone'),
          'website': value('website'),
          'registrationNumber': value('registrationNumber'),
          'pickupAddress': {
            'street': value('street'),
            'city': value('city'),
            'region': value('region'),
            'country': value('country').toUpperCase(),
          },
          'deliveryRegions': value('deliveryRegions')
              .split(',')
              .map((region) => region.trim())
              .where((region) => region.isNotEmpty)
              .toList(),
          'deliveryFee': double.tryParse(value('deliveryFee')) ?? -1,
          'freeDeliveryThreshold': value('freeDeliveryThreshold').isEmpty
              ? null
              : double.tryParse(value('freeDeliveryThreshold')),
          'estimatedDeliveryDays':
              int.tryParse(value('estimatedDeliveryDays')) ?? 3,
          'deliveryInstructions': value('deliveryInstructions'),
        },
      );
      final seller = asJsonMap(response);
      await widget.session.refreshUser();
      widget.onSaved(seller);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Seller account active. You can start listing products.',
            ),
          ),
        );
      }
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
    final rejected = widget.seller?['status'] == 'rejected';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        _PageHeading(
          eyebrow: 'Sell on Novaorizon',
          title: 'Set up your seller account',
          subtitle: 'Seller accounts are free during launch. You arrange delivery and collect cash from customers directly.',
        ),
        if (rejected) ...[
          Card(
            color: const Color(0xFFFFF5D9),
            child: ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('Changes requested'),
              subtitle: Text(
                widget.seller?['statusNote']?.toString() ??
                    'Review your details and resubmit.',
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Card(
          child: Form(
            key: _formKey,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _textField('businessName', 'Store name', required: true),
                  _textField(
                    'legalName',
                    'Legal business name',
                    required: true,
                  ),
                  _textField(
                    'email',
                    'Contact email',
                    required: true,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  _textField(
                    'phone',
                    'Phone',
                    required: true,
                    keyboardType: TextInputType.phone,
                  ),
                  _textField(
                    'website',
                    'Website (optional)',
                    keyboardType: TextInputType.url,
                  ),
                  _textField(
                    'registrationNumber',
                    'Registration number (optional)',
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(),
                  ),
                  Text(
                    'Pickup and delivery',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _textField('street', 'Pickup street address', required: true),
                  _textField('city', 'City', required: true),
                  _textField('region', 'Region', required: true),
                  _textField(
                    'country',
                    'Country code (2 letters)',
                    required: true,
                    maxLength: 2,
                  ),
                  _textField(
                    'deliveryRegions',
                    'Delivery regions (comma-separated)',
                    required: true,
                  ),
                  _textField(
                    'deliveryFee',
                    'Delivery fee (CFA)',
                    required: true,
                    keyboardType: TextInputType.number,
                  ),
                  _textField(
                    'freeDeliveryThreshold',
                    'Free delivery above (optional)',
                    keyboardType: TextInputType.number,
                  ),
                  _textField(
                    'estimatedDeliveryDays',
                    'Estimated delivery days',
                    required: true,
                    keyboardType: TextInputType.number,
                  ),
                  _textField(
                    'deliveryInstructions',
                    'Delivery instructions (optional)',
                    maxLines: 3,
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Activate seller account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _textField(
    String key,
    String label, {
    bool required = false,
    TextInputType? keyboardType,
    int? maxLength,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: _controllers[key],
      keyboardType: keyboardType,
      maxLength: maxLength,
      maxLines: maxLines,
      textCapitalization: key == 'country'
          ? TextCapitalization.characters
          : TextCapitalization.none,
      decoration: InputDecoration(labelText: label),
      validator: required
          ? (text) => (text?.trim().isEmpty ?? true) ? 'Required' : null
          : null,
    ),
  );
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
