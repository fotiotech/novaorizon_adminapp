import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const List<String> _userRoles = ['customer', 'seller', 'support', 'admin'];

/// Permission grants layered on top of a user's role. Mirrors the catalogue
/// used by the web admin (PATCH /api/users/:id/role accepts these strings).
class _PermissionOption {
  const _PermissionOption(this.key, this.label, this.group);

  final String key;
  final String label;
  final String group;
}

const List<_PermissionOption> _permissionOptions = [
  _PermissionOption('manage_users', 'Manage users', 'Users'),
  _PermissionOption('manage_products', 'Manage products', 'Catalog'),
  _PermissionOption('manage_categories', 'Manage categories', 'Catalog'),
  _PermissionOption('manage_orders', 'Manage orders', 'Sales'),
  _PermissionOption('manage_refunds', 'Manage refunds', 'Sales'),
  _PermissionOption('manage_content', 'Manage content', 'Marketing'),
  _PermissionOption('manage_settings', 'Manage settings', 'Settings'),
  _PermissionOption('view_reports', 'View reports', 'Analytics'),
];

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

  bool get _canManage => widget.session.user?.role == 'admin';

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
    final counts = {for (final role in _userRoles) role: 0};
    for (final user in _users) {
      final role = user['role']?.toString() ?? 'customer';
      if (counts.containsKey(role)) counts[role] = counts[role]! + 1;
    }
    return counts;
  }

  Future<void> _createUser() async {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    String role = 'customer';
    bool hidePassword = true;
    String? dialogError;
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Create user'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create an account directly. New accounts are marked active '
                  'and verified, so the user can sign in immediately.',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  enabled: !saving,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailController,
                  enabled: !saving,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passwordController,
                  enabled: !saving,
                  obscureText: hidePassword,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'At least 8 characters',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: hidePassword ? 'Show password' : 'Hide password',
                      onPressed: saving
                          ? null
                          : () => setDialogState(
                              () => hidePassword = !hidePassword,
                            ),
                      icon: Icon(
                        hidePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(
                    labelText: 'Role',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final value in _userRoles)
                      DropdownMenuItem(
                        value: value,
                        child: Text(_roleLabel(value)),
                      ),
                  ],
                  onChanged: saving
                      ? null
                      : (value) =>
                            setDialogState(() => role = value ?? 'customer'),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    dialogError!,
                    style: TextStyle(
                      color: Theme.of(dialogContext).colorScheme.error,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      final email = emailController.text.trim().toLowerCase();
                      final password = passwordController.text;
                      if (name.isEmpty) {
                        setDialogState(
                          () => dialogError = 'Enter the user name.',
                        );
                        return;
                      }
                      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(email)) {
                        setDialogState(
                          () => dialogError = 'Enter a valid email address.',
                        );
                        return;
                      }
                      if (password.length < 8) {
                        setDialogState(
                          () => dialogError =
                              'The password must be at least 8 characters.',
                        );
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      try {
                        await widget.session.api.post(
                          '/api/users',
                          body: {
                            'name': name,
                            'email': email,
                            'password': password,
                            'role': role,
                          },
                        );
                        if (!dialogContext.mounted) return;
                        Navigator.of(dialogContext).pop(true);
                      } on ApiException catch (exception) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          saving = false;
                          dialogError = exception.message;
                        });
                      } catch (_) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          saving = false;
                          dialogError = 'Could not create the user.';
                        });
                      }
                    },
              child: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create user'),
            ),
          ],
        ),
      ),
    );

    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    if (created != true || !mounted) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('User created.')));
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
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'User accounts',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (_canManage)
                FilledButton.icon(
                  onPressed: _createUser,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Create user'),
                ),
            ],
          ),
        ),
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
                for (final role in _userRoles) ...[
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
        canManage: _canManage,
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
    required this.canManage,
    required this.onChanged,
  });

  final AdminSession session;
  final Map<String, dynamic> user;
  final bool canManage;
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

  Future<void> _changeRole(
    String currentRole,
    List<String> currentPermissions,
  ) async {
    if (!widget.canManage) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Change role'),
        children: [
          for (final role in _userRoles)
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
          'The change applies immediately. Existing permissions are kept.',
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
        body: {'role': selected, 'permissions': currentPermissions},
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

  Future<void> _editAccess(String currentRole, List<String> permissions) async {
    if (!widget.canManage) return;
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AccessEditorSheet(
        session: widget.session,
        userId: widget.user['_id']?.toString() ?? '',
        initialRole: currentRole,
        initialPermissions: permissions,
      ),
    );
    if (message != null && mounted) widget.onChanged(message);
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
              if (widget.canManage) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _changeRole(role, permissions),
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.manage_accounts_outlined, size: 18),
                    label: Text(_saving ? 'Saving…' : 'Change role'),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _editAccess(role, permissions),
                    icon: const Icon(Icons.shield_outlined, size: 18),
                    label: const Text('Edit role & permissions'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _AccessEditorSheet extends StatefulWidget {
  const _AccessEditorSheet({
    required this.session,
    required this.userId,
    required this.initialRole,
    required this.initialPermissions,
  });

  final AdminSession session;
  final String userId;
  final String initialRole;
  final List<String> initialPermissions;

  @override
  State<_AccessEditorSheet> createState() => _AccessEditorSheetState();
}

class _AccessEditorSheetState extends State<_AccessEditorSheet> {
  late String _role = widget.initialRole;
  late final Set<String> _permissions = {...widget.initialPermissions};
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    if (widget.userId.isEmpty) {
      setState(() => _error = 'This user record is missing an id.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.patch(
        '/api/users/${widget.userId}/role',
        body: {'role': _role, 'permissions': _permissions.toList()},
      );
      if (!mounted) return;
      Navigator.of(context).pop('Role and permissions updated.');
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
          _error = 'Could not update the role and permissions.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<_PermissionOption>>{};
    for (final option in _permissionOptions) {
      groups.putIfAbsent(option.group, () => []).add(option);
    }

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
            Text(
              'Role & permissions',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Permissions are optional grants layered on top of the role.',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12.5),
            ),
            const SizedBox(height: 18),
            Text(
              'Role',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final role in _userRoles)
                  ChoiceChip(
                    label: Text(_roleLabel(role)),
                    selected: _role == role,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _role = role),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Permissions',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              '${_permissions.length} selected',
              style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11.5),
            ),
            for (final entry in groups.entries) ...[
              const SizedBox(height: 10),
              Text(
                entry.key.toUpperCase(),
                style: TextStyle(
                  color: Colors.blueGrey.shade500,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              for (final option in entry.value)
                CheckboxListTile(
                  value: _permissions.contains(option.key),
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          if (value == true) {
                            _permissions.add(option.key);
                          } else {
                            _permissions.remove(option.key);
                          }
                        }),
                  title: Text(
                    option.label,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    option.key,
                    style: TextStyle(
                      color: Colors.blueGrey.shade500,
                      fontSize: 11,
                    ),
                  ),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save changes'),
                  ),
                ),
              ],
            ),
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
