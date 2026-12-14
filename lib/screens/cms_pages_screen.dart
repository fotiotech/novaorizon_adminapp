import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

List<Map<String, dynamic>> _rows(dynamic response) {
  if (response is List) return response.map(asJsonMap).toList();
  final data = asJsonMap(response)['data'];
  return data is List ? data.map(asJsonMap).toList() : <Map<String, dynamic>>[];
}

List<String> _stringList(dynamic value) =>
    value is List ? value.map((item) => item.toString()).toList() : <String>[];

String _slugify(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// CMS static pages (`/api/pages`).
class CmsPagesScreen extends StatefulWidget {
  const CmsPagesScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CmsPagesScreen> createState() => _CmsPagesScreenState();
}

class _CmsPagesScreenState extends State<CmsPagesScreen> {
  List<Map<String, dynamic>> _pages = [];
  bool _loading = true;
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
      final pages = _rows(await widget.session.api.get('/api/pages'));
      if (!mounted) return;
      setState(() => _pages = pages);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _error = exception.message);
        if (_pages.isNotEmpty) _message(exception.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load pages.');
        if (_pages.isNotEmpty) _message('Could not refresh pages.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? page]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _PageEditorScreen(session: widget.session, page: page),
      ),
    );
    if (saved != true || !mounted) return;
    await _load();
    if (!mounted) return;
    _message(page == null ? 'Page created.' : 'Page updated.');
  }

  Future<void> _delete(Map<String, dynamic> page) async {
    final id = page['_id'];
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete page?'),
        content: Text(
          '“${page['title'] ?? 'This page'}” is permanently removed. '
          'Storefront links to /pages/${page['slug'] ?? ''} will break.',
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
    try {
      await widget.session.api.delete('/api/pages/$id');
      if (!mounted) return;
      setState(() {
        _pages = [
          for (final item in _pages)
            if (item['_id'] != id) item,
        ];
      });
      _message('Page deleted.');
    } on ApiException catch (exception) {
      if (mounted) _message(exception.message);
    } catch (_) {
      if (mounted) _message('Could not delete the page.');
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.pages')),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New page'),
      ),
      body: _loading && _pages.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _pages.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _pages.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        EmptyState(
                          icon: Icons.description_outlined,
                          title: 'No pages',
                          message: 'Create pages such as About, Shipping or Returns.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: _pages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final page = _pages[index];
                        return _PageCard(
                          page: page,
                          onTap: () => _edit(page),
                          onDelete: () => _delete(page),
                        );
                      },
                    ),
            ),
    );
  }
}

