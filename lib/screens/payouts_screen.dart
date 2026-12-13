import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Store payout batches (`/api/sellers/admin/stores/:id/payout-batches`) with
/// reconciliation actions (`PATCH /api/sellers/admin/payout-batches/:id/reconcile`).
class PayoutsScreen extends StatefulWidget {
  const PayoutsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<PayoutsScreen> createState() => _PayoutsScreenState();
}

class _PayoutsScreenState extends State<PayoutsScreen> {
  List<Map<String, dynamic>> _stores = [];
  String? _selectedStoreId;
  List<Map<String, dynamic>> _batches = [];
  String _payoutSchedule = '';
  bool _monetbilEnabled = false;
  String _filter = 'all';

  String? _storesError;
  bool _loadingStores = true;
  String? _batchesError;
  bool _loadingBatches = false;

  @override
  void initState() {
    super.initState();
    _loadStores();
  }

  Future<void> _loadStores() async {
    setState(() {
      _loadingStores = true;
      _storesError = null;
    });
    try {
      final response = await widget.session.api.get(
        '/api/sellers/admin/stores',
      );
      final stores = response is List
          ? response.map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _selectedStoreId ??= _defaultStoreId(stores);
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _storesError = exception.message);
    } catch (_) {
      if (mounted) setState(() => _storesError = 'Could not load stores.');
    } finally {
      if (mounted) setState(() => _loadingStores = false);
    }
    if (mounted && _selectedStoreId != null) await _loadBatches();
  }

  String? _defaultStoreId(List<Map<String, dynamic>> stores) {
    if (stores.isEmpty) return null;
    final approved = stores.where(
      (store) => store['status']?.toString() == 'approved',
    );
    final pool = approved.isNotEmpty ? approved : stores;
    return pool.first['_id']?.toString();
  }

  Map<String, dynamic>? get _selectedStore {
    for (final store in _stores) {
      if (store['_id']?.toString() == _selectedStoreId) return store;
    }
    return null;
  }

  Future<void> _loadBatches() async {
    final storeId = _selectedStoreId;
    if (storeId == null) return;
    setState(() {
      _loadingBatches = true;
      _batchesError = null;
    });
    try {
      final response = asJsonMap(
        await widget.session.api.get(
          '/api/sellers/admin/stores/$storeId/payout-batches',
        ),
      );
      final batches = response['batches'] is List
          ? (response['batches'] as List).map(asJsonMap).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _batches = batches;
        _payoutSchedule = response['payoutSchedule']?.toString() ?? '';
        _monetbilEnabled = response['monetbilEnabled'] == true;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _batchesError = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _batchesError = 'Could not load payout batches.');
      }
    } finally {
      if (mounted) setState(() => _loadingBatches = false);
    }
  }

  List<Map<String, dynamic>> get _visibleBatches {
    if (_filter == 'all') return _batches;
    return _batches
        .where((batch) => batch['status']?.toString() == _filter)
        .toList();
  }

  Future<void> _chooseStore() async {
    if (_stores.isEmpty) return;
    final search = TextEditingController();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final query = search.text.trim().toLowerCase();
          final matches = _stores.where((store) {
            if (query.isEmpty) return true;
            final name = store['businessName']?.toString().toLowerCase() ?? '';
            final email = store['email']?.toString().toLowerCase() ?? '';
            return name.contains(query) || email.contains(query);
          }).toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Choose store',
                  style: Theme.of(sheetContext).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: search,
                  onChanged: (_) => setSheetState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search store',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final store = matches[index];
                      final id = store['_id']?.toString() ?? '';
                      return ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(
                          store['businessName']?.toString() ?? 'Store',
                        ),
                        subtitle: Text(store['status']?.toString() ?? ''),
                        trailing: id == _selectedStoreId
                            ? Icon(
                                Icons.check_rounded,
                                color: Theme.of(sheetContext)
                                    .colorScheme
                                    .primary,
                              )
                            : null,
                        onTap: () => Navigator.of(sheetContext).pop(id),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    search.dispose();
    if (selected == null || selected == _selectedStoreId || !mounted) return;
    setState(() {
      _selectedStoreId = selected;
      _batches = [];
    });
    await _loadBatches();
  }

  Future<void> _reconcile(Map<String, dynamic> batch) async {
    final note = TextEditingController();
    String status = 'paid';
    String? dialogError;
    bool saving = false;

    final reconciled = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reconcile payout batch',
                style: Theme.of(sheetContext).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Check the Monetbil dashboard first, then record the outcome.',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'paid', label: Text('Paid')),
                  ButtonSegment(value: 'failed', label: Text('Failed')),
                ],
                selected: {status},
                onSelectionChanged: saving
                    ? null
                    : (selection) =>
                          setSheetState(() => status = selection.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: note,
                enabled: !saving,
                maxLines: 3,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Reconciliation note',
                  hintText: 'e.g. Monetbil transaction confirmed',
                  alignLabelWithHint: true,
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 6),
                Text(
                  dialogError!,
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: saving
                          ? null
                          : () => Navigator.of(sheetContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final text = note.text.trim();
                              if (text.length < 3) {
                                setSheetState(
                                  () => dialogError =
                                      'Add a short reconciliation note.',
                                );
                                return;
                              }
                              setSheetState(() {
                                saving = true;
                                dialogError = null;
                              });
                              try {
                                await widget.session.api.patch(
                                  '/api/sellers/admin/payout-batches/${batch['_id']}/reconcile',
                                  body: {'status': status, 'note': text},
                                );
                                if (!sheetContext.mounted) return;
                                Navigator.of(sheetContext).pop(true);
                              } on ApiException catch (exception) {
                                setSheetState(() {
                                  saving = false;
                                  dialogError = exception.message;
                                });
                              } catch (_) {
                                setSheetState(() {
                                  saving = false;
                                  dialogError =
                                      'Could not reconcile the batch.';
                                });
                              }
                            },
                      child: saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Mark ${status == 'paid' ? 'paid' : 'failed'}',
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    note.dispose();
    if (reconciled == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Batch marked $status.')));
      await _loadBatches();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingStores && _stores.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_storesError != null && _stores.isEmpty) {
      return LoadError(message: _storesError!, onRetry: _loadStores);
    }
    if (_stores.isEmpty) {
      return const EmptyState(
        icon: Icons.storefront_outlined,
        title: 'No stores yet',
        message: 'Seller payout batches appear here once stores are created.',
      );
    }
    final store = _selectedStore;
    final schedule = _payoutSchedule.isEmpty
        ? 'Payout schedule not available'
        : _payoutSchedule;
    final statuses = <String>{};
    for (final batch in _batches) {
      final status = batch['status']?.toString() ?? '';
      if (status.isNotEmpty) statuses.add(status);
    }
    final visible = _visibleBatches;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              onTap: _chooseStore,
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Icon(
                  Icons.storefront_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              title: Text(
                store?['businessName']?.toString() ?? 'Choose store',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                '${store?['status']?.toString() ?? ''} · $schedule',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.unfold_more_rounded),
            ),
          ),
        ),
        if (!_monetbilEnabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF9A6700).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Monetbil payouts are disabled on this server. Batches show as '
                'read-only until disbursements are enabled.',
                style: TextStyle(color: const Color(0xFF9A6700), fontSize: 12),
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
                  label: Text('All (${_batches.length})'),
                  showCheckmark: false,
                  selected: _filter == 'all',
                  onSelected: (_) => setState(() => _filter = 'all'),
                ),
                const SizedBox(width: 6),
                for (final status in statuses) ...[
                  ChoiceChip(
                    label: Text(_batchStatusLabel(status)),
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
                '${visible.length} batch${visible.length == 1 ? '' : 'es'}',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_loadingBatches)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadBatches,
            child: _batchesError != null && _batches.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      LoadError(message: _batchesError!, onRetry: _loadBatches),
                    ],
                  )
                : visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.account_balance_wallet_outlined,
                        title: 'No payout batches',
                        message: 'Batches appear after delivered online orders are eligible for payout.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _BatchCard(
                      batch: visible[index],
                      onTap: () => _showBatch(visible[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showBatch(Map<String, dynamic> batch) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _BatchDetails(
        batch: batch,
        onReconcile: () {
          Navigator.of(sheetContext).pop();
          _reconcile(batch);
        },
      ),
    );
  }
}

