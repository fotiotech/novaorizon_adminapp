import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Admin customer segments (web admin → Customers → Segments).
///
/// Cards show the member count and active state. Segments can be created,
/// renamed, paused and deleted from here; individual customer membership is
/// still curated in the web admin.
class CustomerSegmentsScreen extends StatefulWidget {
  const CustomerSegmentsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CustomerSegmentsScreen> createState() => _CustomerSegmentsScreenState();
}

class _CustomerSegmentsScreenState extends State<CustomerSegmentsScreen> {
  static const _pageSize = 30;

  List<Map<String, dynamic>> _groups = const [];
  int _total = 0;
  int _page = 1;
  int _pages = 1;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int? page}) async {
    final target = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = asJsonMap(
        await widget.session.api.get(
          '/api/customer-groups',
          query: {'page': '$target', 'limit': '$_pageSize'},
        ),
      );
      final rows = response['groups'];
      if (!mounted) return;
      final nextPage = asInt(response['page']);
      final nextPages = asInt(response['pages']);
      setState(() {
        _groups = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
        _total = asInt(response['total']);
        _page = nextPage < 1 ? 1 : nextPage;
        _pages = nextPages < 1 ? 1 : nextPages;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load customer segments.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? group]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _SegmentEditor(session: widget.session, group: group),
    );
    if (saved != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _load();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(group == null ? 'Segment created.' : 'Segment updated.'),
      ),
    );
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final name = group['name']?.toString() ?? 'this segment';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete segment?'),
        content: Text(
          '"$name" will be removed. Customer accounts are not deleted.',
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
    setState(() => _busy = true);
    try {
      await widget.session.api.delete('/api/customer-groups/${group['_id']}');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Segment deleted.')));
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not delete the segment.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.customerSegments'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _groups.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _groups.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$_total segment${_total == 1 ? '' : 's'}',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : () => _edit(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(),
            child: _groups.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: const [
                      EmptyState(
                        icon: Icons.groups_2_outlined,
                        title: 'No segments yet',
                        message: 'Create a segment to group customers for promotions and messaging.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    itemCount: _groups.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _groupCard(context, _groups[index]),
                  ),
          ),
        ),
        if (_pages > 1) _pager(context),
      ],
    );
  }

  Widget _groupCard(BuildContext context, Map<String, dynamic> group) {
    final colors = Theme.of(context).colorScheme;
    final customers = group['customers'];
    final members = customers is List ? customers.length : 0;
    final description = group['description']?.toString().trim() ?? '';
    final active = group['isActive'] != false;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy ? null : () => _edit(group),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: colors.primaryContainer,
                  child: Icon(
                    Icons.groups_2_outlined,
                    size: 17,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group['name']?.toString() ?? 'Segment',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (description.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.blueGrey.shade600,
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        '$members member${members == 1 ? '' : 's'} · '
                        '${formatDate(group['createdAt'])}',
                        style: TextStyle(
                          color: Colors.blueGrey.shade500,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    StatusPill(label: active ? 'active' : 'inactive'),
                    IconButton(
                      tooltip: 'Delete segment',
                      visualDensity: VisualDensity.compact,
                      onPressed: _busy ? null : () => _delete(group),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: Colors.blueGrey.shade400,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pager(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous page',
            onPressed: _busy || _loading || _page <= 1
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
            onPressed: _busy || _loading || _page >= _pages
                ? null
                : () => _load(page: _page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _SegmentEditor extends StatefulWidget {
  const _SegmentEditor({required this.session, this.group});

  final AdminSession session;
  final Map<String, dynamic>? group;

  @override
  State<_SegmentEditor> createState() => _SegmentEditorState();
}

class _SegmentEditorState extends State<_SegmentEditor> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late bool _active;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final group = widget.group ?? const <String, dynamic>{};
    _name = TextEditingController(text: group['name']?.toString() ?? '');
    _description = TextEditingController(
      text: group['description']?.toString() ?? '',
    );
    _active = group['isActive'] != false;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Name is required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'name': name,
      'description': _description.text.trim(),
      'isActive': _active,
    };
    try {
      final groupId = widget.group?['_id'];
      if (groupId == null) {
        await widget.session.api.post('/api/customer-groups', body: body);
      } else {
        await widget.session.api.patch(
          '/api/customer-groups/$groupId',
          body: body,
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
          _error = 'Could not save the segment.';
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
                widget.group == null ? 'New segment' : 'Edit segment',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                subtitle: const Text('Inactive segments keep their members.'),
                value: _active,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _active = value),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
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
