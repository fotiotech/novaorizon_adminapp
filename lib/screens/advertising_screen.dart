import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const List<({String label, String key})> _summaryFields = [
  (label: 'Account', key: 'accountName'),
  (label: 'Meta app ID', key: 'appId'),
  (label: 'Ad account ID', key: 'adAccountId'),
  (label: 'API version', key: 'apiVersion'),
  (label: 'Default objective', key: 'defaultObjective'),
  (label: 'Page ID', key: 'pageId'),
  (label: 'Pixel ID', key: 'pixelId'),
  (label: 'Business Manager', key: 'businessManagerId'),
  (label: 'Catalog ID', key: 'catalogId'),
  (label: 'Catalog name', key: 'catalogName'),
  (label: 'Catalog type', key: 'catalogType'),
  (label: 'Catalog enabled', key: 'catalogEnabled'),
  (label: 'App secret', key: 'appSecret'),
  (label: 'Access token', key: 'accessToken'),
  (label: 'Updated', key: 'updatedAt'),
];

/// Facebook Ads connection overview (web admin → Marketing → Advertising).
///
/// Shows the stored connection with masked secrets, validates its shape and
/// triggers campaign, ad set and catalog syncs. Editing the connection itself
/// remains a web-admin action because it stores provider credentials.
class AdvertisingScreen extends StatefulWidget {
  const AdvertisingScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<AdvertisingScreen> createState() => _AdvertisingScreenState();
}

class _AdvertisingScreenState extends State<AdvertisingScreen> {
  Map<String, dynamic>? _settings;
  Map<String, dynamic>? _masked;
  bool _loading = true;
  bool _validating = false;
  final Map<String, bool> _syncing = <String, bool>{};
  String? _lastSync;
  String? _error;

  bool get _configured {
    final settings = _settings ?? _masked;
    return settings != null && settings.isNotEmpty;
  }