String _batchStatusLabel(String status) {
  if (status.isEmpty) return 'Unknown';
  return '${status[0].toUpperCase()}${status.substring(1)}';
}

class _BatchCard extends StatelessWidget {
  const _BatchCard({required this.batch, required this.onTap});

  final Map<String, dynamic> batch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = batch['status']?.toString() ?? 'queued';
    final allocations = batch['allocations'] is List
        ? (batch['allocations'] as List).length
        : 0;
    final destination = asJsonMap(batch['destination']);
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
                      formatMoney(batch['amount']),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  StatusPill(label: status),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                [
                  batch['periodKey']?.toString() ?? '',
                  '$allocations order${allocations == 1 ? '' : 's'}',
                  'schedule ${formatDate(batch['scheduledAt'])}',
                ].where((part) => part.isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  destination['beneficiaryName']?.toString() ?? '',
                  destination['operator']?.toString() ?? '',
                ].where((part) => part.isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BatchDetails extends StatelessWidget {
  const _BatchDetails({required this.batch, required this.onReconcile});

  final Map<String, dynamic> batch;
  final VoidCallback onReconcile;

  @override
  Widget build(BuildContext context) {
    final status = batch['status']?.toString() ?? 'queued';
    final destination = asJsonMap(batch['destination']);
    final allocations = batch['allocations'] is List
        ? (batch['allocations'] as List).map(asJsonMap).toList()
        : <Map<String, dynamic>>[];
    final canReconcile = ['processing', 'unknown'].contains(status);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatMoney(batch['amount']),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                StatusPill(label: status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              batch['processingNumber']?.toString() ?? '',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
            ),
            const SizedBox(height: 14),
            _DetailLine(
              label: 'Period',
              value: batch['periodKey']?.toString() ?? '—',
            ),
            _DetailLine(
              label: 'Scheduled',
              value: formatDate(batch['scheduledAt']),
            ),
            _DetailLine(
              label: 'Beneficiary',
              value: [
                destination['beneficiaryName']?.toString() ?? '',
                destination['phone']?.toString() ?? '',
                destination['operator']?.toString() ?? '',
              ].where((part) => part.isNotEmpty).join(' · '),
            ),
            _DetailLine(
              label: 'Provider',
              value: batch['provider']?.toString() ?? 'monetbil',
            ),
            if (batch['initiatedAt'] != null)
              _DetailLine(
                label: 'Initiated',
                value: formatDate(batch['initiatedAt']),
              ),
            if (batch['completedAt'] != null)
              _DetailLine(
                label: 'Completed',
                value: formatDate(batch['completedAt']),
              ),
            if ((batch['providerTransactionId']?.toString() ?? '').isNotEmpty)
              _DetailLine(
                label: 'Provider txn',
                value: batch['providerTransactionId'].toString(),
              ),
            if ((batch['operatorTransactionId']?.toString() ?? '').isNotEmpty)
              _DetailLine(
                label: 'Operator txn',
                value: batch['operatorTransactionId'].toString(),
              ),
            if ((batch['providerMessage']?.toString() ?? '').isNotEmpty)
              _DetailLine(
                label: 'Provider note',
                value: batch['providerMessage'].toString(),
              ),
            if ((batch['reconciliationNote']?.toString() ?? '').isNotEmpty)
              _DetailLine(
                label: 'Reconciled',
                value:
                    '${formatDate(batch['reconciledAt'])} · ${batch['reconciliationNote']}',
              ),
            const SizedBox(height: 16),
            Text(
              'Orders in batch (${allocations.length})',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            if (allocations.isEmpty)
              const Text('No order allocations recorded.')
            else
              for (final allocation in allocations)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '#${allocation['orderNumber']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text(
                        formatMoney(allocation['amount']),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
            if (canReconcile) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onReconcile,
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Reconcile batch'),
                ),
              ),
            ],
          ],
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
