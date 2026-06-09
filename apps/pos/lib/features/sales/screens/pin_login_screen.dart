import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/auth/secure_storage_service.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/app_logger.dart';
import '../../../core/network/network_service.dart';
import '../../../core/sync/sync_service.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/constants/app_constants.dart';
import 'pin_reset_screen.dart';

class PinLoginScreen extends StatefulWidget {
  const PinLoginScreen({super.key});

  @override
  State<PinLoginScreen> createState() => _PinLoginScreenState();
}

class _PinLoginScreenState extends State<PinLoginScreen> {
  String _pin       = '';
  String _error     = '';
  bool _isLoading   = false;
  String _businessName = '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final name = await SecureStorageService.instance.getBusinessName() ?? 'POS';
    if (mounted) setState(() => _businessName = name);
    // NOTE: sync is intentionally NOT started here.
    // Sync requires a valid session token which only exists after PIN login.
    // Sync is started in _tryLogin() after the session token is stored.
  }

  void _onKey(String key) {
    if (_pin.length >= AppConstants.pinMaxLength) return;
    setState(() { _pin += key; _error = ''; });
    if (_pin.length == AppConstants.pinMaxLength) _tryLogin();
  }

  void _onSubmit() {
    if (_pin.length >= AppConstants.pinMinLength) _tryLogin();
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _tryLogin() async {
    setState(() { _isLoading = true; _error = ''; });

    try {
      final db      = LocalDatabase.instance;
      final storage = SecureStorageService.instance;
      final pinHash = SecureStorageService.hashPin(_pin);

      // Step 1 — Offline check: verify PIN against local SQLite hash
      final users = await db.query(
        'users',
        where:     'pin_hash = ? AND is_active = 1',
        whereArgs: [pinHash],
      );

      if (users.isEmpty) {
        await AppLogger.instance.warn(LogEvent.loginFailed, detail: 'Wrong PIN entered');
        if (mounted) {
          setState(() { _error = 'Incorrect PIN. Please try again.'; _pin = ''; });
        }
        return;
      }

      final user = users.first;

      // Step 2 — Set session state in memory (for UI)
      _SessionState.userId   = user['id']   as String;
      _SessionState.userName = user['name'] as String;
      _SessionState.userRole = user['role'] as String;

      // Step 3 — Get a session JWT from the backend (online, best-effort)
      // This token is needed for sync, reports, and any authenticated API call.
      // If offline, we skip it — the app works locally, sync will happen when online.
      await _fetchSessionToken(user['id'] as String);

      await AppLogger.instance.info(
        LogEvent.loginSuccess,
        detail: '${user['name']} (${user['role']})',
      );

      // Step 4 — Navigate to app shell
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/shell');
      }

      // Step 5 — Trigger background sync AFTER navigation and token is stored
      SyncService.instance.sync();

    } catch (e) {
      if (mounted) {
        setState(() { _error = 'Something went wrong. Please try again.'; _pin = ''; });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Calls POST /app/auth/login to get a server-issued session JWT.
  /// Stores it so the network interceptor can attach it to all subsequent calls.
  /// Silently ignored if offline — local functionality continues without it.
  Future<void> _fetchSessionToken(String userId) async {
    try {
      final storage       = SecureStorageService.instance;
      final devicePublicId = await storage.getDevicePublicId();
      final branchId      = await storage.getBranchId();

      if (devicePublicId == null || branchId == null) return;

      final response = await NetworkService.instance.dio.post(
        '/app/auth/login',
        data: {
          'pin':      _pin,
          'deviceId': devicePublicId,
          'branchId': branchId,
        },
      );

      if (response.statusCode == 200) {
        final sessionToken = response.data['data']['sessionToken'] as String;
        await storage.setSessionToken(sessionToken);
      }
    } catch (_) {
      // Offline or server error — session token not stored.
      // The app works offline; sync will get a fresh token when connectivity returns.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            final char = event.character;
            if (char != null && RegExp(r'[0-9]').hasMatch(char)) {
              _onKey(char);
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.backspace) {
              _onBackspace();
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.enter) {
              _onSubmit();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 72, height: 72,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.point_of_sale, color: Colors.white, size: 36),
                ),
                const SizedBox(height: 16),
                Text(_businessName, style: AppText.h2),
                const SizedBox(height: 4),
                const Text('Enter your PIN to continue',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSecond)),
                const SizedBox(height: 40),

                // PIN dots — always show pinMaxLength dots
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(AppConstants.pinMaxLength, (i) {
                    final filled = i < _pin.length;
                    return Container(
                      width: 16, height: 16,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled ? AppTheme.primary : AppTheme.border,
                      ),
                    );
                  }),
                ),

                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: _error.isNotEmpty ? 40 : 0,
                  child: _error.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error,
                          style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : null,
                ),

                const SizedBox(height: 32),

                if (_isLoading)
                  const CircularProgressIndicator()
                else
                  _NumPad(onKey: _onKey, onBackspace: _onBackspace, onSubmit: _onSubmit),

                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PinResetScreen()),
                  ),
                  child: const Text('Forgot PIN? Use reset code',
                    style: TextStyle(color: AppTheme.primary, fontSize: 12)),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pushReplacementNamed('/activate'),
                  child: const Text('Activate device / Settings',
                    style: TextStyle(color: AppTheme.textSecond, fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── In-memory session state ───────────────────────────────────────────────────

class _SessionState {
  static String? userId;
  static String? userName;
  static String? userRole;
}

class SessionState {
  static String get userId   => _SessionState.userId   ?? '';
  static String get userName => _SessionState.userName ?? '';
  static String get userRole => _SessionState.userRole ?? '';
  static bool   get isManager => userRole == 'MANAGER';

  static void clear() {
    _SessionState.userId   = null;
    _SessionState.userName = null;
    _SessionState.userRole = null;
    // Also clear stored session token when locking
    SecureStorageService.instance.clearSessionToken();
  }
}

// ── Numpad ────────────────────────────────────────────────────────────────────

class _NumPad extends StatelessWidget {
  final void Function(String) onKey;
  final VoidCallback onBackspace;
  final VoidCallback onSubmit;

  const _NumPad({required this.onKey, required this.onBackspace, required this.onSubmit});

  @override
  Widget build(BuildContext context) {
    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['✓', '0', '⌫'],
    ];

    return Column(
      children: keys.map((row) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: row.map((key) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: SizedBox(
              width: 80, height: 80,
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(40),
                  side: BorderSide(
                    color: key == '✓' ? AppTheme.primary : AppTheme.border,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(40),
                  onTap: key == '⌫'
                    ? onBackspace
                    : key == '✓'
                    ? onSubmit
                    : () => onKey(key),
                  child: Center(
                    child: key == '⌫'
                      ? const Icon(Icons.backspace_outlined,
                          color: AppTheme.textSecond, size: 22)
                      : key == '✓'
                      ? const Icon(Icons.check_circle_outline,
                          color: AppTheme.primary, size: 26)
                      : Text(key, style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textPrimary,
                        )),
                  ),
                ),
              ),
            ),
          )).toList(),
        ),
      )).toList(),
    );
  }
}