class _PageCard extends StatelessWidget {
  const _PageCard({
    required this.page,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> page;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final title = page['title']?.toString() ?? 'Page';
    final slug = page['slug']?.toString() ?? '';
    final status = page['status']?.toString() ?? 'draft';
    final updatedAt = page['updatedAt'];
    final translations = page['translations'];
    final fr = translations is Map && translations['fr'] is Map
        ? translations['fr'] as Map
        : const <dynamic, dynamic>{};
    final hasFrench = fr.values.any(
      (value) => value is String && value.trim().isNotEmpty,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: Colors.blueGrey.withValues(alpha: 0.08),
                child: Icon(
                  Icons.article_outlined,
                  size: 19,
                  color: Colors.blueGrey.shade500,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      slug.isEmpty ? 'No slug' : '/$slug',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blueGrey.shade600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(label: status),
                        if (hasFrench)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'FR',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.blue,
                              ),
                            ),
                          ),
                        if (updatedAt != null)
                          Text(
                            'Updated ${formatDate(updatedAt)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.blueGrey.shade500,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete page',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Colors.blueGrey.shade400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageEditorScreen extends StatefulWidget {
  const _PageEditorScreen({required this.session, this.page});

  final AdminSession session;
  final Map<String, dynamic>? page;

  @override
  State<_PageEditorScreen> createState() => _PageEditorScreenState();
}

class _PageEditorScreenState extends State<_PageEditorScreen> {
  late final TextEditingController _title;
  late final TextEditingController _slug;
  late final TextEditingController _excerpt;
  late final TextEditingController _content;
  late final TextEditingController _frTitle;
  late final TextEditingController _frExcerpt;
  late final TextEditingController _frContent;
  bool _published = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final page = widget.page ?? {};
    final translations = page['translations'];
    final fr = translations is Map && translations['fr'] is Map
        ? translations['fr'] as Map
        : const <String, dynamic>{};
    _title = TextEditingController(text: page['title']?.toString() ?? '');
    _slug = TextEditingController(text: page['slug']?.toString() ?? '');
    _excerpt = TextEditingController(text: page['excerpt']?.toString() ?? '');
    _content = TextEditingController(text: page['content']?.toString() ?? '');
    _frTitle = TextEditingController(text: fr['title']?.toString() ?? '');
    _frExcerpt = TextEditingController(text: fr['excerpt']?.toString() ?? '');
    _frContent = TextEditingController(text: fr['content']?.toString() ?? '');
    _published = page['status']?.toString() == 'published';
  }

  @override
  void dispose() {
    _title.dispose();
    _slug.dispose();
    _excerpt.dispose();
    _content.dispose();
    _frTitle.dispose();
    _frExcerpt.dispose();
    _frContent.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Title is required.');
      return;
    }
    final enteredSlug = _slug.text.trim();
    final slug = enteredSlug.isNotEmpty
        ? _slugify(enteredSlug)
        : _slugify(title);
    if (slug.isEmpty) {
      setState(() => _error = 'Add a slug for this page.');
      return;
    }
    final existing = widget.page ?? {};
    final existingPublishedAt = existing['publishedAt']?.toString() ?? '';
    final parsedPublishedAt = DateTime.tryParse(existingPublishedAt)
        ?.toUtc()
        .toIso8601String();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final existingTranslations = existing['translations'];
      final fr = <String, dynamic>{
        if (_frTitle.text.trim().isNotEmpty) 'title': _frTitle.text.trim(),
        if (_frExcerpt.text.trim().isNotEmpty) 'excerpt': _frExcerpt.text.trim(),
        if (_frContent.text.trim().isNotEmpty) 'content': _frContent.text.trim(),
      };
      final translations = <String, dynamic>{
        if (existingTranslations is Map)
          ...Map<String, dynamic>.from(existingTranslations),
        'fr': fr,
      };
      final body = <String, dynamic>{
        'title': title,
        'slug': slug,
        'excerpt': _excerpt.text.trim(),
        'content': _content.text,
        'translations': translations,
        'status': _published ? 'published' : 'draft',
        'publishedAt': _published
            ? (parsedPublishedAt ?? DateTime.now().toUtc().toIso8601String())
            : null,
        // Preserve fields this compact editor does not edit, because the API
        // rewrites the whole document and defaults omitted fields.
        'featuredImage': existing['featuredImage']?.toString() ?? '',
        'metaTitle': existing['metaTitle']?.toString() ?? '',
        'metaDescription': existing['metaDescription']?.toString() ?? '',
        'metaKeywords': _stringList(existing['metaKeywords']),
        'tags': _stringList(existing['tags']),
        'category': existing['category']?.toString() ?? '',
        'isFeatured': existing['isFeatured'] == true,
      };
      final id = existing['_id'];
      if (id == null) {
        await widget.session.api.post('/api/pages', body: body);
      } else {
        await widget.session.api.patch('/api/pages/$id', body: body);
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
          _error = 'Could not save the page.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.page == null ? t('screen.newPage') : t('screen.editPage')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          TextField(
            controller: _title,
            enabled: !_saving,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _slug,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Slug',
              hintText: 'about-us',
              helperText: 'Leave blank to generate it from the title.',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _excerpt,
            enabled: !_saving,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Excerpt',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _content,
            enabled: !_saving,
            minLines: 8,
            maxLines: 16,
            decoration: const InputDecoration(
              labelText: 'Content (HTML)',
              hintText: '<h1>About us</h1>…',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'French translation',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _frTitle,
            enabled: !_saving,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Titre (FR)'),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _frExcerpt,
            enabled: !_saving,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Extrait (FR)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _frContent,
            enabled: !_saving,
            minLines: 6,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: 'Contenu (FR, HTML)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile.adaptive(
              value: _published,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _published = value),
              title: const Text('Published'),
              subtitle: const Text(
                'Published pages are visible on the storefront.',
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(_saving ? 'Saving…' : 'Save page'),
          ),
        ],
      ),
    );
  }
}
