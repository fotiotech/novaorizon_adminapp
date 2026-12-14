import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Seller delivery settings and store-owned carriers.
///
/// Loads the seller's stores, then the selected store's delivery terms and the
/// carriers that belong to that store. Account/profile fields are preserved
/// untouched when saving because the store update endpoint validates them.
class SellerShippingScreen extends StatefulWidget {
  const SellerShippingScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SellerShippingScreen> createState() => _SellerShippingScreenState();
}

class _SellerShippingScreenState extends State<SellerShippingScreen> {
  final _regions = TextEditingController();
  final _deliveryFee = TextEditingController();
  final _threshold = TextEditingController();
  final _deliveryDays = TextEditingController();
  final _instructions = TextEditingController();

  List<Map<String, dynamic>> _stores = const [];
  Map<String, dynamic>? _store;
  List<Map<String, dynamic>> _carriers = const [];
  String? _storeId;
  String? _originalStoreId;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _carrierError;
  String? _busyCarrierId;

  @override
  void initState() {
    super.initState();
    _originalStoreId = widget.session.sellerStoreId;
    _load();
  }

  @override
  void dispose() {
    widget.session.api.setSellerStoreId(_originalStoreId);
    _regions.dispose();
    _deliveryFee.dispose();
    _threshold.dispose();
    _deliveryDays.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _carrierError = null;
    });
    try {
      final storesResponse = await widget.session.api.get(
        '/api/sellers/me/stores',
      );
      final stores = storesResponse is List
          ? storesResponse.map(asJsonMap).toList()
          : const <Map<String, dynamic>>[];
      if (!mounted) return;
      if (stores.isEmpty) {
        setState(() {
          _stores = const [];
          _store = null;
          _storeId = null;
        });
        return;
      }
      String? selected = _storeId;
      final current = selected;
      final known =
          current != null &&
          stores.any((store) => store['_id']?.toString() == current);
      if (!known) {
        final preferred = widget.session.sellerStoreId;
        final preferredExists =
            preferred != null &&
            stores.any((store) => store['_id']?.toString() == preferred);
        selected = preferredExists
            ? preferred
            : stores.first['_id']?.toString();
      }
      final storeResponse = await widget.session.api.get(
        '/api/sellers/me',
        query: {'storeId': selected ?? ''},
      );
      if (!mounted) return;
      widget.session.api.setSellerStoreId(selected);
      _applyStore(stores, selected, asJsonMap(storeResponse));
      await _loadCarriers();
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load shipping settings.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyStore(
    List<Map<String, dynamic>> stores,
    String? storeId,
    Map<String, dynamic> store,
  ) {
    final regions = store['deliveryRegions'];
    final days = asInt(store['estimatedDeliveryDays']);
    setState(() {
      _stores = stores;
      _storeId = storeId;
      _store = store;
      _regions.text = regions is List
          ? regions
                .map((region) => region.toString().trim())
                .where((region) => region.isNotEmpty)
                .join(', ')
          : '';
      _deliveryFee.text = _numberText(store['deliveryFee']);
      _threshold.text = _numberText(store['freeDeliveryThreshold']);
      _deliveryDays.text = (days < 1 ? 3 : days).toString();
      _instructions.text = store['deliveryInstructions']?.toString() ?? '';
    });
  }

  Future<void> _loadCarriers() async {
    try {
      final response = await widget.session.api.get('/api/sellers/me/carriers');
      final rows = response is List
          ? response.map(asJsonMap).toList()
          : const <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _carriers = rows;
        _carrierError = null;
      });
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _carriers = const [];
          _carrierError = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _carriers = const [];
          _carrierError = 'Could not load store carriers.';
        });
      }
    }
  }

  Future<void> _selectStore(String? storeId) async {
    if (storeId == null || storeId == _storeId) return;
    setState(() {
      _loading = true;
      _error = null;
      _carrierError = null;
    });
    try {
      final storeResponse = await widget.session.api.get(
        '/api/sellers/me',
        query: {'storeId': storeId},
      );
      if (!mounted) return;
      widget.session.api.setSellerStoreId(storeId);
      _applyStore(_stores, storeId, asJsonMap(storeResponse));
      await _loadCarriers();
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load that store.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveDelivery() async {
    final storeId = _storeId;
    final store = _store;
    if (storeId == null || store == null || _saving) return;
    final regions = _regions.text
        .split(',')
        .map((region) => region.trim())
        .where((region) => region.isNotEmpty)
        .toSet()
        .toList();
    if (regions.isEmpty) {
      _showSnack('Add at least one delivery region.');
      return;
    }
    final fee = double.tryParse(_deliveryFee.text.trim());
    if (fee == null || fee < 0) {
      _showSnack('Delivery fee must be zero or greater.');
      return;
    }
    double? threshold;
    final thresholdText = _threshold.text.trim();
    if (thresholdText.isNotEmpty) {
      threshold = double.tryParse(thresholdText);
      if (threshold == null || threshold < 0) {
        _showSnack('Free delivery threshold must be zero or greater.');
        return;
      }
    }
    final days = int.tryParse(_deliveryDays.text.trim());
    if (days == null || days < 1 || days > 90) {
      _showSnack('Estimated delivery days must be between 1 and 90.');
      return;
    }
    final pickup = asJsonMap(store['pickupAddress']);
    setState(() => _saving = true);
    try {
      final response = asJsonMap(
        await widget.session.api.patch(
          '/api/sellers/me/stores/$storeId',
          body: {
            'businessName': store['businessName']?.toString() ?? '',
            'legalName': store['legalName']?.toString() ?? '',
            'phone': store['phone']?.toString() ?? '',
            'email': store['email']?.toString() ?? '',
            'pickupAddress': {
              'street': pickup['street']?.toString() ?? '',
              'city': pickup['city']?.toString() ?? '',
              'region': pickup['region']?.toString() ?? '',
              'country': pickup['country']?.toString() ?? '',
            },
            'deliveryRegions': regions,
            'deliveryFee': fee,
            'freeDeliveryThreshold': threshold,
            'estimatedDeliveryDays': days,
            'deliveryInstructions': _instructions.text.trim(),
          },
        ),
      );
      if (!mounted) return;
      _applyStore(_stores, storeId, response);
      _showSnack('Delivery settings saved.');
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not save the delivery settings.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addCarrier() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _CarrierEditor(session: widget.session),
    );
    if (created != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _loadCarriers();
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Carrier added.')));
  }

  Future<void> _deleteCarrier(Map<String, dynamic> carrier) async {
    final name = carrier['name']?.toString() ?? 'this carrier';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete carrier?'),
        content: Text(
          '"$name" will be removed. Offers that use it must be updated first.',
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
    final id = carrier['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyCarrierId = id);
    try {
      await widget.session.api.delete('/api/sellers/me/carriers/$id');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await _loadCarriers();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Carrier deleted.')));
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not delete the carrier.');
    } finally {
      if (mounted) setState(() => _busyCarrierId = null);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.shippingDelivery'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _store == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final store = _store;
    if (store == null) {
      return RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: const [
            EmptyState(
              icon: Icons.storefront_outlined,
              title: 'No store yet',
              message: 'Create a store in the web admin before configuring delivery.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
        children: [
          _storeHeader(context, store),
          const SizedBox(height: 10),
          _deliverySection(context),
          const SizedBox(height: 14),
          _carriersSection(context),
        ],
      ),
    );
  }

  Widget _storeHeader(BuildContext context, Map<String, dynamic> store) {
    final colors = Theme.of(context).colorScheme;
    final status = store['status']?.toString() ?? '';
    final regions = store['deliveryRegions'];
    final regionCount = regions is List ? regions.length : 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.storefront_outlined,
                  size: 19,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store['businessName']?.toString() ?? 'Store',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '${status.isEmpty ? 'draft' : status} · '
                      '$regionCount delivery region${regionCount == 1 ? '' : 's'}',
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: status.isEmpty ? 'draft' : status),
            ],
          ),
          if (_stores.length > 1) ...[
            const SizedBox(height: 6),
            DropdownButton<String>(
              value: _storeId,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              items: [
                for (final store in _stores)
                  DropdownMenuItem(
                    value: store['_id']?.toString() ?? '',
                    child: Text(
                      store['businessName']?.toString() ?? 'Store',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _saving || _loading ? null : _selectStore,
            ),
          ],
        ],
      ),
    );
  }

  Widget _deliverySection(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Delivery settings',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regions,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Delivery regions',
              helperText: 'Comma separated, e.g. Douala, Yaoundé',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _deliveryFee,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Delivery fee',
                    prefixText: 'CFA ',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _threshold,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Free delivery from',
                    prefixText: 'CFA ',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _deliveryDays,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Estimated delivery days',
              helperText: 'Between 1 and 90 days',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _instructions,
            enabled: !_saving,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Delivery instructions (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _saving ? null : _saveDelivery,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(_saving ? 'Saving…' : 'Save delivery settings'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Store account fields (name, legal name, phone, pickup address) '
            'are kept as-is. Update them in the web admin if saving fails.',
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: Colors.blueGrey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _carriersSection(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Carriers',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            TextButton.icon(
              onPressed: _busyCarrierId == null ? _addCarrier : null,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add carrier'),
            ),
          ],
        ),
        if (_carrierError != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _carrierError!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blueGrey.shade700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _loadCarriers,
                  child: const Text('Retry'),
                ),
              ],
            ),
          )
        else if (_carriers.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'No carriers yet. Add one so your offers can price delivery.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Colors.blueGrey.shade700,
              ),
            ),
          )
        else
          for (final carrier in _carriers) ...[
            _carrierCard(context, carrier),
            const SizedBox(height: 8),
          ],
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
          child: Text(
            'A carrier used by an offer cannot be deleted until the offer is '
            'updated in the web admin.',
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: Colors.blueGrey.shade500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _carrierCard(BuildContext context, Map<String, dynamic> carrier) {
    final colors = Theme.of(context).colorScheme;
    final id = carrier['_id']?.toString() ?? '';
    final busy = _busyCarrierId == id;
    final rawRegions = carrier['regionsServed'];
    final regions = rawRegions is List
        ? rawRegions.map(asJsonMap).toList()
        : const <Map<String, dynamic>>[];
    final summary = regions.isEmpty
        ? 'No delivery regions'
        : regions
              .map((region) {
                final name = region['region']?.toString() ?? '';
                final price = asDouble(region['basePrice']);
                final time = region['averageDeliveryTime']?.toString() ?? '';
                return [
                  name.isEmpty ? 'Region' : name,
                  if (price > 0) formatMoney(price),
                  if (time.isNotEmpty) time,
                ].join(' · ');
              })
              .join('  |  ');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.local_shipping_outlined, size: 18, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  carrier['name']?.toString() ?? 'Carrier',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Delete carrier',
            visualDensity: VisualDensity.compact,
            onPressed: busy ? null : () => _deleteCarrier(carrier),
            icon: busy
                ? const SizedBox.square(
                    dimension: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: Colors.blueGrey.shade400,
                  ),
          ),
        ],
      ),
    );
  }
}

