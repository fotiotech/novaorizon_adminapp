import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Platform-wide general settings (web admin → Settings → General).
///
/// Reads the public `GET /api/settings/general` document and saves it through
/// the admin-only `PATCH /api/settings/general`. Integration secrets and the
/// notification inbox stay in the web admin / native notifications screen.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

const _currencies = <({String code, String label, String symbol})>[
  (code: 'XAF', label: 'XAF — Central African CFA franc', symbol: 'CFA'),
  (code: 'XOF', label: 'XOF — West African CFA franc', symbol: 'CFA'),
  (code: 'USD', label: 'USD — US Dollar', symbol: r'$'),
  (code: 'EUR', label: 'EUR — Euro', symbol: '€'),
  (code: 'GBP', label: 'GBP — British Pound', symbol: '£'),
  (code: 'NGN', label: 'NGN — Nigerian Naira', symbol: '₦'),
  (code: 'GHS', label: 'GHS — Ghanaian Cedi', symbol: '₵'),
];

const _timezones = <String>[
  'Africa/Douala',
  'Africa/Lagos',
  'Africa/Accra',
  'Africa/Nairobi',
  'Africa/Johannesburg',
  'Europe/London',
  'Europe/Paris',
  'America/New_York',
  'America/Los_Angeles',
  'Asia/Dubai',
  'Asia/Tokyo',
  'UTC',
];

const _languages = <({String code, String label})>[
  (code: 'en', label: 'English'),
  (code: 'fr', label: 'Français'),
  (code: 'es', label: 'Español'),
  (code: 'pt', label: 'Português'),
];

