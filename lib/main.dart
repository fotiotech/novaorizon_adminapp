import 'package:material_ui/material_ui.dart';

import 'services/admin_session.dart';
import 'services/api_client.dart';
import 'services/token_storage.dart';
import 'screens/business_shell.dart';
import 'screens/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  runApp(NovaorizonAdminApp(session: AdminSession(api, TokenStorage())));
}

class NovaorizonAdminApp extends StatelessWidget {
  const NovaorizonAdminApp({super.key, required this.session});

  final AdminSession session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Novaorizon Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1769E0),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F7FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF5F7FB),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE8ECF3)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E7EF)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E7EF)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF1769E0), width: 1.5),
          ),
        ),
      ),
      home: SessionGate(session: session),
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key, required this.session});

  final AdminSession session;

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  @override
  void initState() {
    super.initState();
    widget.session.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.session,
      builder: (context, _) {
        final session = widget.session;
        if (!session.initialized) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (session.user != null) {
          if (['admin', 'seller', 'customer'].contains(session.user!.role)) {
            return BusinessShell(session: session);
          }
          return _NoWorkspaceScreen(session: session);
        }
        if (session.startupError != null) {
          return _StartupErrorScreen(session: session);
        }
        return LoginScreen(session: session);
      },
    );
  }
}

class _NoWorkspaceScreen extends StatelessWidget {
  const _NoWorkspaceScreen({required this.session});

  final AdminSession session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline_rounded, size: 42),
                const SizedBox(height: 18),
                Text(
                  'No business workspace access',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'This account does not have access to business tools.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.blueGrey.shade600),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: session.signOut,
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.session});

  final AdminSession session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 42),
                const SizedBox(height: 18),
                Text(
                  'Can’t connect to Novaorizon',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  session.startupError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.blueGrey.shade600),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: session.initialize,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
                TextButton(
                  onPressed: session.signOut,
                  child: const Text('Sign in with another account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
