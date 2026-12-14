import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Read-only admin audit trail (web admin → Reports → Audit logs).
///
/// Lists privileged actions with actor, entity and summary, and supports the
/// same action/entity filters and text search as the web admin.
class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen> {
  static const _pageSize = 30;

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _logs = const [];
  List<String> _actions = const <String>[];
  List<String> _entityTypes = const <String>[];
  int _total = 0;
  int _page = 1;
  int _pages = 1;
  String _action = 'all';
  String _entityType = 'all';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _loadFacets();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final target = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{'page': '$target', 'limit': '$_pageSize'};
      if (_action != 'all') query['action'] = _action;
      if (_entityType != 'all') query['entityType'] = _entityType;
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['search'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/audit-logs', query: query),
      );
      final rows = response['logs'];
      if (!mounted) return;
      final nextPage = asInt(response['page']);
      final nextPages = asInt(response['pages']);
      setState(() {
        _logs = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
        _total = asInt(response['total']);
        _page = nextPage < 1 ? 1 : nextPage;
        _pages = nextPages < 1 ? 1 : nextPages;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load the audit trail.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadFacets() async {
    try {
      final data = asJsonMap(
        await widget.session.api.get('/api/audit-logs/facets'),
      );
      if (!mounted) return;
      setState(() {
        _actions = _stringList(data['actions']);
        _entityTypes = _stringList(data['entityTypes']);
      });
    } catch (_) {
      // Filters simply stay at "All" when the facet list cannot be loaded.
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(page: 1);
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.auditLogs')),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : () => _load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _logs.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _logs.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(page: 1),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search summary, actor or action',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        _load(page: 1);
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: _filterDropdown(
                  label: 'Action',
                  value: _action,
                  options: _actions,
                  onChanged: (value) {
                    setState(() => _action = value);
                    _load(page: 1);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _filterDropdown(
                  label: 'Entity',
                  value: _entityType,
                  options: _entityTypes,
                  onChanged: (value) {
                    setState(() => _entityType = value);
                    _load(page: 1);
                  },
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '$_total event${_total == 1 ? '' : 's'}',
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(),
            child: _logs.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: const [
                      EmptyState(
                        icon: Icons.history_rounded,
                        title: 'No audit events',
                        message: 'Privileged admin actions appear here as they happen.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
                    itemCount: _logs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _logCard(context, _logs[index]),
                  ),
          ),
        ),
        if (_pages > 1) _pager(),
      ],
    );
  }

  Widget _filterDropdown({
    required String label,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: options.contains(value) ? value : 'all',
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
      ),
      items: [
        const DropdownMenuItem(value: 'all', child: Text('All')),
        for (final option in options)
          DropdownMenuItem(
            value: option,
            child: Text(option, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
    );
  }

  Widget _logCard(BuildContext context, Map<String, dynamic> log) {
    final colors = Theme.of(context).colorScheme;
    final action = log['action']?.toString() ?? 'unknown';
    final actor = log['actorName']?.toString().trim() ?? '';
    final actorRole = log['actorRole']?.toString().trim() ?? '';
    final entityType = log['entityType']?.toString().trim() ?? '';
    final entityId = log['entityId']?.toString().trim() ?? '';
    final summary = log['summary']?.toString().trim() ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      action,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.primary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatDate(log['createdAt']),
                style: TextStyle(
                  color: Colors.blueGrey.shade500,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            summary.isEmpty ? 'No summary recorded' : summary,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              actor.isEmpty ? 'System' : actor,
              if (actorRole.isNotEmpty) actorRole,
              if (entityType.isNotEmpty) entityType,
              if (entityId.isNotEmpty) entityId,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pager() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous page',
            onPressed: _loading || _page <= 1
                ? null
                : () => _load(page: _page - 1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              'Page $_page of $_pages',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: _loading || _page >= _pages
                ? null
                : () => _load(page: _page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

List<String> _stringList(dynamic value) {
  if (value is! List) return const <String>[];
  return value
      .map((entry) => entry?.toString() ?? '')
      .where((entry) => entry.isNotEmpty)
      .toList();
}
