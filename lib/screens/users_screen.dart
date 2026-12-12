import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Admin user directory with role management (`/api/users`).
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _users = [];
  String _roleFilter = 'all';
  String? _error;
  bool _loading = true;

  static const _roles = ['customer', 'seller', 'support', 'admin'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.session.api.get('/api/users');
      if (!mounted) return;
      setState(() {
        _users = response is List ? response.map(asJsonMap).toList() : [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load users.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleUsers {
    final query = _searchController.text.trim().toLowerCase();
    return _users.where((user) {
      final role = user['role']?.toString() ?? 'customer';
      if (_roleFilter != 'all' && role != _roleFilter) return false;
      if (query.isEmpty) return true;
      final name = user['name']?.toString().toLowerCase() ?? '';
      final email = user['email']?.toString().toLowerCase() ?? '';
      final phone = user['phone'] is Map
          ? (asJsonMap(user['phone'])['e164']?.toString().toLowerCase() ?? '')
          : '';
      return name.contains(query) ||
          email.contains(query) ||
          phone.contains(query);
    }).toList();
  }

  Map<String, int> get _roleCounts {
    final counts = {for (final role in _roles) role: 0};
    for (final user in _users) {
      final role = user['role']?.toString() ?? 'customer';
      if (counts.containsKey(role)) counts[role] = counts[role]! + 1;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _users.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _users.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleUsers;
    final counts = _roleCounts;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search name, email or phone',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('All (${_users.length})'),
                  showCheckmark: false,
                  selected: _roleFilter == 'all',
                  onSelected: (_) => setState(() => _roleFilter = 'all'),
                ),
                const SizedBox(width: 6),
                for (final role in _roles) ...[
                  ChoiceChip(
                    label: Text('${_roleLabel(role)} (${counts[role] ?? 0})'),
                    showCheckmark: false,
                    selected: _roleFilter == role,
                    onSelected: (_) => setState(() => _roleFilter = role),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              Text(
                '${visible.length} user${visible.length == 1 ? '' : 's'}',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.people_outline,
                        title: 'No users found',
                        message: 'Try another search or role filter.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _UserCard(
                      user: visible[index],
                      onTap: () => _showUser(visible[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showUser(Map<String, dynamic> user) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _UserDetails(
        session: widget.session,
        user: user,
        onChanged: (message) {
          Navigator.of(sheetContext).pop();
          _load();
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        },
      ),
    );
  }
}

String _roleLabel(String role) {
  if (role.isEmpty) return 'Unknown';
  return '${role[0].toUpperCase()}${role.substring(1)}';
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onTap});

  final Map<String, dynamic> user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = (user['name']?.toString().trim().isNotEmpty ?? false)
        ? user['name'].toString()
        : 'Unnamed user';
    final email = user['email']?.toString() ?? '';
    final role = user['role']?.toString() ?? 'customer';
    final status = user['status']?.toString() ?? '';
    final image = user['image']?.toString() ?? '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                backgroundImage: image.isNotEmpty ? NetworkImage(image) : null,
                child: image.isEmpty
                    ? Text(
                        name.substring(0, 1).toUpperCase(),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  StatusPill(label: role),
                  if (status.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      status,
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserDetails extends StatefulWidget {
  const _UserDetails({
    required this.session,
    required this.user,
    required this.onChanged,
  });

  final AdminSession session;
  final Map<String, dynamic> user;
  final void Function(String message) onChanged;

  @override
  State<_UserDetails> createState() => _UserDetailsState();
}

class _UserDetailsState extends State<_UserDetails> {
  Map<String, dynamic>? _detail;
  String? _error;
  bool _loading = true;
  bool _saving = false;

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
      final result = asJsonMap(
        await widget.session.api.get('/api/users/${widget.user['_id']}'),
      );
      if (!mounted) return;
      setState(() => _detail = result);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load this user.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeRole(String currentRole) async {
    const roles = ['customer', 'seller', 'support', 'admin'];
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Change role'),
        children: [
          for (final role in roles)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(role),
              child: Row(
                children: [
                  StatusPill(label: role),
                  const SizedBox(width: 10),
                  if (role == currentRole)
                    Text(
                      'current',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected == null || selected == currentRole || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Make this user ${_roleLabel(selected).toLowerCase()}?'),
        content: const Text(
          'The change applies immediately. Admin roles include dashboard and '
          'platform management access.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Change role'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.patch(
        '/api/users/${widget.user['_id']}/role',
        body: {'role': selected},
      );
      if (!mounted) return;
      widget.onChanged('Role updated to ${_roleLabel(selected)}.');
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
          _error = 'Could not update the role.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = {...widget.user, ...?_detail};
    final name = user['name']?.toString() ?? 'User';
    final role = user['role']?.toString() ?? 'customer';
    final phone = user['phone'];
    final phoneText = phone is Map
        ? (asJsonMap(phone)['e164']?.toString() ??
              [
                asJsonMap(phone)['countryCode'],
                asJsonMap(phone)['number'],
              ].where((part) => part != null).join(' '))
        : phone?.toString() ?? '';
    final permissions = user['permissions'] is List
        ? (user['permissions'] as List).map((item) => item.toString()).toList()
        : <String>[];

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          4,
          22,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                StatusPill(label: role),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else ...[
              _DetailLine(
                label: 'Email',
                value: user['email']?.toString() ?? '—',
              ),
              _DetailLine(
                label: 'Phone',
                value: phoneText.isEmpty ? '—' : phoneText,
              ),
              _DetailLine(
                label: 'Status',
                value: user['status']?.toString() ?? '—',
              ),
              _DetailLine(
                label: 'Email verified',
                value:
                    user['isVerified'] == true || user['emailVerified'] != null
                    ? 'Yes'
                    : 'No',
              ),
              _DetailLine(
                label: 'Joined',
                value: formatDate(user['createdAt']),
              ),
              _DetailLine(
                label: 'Last active',
                value: user['lastActive'] != null
                    ? formatDate(user['lastActive'])
                    : '—',
              ),
              if (permissions.isNotEmpty)
                _DetailLine(
                  label: 'Permissions',
                  value: permissions.join(', '),
                ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : () => _changeRole(role),
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.manage_accounts_outlined, size: 18),
                  label: Text(_saving ? 'Saving…' : 'Change role'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
