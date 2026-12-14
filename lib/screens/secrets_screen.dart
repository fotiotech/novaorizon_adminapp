import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../config.dart';
import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Managed integration secrets (web admin → Settings → Secrets).
///
/// The server only ever returns a masked preview for a stored value. Tapping
/// "Replace" queues a new value locally; nothing is submitted until "Save",
/// and an empty queue never sends a request.
class SecretsScreen extends StatefulWidget {
  const SecretsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SecretsScreen> createState() => _SecretsScreenState();
}

class _SecretsScreenState extends State<SecretsScreen> {
  List<Map<String, dynamic>> _items = const [];
  final Map<String, String> _edits = <String, String>{};
  String _source = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;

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
      final response = asJsonMap(
        await widget.session.api.get('/api/integrations/secrets'),
      );
      final groups = response['groups'];
      if (!mounted) return;
      setState(() {
        _source = response['source']?.toString() ?? '';
        _items = groups is List
            ? groups.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load integration secrets.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _promptReplacement(Map<String, dynamic> item) async {
    final key = item['key']?.toString() ?? '';
    if (key.isEmpty) return;
    final controller = TextEditingController();
    var obscure = true;
    final configured = item['configured'] == true;
    final preview = item['preview']?.toString() ?? '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(item['label']?.toString() ?? key),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                key,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.blueGrey.shade600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                configured
                    ? 'Stored value: $preview (masked). It will never be shown in full.'
                    : 'This secret is not configured yet.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: Colors.blueGrey.shade700,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'New value',
                  helperText: 'Leave blank to keep the current value.',
                  suffixIcon: IconButton(
                    tooltip: obscure ? 'Show value' : 'Hide value',
                    onPressed: () => setDialogState(() => obscure = !obscure),
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final next = controller.text.trim();
                if (next.isEmpty) return;
                Navigator.of(dialogContext).pop(next);
              },
              child: const Text('Queue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (value == null || value.isEmpty || !mounted) return;
    setState(() => _edits[key] = value);
  }

  Future<void> _save() async {
    final values = <String, String>{
      for (final entry in _edits.entries)
        if (entry.value.trim().isNotEmpty) entry.key: entry.value,
    };
    if (values.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final response = asJsonMap(
        await _putJson('/api/integrations/secrets', {'values': values}),
      );
      if (!mounted) return;
      final updated = response['updated'];
      final count = updated is List ? updated.length : values.length;
      setState(() => _edits.clear());
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      final note = response['note']?.toString() ?? '';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Updated $count secret${count == 1 ? '' : 's'}.'
            '${note.isEmpty ? '' : ' $note'}',
          ),
        ),
      );
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not save the secret values.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The shared [ApiClient] does not expose PUT, and the integration secrets
  /// endpoint only accepts PUT, so send the single PUT request directly with
  /// the same auth headers while keeping all other calls on the session client.
  Future<dynamic> _putJson(String path, Map<String, dynamic> body) async {
    final token = await widget.session.storage.read();
    final base = AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/$'), '');
    final http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('$base$path'),
            headers: <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'x-auth-audience': 'admin',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach the Novaorizon API. Check your connection.',
      );
    } on Exception catch (error) {
      if (error is ApiException) rethrow;
      throw const ApiException('The request could not be completed.');
    }
    dynamic decoded;
    try {
      decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } on FormatException {
      throw const ApiException('The server returned an invalid response.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? (decoded['error'] ?? decoded['message'] ?? 'Request failed')
                .toString()
          : 'Request failed (${response.statusCode})';
      throw ApiException(message, statusCode: response.statusCode);
    }
    if (decoded is Map && decoded.containsKey('data')) return decoded['data'];
    return decoded;
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  List<MapEntry<String, List<Map<String, dynamic>>>> _groupedItems() {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final item in _items) {
      final raw = item['group']?.toString().trim() ?? '';
      final label = raw.isEmpty ? 'Other' : raw;
      groups.putIfAbsent(label, () => <Map<String, dynamic>>[]).add(item);
    }
    return groups.entries.toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.secrets'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_loading && _items.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Stored in AWS Secrets Manager'
                    '${_source.isEmpty ? '' : ' ($_source)'}. Existing values '
                    'are never shown in full; enter a replacement and save to '
                    'rotate one.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: Colors.blueGrey.shade700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(),
            child: _items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: const [
                      EmptyState(
                        icon: Icons.key_outlined,
                        title: 'No managed secrets',
                        message: 'Integration keys appear here once the server exposes them.',
                      ),
                    ],
                  )
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                    children: [
                      for (final group in _groupedItems()) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                          child: Text(
                            group.key.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                              color: Colors.blueGrey.shade600,
                            ),
                          ),
                        ),
                        for (final item in group.value) ...[
                          _secretRow(context, item),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ],
                  ),
          ),
        ),
        _saveBar(context),
      ],
    );
  }

  Widget _secretRow(BuildContext context, Map<String, dynamic> item) {
    final colors = Theme.of(context).colorScheme;
    final key = item['key']?.toString() ?? '';
    final label = item['label']?.toString().trim() ?? '';
    final hint = item['hint']?.toString().trim() ?? '';
    final configured = item['configured'] == true;
    final preview = item['preview']?.toString() ?? '';
    final pending = (_edits[key] ?? '').trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              configured ? Icons.key_rounded : Icons.key_off_outlined,
              size: 17,
              color: configured ? colors.primary : Colors.blueGrey.shade400,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label.isEmpty ? key : label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: pending
                          ? 'pending'
                          : configured
                          ? 'configured'
                          : 'not set',
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  key,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: Colors.blueGrey.shade500,
                  ),
                ),
                if (configured && preview.isNotEmpty)
                  Text(
                    'Stored: $preview',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.blueGrey.shade600,
                    ),
                  ),
                if (hint.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      hint,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.blueGrey.shade600,
                      ),
                    ),
                  ),
                if (pending)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Replacement queued — not saved yet.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.blueGrey.shade700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: _saving ? null : () => _promptReplacement(item),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(pending ? 'Change' : 'Replace'),
              ),
              if (pending)
                IconButton(
                  tooltip: 'Clear queued value',
                  visualDensity: VisualDensity.compact,
                  onPressed: _saving
                      ? null
                      : () => setState(() => _edits.remove(key)),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Colors.blueGrey.shade400,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _saveBar(BuildContext context) {
    final pendingCount = _edits.values
        .where((value) => value.trim().isNotEmpty)
        .length;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                pendingCount == 0
                    ? 'No replacements queued'
                    : '$pendingCount replacement'
                          '${pendingCount == 1 ? '' : 's'} queued',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.blueGrey.shade600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _saving || pendingCount == 0 ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.lock_reset_rounded, size: 18),
              label: Text(_saving ? 'Saving…' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