class _SettingsScreenState extends State<SettingsScreen> {
  final _imagePicker = ImagePicker();
  final Map<String, TextEditingController> _controllers = {
    for (final key in const [
      'storeName',
      'storeTagline',
      'storeDescription',
      'contactEmail',
      'contactPhone',
      'supportEmail',
      'street',
      'city',
      'region',
      'postalCode',
      'country',
      'businessHours',
      'currencySymbol',
      'orderPrefix',
      'lowStockThreshold',
      'logoUrl',
      'faviconUrl',
      'facebook',
      'instagram',
      'twitter',
      'tiktok',
      'youtube',
    ])
      key: TextEditingController(),
  };
  final Map<String, bool> _uploading = {};

  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic> _initial = {};
  bool _maintenanceMode = false;
  String _currency = 'XAF';
  String _timezone = 'Africa/Douala';
  String _language = 'en';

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
      final data = asJsonMap(
        await widget.session.api.get('/api/settings/general'),
      );
      if (!mounted) return;
      _apply(data);
      setState(() {
        _initial = _collect();
        _loading = false;
      });
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _error = exception.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load store settings.';
          _loading = false;
        });
      }
    }
  }

  void _apply(Map<String, dynamic> data) {
    final address = asJsonMap(data['address']);
    final social = asJsonMap(data['socialLinks']);
    void set(String key, dynamic value) =>
        _controllers[key]!.text = value?.toString() ?? '';
    set('storeName', data['storeName']);
    set('storeTagline', data['storeTagline']);
    set('storeDescription', data['storeDescription']);
    set('contactEmail', data['contactEmail']);
    set('contactPhone', data['contactPhone']);
    set('supportEmail', data['supportEmail']);
    set('street', address['street']);
    set('city', address['city']);
    set('region', address['region']);
    set('postalCode', address['postalCode']);
    set('country', address['country']);
    set('businessHours', data['businessHours']);
    set('currencySymbol', data['currencySymbol']);
    set('orderPrefix', data['orderPrefix']);
    set('lowStockThreshold', data['lowStockThreshold'] ?? 5);
    set('logoUrl', data['logoUrl']);
    set('faviconUrl', data['faviconUrl']);
    set('facebook', social['facebook']);
    set('instagram', social['instagram']);
    set('twitter', social['twitter']);
    set('tiktok', social['tiktok']);
    set('youtube', social['youtube']);
    final currency = data['currency']?.toString() ?? 'XAF';
    _currency = _currencies.any((entry) => entry.code == currency)
        ? currency
        : _currencies.first.code;
    final timezone = data['timezone']?.toString() ?? 'Africa/Douala';
    _timezone = _timezones.contains(timezone) ? timezone : _timezones.first;
    final language = data['language']?.toString() ?? 'en';
    _language = _languages.any((entry) => entry.code == language)
        ? language
        : _languages.first.code;
    _maintenanceMode = data['maintenanceMode'] == true;
  }

  Map<String, dynamic> _collect() => {
    'storeName': _controllers['storeName']!.text.trim(),
    'storeTagline': _controllers['storeTagline']!.text.trim(),
    'storeDescription': _controllers['storeDescription']!.text.trim(),
    'contactEmail': _controllers['contactEmail']!.text.trim(),
    'contactPhone': _controllers['contactPhone']!.text.trim(),
    'supportEmail': _controllers['supportEmail']!.text.trim(),
    'address': {
      'street': _controllers['street']!.text.trim(),
      'city': _controllers['city']!.text.trim(),
      'region': _controllers['region']!.text.trim(),
      'postalCode': _controllers['postalCode']!.text.trim(),
      'country': _controllers['country']!.text.trim(),
    },
    'businessHours': _controllers['businessHours']!.text.trim(),
    'currency': _currency,
    'currencySymbol': _controllers['currencySymbol']!.text.trim(),
    'timezone': _timezone,
    'language': _language,
    'orderPrefix': _controllers['orderPrefix']!.text.trim(),
    'lowStockThreshold':
        int.tryParse(_controllers['lowStockThreshold']!.text.trim()) ?? 0,
    'maintenanceMode': _maintenanceMode,
    'logoUrl': _controllers['logoUrl']!.text.trim(),
    'faviconUrl': _controllers['faviconUrl']!.text.trim(),
    'socialLinks': {
      'facebook': _controllers['facebook']!.text.trim(),
      'instagram': _controllers['instagram']!.text.trim(),
      'twitter': _controllers['twitter']!.text.trim(),
      'tiktok': _controllers['tiktok']!.text.trim(),
      'youtube': _controllers['youtube']!.text.trim(),
    },
  };

  bool get _dirty => jsonEncode(_collect()) != jsonEncode(_initial);

  Future<void> _save() async {
    if (_saving) return;
    if (_controllers['storeName']!.text.trim().isEmpty) {
      _message('Store name is required.');
      return;
    }
    final threshold = int.tryParse(
      _controllers['lowStockThreshold']!.text.trim(),
    );
    if (threshold == null || threshold < 0) {
      _message('Low-stock threshold must be a non-negative integer.');
      return;
    }
    setState(() => _saving = true);
    try {
      final data = asJsonMap(
        await widget.session.api.patch(
          '/api/settings/general',
          body: _collect(),
        ),
      );
      if (!mounted) return;
      _apply(data.isEmpty ? _collect() : data);
      setState(() {
        _initial = _collect();
        _saving = false;
      });
      _message('Store settings saved.');
    } on ApiException catch (exception) {
      if (mounted) setState(() => _saving = false);
      _message(exception.message);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      _message('Could not save store settings.');
    }
  }

  Future<void> _uploadImage(String key, {required String subfolder}) async {
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2000,
        maxHeight: 2000,
      );
      if (file == null || !mounted) return;
      setState(() => _uploading[key] = true);
      final result = asJsonMap(
        await widget.session.api.uploadFile(
          await file.readAsBytes(),
          filename: file.name,
          instanceId:
              'adminapp-settings-${DateTime.now().microsecondsSinceEpoch}',
          subfolder: subfolder,
        ),
      );
      final url = result['url']?.toString() ?? '';
      if (url.isEmpty) {
        throw const ApiException(
          'Upload response did not include an image URL.',
        );
      }
      _controllers[key]!.text = url;
      if (mounted) setState(() {});
    } on ApiException catch (exception) {
      _message(exception.message);
    } catch (_) {
      _message('Could not upload this image.');
    } finally {
      if (mounted) setState(() => _uploading[key] = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.user?.role != 'admin') {
      return const EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Admins only',
        message: 'Store settings are managed by the platform administrator.',
      );
    }
    if (_loading && _initial.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _initial.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        _header(),
        const SizedBox(height: 10),
        _section(
          icon: Icons.storefront_rounded,
          title: 'Store identity',
          description: 'Name, tagline and branding shown across the apps.',
          children: [
            _field('storeName', 'Store name', required: true),
            _field('storeTagline', 'Tagline'),
            _field(
              'storeDescription',
              'Description',
              maxLines: 3,
              hint: 'Short description for the storefront and social cards.',
            ),
            _imageField('logoUrl', 'Logo', subfolder: 'settings'),
            _imageField('faviconUrl', 'Favicon', subfolder: 'settings'),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          icon: Icons.support_agent_rounded,
          title: 'Contact',
          description: 'Reachable details published on the storefront.',
          children: [
            _field(
              'contactEmail',
              'Contact email',
              keyboardType: TextInputType.emailAddress,
            ),
            _field(
              'contactPhone',
              'Contact phone',
              keyboardType: TextInputType.phone,
            ),
            _field(
              'supportEmail',
              'Support email',
              keyboardType: TextInputType.emailAddress,
            ),
            _field('businessHours', 'Business hours'),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          icon: Icons.location_on_rounded,
          title: 'Address',
          description: 'Used on invoices, receipts and the contact page.',
          children: [
            _field('street', 'Street'),
            _field('city', 'City'),
            _field('region', 'Region / state'),
            _field('postalCode', 'Postal code'),
            _field('country', 'Country'),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          icon: Icons.tune_rounded,
          title: 'Commerce defaults',
          description: 'Currency, locale, numbering and stock alerts.',
          children: [
            _dropdown<String>(
              label: 'Currency',
              value: _currency,
              items: _currencies
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.code,
                      child: Text(entry.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                final entry = _currencies.firstWhere(
                  (candidate) => candidate.code == value,
                );
                setState(() {
                  _currency = value;
                  _controllers['currencySymbol']!.text = entry.symbol;
                });
              },
            ),
            _field('currencySymbol', 'Currency symbol'),
            _dropdown<String>(
              label: 'Timezone',
              value: _timezone,
              items: _timezones
                  .map(
                    (zone) => DropdownMenuItem(value: zone, child: Text(zone)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _timezone = value);
              },
            ),
            _dropdown<String>(
              label: 'Language',
              value: _language,
              items: _languages
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.code,
                      child: Text(entry.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _language = value);
              },
            ),
            _field('orderPrefix', 'Order prefix', hint: 'e.g. ORD'),
            _field(
              'lowStockThreshold',
              'Low-stock threshold',
              keyboardType: TextInputType.number,
              hint: 'Flag products at or below this quantity.',
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _maintenanceMode,
              onChanged: (value) => setState(() => _maintenanceMode = value),
              title: const Text('Maintenance mode'),
              subtitle: const Text(
                'Show the maintenance page instead of the storefront.',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          icon: Icons.share_rounded,
          title: 'Social links',
          description: 'Public profile URLs rendered in the storefront footer.',
          children: [
            _field('facebook', 'Facebook'),
            _field('instagram', 'Instagram'),
            _field('twitter', 'Twitter / X'),
            _field('tiktok', 'TikTok'),
            _field('youtube', 'YouTube'),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _saving || !_dirty ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(_saving ? 'Saving…' : 'Save changes'),
          ),
        ),
      ],
    );
  }

  Widget _header() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Store settings',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _dirty
                        ? 'Unsaved changes'
                        : 'Platform-wide settings for every Novaorizon app.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: _dirty
                          ? const Color(0xFFB54708)
                          : Colors.blueGrey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Reload settings',
              onPressed: _saving ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const SizedBox(width: 2),
            FilledButton(
              onPressed: _saving || !_dirty ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section({
    required IconData icon,
    required String title,
    required String description,
    required List<Widget> children,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _field(
    String key,
    String label, {
    bool required = false,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _controllers[key],
        maxLines: maxLines,
        keyboardType: keyboardType,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          hintText: hint,
          alignLabelWithHint: maxLines > 1,
        ),
      ),
    );
  }

  Widget _imageField(String key, String label, {required String subfolder}) {
    final value = _controllers[key]!.text.trim();
    final uploading = _uploading[key] == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.blueGrey.shade50,
                border: Border.all(color: Colors.blueGrey.shade100),
                borderRadius: BorderRadius.circular(10),
              ),
              child: value.isEmpty
                  ? Icon(Icons.image_outlined, color: Colors.blueGrey.shade300)
                  : Image.network(
                      value,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.broken_image_outlined,
                        color: Colors.blueGrey.shade300,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _controllers[key],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: label,
                hintText: 'Upload or paste an image URL',
                suffixIcon: uploading
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Upload $label',
                        onPressed: _saving || uploading
                            ? null
                            : () => _uploadImage(key, subfolder: subfolder),
                        icon: const Icon(Icons.upload_rounded),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            isExpanded: true,
            isDense: true,
            value: value,
            items: items,
            onChanged: _saving ? null : onChanged,
          ),
        ),
      ),
    );
  }
}