  bool get _syncingAny => _syncing.values.any((value) => value);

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
        widget.session.api.get('/api/facebook-ads/settings'),
        widget.session.api.get('/api/facebook-ads/settings/masked'),
      ]);
      if (!mounted) return;
      setState(() {
        _settings = results[0] is Map ? asJsonMap(results[0]) : null;
        _masked = results[1] is Map ? asJsonMap(results[1]) : null;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load the Facebook Ads connection.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _validate() async {
    final payload = _settings ?? _masked;
    if (payload == null || payload.isEmpty) {
      _showSnack('No Facebook Ads connection is configured yet.');
      return;
    }
    setState(() => _validating = true);
    try {
      final response = asJsonMap(
        await widget.session.api.post(
          '/api/facebook-ads/settings/validate',
          body: payload,
        ),
      );
      if (!mounted) return;
      final ok = response['ok'] == true;
      final message = response['message']?.toString() ?? '';
      _showSnack(
        message.isEmpty
            ? ok
                  ? 'Connection settings look valid.'
                  : 'Connection settings are incomplete.'
            : message,
      );
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not validate the connection settings.');
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  Future<void> _sync(String kind, String label) async {
    if (_syncingAny) return;
    String path;
    switch (kind) {
      case 'campaigns':
        path = '/api/facebook-ads/sync/campaigns';
      case 'adsets':
        path = '/api/facebook-ads/sync/adsets';
      default:
        path = '/api/facebook-ads/sync/catalog';
    }
    setState(() => _syncing[kind] = true);
    try {
      final response = asJsonMap(await widget.session.api.post(path));
      if (!mounted) return;
      final ok = response['ok'] == true;
      final message = response['message']?.toString() ?? '';
      final fallback = ok ? 'Sync finished.' : 'Sync failed.';
      final text = message.isEmpty ? fallback : message;
      setState(() => _lastSync = '$label: $text');
      _showSnack(text);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _lastSync = '$label: ${exception.message}');
        _showSnack(exception.message);
      }
    } catch (_) {
      if (mounted) _showSnack('Could not run the $label sync.');
    } finally {
      if (mounted) setState(() => _syncing[kind] = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.advertising'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && !_configured && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final data = _settings ?? _masked ?? const <String, dynamic>{};
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
        children: [
          _connectionCard(context, data),
          const SizedBox(height: 10),
          if (!_configured)
            _note(
              context,
              icon: Icons.info_outline_rounded,
              message:
                  'Configure the Facebook Ads connection in the web admin '
                  '(Marketing → Advertising). Provider credentials are never '
                  'entered on mobile.',
            )
          else ...[
            _maskedSummary(context, data),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _validating || _syncingAny ? null : _validate,
                icon: _validating
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.verified_outlined, size: 18),
                label: Text(
                  _validating ? 'Validating…' : 'Validate connection settings',
                ),
              ),
            ),
            const SizedBox(height: 14),
            _syncSection(context),
            if (_lastSync != null) ...[
              const SizedBox(height: 10),
              _note(context, icon: Icons.sync_rounded, message: _lastSync!),
            ],
          ],
        ],
      ),
    );
  }

  Widget _connectionCard(BuildContext context, Map<String, dynamic> data) {
    final colors = Theme.of(context).colorScheme;
    final accountName = data['accountName']?.toString().trim() ?? '';
    final adAccountId = data['adAccountId']?.toString().trim() ?? '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: colors.primaryContainer,
            child: Icon(
              _configured ? Icons.link_rounded : Icons.link_off_rounded,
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
                  _configured ? 'Facebook Ads connected' : 'Not configured',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                Text(
                  _configured
                      ? [
                          if (accountName.isNotEmpty) accountName,
                          if (adAccountId.isNotEmpty) adAccountId,
                        ].join(' · ')
                      : 'No Facebook Ads connection is stored yet.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(label: _configured ? 'active' : 'inactive'),
        ],
      ),
    );
  }

  Widget _maskedSummary(BuildContext context, Map<String, dynamic> data) {
    final colors = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (final field in _summaryFields) {
      final display = _summaryValue(field.key, data[field.key]);
      if (display.isEmpty) continue;
      rows.add(_SummaryRow(label: field.label, value: display));
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Stored connection (masked)',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            'App secret and access token are masked by the server.',
            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
          ),
          const SizedBox(height: 8),
          ...rows,
        ],
      ),
    );
  }

  Widget _syncSection(BuildContext context) {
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
            'Sync with Meta',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            'Pull campaigns and ad sets, or push catalog products.',
            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
          ),
          const SizedBox(height: 6),
          _syncRow(
            context,
            kind: 'campaigns',
            label: 'Campaigns',
            icon: Icons.campaign_outlined,
          ),
          _syncRow(
            context,
            kind: 'adsets',
            label: 'Ad sets',
            icon: Icons.tune_rounded,
          ),
          _syncRow(
            context,
            kind: 'catalog',
            label: 'Catalog products',
            icon: Icons.inventory_2_outlined,
          ),
        ],
      ),
    );
  }

  Widget _syncRow(
    BuildContext context, {
    required String kind,
    required String label,
    required IconData icon,
  }) {
    final busy = _syncing[kind] == true;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          FilledButton.tonal(
            onPressed: _syncingAny ? null : () => _sync(kind, label),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Sync'),
          ),
        ],
      ),
    );
  }

  Widget _note(
    BuildContext context, {
    required IconData icon,
    required String message,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: Colors.blueGrey.shade600),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: Colors.blueGrey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _summaryValue(String key, dynamic value) {
  if (value == null) return '';
  if (key == 'updatedAt') {
    return value.toString().isEmpty ? '' : formatDate(value);
  }
  if (value is bool) return value ? 'Yes' : 'No';
  final text = value.toString().trim();
  return text;
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 122,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: Colors.blueGrey.shade600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
