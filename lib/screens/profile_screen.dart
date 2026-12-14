import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Signed-in account profile: identity, language, password, saved addresses
/// and payment methods. Pushed from the app-bar avatar and the Account tab.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

const double _pad = 12;

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic> _profile = const {};
  List<Map<String, dynamic>> _addresses = const [];
  List<Map<String, dynamic>> _methods = const [];
  bool _loading = true;
  String? _error;
  String _locale = 'en';

  String _tr(String key, {String? fallback}) =>
      tr(_locale, key, fallback: fallback);

  @override
  void initState() {
    super.initState();
    _locale = normalizeLocale(widget.session.user?.language);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.session.api.get('/api/users/me'),
        widget.session.api.get('/api/addresses'),
        widget.session.api.get('/api/payment-methods'),
      ]);
      if (!mounted) return;
      final profile = asJsonMap(results[0]);
      final preferences = asJsonMap(profile['preferences']);
      setState(() {
        _profile = profile;
        _addresses = _asList(results[1]);
        _methods = _asList(results[2]);
        _locale = normalizeLocale(preferences['language']?.toString());
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = _tr('profile.loadError'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _asList(dynamic value) =>
      value is List ? value.map(asJsonMap).toList() : const [];

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setLocale(String locale) async {
    final next = normalizeLocale(locale);
    currentAdminLocale = next;
    setState(() => _locale = next);
    try {
      await widget.session.api.patch(
        '/api/users/me',
        body: {
          'preferences': {'language': next},
        },
      );
      await widget.session.refreshUser();
      await widget.session.storage.writeLanguage(next);
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _editProfile() async {
    final phone = asJsonMap(_profile['phone']);
    final name = TextEditingController(text: _profile['name']?.toString() ?? '');
    final countryCode = TextEditingController(
      text: phone['countryCode']?.toString() ?? '+237',
    );
    final number = TextEditingController(
      text: phone['number']?.toString() ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('profile.editProfile')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: _tr('common.name'),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: TextField(
                      controller: countryCode,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: '+237'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: number,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: _tr('common.phone'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_tr('common.saveChanges')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await widget.session.api.patch(
        '/api/users/me',
        body: {
          'name': name.text.trim(),
          'phone': {
            'countryCode': countryCode.text.trim(),
            'number': number.text.trim(),
          },
        },
      );
      await widget.session.refreshUser();
      await _load();
      _snack(_tr('profile.updated'));
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('profile.changePassword')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: current,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: _tr('profile.currentPassword'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: next,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: _tr('profile.newPassword'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirm,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: _tr('profile.confirmPassword'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (next.text.length < 8) {
                _snack(_tr('profile.passwordTooShort'));
                return;
              }
              if (next.text != confirm.text) {
                _snack(_tr('profile.passwordMismatch'));
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(_tr('profile.updatePassword')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await widget.session.api.post(
        '/api/auth/change-password',
        body: {
          'currentPassword': current.text,
          'newPassword': next.text,
        },
      );
      _snack(_tr('profile.passwordUpdated'));
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _addAddress() async {
    final label = TextEditingController();
    final street = TextEditingController();
    final city = TextEditingController();
    final state = TextEditingController();
    final postalCode = TextEditingController();
    final country = TextEditingController(text: 'Cameroon');
    bool isDefault = _addresses.isEmpty;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(_tr('profile.addAddress')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: label,
                  decoration: InputDecoration(
                    labelText: _tr('profile.addressLabel'),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: street,
                  decoration: InputDecoration(
                    labelText: _tr('profile.street'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: city,
                        decoration: InputDecoration(
                          labelText: _tr('profile.city'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: state,
                        decoration: InputDecoration(
                          labelText: _tr('profile.state'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: postalCode,
                        decoration: InputDecoration(
                          labelText: _tr('profile.postalCode'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: country,
                        decoration: InputDecoration(
                          labelText: _tr('profile.country'),
                        ),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_tr('profile.defaultAddress')),
                  value: isDefault,
                  onChanged: (value) =>
                      setDialogState(() => isDefault = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(_tr('common.add')),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      await widget.session.api.post(
        '/api/addresses',
        body: {
          'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
          'street': street.text.trim(),
          'city': city.text.trim(),
          'state': state.text.trim(),
          'postalCode': postalCode.text.trim(),
          'country': country.text.trim(),
          'isDefault': isDefault,
        },
      );
      await _load();
      _snack(_tr('profile.addressAdded'));
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _deleteAddress(Map<String, dynamic> address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('profile.deleteAddress')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_tr('common.delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.session.api.delete(
        '/api/addresses/${address['_id']}',
      );
      await _load();
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _addPaymentMethod() async {
    String type = 'MobileMoney';
    String provider = 'MTN';
    final phone = TextEditingController();
    final email = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(_tr('profile.addPaymentMethod')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'MobileMoney',
                      label: Text(_tr('profile.mobileMoney')),
                    ),
                    ButtonSegment(
                      value: 'PayPal',
                      label: Text(_tr('profile.paypal')),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (selection) =>
                      setDialogState(() => type = selection.first),
                ),
                const SizedBox(height: 10),
                if (type == 'MobileMoney') ...[
                  DropdownButtonFormField<String>(
                    initialValue: provider,
                    decoration: InputDecoration(
                      labelText: _tr('profile.operator'),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'MTN', child: Text('MTN')),
                      DropdownMenuItem(value: 'Orange', child: Text('Orange')),
                      DropdownMenuItem(value: 'Camtel', child: Text('Camtel')),
                      DropdownMenuItem(
                        value: 'Express Union',
                        child: Text('Express Union'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => provider = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: _tr('profile.phoneNumber'),
                    ),
                  ),
                ] else
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: _tr('profile.paypalEmail'),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(_tr('common.add')),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      await widget.session.api.post(
        '/api/payment-methods',
        body: type == 'MobileMoney'
            ? {
                'methodType': 'MobileMoney',
                'details': {
                  'phoneNumber': phone.text.trim(),
                  'provider': provider,
                },
              }
            : {
                'methodType': 'PayPal',
                'details': {'email': email.text.trim()},
              },
      );
      await _load();
      _snack(_tr('profile.methodAdded'));
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _deleteMethod(Map<String, dynamic> method) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('profile.deleteMethod')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_tr('common.delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.session.api.delete(
        '/api/payment-methods/${method['_id']}',
      );
      await _load();
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('common.signOut')),
        content: Text(_tr('profile.signOutConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_tr('common.signOut')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.session.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = _profile['name']?.toString() ?? widget.session.user?.name ?? '';
    final email = _profile['email']?.toString() ?? widget.session.user?.email ?? '';
    final role = widget.session.user?.role ?? '';
    final phone = asJsonMap(_profile['phone']);
    final phoneLabel = [
      phone['countryCode'],
      phone['number'],
    ].where((p) => p != null && p.toString().isNotEmpty).join(' ');

    return Scaffold(
      appBar: AppBar(title: Text(_tr('profile.title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(message: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(_pad, 8, _pad, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: colors.primaryContainer,
                        child: Text(
                          (name.isNotEmpty ? name[0] : email.isNotEmpty ? email[0] : 'N')
                              .toUpperCase(),
                          style: TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty ? email : name,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            if (email.isNotEmpty)
                              Text(
                                email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if (phoneLabel.isNotEmpty)
                              Text(
                                phoneLabel,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if (role.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  role.toUpperCase(),
                                  style: TextStyle(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _section(
                  title: _tr('profile.account'),
                  children: [
                    _actionRow(
                      icon: Icons.person_outline_rounded,
                      title: _tr('profile.editProfile'),
                      subtitle: _tr('profile.editProfileHint'),
                      onTap: _editProfile,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.translate_rounded),
                          const SizedBox(width: 12),
                          Expanded(child: Text(_tr('profile.language'))),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(value: 'en', label: Text('EN')),
                              ButtonSegment(value: 'fr', label: Text('FR')),
                            ],
                            selected: {_locale},
                            style: ButtonStyle(
                              visualDensity: VisualDensity.compact,
                              side: WidgetStateProperty.all(BorderSide.none),
                            ),
                            onSelectionChanged: (selection) =>
                                _setLocale(selection.first),
                          ),
                        ],
                      ),
                    ),
                    _actionRow(
                      icon: Icons.lock_outline_rounded,
                      title: _tr('profile.changePassword'),
                      subtitle: _tr('profile.changePasswordHint'),
                      onTap: _changePassword,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _section(
                  title: _tr('profile.addresses'),
                  action: TextButton.icon(
                    onPressed: _addAddress,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(_tr('common.add')),
                  ),
                  children: [
                    if (_addresses.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          _tr('profile.noAddresses'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    else
                      for (final address in _addresses)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(address['label']?.toString() ?? ''),
                          subtitle: Text(
                            [
                              address['street'],
                              address['city'],
                              address['country'],
                            ].where((v) => v != null && v.toString().isNotEmpty).join(', '),
                          ),
                          trailing: IconButton(
                            onPressed: () => _deleteAddress(address),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ),
                  ],
                ),
                const SizedBox(height: 14),
                _section(
                  title: _tr('profile.paymentMethods'),
                  action: TextButton.icon(
                    onPressed: _addPaymentMethod,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(_tr('common.add')),
                  ),
                  children: [
                    if (_methods.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          _tr('profile.noPaymentMethods'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    else
                      for (final method in _methods)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            method['methodType'] == 'PayPal'
                                ? Icons.account_balance_wallet_outlined
                                : Icons.phone_android_rounded,
                          ),
                          title: Text(method['methodType']?.toString() ?? ''),
                          subtitle: Text(
                            asJsonMap(method['details'])['phoneNumber']
                                    ?.toString() ??
                                asJsonMap(method['details'])['email']
                                    ?.toString() ??
                                '',
                          ),
                          trailing: IconButton(
                            onPressed: () => _deleteMethod(method),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('support.title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _tr('support.body'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _tr('common.supportEmail'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(_tr('common.signOut')),
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                ),
              ],
            ),
    );
  }

  Widget _section({
    required String title,
    required List<Widget> children,
    Widget? action,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _actionRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
