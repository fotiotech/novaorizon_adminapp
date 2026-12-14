import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../services/admin_session.dart';
import '../services/api_client.dart';

/// Requests a password-reset email for a business account
/// (`POST /api/auth/forgot-password`, admin audience).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _submitting = false;
  bool _sent = false;
  String? _error;
  String _sentEmail = '';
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
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _emailController.text.trim().toLowerCase();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.session.api.post(
        '/api/auth/forgot-password',
        body: {'email': email, 'audience': 'admin'},
      );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _sent = true;
        _sentEmail = email;
      });
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error =
              _tr('auth.resetError');
        });
      }
    }
  }

  void _useAnotherEmail() {
    setState(() {
      _sent = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_tr('auth.resetPassword'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 24, 12, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: _sent ? _successView(context) : _formView(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _successView(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(
              Icons.mark_email_read_outlined,
              color: colors.primary,
              size: 34,
            ),
          ),
        ),
        const SizedBox(height: 22),
        Text(
          _tr('auth.checkEmail'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          _tr('auth.resetSent'),
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.blueGrey.shade600, height: 1.35),
        ),
        if (_sentEmail.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${_tr('auth.resetRequestedFor')} $_sentEmail',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 26),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded),
            label: Text(_tr('auth.backToSignIn')),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _useAnotherEmail,
          child: Text(_tr('auth.useAnotherEmail')),
        ),
      ],
    );
  }

  Widget _formView(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Form(
      key: _formKey,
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
                Icons.lock_reset_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            _tr('auth.forgotPassword'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _tr('auth.forgotBody'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.blueGrey.shade600, height: 1.35),
          ),
          const SizedBox(height: 28),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enabled: !_submitting,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _submit(),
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
          if (_error != null) ...[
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
                      _error!,
                      style: const TextStyle(color: Color(0xFFB42318)),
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
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox.square(
                      dimension: 21,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Text(_tr('auth.sendResetLink')),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: Text(_tr('auth.backToSignIn')),
          ),
        ],
      ),
    );
  }
}
