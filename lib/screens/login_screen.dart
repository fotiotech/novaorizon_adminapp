import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../services/admin_session.dart';
import 'forgot_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _businessNameController = TextEditingController();
  bool _hidePassword = true;
  bool _isSigningUp = false;
  String _locale = 'en';

  String _tr(String key) => tr(_locale, key);

  @override
  void initState() {
    super.initState();
    final sessionLanguage = widget.session.user?.language;
    if (sessionLanguage != null && sessionLanguage.isNotEmpty) {
      _locale = normalizeLocale(sessionLanguage);
      return;
    }
    widget.session.storage.readLanguage().then((value) {
      if (!mounted) return;
      setState(() => _locale = normalizeLocale(value));
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _businessNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSigningUp) {
      await widget.session.signUpSeller(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        businessName: _businessNameController.text,
        phone: _phoneController.text.trim(),
      );
    } else {
      await widget.session.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
    }
  }

  Future<void> _openForgotPassword() async {
    widget.session.clearError();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(session: widget.session),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 32, 12, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'Novaorizon',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isSigningUp
                            ? _tr('auth.sellerWorkspace')
                            : _tr('auth.businessWorkspace'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(color: Colors.blueGrey.shade600),
                      ),
                      const SizedBox(height: 36),
                      Text(
                        _isSigningUp
                            ? _tr('auth.createSellerAccount')
                            : _tr('auth.welcomeBack'),
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isSigningUp
                            ? _tr('auth.signUpHint')
                            : _tr('auth.signInHint'),
                        style: TextStyle(color: Colors.blueGrey.shade600),
                      ),
                      const SizedBox(height: 24),
                      if (_isSigningUp) ...[
                        TextFormField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          decoration: InputDecoration(
                            labelText: _tr('auth.fullName'),
                            prefixIcon: const Icon(Icons.person_outline_rounded),
                          ),
                          validator: (value) {
                            final parts = (value ?? '')
                                .trim()
                                .split(RegExp(r'\s+'))
                                .where((part) => part.isNotEmpty);
                            if (parts.length < 2) {
                              return _tr('auth.enterName');
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email,
                        ],
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: _tr('auth.emailAddress'),
                          prefixIcon: const Icon(Icons.mail_outline_rounded),
                        ),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          if (email.isEmpty || !email.contains('@')) {
                            return _tr('auth.enterEmail');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      if (_isSigningUp) ...[
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          decoration: InputDecoration(
                            labelText: _tr('auth.phone'),
                            hintText: '+237 6XX XXX XXX',
                            prefixIcon: const Icon(Icons.phone_outlined),
                          ),
                          validator: (value) {
                            final digits =
                                (value ?? '').replaceAll(RegExp(r'\D'), '');
                            if (digits.isEmpty) {
                              return _tr('auth.enterPhone');
                            }
                            if (digits.length < 6 || digits.length > 15) {
                              return _tr('auth.enterValidPhone');
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _businessNameController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.organizationName],
                          decoration: InputDecoration(
                            labelText: _tr('auth.storeName'),
                            prefixIcon: const Icon(Icons.storefront_outlined),
                          ),
                          validator: (value) => (value?.trim().length ?? 0) < 2
                              ? _tr('auth.enterStoreName')
                              : null,
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _hidePassword,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: _tr('auth.password'),
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _hidePassword
                                ? _tr('auth.showPassword')
                                : _tr('auth.hidePassword'),
                            onPressed: () =>
                                setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(
                              _hidePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return _tr('auth.enterPassword');
                          }
                          if (_isSigningUp && value.length < 8) {
                            return _tr('auth.passwordMin');
                          }
                          if (_isSigningUp &&
                              !RegExp(r'[A-Za-z]').hasMatch(value)) {
                            return _tr('auth.passwordLetter');
                          }
                          if (_isSigningUp &&
                              !RegExp(r'[0-9]').hasMatch(value)) {
                            return _tr('auth.passwordNumber');
                          }
                          if (_isSigningUp &&
                              !RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
                            return _tr('auth.passwordSpecial');
                          }
                          return null;
                        },
                      ),
                      if (!_isSigningUp) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: session.busy
                                ? null
                                : _openForgotPassword,
                            child: Text(_tr('auth.forgotPassword')),
                          ),
                        ),
                      ],
                      if (session.error != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF0F0),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Color(0xFFB42318),
                                size: 20,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  session.error!,
                                  style: const TextStyle(
                                    color: Color(0xFFB42318),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: session.busy ? null : _submit,
                          child: session.busy
                              ? const SizedBox.square(
                                  dimension: 21,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : Text(
                                  _isSigningUp
                                      ? _tr('auth.signUp')
                                      : _tr('auth.signIn'),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: session.busy
                            ? null
                            : () {
                                widget.session.clearError();
                                setState(() => _isSigningUp = !_isSigningUp);
                              },
                        child: Text(
                          _isSigningUp
                              ? _tr('auth.haveAccount')
                              : _tr('auth.noAccount'),
                        ),
                      ),
                      if (!_isSigningUp)
                        Text(
                          _tr('auth.signInHint'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: Colors.blueGrey.shade500),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
