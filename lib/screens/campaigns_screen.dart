import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Email/SMS campaign monitoring (`/api/campaigns`) with start/pause controls.
/// Campaign creation and template editing stay in the web admin.
class CampaignsScreen extends StatefulWidget {
  const CampaignsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CampaignsScreen> createState() => _CampaignsScreenState();
}

class _CampaignsScreenState extends State<CampaignsScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _campaigns = [];
  String _filter = 'all';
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
      final response = asJsonMap(
        await widget.session.api.get('/api/campaigns', query: {'limit': '100'}),
      );
      final rows = response['data'];
      if (!mounted) return;
      setState(() {
        _campaigns = rows is List ? rows.map(asJsonMap).toList() : [];
        _total = asInt(response['total']);
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load campaigns.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleCampaigns {
    final query = _searchController.text.trim().toLowerCase();
    return _campaigns.where((campaign) {
      final status = campaign['status']?.toString() ?? '';
      if (_filter != 'all' && status != _filter) return false;
      if (query.isEmpty) return true;
      final haystack = [
        campaign['name'],
        campaign['subject'],
        campaign['channel'],
      ].whereType<Object>().map((value) => value.toString().toLowerCase());
      return haystack.any((value) => value.contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _campaigns.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _campaigns.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleCampaigns;
    final statuses = <String>{};
    for (final campaign in _campaigns) {
      final status = campaign['status']?.toString() ?? '';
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
              hintText: 'Search campaign or subject',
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
                  label: Text('All ($_total)'),
                  showCheckmark: false,
                  selected: _filter == 'all',
                  onSelected: (_) => setState(() => _filter = 'all'),
                ),
                const SizedBox(width: 6),
                for (final status in statuses) ...[
                  ChoiceChip(
                    label: Text(_campaignStatusLabel(status)),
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
                '${visible.length} campaign${visible.length == 1 ? '' : 's'}',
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
                        icon: Icons.campaign_outlined,
                        title: 'No campaigns found',
                        message: 'Create email/SMS campaigns in the web admin; they appear here for monitoring and send control.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _CampaignCard(
                      campaign: visible[index],
                      onTap: () => _showCampaign(visible[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showCampaign(Map<String, dynamic> campaign) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _CampaignDetails(
        session: widget.session,
        campaign: campaign,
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

String _campaignStatusLabel(String status) {
  if (status.isEmpty) return 'Unknown';
  return '${status[0].toUpperCase()}${status.substring(1)}';
}

String _plainBody(String html) => html
    .replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), ' ')
    .replaceAll(RegExp(r'<[^>]+>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _CampaignCard extends StatelessWidget {
  const _CampaignCard({required this.campaign, required this.onTap});

  final Map<String, dynamic> campaign;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = campaign['status']?.toString() ?? 'draft';
    final channel = campaign['channel']?.toString() ?? 'email';
    final stats = asJsonMap(campaign['stats']);
    final sent = asInt(stats['sent']);
    final total = asInt(stats['total']);
    final failed = asInt(stats['failed']);
    final progress = total > 0 ? (sent / total).clamp(0.0, 1.0) : 0.0;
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
                      campaign['name']?.toString() ?? 'Campaign',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  StatusPill(label: status),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                [
                  channel.toUpperCase(),
                  if ((campaign['subject']?.toString() ?? '').isNotEmpty)
                    campaign['subject'].toString(),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: Colors.blueGrey.withValues(alpha: 0.12),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    total > 0 ? '$sent of $total sent' : 'Audience not started',
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (failed > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      '$failed failed',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    formatDate(campaign['sentAt'] ?? campaign['createdAt']),
                    style: TextStyle(
                      color: Colors.blueGrey.shade500,
                      fontSize: 10.5,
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

class _CampaignDetails extends StatefulWidget {
  const _CampaignDetails({
    required this.session,
    required this.campaign,
    required this.onChanged,
  });

  final AdminSession session;
  final Map<String, dynamic> campaign;
  final void Function(String message) onChanged;

  @override
  State<_CampaignDetails> createState() => _CampaignDetailsState();
}

class _CampaignDetailsState extends State<_CampaignDetails> {
  bool _busy = false;
  String? _error;

  Future<void> _start() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Start sending?'),
        content: const Text(
          'The campaign will be sent to its audience in batches by the server '
          'worker. You can pause it while it is sending.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Start sending'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.session.api.post(
        '/api/campaigns/${widget.campaign['_id']}/send/start',
      ),
      'Campaign sending started.',
    );
  }

  Future<void> _pause() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pause campaign?'),
        content: const Text(
          'The server stops sending further batches until you start it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Pause'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.session.api.post(
        '/api/campaigns/${widget.campaign['_id']}/send/pause',
      ),
      'Campaign paused.',
    );
  }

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
      widget.onChanged(successMessage);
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
          _error = 'The action failed. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final campaign = widget.campaign;
    final status = campaign['status']?.toString() ?? 'draft';
    final channel = campaign['channel']?.toString() ?? 'email';
    final subject = campaign['subject']?.toString() ?? '';
    final preview = campaign['previewText']?.toString() ?? '';
    final body = campaign['body']?.toString() ?? '';
    final stats = asJsonMap(campaign['stats']);
    final progress = asJsonMap(campaign['progress']);
    final audience = asJsonMap(campaign['audience']);
    final sources = audience['sources'] is List
        ? (audience['sources'] as List).map((item) => item.toString()).toList()
        : <String>[];
    final canStart = !['sending', 'sent'].contains(status);
    final canPause = status == 'sending';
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
                    campaign['name']?.toString() ?? 'Campaign',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                StatusPill(label: status),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusPill(label: channel),
                if ((campaign['scheduledFor']?.toString() ?? '').isNotEmpty)
                  StatusPill(
                    label: 'scheduled ${formatDate(campaign['scheduledFor'])}',
                  ),
              ],
            ),
            if (subject.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                subject,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            if (preview.isNotEmpty)
              Text(
                preview,
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12.5,
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Progress',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            _DetailLine(
              label: 'Total',
              value: asInt(stats['total']).toString(),
            ),
            _DetailLine(
              label: 'Queued',
              value: asInt(stats['queued']).toString(),
            ),
            _DetailLine(label: 'Sent', value: asInt(stats['sent']).toString()),
            _DetailLine(
              label: 'Delivered',
              value: asInt(stats['delivered']).toString(),
            ),
            _DetailLine(
              label: 'Failed',
              value: asInt(stats['failed']).toString(),
            ),
            if (asInt(stats['opened']) > 0)
              _DetailLine(
                label: 'Opened',
                value: asInt(stats['opened']).toString(),
              ),
            if (asInt(stats['clicked']) > 0)
              _DetailLine(
                label: 'Clicked',
                value: asInt(stats['clicked']).toString(),
              ),
            _DetailLine(
              label: 'Processed',
              value: asInt(progress['processed']).toString(),
            ),
            if (progress['lastRunAt'] != null)
              _DetailLine(
                label: 'Last run',
                value: formatDate(progress['lastRunAt']),
              ),
            if (progress['lastError'] != null)
              _DetailLine(
                label: 'Last error',
                value: progress['lastError'].toString(),
              ),
            const SizedBox(height: 12),
            Text(
              'Audience',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            _DetailLine(
              label: 'Status',
              value: audience['status']?.toString() ?? 'subscribed',
            ),
            if (sources.isNotEmpty)
              _DetailLine(label: 'Sources', value: sources.join(', ')),
            if (audience['joinedAfter'] != null)
              _DetailLine(
                label: 'Joined after',
                value: formatDate(audience['joinedAfter']),
              ),
            if (audience['joinedBefore'] != null)
              _DetailLine(
                label: 'Joined before',
                value: formatDate(audience['joinedBefore']),
              ),
            if (body.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Content',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                _plainBody(body),
                maxLines: 12,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.4),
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
                  if (canStart)
                    FilledButton.icon(
                      onPressed: _start,
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        status == 'paused' ? 'Resume sending' : 'Start sending',
                      ),
                    ),
                  if (canPause)
                    OutlinedButton.icon(
                      onPressed: _pause,
                      icon: const Icon(Icons.pause_rounded, size: 18),
                      label: const Text('Pause sending'),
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
    padding: const EdgeInsets.symmetric(vertical: 5),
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
