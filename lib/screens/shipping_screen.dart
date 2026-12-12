import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Delivery operations: shipments (`/api/shipping`) and platform carriers
/// (`/api/carriers`).
class ShippingScreen extends StatelessWidget {
  const ShippingScreen({super.key, required this.session});

  final AdminSession session;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            labelColor: Theme.of(context).colorScheme.primary,
            indicatorColor: Theme.of(context).colorScheme.primary,
            tabs: const [
              Tab(text: 'Shipments'),
              Tab(text: 'Carriers'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _ShipmentsTab(session: session),
                _CarriersTab(session: session),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ------------------------------- shipments ------------------------------- */

const Map<String, List<String>> _shipmentTransitions = {
  'pending': ['assigned', 'cancelled'],
  'processing': ['assigned', 'cancelled'],
  'assigned': ['in_transit'],
  'in_transit': ['delivered'],
  'delivered': ['completed', 'returned'],
  'returned': [],
  'completed': [],
  'cancelled': [],
};

String _shipmentStatusLabel(String status) {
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

class _ShipmentsTab extends StatefulWidget {
  const _ShipmentsTab({required this.session});

  final AdminSession session;

  @override
  State<_ShipmentsTab> createState() => _ShipmentsTabState();
}

class _ShipmentsTabState extends State<_ShipmentsTab> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _shipments = [];
  String _filter = 'all';
  String? _error;
  bool _loading = true;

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
      final response = await widget.session.api.get('/api/shipping');
      if (!mounted) return;
      setState(() {
        _shipments = response is List ? response.map(asJsonMap).toList() : [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load shipments.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleShipments {
    final query = _searchController.text.trim().toLowerCase();
    return _shipments.where((shipment) {
      final status = shipment['status']?.toString() ?? '';
      if (_filter != 'all' && status != _filter) return false;
      if (query.isEmpty) return true;
      final haystack = [
        shipment['orderNumber'],
        shipment['trackingNumber'],
        shipment['carrier'],
        shipment['customerName'],
        shipment['customerEmail'],
        asJsonMap(shipment['address'])['city'],
      ].whereType<Object>().map((value) => value.toString().toLowerCase());
      return haystack.any((value) => value.contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _shipments.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _shipments.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleShipments;
    final statuses = <String>{};
    for (final shipment in _shipments) {
      final status = shipment['status']?.toString() ?? '';
      if (status.isNotEmpty) statuses.add(status);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search order, tracking, carrier or customer',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  showCheckmark: false,
                  selected: _filter == 'all',
                  onSelected: (_) => setState(() => _filter = 'all'),
                ),
                const SizedBox(width: 6),
                for (final status in statuses) ...[
                  ChoiceChip(
                    label: Text(_shipmentStatusLabel(status)),
                    showCheckmark: false,
                    selected: _filter == status,
                    onSelected: (_) => setState(() => _filter = status),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              Text(
                '${visible.length} shipment${visible.length == 1 ? '' : 's'}',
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
                    children: const [
                      EmptyState(
                        icon: Icons.local_shipping_outlined,
                        title: 'No shipments found',
                        message:
                            'Shipment records appear once stores add tracking.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _ShipmentCard(
                      shipment: visible[index],
                      onTap: () => _showShipment(visible[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showShipment(Map<String, dynamic> shipment) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _ShipmentDetails(
        session: widget.session,
        shipment: shipment,
        onChanged: (message) {
          Navigator.of(sheetContext).pop();
          _load();
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        },
      ),
    );
  }
}

class _ShipmentCard extends StatelessWidget {
  const _ShipmentCard({required this.shipment, required this.onTap});

  final Map<String, dynamic> shipment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = shipment['status']?.toString() ?? 'processing';
    final orderNumber = shipment['orderNumber']?.toString();
    final tracking = shipment['trackingNumber']?.toString();
    final carrier = shipment['carrier']?.toString() ?? '';
    final method = shipment['shippingMethod']?.toString() ?? '';
    final address = asJsonMap(shipment['address']);
    final place = [
      address['city'],
      address['country'],
    ].where((part) => part != null && part.toString().isNotEmpty).join(', ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      orderNumber == null
                          ? (tracking?.isNotEmpty == true
                                ? 'Tracking $tracking'
                                : 'Shipment')
                          : 'Order #$orderNumber',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  StatusPill(label: status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (carrier.isNotEmpty) carrier,
                  if (method.isNotEmpty) _shipmentStatusLabel(method),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if (tracking?.isNotEmpty == true) 'Tracking $tracking',
                        if (place.isNotEmpty) place,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Text(
                    formatMoney(shipment['shippingCost']),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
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

class _ShipmentDetails extends StatefulWidget {
  const _ShipmentDetails({
    required this.session,
    required this.shipment,
    required this.onChanged,
  });

  final AdminSession session;
  final Map<String, dynamic> shipment;
  final void Function(String message) onChanged;

  @override
  State<_ShipmentDetails> createState() => _ShipmentDetailsState();
}

class _ShipmentDetailsState extends State<_ShipmentDetails> {
  bool _busy = false;
  String? _error;

  Future<void> _updateStatus(String currentStatus) async {
    final next = _shipmentTransitions[currentStatus] ?? const <String>[];
    if (next.isEmpty) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Update shipment status'),
        children: [
          for (final status in next)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(status),
              child: Row(
                children: [
                  StatusPill(label: status),
                  const SizedBox(width: 10),
                  Text(_shipmentStatusLabel(status)),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api.patch(
        '/api/shipping/${widget.shipment['_id']}',
        body: {'status': selected},
      );
      if (!mounted) return;
      widget.onChanged(
        'Shipment marked ${_shipmentStatusLabel(selected).toLowerCase()}.',
      );
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not update the shipment.';
        });
      }
    }
  }

  Future<void> _editTracking() async {
    final controller = TextEditingController(
      text: widget.shipment['trackingNumber']?.toString() ?? '',
    );
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tracking number'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Tracking number',
            hintText: 'Leave empty to clear',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api.patch(
        '/api/shipping/${widget.shipment['_id']}',
        body: {'trackingNumber': value},
      );
      if (!mounted) return;
      widget.onChanged('Tracking number updated.');
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not update the tracking number.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shipment = widget.shipment;
    final status = shipment['status']?.toString() ?? 'processing';
    final address = asJsonMap(shipment['address']);
    final orderNumber = shipment['orderNumber']?.toString();
    final tracking = shipment['trackingNumber']?.toString() ?? '';
    final customerName = shipment['customerName']?.toString() ?? '';
    final customerEmail = shipment['customerEmail']?.toString() ?? '';
    final transitions = _shipmentTransitions[status] ?? const <String>[];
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    orderNumber == null ? 'Shipment' : 'Order #$orderNumber',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                StatusPill(label: status),
              ],
            ),
            const SizedBox(height: 12),
            if (customerName.isNotEmpty || customerEmail.isNotEmpty)
              _DetailLine(
                label: 'Customer',
                value: [
                  customerName,
                  customerEmail,
                ].where((part) => part.isNotEmpty).join(' · '),
              ),
            _DetailLine(
              label: 'Carrier',
              value: [
                shipment['carrier']?.toString() ?? '',
                _shipmentStatusLabel(
                  shipment['shippingMethod']?.toString() ?? '',
                ),
              ].where((part) => part.isNotEmpty).join(' · '),
            ),
            _DetailLine(
              label: 'Shipping cost',
              value: formatMoney(shipment['shippingCost']),
            ),
            _DetailLine(
              label: 'Tracking',
              value: tracking.isEmpty ? 'Not set' : tracking,
            ),
            _DetailLine(
              label: 'Address',
              value:
                  [
                        address['street'],
                        address['city'],
                        address['region'],
                        address['postalCode'],
                        address['country'],
                      ]
                      .where(
                        (part) =>
                            part != null && part.toString().trim().isNotEmpty,
                      )
                      .join(', '),
            ),
            _DetailLine(
              label: 'Created',
              value: formatDate(shipment['createdAt']),
            ),
            if (shipment['shippedAt'] != null)
              _DetailLine(
                label: 'Shipped',
                value: formatDate(shipment['shippedAt']),
              ),
            if (shipment['deliveredAt'] != null)
              _DetailLine(
                label: 'Delivered',
                value: formatDate(shipment['deliveredAt']),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 18),
            if (_busy)
              const Center(
                child: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (transitions.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () => _updateStatus(status),
                      icon: const Icon(Icons.local_shipping_outlined, size: 18),
                      label: const Text('Update status'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _editTracking,
                    icon: const Icon(Icons.tag_rounded, size: 18),
                    label: const Text('Edit tracking'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/* -------------------------------- carriers ------------------------------- */

class _CarriersTab extends StatefulWidget {
  const _CarriersTab({required this.session});

  final AdminSession session;

  @override
  State<_CarriersTab> createState() => _CarriersTabState();
}

class _CarriersTabState extends State<_CarriersTab> {
  List<Map<String, dynamic>> _carriers = [];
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
      final response = await widget.session.api.get('/api/carriers');
      if (!mounted) return;
      setState(() {
        _carriers = response is List ? response.map(asJsonMap).toList() : [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load carriers.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? carrier]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _CarrierEditor(session: widget.session, carrier: carrier),
    );
    if (saved == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            carrier == null ? 'Carrier added.' : 'Carrier updated.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _carriers.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _carriers.isEmpty) {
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
                  '${_carriers.length} platform carrier${_carriers.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add carrier'),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _carriers.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.local_shipping_outlined,
                        title: 'No carriers yet',
                        message:
                            'Add a carrier with its regions and base prices.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: _carriers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final carrier = _carriers[index];
                      final regions = carrier['regionsServed'] is List
                          ? (carrier['regionsServed'] as List).length
                          : 0;
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          onTap: () => _edit(carrier),
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Icon(
                              Icons.local_shipping_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          title: Text(
                            carrier['name']?.toString() ?? 'Carrier',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              carrier['contact']?.toString() ?? '',
                              '$regions region${regions == 1 ? '' : 's'}',
                            ].where((part) => part.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _CarrierEditor extends StatefulWidget {
  const _CarrierEditor({required this.session, this.carrier});

  final AdminSession session;
  final Map<String, dynamic>? carrier;

  @override
  State<_CarrierEditor> createState() => _CarrierEditorState();
}

class _RegionRow {
  _RegionRow({String region = '', String price = '', String delivery = ''})
    : region = TextEditingController(text: region),
      price = TextEditingController(text: price),
      delivery = TextEditingController(text: delivery);

  final TextEditingController region;
  final TextEditingController price;
  final TextEditingController delivery;

  void dispose() {
    region.dispose();
    price.dispose();
    delivery.dispose();
  }
}

class _CarrierEditorState extends State<_CarrierEditor> {
  late final TextEditingController _name;
  late final TextEditingController _contact;
  late final TextEditingController _email;
  late final TextEditingController _costWeight;
  late final List<_RegionRow> _regions;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final carrier = widget.carrier ?? {};
    _name = TextEditingController(text: carrier['name']?.toString() ?? '');
    _contact = TextEditingController(
      text: carrier['contact']?.toString() ?? '',
    );
    _email = TextEditingController(text: carrier['email']?.toString() ?? '');
    _costWeight = TextEditingController(
      text: asDouble(carrier['costWeight']).toString(),
    );
    _regions = [];
    final regions = carrier['regionsServed'];
    if (regions is List) {
      for (final value in regions.map(asJsonMap)) {
        _regions.add(
          _RegionRow(
            region: value['region']?.toString() ?? '',
            price: asDouble(value['basePrice']).toString(),
            delivery: value['averageDeliveryTime']?.toString() ?? '',
          ),
        );
      }
    }
    if (_regions.isEmpty) _regions.add(_RegionRow());
  }

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _email.dispose();
    _costWeight.dispose();
    for (final row in _regions) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete carrier?'),
        content: const Text(
          'The carrier is removed from the platform list and unassigned from '
          'products. Existing shipments keep their carrier name.',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.delete(
        '/api/carriers/${widget.carrier!['_id']}',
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
          _error = 'Could not delete the carrier.';
        });
      }
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final contact = _contact.text.trim();
    if (name.isEmpty || contact.isEmpty) {
      setState(() => _error = 'Name and contact are required.');
      return;
    }
    final regions = <Map<String, dynamic>>[];
    for (final row in _regions) {
      final region = row.region.text.trim();
      if (region.isEmpty) continue;
      final price = double.tryParse(row.price.text.trim());
      if (price == null || price < 0) {
        setState(() => _error = 'Each region needs a valid base price.');
        return;
      }
      if (row.delivery.text.trim().isEmpty) {
        setState(() => _error = 'Each region needs an average delivery time.');
        return;
      }
      regions.add({
        'region': region,
        'basePrice': price,
        'averageDeliveryTime': row.delivery.text.trim(),
      });
    }
    if (regions.isEmpty) {
      setState(() => _error = 'Add at least one region.');
      return;
    }
    final payload = {
      'name': name,
      'contact': contact,
      'email': _email.text.trim(),
      'costWeight': double.tryParse(_costWeight.text.trim()) ?? 0,
      'regionsServed': regions,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final carrierId = widget.carrier?['_id'];
      if (carrierId == null) {
        await widget.session.api.post('/api/carriers', body: payload);
      } else {
        await widget.session.api.patch(
          '/api/carriers/$carrierId',
          body: payload,
        );
      }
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
          _error = 'Could not save the carrier.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.carrier == null ? 'Add carrier' : 'Edit carrier',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Carrier name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _contact,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Contact phone'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Contact email (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _costWeight,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Cost weight',
                  helperText: 'Pricing weight used by shipping calculation',
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    'Regions served',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () => setState(() => _regions.add(_RegionRow())),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add region'),
                  ),
                ],
              ),
              for (var index = 0; index < _regions.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _regions[index].region,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Region',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _regions[index].price,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Base price',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _regions[index].delivery,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Delivery time',
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove region',
                        onPressed: _saving || _regions.length == 1
                            ? null
                            : () {
                                setState(() {
                                  _regions.removeAt(index).dispose();
                                });
                              },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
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
                  if (widget.carrier != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: _saving ? null : _delete,
                      child: const Text('Delete'),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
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

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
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
