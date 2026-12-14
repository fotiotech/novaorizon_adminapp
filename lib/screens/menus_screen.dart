import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const _menuLocations = <String>[
  'Banner',
  'NavBar',
  'SideBar',
  'Footer',
  'mobile',
];
const _menuDisplayTypes = <String>['horizontal', 'vertical', 'mega', 'grid'];

/// Storefront menu sections (web admin → Channels → Navigation).
///
/// This screen creates and deletes menus, toggles their visibility and shows
/// how many items each menu holds. Item editing stays in the web admin.
class MenusScreen extends StatefulWidget {
  const MenusScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<MenusScreen> createState() => _MenusScreenState();
}

class _MenusScreenState extends State<MenusScreen> {
  List<Map<String, dynamic>> _menus = const [];
  bool _loading = true;
  String? _error;
  String? _busyId;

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
      final response = await widget.session.api.get('/api/menus');
      if (!mounted) return;
      setState(() {
        _menus = response is List
            ? response.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load menus.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _MenuEditor(session: widget.session),
    );
    if (created != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _load();
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Menu created.')));
  }

  Future<void> _toggleVisible(Map<String, dynamic> menu) async {
    final id = menu['_id']?.toString() ?? '';
    if (id.isEmpty || _busyId != null) return;
    final visible = menu['visible'] != false;
    setState(() => _busyId = id);
    try {
      // The PATCH endpoint validates a full menu payload, so send the loaded
      // document back with only `visible` changed to avoid wiping items.
      final body = Map<String, dynamic>.from(menu)..remove('_id');
      body['visible'] = !visible;
      final updated = asJsonMap(
        await widget.session.api.patch('/api/menus/$id', body: body),
      );
      if (!mounted) return;
      setState(() {
        _menus = [
          for (final item in _menus)
            if (item['_id']?.toString() == id) {...item, ...updated} else item,
        ];
      });
      _showSnack(visible ? 'Menu hidden.' : 'Menu is now visible.');
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not update menu visibility.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(Map<String, dynamic> menu) async {
    final name = menu['name']?.toString() ?? 'this menu';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete menu?'),
        content: Text(
          '"$name" and its items will be removed from the storefront.',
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
    final id = menu['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.delete('/api/menus/$id');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Menu deleted.')));
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not delete the menu.');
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
      appBar: AppBar(title: Text(t('screen.menus'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _menus.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _menus.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_menus.length} menu${_menus.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _busyId == null ? _create : null,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Menu items are edited in the web admin. This screen manages '
              'menu sections and their visibility.',
              style: TextStyle(
                fontSize: 11,
                height: 1.3,
                color: Colors.blueGrey.shade500,
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(),
            child: _menus.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: const [
                      EmptyState(
                        icon: Icons.menu_rounded,
                        title: 'No menus yet',
                        message: 'Menus power the storefront header, footer and mobile navigation.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
                    itemCount: _menus.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _menuCard(context, _menus[index]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _menuCard(BuildContext context, Map<String, dynamic> menu) {
    final colors = Theme.of(context).colorScheme;
    final id = menu['_id']?.toString() ?? '';
    final busy = _busyId == id;
    final visible = menu['visible'] != false;
    final location = menu['location']?.toString().trim() ?? '';
    final display = menu['display']?.toString().trim() ?? '';
    final items = menu['items'];
    final itemCount = _countItems(items);
    final topLevel = items is List ? items.length : 0;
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
                  menu['name']?.toString() ?? 'Menu',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: visible ? 'active' : 'inactive'),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            [
              location.isEmpty ? 'No location' : location,
              if (display.isNotEmpty) display,
              '$itemCount item${itemCount == 1 ? '' : 's'}',
              if (topLevel != itemCount) '$topLevel top-level',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.blueGrey.shade600,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  visible ? 'Shown on the storefront' : 'Hidden from shoppers',
                  style: TextStyle(
                    color: Colors.blueGrey.shade500,
                    fontSize: 10.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: visible ? 'Hide menu' : 'Show menu',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : () => _toggleVisible(menu),
                icon: busy
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 19,
                        color: colors.primary,
                      ),
              ),
              IconButton(
                tooltip: 'Delete menu',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : () => _delete(menu),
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
}

int _countItems(dynamic items) {
  if (items is! List) return 0;
  var count = 0;
  for (final raw in items) {
    if (raw is Map) {
      count += 1 + _countItems(raw['children']);
    }
  }
  return count;
}

class _MenuEditor extends StatefulWidget {
  const _MenuEditor({required this.session});

  final AdminSession session;

  @override
  State<_MenuEditor> createState() => _MenuEditorState();
}

class _MenuEditorState extends State<_MenuEditor> {
  final _name = TextEditingController();
  String _location = 'NavBar';
  String _display = 'horizontal';
  bool _visible = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Menu name is required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.post(
        '/api/menus',
        body: {
          'name': name,
          'location': _location,
          'display': _display,
          'visible': _visible,
        },
      );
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
          _error = 'Could not create the menu.';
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
                'New menu',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Items are added after creating the menu in the web admin.',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Menu name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _location,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Location'),
                      items: [
                        for (final location in _menuLocations)
                          DropdownMenuItem(
                            value: location,
                            child: Text(location),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) =>
                                setState(() => _location = value ?? 'NavBar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _display,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Display'),
                      items: [
                        for (final display in _menuDisplayTypes)
                          DropdownMenuItem(
                            value: display,
                            child: Text(display),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(
                              () => _display = value ?? 'horizontal',
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Visible'),
                subtitle: const Text('Show this menu on the storefront.'),
                value: _visible,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _visible = value),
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
                          : const Text('Create'),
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
