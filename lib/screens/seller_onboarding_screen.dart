import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../services/admin_session.dart';
import '../services/api_client.dart';

/// Clean 3-step seller onboarding for signed-in customers:
/// 1 Account -> 2 Store -> 3 Payment -> submit (role upgrades to seller).
///
/// UI conventions used here (and intended for the rest of the app):
/// - consistent horizontal screen padding of 12 (spacing scale step 3)
/// - quiet surfaces: filled containers, borders only where an input needs one
/// - one primary action per step.
class SellerOnboardingScreen extends StatefulWidget {
  const SellerOnboardingScreen({
    super.key,
    required this.session,
    this.onCompleted,
    this.embedded = false,
  });

  final AdminSession session;
  final Future<void> Function()? onCompleted;

  /// Rendered inside the seller workspace (Home tab) instead of a pushed
  /// route: no scaffold/app bar and completion refreshes the parent instead of
  /// popping.
  final bool embedded;

  @override
  State<SellerOnboardingScreen> createState() => _SellerOnboardingScreenState();
}

const double kScreenPadding = 12;

class _SellerOnboardingScreenState extends State<SellerOnboardingScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _done = false;
  bool _pending = false;
  int _step = 1;
  String _locale = 'en';
  String? _error;
  String _status = 'draft';

  final _name = TextEditingController();
  final _countryCode = TextEditingController(text: '+237');
  final _phone = TextEditingController();
  final _businessName = TextEditingController();
  final _legalName = TextEditingController();
  final _storePhone = TextEditingController(text: '+237');
  final _storeEmail = TextEditingController();
  final _website = TextEditingController();
  final _registrationNumber = TextEditingController();
  final _street = TextEditingController();
  final _city = TextEditingController();
  final _region = TextEditingController();
  final _country = TextEditingController(text: 'CM');
  final _deliveryRegions = TextEditingController();
  final _deliveryFee = TextEditingController(text: '0');
  final _freeDeliveryThreshold = TextEditingController();
  final _estimatedDays = TextEditingController(text: '3');
  final _deliveryInstructions = TextEditingController();
  final _beneficiaryName = TextEditingController();
  final _payoutPhone = TextEditingController(text: '+237');
  String _operator = 'CM_MTNMOBILEMONEY';

  String _tr(String key) => tr(_locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _countryCode,
      _phone,
      _businessName,
      _legalName,
      _storePhone,
      _storeEmail,
      _website,
      _registrationNumber,
      _street,
      _city,
      _region,
      _country,
      _deliveryRegions,
      _deliveryFee,
      _freeDeliveryThreshold,
      _estimatedDays,
      _deliveryInstructions,
      _beneficiaryName,
      _payoutPhone,
    ]) {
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
      final raw = await widget.session.api.get('/api/sellers/onboarding');
      final data = raw is Map<String, dynamic>
          ? raw
          : <String, dynamic>{};
      _hydrate(data);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = _tr('common.unexpectedError'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _hydrate(Map<String, dynamic> data) {
    final user = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : <String, dynamic>{};
    final store = data['store'] is Map
        ? Map<String, dynamic>.from(data['store'] as Map)
        : <String, dynamic>{};
    final phone = user['phone'] is Map
        ? Map<String, dynamic>.from(user['phone'] as Map)
        : <String, dynamic>{};
    final pickup = store['pickupAddress'] is Map
        ? Map<String, dynamic>.from(store['pickupAddress'] as Map)
        : <String, dynamic>{};
    final payout = store['payoutDetails'] is Map
        ? Map<String, dynamic>.from(store['payoutDetails'] as Map)
        : <String, dynamic>{};

    setState(() {
      _locale = normalizeLocale(user['language']?.toString());
      _name.text = user['name']?.toString() ?? '';
      _countryCode.text = phone['countryCode']?.toString() ?? '+237';
      _phone.text = phone['number']?.toString() ?? '';
      _businessName.text = store['businessName']?.toString() ?? '';
      _legalName.text = store['legalName']?.toString() ?? '';
      _storePhone.text = store['phone']?.toString() ?? '+237';
      _storeEmail.text =
          store['email']?.toString() ?? user['email']?.toString() ?? '';
      _website.text = store['website']?.toString() ?? '';
      _registrationNumber.text = store['registrationNumber']?.toString() ?? '';
      _street.text = pickup['street']?.toString() ?? '';
      _city.text = pickup['city']?.toString() ?? '';
      _region.text = pickup['region']?.toString() ?? '';
      _country.text = pickup['country']?.toString() ?? 'CM';
      final regions = store['deliveryRegions'];
      _deliveryRegions.text = regions is List ? regions.join(', ') : '';
      _deliveryFee.text = (store['deliveryFee'] ?? 0).toString();
      _freeDeliveryThreshold.text =
          store['freeDeliveryThreshold']?.toString() ?? '';
      _estimatedDays.text = (store['estimatedDeliveryDays'] ?? 3).toString();
      _deliveryInstructions.text =
          store['deliveryInstructions']?.toString() ?? '';
      _beneficiaryName.text = payout['beneficiaryName']?.toString() ?? '';
      _payoutPhone.text = payout['phone']?.toString() ?? '+237';
      _operator = payout['operator']?.toString() ?? 'CM_MTNMOBILEMONEY';
      _status = data['status']?.toString() ?? 'draft';
      final completed = data['completed'] == true;
      final currentStep = int.tryParse(data['currentStep']?.toString() ?? '') ?? 1;
      if (completed) {
        _done = true;
        _pending = _status != 'approved';
      } else {
        _done = false;
        // A store with all fields filled but not yet approved (for example a
        // rejected legacy application) must stay editable: land on the last
        // step instead of showing the completion screen.
        _step = currentStep >= 4 ? 3 : currentStep.clamp(1, 3);
      }
    });
  }

  Future<void> _switchLocale(String locale) async {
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
      await widget.session.storage.writeLanguage(next);
    } catch (_) {
      // Non-fatal: the onboarding screen still uses the chosen language.
    }
  }

  Map<String, dynamic> _accountPayload() => {
    'name': _name.text.trim(),
    'phone': {
      'countryCode': _countryCode.text.trim(),
      'number': _phone.text.trim(),
    },
    'language': _locale,
  };

  Map<String, dynamic> _storePayload() => {
    'businessName': _businessName.text.trim(),
    'legalName': _legalName.text.trim(),
    'phone': _storePhone.text.trim(),
    'email': _storeEmail.text.trim(),
    'website': _website.text.trim(),
    'registrationNumber': _registrationNumber.text.trim(),
    'pickupAddress': {
      'street': _street.text.trim(),
      'city': _city.text.trim(),
      'region': _region.text.trim(),
      'country': _country.text.trim().toUpperCase(),
    },
    'deliveryRegions': _deliveryRegions.text
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(),
    'deliveryFee': num.tryParse(_deliveryFee.text.trim()) ?? 0,
    'freeDeliveryThreshold': _freeDeliveryThreshold.text.trim().isEmpty
        ? null
        : num.tryParse(_freeDeliveryThreshold.text.trim()) ?? 0,
    'estimatedDeliveryDays':
        int.tryParse(_estimatedDays.text.trim()) ?? 3,
    'deliveryInstructions': _deliveryInstructions.text.trim(),
  };

  Map<String, dynamic> _paymentPayload() => {
    'beneficiaryName': _beneficiaryName.text.trim(),
    'phone': _payoutPhone.text.trim(),
    'operator': _operator,
  };

  Future<bool> _saveAccount() async {
    if (_name.text.trim().isEmpty ||
        _phone.text.replaceAll(RegExp(r'\D'), '').length < 6) {
      setState(() => _error = _tr('seller.error.account'));
      return false;
    }
    try {
      final raw = await widget.session.api.patch(
        '/api/sellers/onboarding/account',
        body: _accountPayload(),
      );
      if (raw is Map<String, dynamic>) _hydrate(raw);
      return true;
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
      return false;
    }
  }

  Future<bool> _saveStore() async {
    if (_businessName.text.trim().isEmpty ||
        _legalName.text.trim().isEmpty ||
        _street.text.trim().isEmpty ||
        _city.text.trim().isEmpty ||
        _region.text.trim().isEmpty ||
        _deliveryRegions.text.trim().isEmpty) {
      setState(() => _error = _tr('seller.error.store'));
      return false;
    }
    try {
      final raw = await widget.session.api.patch(
        '/api/sellers/onboarding/store',
        body: _storePayload(),
      );
      if (raw is Map<String, dynamic>) _hydrate(raw);
      return true;
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
      return false;
    }
  }

  Future<bool> _savePayment() async {
    if (_beneficiaryName.text.trim().isEmpty ||
        _payoutPhone.text.replaceAll(RegExp(r'\D'), '').length < 6) {
      setState(() => _error = _tr('seller.error.payment'));
      return false;
    }
    try {
      final raw = await widget.session.api.patch(
        '/api/sellers/onboarding/payment',
        body: _paymentPayload(),
      );
      if (raw is Map<String, dynamic>) _hydrate(raw);
      return true;
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
      return false;
    }
  }

  Future<void> _next() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_step == 1 && await _saveAccount()) {
        setState(() => _step = 2);
      } else if (_step == 2 && await _saveStore()) {
        setState(() => _step = 3);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (!await _savePayment()) return;
      final raw = await widget.session.api.post(
        '/api/sellers/onboarding/submit',
      );
      final data = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
      final token = data['token']?.toString();
      if (token != null && token.isNotEmpty) {
        await widget.session.applyToken(token);
      } else {
        await widget.session.refreshUser();
      }
      if (!mounted) return;
      setState(() {
        _status = data['status']?.toString() ?? 'approved';
        _pending = _status != 'approved';
        _done = true;
      });
      await widget.onCompleted?.call();
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = _tr('seller.error.submit'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(String label, {String? hint}) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final Widget content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _done
        ? _successView(colors)
        : ListView(
                padding: const EdgeInsets.fromLTRB(
                  kScreenPadding,
                  8,
                  kScreenPadding,
                  24,
                ),
                children: [
                  if (widget.embedded) ...[
                    Text(
                      _tr('seller.title'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          _tr('seller.subtitle'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 12),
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
                            _switchLocale(selection.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _stepIndicator(colors),
                  const SizedBox(height: 16),
                  Text(
                    _step == 1
                        ? _tr('seller.step.accountHint')
                        : _step == 2
                        ? _tr('seller.step.storeHint')
                        : _tr('seller.step.paymentHint'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.errorContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.onErrorContainer),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: _step == 1
                        ? _accountStep()
                        : _step == 2
                        ? _storeStep()
                        : _paymentStep(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: _step == 1 || _saving
                            ? null
                            : () => setState(() {
                                _error = null;
                                _step -= 1;
                              }),
                        child: Text(_tr('common.back')),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _saving
                            ? null
                            : _step < 3
                            ? _next
                            : _submit,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          _saving
                              ? (_step < 3
                                    ? _tr('common.saving')
                                    : _tr('seller.submitting'))
                              : (_step < 3
                                    ? _tr('common.continue')
                                    : _tr('seller.submit')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _tr('support.sellerHint'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              );
    if (widget.embedded) return SafeArea(child: content);
    return Scaffold(
      appBar: AppBar(title: Text(_tr('seller.title'))),
      body: SafeArea(child: content),
    );
  }

  Widget _stepIndicator(ColorScheme colors) {
    final labels = [
      _tr('seller.step.account'),
      _tr('seller.step.store'),
      _tr('seller.step.payment'),
    ];
    return Row(
      children: [
        for (var index = 0; index < labels.length; index++) ...[
          if (index > 0)
            Expanded(
              child: Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: _step > index ? colors.primary : colors.outlineVariant,
              ),
            ),
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _step >= index + 1
                      ? colors.primary
                      : colors.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _step > index + 1 ? '✓' : '${index + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _step >= index + 1
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                labels[index],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: _step == index + 1
                      ? FontWeight.w800
                      : FontWeight.w500,
                  color: _step == index + 1
                      ? colors.onSurface
                      : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _accountStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: _decoration(_tr('seller.account.fullName')),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            SizedBox(
              width: 92,
              child: TextField(
                controller: _countryCode,
                keyboardType: TextInputType.phone,
                decoration: _decoration('+237'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: _decoration(_tr('seller.account.phone')),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _tr('seller.account.phoneHint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _storeEmail,
          readOnly: true,
          decoration: _decoration(_tr('seller.account.email')),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _tr('seller.account.emailHint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _locale,
          decoration: _decoration(_tr('seller.account.language')),
          items: [
            DropdownMenuItem(value: 'en', child: Text(_tr('common.english'))),
            DropdownMenuItem(value: 'fr', child: Text(_tr('common.french'))),
          ],
          onChanged: (value) {
            if (value != null) _switchLocale(value);
          },
        ),
      ],
    );
  }

  Widget _storeStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _businessName,
          textCapitalization: TextCapitalization.words,
          decoration: _decoration(_tr('seller.store.businessName')),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _tr('seller.store.businessNameHint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _legalName,
          decoration: _decoration(_tr('seller.store.legalName')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _storePhone,
          keyboardType: TextInputType.phone,
          decoration: _decoration(_tr('seller.store.storePhone')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _storeEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: _decoration(_tr('seller.store.storeEmail')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _website,
          decoration: _decoration(_tr('seller.store.website')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _registrationNumber,
          decoration: _decoration(_tr('seller.store.registrationNumber')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _street,
          decoration: _decoration(_tr('seller.store.pickupStreet')),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _city,
                decoration: _decoration(_tr('seller.store.pickupCity')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _region,
                decoration: _decoration(_tr('seller.store.pickupRegion')),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 70,
              child: TextField(
                controller: _country,
                textCapitalization: TextCapitalization.characters,
                decoration: _decoration(_tr('seller.store.pickupCountry')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _deliveryRegions,
          decoration: _decoration(
            _tr('seller.store.deliveryRegions'),
            hint: 'Douala, Yaoundé',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _tr('seller.store.deliveryRegionsHint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _deliveryFee,
                keyboardType: TextInputType.number,
                decoration: _decoration(_tr('seller.store.deliveryFee')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _freeDeliveryThreshold,
                keyboardType: TextInputType.number,
                decoration: _decoration(
                  _tr('seller.store.freeDeliveryThreshold'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _estimatedDays,
          keyboardType: TextInputType.number,
          decoration: _decoration(_tr('seller.store.estimatedDays')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _deliveryInstructions,
          maxLines: 3,
          decoration: _decoration(_tr('seller.store.deliveryInstructions')),
        ),
      ],
    );
  }

  Widget _paymentStep() {
    const operators = [
      ('CM_MTNMOBILEMONEY', 'seller.payment.operator.mtn'),
      ('CM_ORANGEMONEY', 'seller.payment.operator.orange'),
      ('CM_EUMM', 'seller.payment.operator.eu'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _beneficiaryName,
          decoration: _decoration(_tr('seller.payment.beneficiaryName')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _payoutPhone,
          keyboardType: TextInputType.phone,
          decoration: _decoration(_tr('seller.payment.phone')),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _tr('seller.payment.phoneHint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _operator,
          decoration: _decoration(_tr('seller.payment.operator')),
          items: [
            for (final operator in operators)
              DropdownMenuItem(
                value: operator.$1,
                child: Text(_tr(operator.$2)),
              ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _operator = value);
          },
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _tr('seller.payment.note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tr('seller.review.title'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                _tr('seller.review.body'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              _reviewRow(_tr('seller.store.businessName'), _businessName.text),
              _reviewRow(_tr('seller.account.fullName'), _name.text),
              _reviewRow(
                _tr('seller.store.deliveryRegions'),
                _deliveryRegions.text,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value.trim().isEmpty ? '—' : value.trim(),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _successView(ColorScheme colors) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        kScreenPadding,
        24,
        kScreenPadding,
        24,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _pending ? Icons.hourglass_top_rounded : Icons.check_rounded,
                  color: colors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _tr('seller.success.title'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _pending
                    ? _tr('seller.success.pendingBody')
                    : _tr('seller.success.body'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    if (widget.embedded) {
                      await widget.onCompleted?.call();
                      return;
                    }
                    if (_pending) {
                      Navigator.of(context).pop();
                      return;
                    }
                    await widget.onCompleted?.call();
                    if (!mounted) return;
                    Navigator.of(context).pop();
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(_tr('seller.success.openWorkspace')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Convenience for tests/debug: expose the raw message bundle keys.
String debugOnboardingPayload(Map<String, dynamic> value) => jsonEncode(value);
