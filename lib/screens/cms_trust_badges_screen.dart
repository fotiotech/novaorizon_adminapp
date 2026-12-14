import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Stable identifiers accepted by `server/utils/trust-badges.ts`.
const _badgeIcons = <String, IconData>{
  'shield': Icons.shield_outlined,
  'shield-check': Icons.verified_user_outlined,
  'lock': Icons.lock_outline,
  'truck': Icons.local_shipping_outlined,
  'refresh': Icons.refresh_rounded,
  'credit-card': Icons.credit_card_rounded,
  'wallet': Icons.account_balance_wallet_outlined,
  'support': Icons.support_agent_rounded,
  'headphones': Icons.headphones_outlined,
  'check-circle': Icons.check_circle_outline,
  'star': Icons.star_border_rounded,
  'award': Icons.workspace_premium_outlined,
  'badge-check': Icons.badge_outlined,
  'verified': Icons.verified_outlined,
  'clock': Icons.schedule_rounded,
  'phone': Icons.phone_outlined,
  'mail': Icons.mail_outline_rounded,
  'globe': Icons.public_rounded,
  'package': Icons.inventory_2_outlined,
  'thumbs-up': Icons.thumb_up_outlined,
};

List<Map<String, dynamic>> _rows(dynamic response) {
  if (response is List) return response.map(asJsonMap).toList();
  final data = asJsonMap(response)['data'];
  return data is List ? data.map(asJsonMap).toList() : <Map<String, dynamic>>[];
}

/// Trust badge library (`/api/trust-badges`), reused by hero slides.
class CmsTrustBadgesScreen extends StatefulWidget {
  const CmsTrustBadgesScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CmsTrustBadgesScreen> createState() => _CmsTrustBadgesScreenState();
}

