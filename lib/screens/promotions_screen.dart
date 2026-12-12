import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Platform promotion management (`/api/promotions`). Creation/editing of the
/// full rule graph stays in the web admin; this companion covers reviewing,
/// pausing/activating and deleting promotions.
class PromotionsScreen extends StatefulWidget {
  const PromotionsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends State<PromotionsScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _promotions = [];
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
      final response = asJsonMap(
        await widget.session.api.get(
          '/api/promotions',
          query: {'limit': '100', 'skip': '0'},
        ),
      );
      final rows = response['data'];
      if (!mounted) return;
      setState(() {
        _promotions = rows is List ? rows.map(asJsonMap).toList() : [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load promotions.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visiblePromotions {
    final query = _searchController.text.trim().toLowerCase();
    return _promotions.where((promotion) {
      if (_filter != 'all' && _statusOf(promotion) != _filter) return false;
      if (query.isEmpty) return true;
      final name = promotion['name']?.toString().toLowerCase() ?? '';
      final code = promotion['code']?.toString().toLowerCase() ?? '';
      return name.contains(query) || code.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _promotions.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _promotions.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visiblePromotions;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search promotion or code',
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
                for (final entry in const [
                  ('all', 'All'),
                  ('active', 'Active'),
                  ('scheduled', 'Scheduled'),
                  ('expired', 'Expired'),
                  ('paused', 'Paused'),
                ]) ...[
                  ChoiceChip(
                    label: Text(entry.$2),
                    showCheckmark: false,
                    selected: _filter == entry.$1,
                    onSelected: (_) => setState(() => _filter = entry.$1),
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
                '${visible.length} of ${_promotions.length} promotions',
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
                        icon: Icons.percent_rounded,
                        title: 'No promotions found',
                        message: 'Create promotions in the web admin; they appear here for management.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final promotion = visible[index];
                      return _PromotionCard(
                        promotion: promotion,
                        onTap: () => _showPromotion(promotion),
                        onToggle: () => _toggle(promotion),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _toggle(Map<String, dynamic> promotion) async {
    final id = promotion['_id']?.toString() ?? '';
    final next = !(promotion['isActive'] == true);
    try {
      await widget.session.api.patch(
        '/api/promotions/$id',
        body: {'isActive': next},
      );
      if (!mounted) return;
      setState(() => promotion['isActive'] = next);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(next ? 'Promotion activated.' : 'Promotion paused.'),
        ),
      );
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the promotion.')),
        );
      }
    }
  }

  void _showPromotion(Map<String, dynamic> promotion) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _PromotionDetails(
        session: widget.session,
        promotion: promotion,
        onChanged: () {
          Navigator.of(sheetContext).pop();
          _load();
        },
        onDeleted: () {
          Navigator.of(sheetContext).pop();
          _load();
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Promotion deleted.')));
        },
      ),
    );
  }
}

String _statusOf(Map<String, dynamic> promotion) {
  if (promotion['isActive'] != true) return 'paused';
  final now = DateTime.now();
  final start = DateTime.tryParse(promotion['startDate']?.toString() ?? '');
  final end = DateTime.tryParse(promotion['endDate']?.toString() ?? '');
  if (start != null && now.isBefore(start)) return 'scheduled';
  if (end != null && now.isAfter(end)) return 'expired';
  return 'active';
}

String _typeLabel(Map<String, dynamic> promotion) {
  final type = asJsonMap(promotion['promotionType']);
  final raw =
      type['calculationType']?.toString() ?? type['code']?.toString() ?? '';
  if (raw.isEmpty) return 'Promotion';
  final words = raw.replaceAll('_', ' ').split(' ');
  return words
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}

String _shortDate(dynamic value) {
  if (value == null) return '—';
  final date = DateTime.tryParse(value.toString())?.toLocal();
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

class _PromotionCard extends StatelessWidget {
  const _PromotionCard({
    required this.promotion,
    required this.onTap,
    required this.onToggle,
  });

  final Map<String, dynamic> promotion;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final status = _statusOf(promotion);
    final code = promotion['code']?.toString() ?? '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            promotion['name']?.toString() ?? 'Promotion',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(label: status),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_typeLabel(promotion)}'
                      '${code.isEmpty ? '' : ' · code $code'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11.5,
                      ),
                    ),
                    Text(
                      '${_shortDate(promotion['startDate'])} → ${_shortDate(promotion['endDate'])}',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: promotion['isActive'] == true,
                onChanged: (_) => onToggle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromotionDetails extends StatefulWidget {
  const _PromotionDetails({
    required this.session,
    required this.promotion,
    required this.onChanged,
    required this.onDeleted,
  });

  final AdminSession session;
  final Map<String, dynamic> promotion;
  final VoidCallback onChanged;
  final VoidCallback onDeleted;

  @override
  State<_PromotionDetails> createState() => _PromotionDetailsState();
}

class _PromotionDetailsState extends State<_PromotionDetails> {
  bool _busy = false;
  String? _error;
  late bool _isActive = widget.promotion['isActive'] == true;

  Future<void> _toggle() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api.patch(
        '/api/promotions/${widget.promotion['_id']}',
        body: {'isActive': !_isActive},
      );
      if (!mounted) return;
      setState(() {
        _isActive = !_isActive;
        _busy = false;
      });
      widget.onChanged();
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
          _error = 'Could not update the promotion.';
        });
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete promotion?'),
        content: const Text(
          'The promotion stops applying immediately and is removed. '
          'Orders that already used it keep their discount.',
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
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api.delete(
        '/api/promotions/${widget.promotion['_id']}',
      );
      if (!mounted) return;
      widget.onDeleted();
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
          _error = 'Could not delete the promotion.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final promotion = widget.promotion;
    final type = asJsonMap(promotion['promotionType']);
    final scope = asJsonMap(promotion['scope']);
    final eligibility = asJsonMap(promotion['customerEligibility']);
    final limits = asJsonMap(promotion['usageLimits']);
    final code = promotion['code']?.toString() ?? '';
    final properties = asJsonMap(type['properties']);
    final appliesTo = scope['appliesTo']?.toString() ?? 'all';
    final selected =
        (scope['productIds'] ??
                scope['categoryIds'] ??
                scope['collectionIds'] ??
                scope['brandIds'])
            is List
        ? ((scope['productIds'] ??
                      scope['categoryIds'] ??
                      scope['collectionIds'] ??
                      scope['brandIds'])
                  as List)
              .length
        : 0;
    final allCustomers = eligibility['allCustomers'] != false;
    final minSpend = asDouble(limits['minSpend']).toStringAsFixed(0);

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
              promotion['name']?.toString() ?? 'Promotion',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusPill(
                  label: _statusOf({...promotion, 'isActive': _isActive}),
                ),
                StatusPill(label: _typeLabel(promotion)),
                if (code.isNotEmpty) StatusPill(label: code),
              ],
            ),
            if ((promotion['description']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(promotion['description'].toString()),
            ],
            const SizedBox(height: 16),
            _DetailLine(
              label: 'Window',
              value:
                  '${_shortDate(promotion['startDate'])} → ${_shortDate(promotion['endDate'])}',
            ),
            _DetailLine(
              label: 'Priority',
              value: asInt(promotion['priority']).toString(),
            ),
            _DetailLine(
              label: 'Applies to',
              value: selected > 0
                  ? '$appliesTo ($selected selected)'
                  : appliesTo,
            ),
            _DetailLine(
              label: 'Customers',
              value: allCustomers ? 'All customers' : 'Restricted segment',
            ),
            _DetailLine(
              label: 'Minimum spend',
              value: asDouble(minSpend) > 0 ? formatMoney(minSpend) : 'None',
            ),
            _DetailLine(
              label: 'Stackable',
              value: promotion['stackable'] == true ? 'Yes' : 'No',
            ),
            if (properties.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Rules',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              for (final entry in properties.entries)
                _DetailLine(
                  label: entry.key.replaceAll('_', ' '),
                  value: entry.value is List
                      ? (entry.value as List).join(', ')
                      : entry.value?.toString() ?? '—',
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _toggle,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _isActive
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 18,
                          ),
                    label: Text(_isActive ? 'Pause' : 'Activate'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    ),
                    onPressed: _busy ? null : _delete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Delete'),
                  ),
                ),
              ],
            ),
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
