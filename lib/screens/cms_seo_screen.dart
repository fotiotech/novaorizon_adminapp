import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const _robotsOptions = ['index,follow', 'noindex,nofollow'];

/// Singleton SEO defaults (`/api/seo`) used for the storefront `<head>`.
class CmsSeoScreen extends StatefulWidget {
  const CmsSeoScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CmsSeoScreen> createState() => _CmsSeoScreenState();
}

class _CmsSeoScreenState extends State<CmsSeoScreen> {
  final Map<String, TextEditingController> _controllers = {
    for (final key in const [
      'siteName',
      'title',
      'description',
      'keywords',
      'canonicalUrl',
      'ogImage',
    ])
      key: TextEditingController(),
  };
  Map<String, dynamic> _initial = {};
  String _robots = _robotsOptions.first;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = asJsonMap(await widget.session.api.get('/api/seo'));
      if (!mounted) return;
      for (final entry in _controllers.entries) {
        entry.value.text = data[entry.key]?.toString() ?? '';
      }
      final robots = data['robots']?.toString() ?? _robotsOptions.first;
      setState(() {
        _robots = _robotsOptions.contains(robots)
            ? robots
            : _robotsOptions.first;
        _initial = _collect();
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load SEO settings.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _collect() => {
    for (final key in _controllers.keys) key: _controllers[key]!.text.trim(),
    'robots': _robots,
  };

  bool get _dirty => jsonEncode(_collect()) != jsonEncode(_initial);

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.session.api.patch('/api/seo', body: _collect());
      if (!mounted) return;
      setState(() {
        _initial = _collect();
        _saving = false;
      });
      _message('SEO settings saved.');
    } on ApiException catch (exception) {
      if (mounted) setState(() => _saving = false);
      _message(exception.message);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      _message('Could not save SEO settings.');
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
        title: Text(t('screen.seo')),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          IconButton(
            tooltip: 'Reload SEO settings',
            onPressed: _saving || _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && _initial.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _initial.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionHeader(
                            Icons.travel_explore_rounded,
                            'Search engine listing',
                            'Shown in search results and social previews.',
                          ),
                          const SizedBox(height: 12),
                          _field('siteName', 'Site name'),
                          _field(
                            'title',
                            'Meta title',
                            hint: 'Aim for 50–60 characters.',
                          ),
                          _field(
                            'description',
                            'Meta description',
                            maxLines: 3,
                            hint: 'Aim for 150–160 characters.',
                          ),
                          _field(
                            'keywords',
                            'Keywords',
                            hint: 'Comma-separated, e.g. online store, electronics',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionHeader(
                            Icons.share_rounded,
                            'Sharing & indexing',
                            'Canonical URL, share image and crawler rules.',
                          ),
                          const SizedBox(height: 12),
                          _field(
                            'canonicalUrl',
                            'Canonical URL',
                            hint: 'https://novaorizon.com',
                          ),
                          _field(
                            'ogImage',
                            'Social share image URL',
                            hint: 'https://…',
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: _robots,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Search engine indexing',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'index,follow',
                                child: Text('Index and follow links'),
                              ),
                              DropdownMenuItem(
                                value: 'noindex,nofollow',
                                child: Text('No index, no follow'),
                              ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) => setState(
                                    () =>
                                        _robots = value ?? _robotsOptions.first,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _saving || !_dirty ? null : _save,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_rounded),
                    label: Text(_saving ? 'Saving…' : 'Save SEO settings'),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _sectionHeader(IconData icon, String title, String description) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer
                .withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 1),
              Text(description, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(String key, String label, {String? hint, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _controllers[key],
        maxLines: maxLines,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: maxLines > 1,
        ),
      ),
    );
  }
}
