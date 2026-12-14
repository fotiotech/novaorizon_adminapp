import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const _tileStatuses = ['active', 'inactive'];

List<Map<String, dynamic>> _rows(dynamic response) {
  if (response is List) return response.map(asJsonMap).toList();
  final data = asJsonMap(response)['data'];
  return data is List ? data.map(asJsonMap).toList() : <Map<String, dynamic>>[];
}

Color? _parseColor(String? raw) {
  final value = (raw ?? '').trim().replaceFirst('#', '');
  if (value.length != 6 && value.length != 8) return null;
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return null;
  return Color(value.length == 6 ? (0xFF000000 | parsed) : parsed);
}

/// Storefront shortcut tiles (`/api/tiles`).
class CmsTilesScreen extends StatefulWidget {
  const CmsTilesScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<CmsTilesScreen> createState() => _CmsTilesScreenState();
}

class _CmsTilesScreenState extends State<CmsTilesScreen> {
  List<Map<String, dynamic>> _tiles = [];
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
      final tiles = _rows(await widget.session.api.get('/api/tiles/admin'));
      if (!mounted) return;
      setState(() => _tiles = tiles);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _error = exception.message);
        if (_tiles.isNotEmpty) _message(exception.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load storefront tiles.');
        if (_tiles.isNotEmpty) _message('Could not refresh the tiles.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? tile]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TileEditor(session: widget.session, tile: tile),
    );
    if (saved != true || !mounted) return;
    await _load();
    if (!mounted) return;
    _message(tile == null ? 'Tile created.' : 'Tile updated.');
  }

  Future<void> _setStatus(Map<String, dynamic> tile, bool active) async {
    final id = tile['_id'];
    if (id == null) return;
    final status = active ? 'active' : 'inactive';
    try {
      await widget.session.api.patch(
        '/api/tiles/$id',
        body: {
          'title': tile['title']?.toString() ?? '',
          'imageUrl': tile['imageUrl']?.toString() ?? '',
          'link': tile['link']?.toString() ?? '',
          'backgroundColor': tile['backgroundColor']?.toString() ?? '',
          'backgroundImage': tile['backgroundImage']?.toString() ?? '',
          'status': status,
          'order': asInt(tile['order']),
        },
      );
      if (!mounted) return;
      setState(() => tile['status'] = status);
      _message(active ? 'Tile activated.' : 'Tile deactivated.');
    } on ApiException catch (exception) {
      if (mounted) _message(exception.message);
    } catch (_) {
      if (mounted) _message('Could not update the tile status.');
    }
  }

  Future<void> _delete(Map<String, dynamic> tile) async {
    final id = tile['_id'];
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete tile?'),
        content: Text(
          '“${tile['title'] ?? 'This tile'}” is removed from the storefront.',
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
      await widget.session.api.delete('/api/tiles/$id');
      if (!mounted) return;
      setState(() {
        _tiles = [
          for (final item in _tiles)
            if (item['_id'] != id) item,
        ];
      });
      _message('Tile deleted.');
    } on ApiException catch (exception) {
      if (mounted) _message(exception.message);
    } catch (_) {
      if (mounted) _message('Could not delete the tile.');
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
        title: Text(t('screen.tiles')),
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
        label: const Text('New tile'),
      ),
      body: _loading && _tiles.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _tiles.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _tiles.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        EmptyState(
                          icon: Icons.dashboard_customize_outlined,
                          title: 'No tiles',
                          message: 'Shortcut tiles appear below the storefront hero.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: _tiles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final tile = _tiles[index];
                        return _TileCard(
                          tile: tile,
                          onTap: () => _edit(tile),
                          onToggle: (value) => _setStatus(tile, value),
                          onDelete: () => _delete(tile),
                        );
                      },
                    ),
            ),
    );
  }
}

class _TileCard extends StatelessWidget {
  const _TileCard({
    required this.tile,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  final Map<String, dynamic> tile;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final imageUrl = tile['imageUrl']?.toString() ?? '';
    final backgroundImage = tile['backgroundImage']?.toString() ?? '';
    final preview = imageUrl.isNotEmpty ? imageUrl : backgroundImage;
    final color = _parseColor(tile['backgroundColor']?.toString());
    final status = tile['status']?.toString() ?? 'active';
    final link = tile['link']?.toString() ?? '';
    final order = asInt(tile['order']);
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
                child: Container(
                  width: 76,
                  height: 76,
                  color: color ?? Colors.blueGrey.shade50,
                  child: preview.isEmpty
                      ? Icon(
                          Icons.dashboard_customize_outlined,
                          color: color == null
                              ? Colors.blueGrey.shade300
                              : Colors.white70,
                        )
                      : Image.network(
                          preview,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Icon(
                            Icons.broken_image_outlined,
                            color: Colors.blueGrey.shade300,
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
                      tile['title']?.toString() ?? 'Tile',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (link.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          link,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blueGrey.shade600,
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(label: status),
                        Text(
                          'order $order',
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
                  Switch.adaptive(
                    value: status == 'active',
                    onChanged: onToggle,
                  ),
                  IconButton(
                    tooltip: 'Delete tile',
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

class _TileEditor extends StatefulWidget {
  const _TileEditor({required this.session, this.tile});

  final AdminSession session;
  final Map<String, dynamic>? tile;

  @override
  State<_TileEditor> createState() => _TileEditorState();
}

class _TileEditorState extends State<_TileEditor> {
  late final TextEditingController _title;
  late final TextEditingController _imageUrl;
  late final TextEditingController _link;
  late final TextEditingController _backgroundColor;
  late final TextEditingController _backgroundImage;
  late final TextEditingController _order;
  String _status = 'active';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final tile = widget.tile ?? {};
    _title = TextEditingController(text: tile['title']?.toString() ?? '');
    _imageUrl = TextEditingController(text: tile['imageUrl']?.toString() ?? '');
    _link = TextEditingController(text: tile['link']?.toString() ?? '');
    _backgroundColor = TextEditingController(
      text: tile['backgroundColor']?.toString() ?? '',
    );
    _backgroundImage = TextEditingController(
      text: tile['backgroundImage']?.toString() ?? '',
    );
    _order = TextEditingController(text: asInt(tile['order']).toString());
    final status = tile['status']?.toString() ?? '';
    _status = _tileStatuses.contains(status) ? status : 'active';
  }

  @override
  void dispose() {
    _title.dispose();
    _imageUrl.dispose();
    _link.dispose();
    _backgroundColor.dispose();
    _backgroundImage.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Title is required.');
      return;
    }
    final order = int.tryParse(_order.text.trim());
    if (order == null || order < 0) {
      setState(() => _error = 'Order must be a non-negative integer.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'title': title,
        'imageUrl': _imageUrl.text.trim(),
        'link': _link.text.trim(),
        'backgroundColor': _backgroundColor.text.trim(),
        'backgroundImage': _backgroundImage.text.trim(),
        'status': _status,
        'order': order,
      };
      final id = widget.tile?['_id'];
      if (id == null) {
        await widget.session.api.post('/api/tiles', body: body);
      } else {
        await widget.session.api.patch('/api/tiles/$id', body: body);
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
          _error = 'Could not save the tile.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.tile == null ? 'New tile' : 'Edit tile'),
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
                controller: _link,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Link',
                  hintText: '/products or https://…',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _backgroundColor,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Background color',
                  hintText: '#1769E0',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _backgroundImage,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Background image URL',
                  hintText: 'https://…',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _order,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Sort order',
                  helperText: 'Lower numbers appear first.',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _status = value ?? 'active'),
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
              : Text(widget.tile == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
