import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/auth/secure_storage_service.dart';
import '../../../core/database/local_database.dart';
import '../../../core/network/network_service.dart';
import '../../../shared/constants/app_constants.dart';
import '../../../shared/theme/app_theme.dart';
import 'pin_login_screen.dart';

/// Allow the logged-in user to change their own PIN.
class ChangePinScreen extends StatefulWidget {
  const ChangePinScreen({super.key});

  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl     = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() { _error = null; _loading = true; });

    final current = _currentCtrl.text.trim();
    final newPin  = _newCtrl.text.trim();
    final confirm = _confirmCtrl.text.trim();

    if (current.length < AppConstants.pinMinLength) {
      setState(() { _error = 'Enter your current PIN.'; _loading = false; });
      return;
    }
    if (newPin.length < AppConstants.pinMinLength || newPin.length > AppConstants.pinMaxLength) {
      setState(() { _error = 'New PIN must be ${AppConstants.pinMinLength}–${AppConstants.pinMaxLength} digits.'; _loading = false; });
      return;
    }
    if (newPin != confirm) {
      setState(() { _error = 'PIN confirmation does not match.'; _loading = false; });
      return;
    }

    final userId = SessionState.userId;
    if (userId.isEmpty) {
      setState(() { _error = 'Session expired.'; _loading = false; });
      return;
    }

    final currentHash = SecureStorageService.hashPin(current);
    final users = await LocalDatabase.instance.query(
      'users',
      where: 'id = ? AND pin_hash = ?',
      whereArgs: [userId, currentHash],
    );
    if (users.isEmpty) {
      setState(() { _error = 'Current PIN is incorrect.'; _loading = false; });
      return;
    }

    String pinHash = SecureStorageService.hashPin(newPin);

    if (await NetworkService.instance.isOnline()) {
      try {
        final response = await NetworkService.instance.dio.post('/app/auth/change-pin', data: {
          'currentPin': current,
          'newPin':     newPin,
        });
        pinHash = response.data['data']['pinHash'] as String? ?? pinHash;
      } catch (_) {
        setState(() {
          _error = 'Could not update PIN on server. Check your connection and try again.';
          _loading = false;
        });
        return;
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    await LocalDatabase.instance.update('users', {
      'pin_hash':    pinHash,
      'updated_at':  now,
      'sync_status': 'synced',
    }, where: 'id = ?', whereArgs: [userId]);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('PIN changed successfully.'),
        backgroundColor: AppTheme.success,
      ));
      Navigator.of(context).pop();
    }

    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change PIN')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Signed in as ${SessionState.userName}',
                  style: const TextStyle(color: AppTheme.textSecond, fontSize: 13)),
                const SizedBox(height: 20),
                TextField(
                  controller: _currentCtrl,
                  decoration: const InputDecoration(labelText: 'Current PIN'),
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: AppConstants.pinMaxLength,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newCtrl,
                  decoration: const InputDecoration(labelText: 'New PIN'),
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: AppConstants.pinMaxLength,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmCtrl,
                  decoration: const InputDecoration(labelText: 'Confirm new PIN'),
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: AppConstants.pinMaxLength,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Save new PIN'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
