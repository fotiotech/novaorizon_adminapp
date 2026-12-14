import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const _robotsOptions = <String>[
  'index, follow',
  'noindex, follow',
  'index, nofollow',
  'noindex, nofollow',
];

const _changeFrequencies = <String>[
  'always',
  'hourly',
  'daily',
  'weekly',
  'monthly',
  'yearly',
  'never',
];

/// Per-URL SEO meta tags (web admin → Channels → Meta tags).
///
/// Only the core fields are editable on mobile: URL, title, description,
/// keywords, robots, priority, change frequency and active state.
class MetaTagsScreen extends StatefulWidget {
  const MetaTagsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<MetaTagsScreen> createState() => _MetaTagsScreenState();
}

class _MetaTagsScreenState extends State<MetaTagsScreen> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _tags = const [];
  int _total = 0;
  int _page = 1;
  int _pages = 1;
  bool _loading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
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
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['search'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/meta-tags', query: query),
      );
      final rows = response['data'];
      if (!mounted) return;
      final total = asInt(response['total']);
      final nextPage = asInt(response['page']);
      setState(() {
        _tags = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
        _total = total;
        _page = nextPage < 1 ? 1 : nextPage;
        _pages = total <= 0 ? 1 : (total / _pageSize).ceil();
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load meta tags.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(page: 1);
    });
    setState(() {});
  }

  Future<void> _edit([Map<String, dynamic>? tag]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _MetaTagEditor(session: widget.session, tag: tag),
    );
    if (saved != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _load();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(tag == null ? 'Meta tag created.' : 'Meta tag updated.'),
      ),
    );
  }

  Future<void> _toggle(Map<String, dynamic> tag) async {
    final id = tag['_id']?.toString() ?? '';
    if (id.isEmpty || _busyId != null) return;
    setState(() => _busyId = id);
    try {
      final updated = asJsonMap(
        await widget.session.api.post('/api/meta-tags/$id/toggle'),
      );
      if (!mounted) return;
      final active = updated['isActive'] != false;
      setState(() {
        _tags = [
          for (final item in _tags)
            if (item['_id']?.toString() == id) {...item, ...updated} else item,
        ];
      });
      _showSnack(active ? 'Meta tag activated.' : 'Meta tag paused.');
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not toggle the meta tag.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(Map<String, dynamic> tag) async {
    final url = tag['url']?.toString() ?? 'this URL';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete meta tag?'),
        content: Text('Meta tags for $url will be removed permanently.'),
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
    final id = tag['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.delete('/api/meta-tags/$id');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await _load(page: _tags.length == 1 && _page > 1 ? _page - 1 : _page);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Meta tag deleted.')),
      );
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not delete the meta tag.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.metaTags'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _tags.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _tags.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _load(page: 1),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search URL or title',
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
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _edit(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '$_total tagged page${_total == 1 ? '' : 's'}',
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
            child: _tags.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: const [
                      EmptyState(
                        icon: Icons.travel_explore_rounded,
                        title: 'No meta tags yet',
                        message: 'Tag important storefront URLs with SEO titles and descriptions.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
                    itemCount: _tags.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _tagCard(context, _tags[index]),
                  ),
          ),
        ),
        if (_pages > 1) _pager(),
      ],
    );
  }

  Widget _tagCard(BuildContext context, Map<String, dynamic> tag) {
    final colors = Theme.of(context).colorScheme;
    final id = tag['_id']?.toString() ?? '';
    final busy = _busyId == id;
    final active = tag['isActive'] != false;
    final title = tag['title']?.toString().trim() ?? '';
    final description = tag['description']?.toString().trim() ?? '';
    final robots = tag['robots']?.toString() ?? 'index, follow';
    final priority = tag['priority'];
    final changeFrequency = tag['changeFrequency']?.toString() ?? 'weekly';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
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
                child: Text(
                  tag['url']?.toString() ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: active ? 'active' : 'paused'),
            ],
          ),
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.blueGrey.shade700,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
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
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                robots,
                'priority ${asDouble(priority).toStringAsFixed(1)}',
                changeFrequency,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.blueGrey.shade500,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  active ? 'Live on the storefront' : 'Paused',
                  style: TextStyle(
                    color: Colors.blueGrey.shade500,
                    fontSize: 10.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: active ? 'Pause meta tag' : 'Activate meta tag',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : () => _toggle(tag),
                icon: busy
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        active
                            ? Icons.pause_circle_outline_rounded
                            : Icons.play_circle_outline_rounded,
                        size: 20,
                        color: colors.primary,
                      ),
              ),
              IconButton(
                tooltip: 'Edit meta tag',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : () => _edit(tag),
                icon: Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: Colors.blueGrey.shade500,
                ),
              ),
              IconButton(
                tooltip: 'Delete meta tag',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : () => _delete(tag),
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

class _MetaTagEditor extends StatefulWidget {
  const _MetaTagEditor({required this.session, this.tag});

  final AdminSession session;
  final Map<String, dynamic>? tag;

  @override
  State<_MetaTagEditor> createState() => _MetaTagEditorState();
}

class _MetaTagEditorState extends State<_MetaTagEditor> {
  late final TextEditingController _url;
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _keywords;
  late final TextEditingController _priority;
  late String _robots;
  late String _changeFrequency;
  late bool _active;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final tag = widget.tag ?? const <String, dynamic>{};
    _url = TextEditingController(text: tag['url']?.toString() ?? '');
    _title = TextEditingController(text: tag['title']?.toString() ?? '');
    _description = TextEditingController(
      text: tag['description']?.toString() ?? '',
    );
    final keywords = tag['keywords'];
    _keywords = TextEditingController(
      text: keywords is List ? keywords.join(', ') : '',
    );
    final priority = asDouble(tag['priority']);
    _priority = TextEditingController(
      text: (priority <= 0 ? 0.5 : priority).toStringAsFixed(1),
    );
    final robots = tag['robots']?.toString() ?? '';
    _robots = _robotsOptions.contains(robots) ? robots : _robotsOptions.first;
    final frequency = tag['changeFrequency']?.toString() ?? '';
    _changeFrequency = _changeFrequencies.contains(frequency)
        ? frequency
        : 'weekly';
    _active = tag['isActive'] != false;
  }

  @override
  void dispose() {
    _url.dispose();
    _title.dispose();
    _description.dispose();
    _keywords.dispose();
    _priority.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final url = _url.text.trim();
    final title = _title.text.trim();
    final description = _description.text.trim();
    if (url.isEmpty || title.isEmpty || description.isEmpty) {
      setState(() => _error = 'URL, title and description are required.');
      return;
    }
    var priority = double.tryParse(_priority.text.trim()) ?? 0.5;
    if (priority < 0) priority = 0;
    if (priority > 1) priority = 1;
    final keywords = _keywords.text
        .split(',')
        .map((keyword) => keyword.trim())
        .where((keyword) => keyword.isNotEmpty)
        .toList();
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'url': url,
      'title': title,
      'description': description,
      'keywords': keywords,
      'robots': _robots,
      'priority': priority,
      'changeFrequency': _changeFrequency,
      'isActive': _active,
    };
    try {
      final tagId = widget.tag?['_id'];
      if (tagId == null) {
        await widget.session.api.post('/api/meta-tags', body: body);
      } else {
        await widget.session.api.patch('/api/meta-tags/$tagId', body: body);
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
          _error = 'Could not save the meta tag.';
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
                widget.tag == null ? 'New meta tag' : 'Edit meta tag',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _url,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'URL',
                  hintText: '/products/example',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                enabled: !_saving,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 3,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
              ),
              TextField(
                controller: _keywords,
                enabled: !_saving,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Keywords (comma separated)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priority,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                        helperText: '0.0 – 1.0',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _changeFrequency,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Frequency'),
                      items: [
                        for (final frequency in _changeFrequencies)
                          DropdownMenuItem(
                            value: frequency,
                            child: Text(frequency),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(
                              () => _changeFrequency = value ?? 'weekly',
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _robots,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Robots'),
                items: [
                  for (final robots in _robotsOptions)
                    DropdownMenuItem(value: robots, child: Text(robots)),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(
                        () => _robots = value ?? _robotsOptions.first,
                      ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                subtitle: const Text(
                  'Only active tags are served to the storefront.',
                ),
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
