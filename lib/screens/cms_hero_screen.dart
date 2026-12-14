import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const _imagePositions = ['behind', 'above'];

List<Map<String, dynamic>> _rows(dynamic response) {
  if (response is List) return response.map(asJsonMap).toList();
  final data = asJsonMap(response)['data'];
  return data is List ? data.map(asJsonMap).toList() : <Map<String, dynamic>>[];
}

/// Storefront hero slides (`/api/hero-content`).
class CmsHeroScreen extends StatefulWidget {
  const CmsHeroScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CmsHeroScreen> createState() => _CmsHeroScreenState();
}

class _CmsHeroScreenState extends State<CmsHeroScreen> {
  List<Map<String, dynamic>> _slides = [];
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
      final slides = _rows(await widget.session.api.get('/api/hero-content'));
      if (!mounted) return;
      setState(() => _slides = slides);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _error = exception.message);
        if (_slides.isNotEmpty) _message(exception.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load hero slides.');
        if (_slides.isNotEmpty) _message('Could not refresh hero slides.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? slide]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _HeroEditor(session: widget.session, slide: slide),
    );
    if (saved != true || !mounted) return;
    await _load();
    if (!mounted) return;
    _message(slide == null ? 'Hero slide created.' : 'Hero slide updated.');
  }

  Future<void> _delete(Map<String, dynamic> slide) async {
    final id = slide['_id'];
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete hero slide?'),
        content: Text(
          '“${slide['title'] ?? 'This slide'}” is removed from the storefront home page.',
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
      await widget.session.api.delete('/api/hero-content/$id');
      if (!mounted) return;
      setState(() {
        _slides = [
          for (final item in _slides)
            if (item['_id'] != id) item,
        ];
      });
      _message('Hero slide deleted.');
    } on ApiException catch (exception) {
      if (mounted) _message(exception.message);
    } catch (_) {
      if (mounted) _message('Could not delete the hero slide.');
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
        title: Text(t('screen.heroContent')),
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
        label: const Text('New slide'),
      ),
      body: _loading && _slides.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _slides.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _slides.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        EmptyState(
                          icon: Icons.slideshow_outlined,
                          title: 'No hero slides',
                          message: 'Add the first slide shown on the storefront home page.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: _slides.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final slide = _slides[index];
                        return _HeroCard(
                          slide: slide,
                          onTap: () => _edit(slide),
                          onDelete: () => _delete(slide),
                        );
                      },
                    ),
            ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.slide,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> slide;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final imageUrl = slide['imageUrl']?.toString() ?? '';
    final title = slide['title']?.toString() ?? 'Hero slide';
    final description = slide['description']?.toString() ?? '';
    final position = slide['imagePosition']?.toString() ?? 'behind';
    final ctaText = slide['cta_text']?.toString() ?? '';
    final ctaLink = slide['cta_link']?.toString() ?? '';
    final updatedAt = slide['updated_at'];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 96,
                  height: 78,
                  child: ColoredBox(
                    color: Colors.blueGrey.shade50,
                    child: imageUrl.isEmpty
                        ? Icon(
                            Icons.image_outlined,
                            color: Colors.blueGrey.shade300,
                          )
                        : Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.broken_image_outlined,
                              color: Colors.blueGrey.shade300,
                            ),
                          ),
                  ),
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
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.blueGrey.shade700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(label: position),
                        if (ctaText.isNotEmpty)
                          Text(
                            ctaText,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.blueGrey.shade600,
                            ),
                          ),
                        if (updatedAt != null)
                          Text(
                            'Updated ${formatDate(updatedAt)}',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.blueGrey.shade500,
                            ),
                          ),
                      ],
                    ),
                    if (ctaLink.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          ctaLink,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.blueGrey.shade500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete slide',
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

class _HeroEditor extends StatefulWidget {
  const _HeroEditor({required this.session, this.slide});

  final AdminSession session;
  final Map<String, dynamic>? slide;

  @override
  State<_HeroEditor> createState() => _HeroEditorState();
}

class _HeroEditorState extends State<_HeroEditor> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _imageUrl;
  late final TextEditingController _ctaText;
  late final TextEditingController _ctaLink;
  String _position = 'behind';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final slide = widget.slide ?? {};
    _title = TextEditingController(text: slide['title']?.toString() ?? '');
    _description = TextEditingController(
      text: slide['description']?.toString() ?? '',
    );
    _imageUrl = TextEditingController(
      text: slide['imageUrl']?.toString() ?? '',
    );
    _ctaText = TextEditingController(text: slide['cta_text']?.toString() ?? '');
    _ctaLink = TextEditingController(text: slide['cta_link']?.toString() ?? '');
    final position = slide['imagePosition']?.toString() ?? '';
    _position = _imagePositions.contains(position) ? position : 'behind';
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _imageUrl.dispose();
    _ctaText.dispose();
    _ctaLink.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final description = _description.text.trim();
    final imageUrl = _imageUrl.text.trim();
    final ctaText = _ctaText.text.trim();
    final ctaLink = _ctaLink.text.trim();
    if (title.isEmpty ||
        description.isEmpty ||
        imageUrl.isEmpty ||
        ctaText.isEmpty ||
        ctaLink.isEmpty) {
      setState(() => _error = 'All fields are required.');
      return;
    }
    if (!ctaLink.startsWith('http://') && !ctaLink.startsWith('https://')) {
      setState(() => _error = 'CTA link must start with http:// or https://.');
      return;
    }
    final slide = widget.slide ?? {};
    final trustBadges = slide['trustBadges'];
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'title': title,
        'description': description,
        'imageUrl': imageUrl,
        'cta_text': ctaText,
        'cta_link': ctaLink,
        'imagePosition': _position,
        // The API replaces the badge snapshot on every save; keep it intact.
        'trustBadges': trustBadges is List ? trustBadges : <dynamic>[],
      };
      final id = slide['_id'];
      if (id == null) {
        await widget.session.api.post('/api/hero-content', body: body);
      } else {
        await widget.session.api.patch('/api/hero-content/$id', body: body);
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
          _error = 'Could not save the hero slide.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.slide == null ? 'New hero slide' : 'Edit hero slide'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _imageUrl,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Image URL',
                  hintText: 'https://…',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _ctaText,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'CTA text'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _ctaLink,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'CTA link',
                  hintText: 'https://…',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _position,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Image position'),
                items: const [
                  DropdownMenuItem(
                    value: 'behind',
                    child: Text('Behind the content'),
                  ),
                  DropdownMenuItem(
                    value: 'above',
                    child: Text('Above the content'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _position = value ?? 'behind'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.slide == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