String _numberText(dynamic value) {
  if (value == null) return '';
  final number = asDouble(value);
  if (number == number.roundToDouble()) return number.round().toString();
  return number.toString();
}

class _CarrierEditor extends StatefulWidget {
  const _CarrierEditor({required this.session});

  final AdminSession session;

  @override
  State<_CarrierEditor> createState() => _CarrierEditorState();
}

class _CarrierEditorState extends State<_CarrierEditor> {
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _email = TextEditingController();
  final _costWeight = TextEditingController(text: '0');
  final _region = TextEditingController();
  final _basePrice = TextEditingController(text: '0');
  final _averageDeliveryTime = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _email.dispose();
    _costWeight.dispose();
    _region.dispose();
    _basePrice.dispose();
    _averageDeliveryTime.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final contact = _contact.text.trim();
    final region = _region.text.trim();
    final time = _averageDeliveryTime.text.trim();
    if (name.isEmpty || contact.isEmpty || region.isEmpty || time.isEmpty) {
      setState(
        () => _error =
            'Name, contact, region and average delivery time are required.',
      );
      return;
    }
    final basePrice = double.tryParse(_basePrice.text.trim());
    if (basePrice == null || basePrice < 0) {
      setState(() => _error = 'Base price must be zero or greater.');
      return;
    }
    final costWeight = double.tryParse(_costWeight.text.trim());
    if (costWeight == null || costWeight < 0) {
      setState(() => _error = 'Cost per kg must be zero or greater.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.post(
        '/api/sellers/me/carriers',
        body: {
          'name': name,
          'contact': contact,
          'email': _email.text.trim(),
          'costWeight': costWeight,
          'regionsServed': [
            {
              'region': region,
              'basePrice': basePrice,
              'averageDeliveryTime': time,
            },
          ],
        },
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
          _error = 'Could not add the carrier.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add carrier',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Adds one delivery region. More regions can be added from the '
                'web admin.',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Carrier name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _contact,
                      enabled: !_saving,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Contact phone',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _email,
                      enabled: !_saving,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email (optional)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _region,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Delivery region',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _basePrice,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Base price',
                        prefixText: 'CFA ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _averageDeliveryTime,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Average delivery time',
                        hintText: 'e.g. 2–4 days',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _costWeight,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Cost per kg',
                        prefixText: 'CFA ',
                      ),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Add carrier'),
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