class _CmsTrustBadgesScreenState extends State<CmsTrustBadgesScreen> {
  List<Map<String, dynamic>> _badges = [];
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
      final badges = _rows(
        await widget.session.api.get(
          '/api/trust-badges',
          query: const {'includeInactive': 'true'},
        ),
      );
      if (!mounted) return;
      setState(() => _badges = badges);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _error = exception.message);
        if (_badges.isNotEmpty) _message(exception.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load trust badges.');
        if (_badges.isNotEmpty) _message('Could not refresh trust badges.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? badge]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BadgeEditor(session: widget.session, badge: badge),
    );
    if (saved != true || !mounted) return;
    await _load();
    if (!mounted) return;
    _message(badge == null ? 'Trust badge created.' : 'Trust badge updated.');
  }

  Map<String, dynamic> _body(Map<String, dynamic> badge, {bool? isActive}) => {
    'name': badge['name']?.toString() ?? '',
    'icon': badge['icon']?.toString() ?? _badgeIcons.keys.first,
    'title': badge['title']?.toString() ?? '',
    'description': badge['description']?.toString() ?? '',
    'popupText': badge['popupText']?.toString() ?? '',
    'link': badge['link']?.toString() ?? '',
    'isActive': isActive ?? badge['isActive'] == true,
    'sortOrder': asInt(badge['sortOrder']),
  };

  Future<void> _toggle(Map<String, dynamic> badge, bool active) async {
    final id = badge['_id'];
    if (id == null) return;
    try {
      await widget.session.api.patch(
        '/api/trust-badges/$id',
        body: _body(badge, isActive: active),
      );
      if (!mounted) return;
      setState(() => badge['isActive'] = active);
    } on ApiException catch (exception) {
      if (mounted) _message(exception.message);
    } catch (_) {
      if (mounted) _message('Could not update the trust badge.');
    }
  }

  Future<void> _delete(Map<String, dynamic> badge) async {
    final id = badge['_id'];
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete trust badge?'),
        content: Text(
          '“${badge['title'] ?? 'This badge'}” will be removed from the library. '
          'Hero slides already using it are detached.',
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
      await widget.session.api.delete('/api/trust-badges/$id');
      if (!mounted) return;
      _remove(id);
      _message('Trust badge deleted.');
    } on ApiException catch (exception) {
      if (!mounted) return;
      if (exception.statusCode == 409) {
        await _forceDelete(badge, id);
      } else {
        _message(exception.message);
      }
    } catch (_) {
      if (mounted) _message('Could not delete the trust badge.');
    }
  }

  Future<void> _forceDelete(Map<String, dynamic> badge, Object id) async {
    final force = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Badge is in use'),
        content: Text(
          '“${badge['title'] ?? 'This badge'}” is used by hero slides. '
          'Force delete removes it and detaches it from every hero.',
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
            child: const Text('Force delete'),
          ),
        ],
      ),
    );
    if (force != true || !mounted) return;
    try {
      await widget.session.api.delete('/api/trust-badges/$id?force=true');
      if (!mounted) return;
      _remove(id);
      _message('Trust badge force-deleted.');
    } on ApiException catch (exception) {
      if (mounted) _message(exception.message);
    } catch (_) {
      if (mounted) _message('Could not delete the trust badge.');
    }
  }

  void _remove(Object id) {
    setState(() {
      _badges = [
        for (final item in _badges)
          if (item['_id'] != id) item,
      ];
    });
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.trustBadges')),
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
        label: const Text('New badge'),
      ),
      body: _loading && _badges.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _badges.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _badges.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        EmptyState(
                          icon: Icons.verified_user_outlined,
                          title: 'No trust badges',
                          message:
                              'Badges such as “Secure payment” or “Fast delivery” '
                              'are shown on storefront hero slides.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: _badges.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final badge = _badges[index];
                        return _BadgeCard(
                          badge: badge,
                          onTap: () => _edit(badge),
                          onToggle: (value) => _toggle(badge, value),
                          onDelete: () => _delete(badge),
                        );
                      },
                    ),
            ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard({
    required this.badge,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  final Map<String, dynamic> badge;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final icon = badge['icon']?.toString() ?? '';
    final name = badge['name']?.toString() ?? '';
    final usage = asInt(badge['usageCount']);
    final isActive = badge['isActive'] == true;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isActive
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Colors.blueGrey.withValues(alpha: 0.08),
                child: Icon(
                  _badgeIcons[icon] ?? Icons.verified_outlined,
                  size: 20,
                  color: isActive
                      ? Theme.of(context).colorScheme.primary
                      : Colors.blueGrey.shade400,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      badge['title']?.toString() ?? 'Trust badge',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if ((badge['description']?.toString() ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          badge['description'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.blueGrey.shade700,
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(label: isActive ? 'active' : 'inactive'),
                        if (name.isNotEmpty)
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.blueGrey.shade500,
                            ),
                          ),
                        Text(
                          usage > 0
                              ? 'used in $usage hero${usage == 1 ? '' : 'es'}'
                              : 'unused',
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
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch.adaptive(value: isActive, onChanged: onToggle),
                  IconButton(
                    tooltip: 'Delete badge',
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: Colors.blueGrey.shade400,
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

class _BadgeEditor extends StatefulWidget {
  const _BadgeEditor({required this.session, this.badge});

  final AdminSession session;
  final Map<String, dynamic>? badge;

  @override
  State<_BadgeEditor> createState() => _BadgeEditorState();
}

class _BadgeEditorState extends State<_BadgeEditor> {
  late final TextEditingController _name;
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _popupText;
  late final TextEditingController _link;
  late final TextEditingController _sortOrder;
  String _icon = _badgeIcons.keys.first;
  bool _active = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final badge = widget.badge ?? {};
    _name = TextEditingController(text: badge['name']?.toString() ?? '');
    _title = TextEditingController(text: badge['title']?.toString() ?? '');
    _description = TextEditingController(
      text: badge['description']?.toString() ?? '',
    );
    _popupText = TextEditingController(
      text: badge['popupText']?.toString() ?? '',
    );
    _link = TextEditingController(text: badge['link']?.toString() ?? '');
    _sortOrder = TextEditingController(
      text: asInt(badge['sortOrder']).toString(),
    );
    final icon = badge['icon']?.toString() ?? '';
    _icon = _badgeIcons.containsKey(icon) ? icon : _badgeIcons.keys.first;
    _active = badge['isActive'] != false;
  }

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    _description.dispose();
    _popupText.dispose();
    _link.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final title = _title.text.trim();
    if (name.isEmpty || title.isEmpty) {
      setState(() => _error = 'Internal name and title are required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'name': name,
        'icon': _icon,
        'title': title,
        'description': _description.text.trim(),
        'popupText': _popupText.text.trim(),
        'link': _link.text.trim(),
        'isActive': _active,
        'sortOrder': int.tryParse(_sortOrder.text.trim()) ?? 0,
      };
      final id = widget.badge?['_id'];
      if (id == null) {
        await widget.session.api.post('/api/trust-badges', body: body);
      } else {
        await widget.session.api.patch('/api/trust-badges/$id', body: body);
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
          _error = 'Could not save the trust badge.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.badge == null ? 'New trust badge' : 'Edit trust badge',
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Internal name',
                  helperText: 'Only shown in the admin.',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _icon,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Icon'),
                items: [
                  for (final entry in _badgeIcons.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Row(
                        children: [
                          Icon(entry.value, size: 18),
                          const SizedBox(width: 8),
                          Text(entry.key),
                        ],
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(
                        () => _icon = value ?? _badgeIcons.keys.first,
                      ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _title,
                enabled: !_saving,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              TextField(
                controller: _description,
                enabled: !_saving,
                maxLines: 2,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
              ),
              TextField(
                controller: _popupText,
                enabled: !_saving,
                maxLines: 3,
                maxLength: 600,
                decoration: const InputDecoration(
                  labelText: 'Popup text',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _link,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Link',
                  hintText: '/shipping or https://…',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _sortOrder,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Sort order',
                  helperText: 'Lower numbers appear first in the hero.',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _active = value),
                title: const Text('Active'),
                subtitle: const Text('Inactive badges are hidden from heroes.'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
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
              : Text(widget.badge == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
