import 'package:flutter/material.dart';

import 'core/display/customer_display_window_service.dart';
import 'core/license/license_service.dart';
import 'core/network/network_service.dart';
import 'core/sync/sync_service.dart';
import 'shared/theme/app_theme.dart';
import 'features/sales/screens/pin_login_screen.dart';
import 'features/sales/screens/activation_screen.dart';
import 'features/sales/screens/customer_display_screen.dart';
import 'app_shell.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Dedicated customer-facing window on Windows (second monitor)
  if (CustomerDisplayWindowService.isCustomerDisplayWindow(args)) {
    runApp(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: CustomerDisplayScreen(),
    ));
    return;
  }

  NetworkService.instance.init();
  runApp(const POSApp());
}

class POSApp extends StatelessWidget {
  const POSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS SaaS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // Named routes used throughout the app with Navigator.pushReplacementNamed()
      initialRoute: '/',
      routes: {
        '/':        (_) => const _StartupGate(),
        '/login':   (_) => const PinLoginScreen(),
        '/shell':   (_) => const AppShell(),
        '/activate': (ctx) => ActivationScreen(
          onActivated: () {
            // After activation completes, go to PIN login
            Navigator.of(ctx).pushReplacementNamed('/login');
          },
        ),
      },
    );
  }
}

// ── Startup gate ──────────────────────────────────────────────────────────────

class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  @override
  void initState() {
    super.initState();
    _startup();
  }

  Future<void> _startup() async {
    await Future.delayed(const Duration(milliseconds: 600));
    final licenseStatus = await LicenseService.instance.validateLocally();
    if (!mounted) return;

    switch (licenseStatus.state) {
      case LicenseState.notActivated:
        Navigator.of(context).pushReplacementNamed('/activate');

      case LicenseState.expired:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const _LicenseExpiredScreen()),
        );

      case LicenseState.valid:
      case LicenseState.expiringSoon:
      case LicenseState.revoked:
        Navigator.of(context).pushReplacementNamed('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1D4C),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88, height: 88,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withOpacity(0.4),
                    blurRadius: 32,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(Icons.point_of_sale, color: Colors.white, size: 48),
            ),
            const SizedBox(height: 24),
            const Text('POS SaaS', style: TextStyle(
              color: Colors.white, fontSize: 28,
              fontWeight: FontWeight.w800, letterSpacing: -0.5,
            )),
            const SizedBox(height: 8),
            const Text('Retail Point of Sale',
              style: TextStyle(color: Color(0xFF8093F8), fontSize: 14)),
            const SizedBox(height: 48),
            const SizedBox(
              width: 24, height: 24,
              child: CircularProgressIndicator(
                color: Color(0xFF8093F8), strokeWidth: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── License expired screen ────────────────────────────────────────────────────

class _LicenseExpiredScreen extends StatelessWidget {
  const _LicenseExpiredScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(
                      color: AppTheme.danger.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_outline,
                      size: 40, color: AppTheme.danger),
                  ),
                  const SizedBox(height: 20),
                  const Text('License expired', style: AppText.h2),
                  const SizedBox(height: 12),
                  const Text(
                    'This device has not synced for more than 14 days. '
                    'Connect to the internet to restore access.',
                    style: AppText.small,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final result = await SyncService.instance.sync();
                      if (result == SyncResult.success && context.mounted) {
                        Navigator.of(context).pushReplacementNamed('/login');
                      }
                    },
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Try to sync now'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'If the problem persists, contact your administrator.',
                    style: TextStyle(fontSize: 11, color: AppTheme.textSecond),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
