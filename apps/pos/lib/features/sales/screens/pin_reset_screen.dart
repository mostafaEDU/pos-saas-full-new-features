import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/auth/secure_storage_service.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/app_logger.dart';
import '../../../core/network/network_service.dart';
import '../../../shared/constants/app_constants.dart';
import '../../../shared/theme/app_theme.dart';

/// Reset a staff PIN using a one-time code issued from the admin panel.
class PinResetScreen extends StatefulWidget {
  const PinResetScreen({super.key});

  @override
  State<PinResetScreen> createState() => _PinResetScreenState();
}

class _PinResetScreenState extends State<PinResetScreen> {
  final _codeCtrl   = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  List<Map<String, dynamic>> _users = [];
  String? _selectedUserId;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _newPinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final rows = await LocalDatabase.instance.query(
      'users',
      where: 'is_active = ?',
      whereArgs: [1],
      orderBy: 'name ASC',
    );
    if (mounted) setState(() => _users = rows);
  }

  Future<void> _submit() async {
    setState(() { _error = null; _loading = true; });

    final userId   = _selectedUserId;
    final code     = _codeCtrl.text.trim();
    final newPin   = _newPinCtrl.text.trim();
    final confirm  = _confirmCtrl.text.trim();

    if (userId == null) {
      setState(() { _error = 'Select a staff member.'; _loading = false; });
      return;
    }
    if (code.length != 6) {
      setState(() { _error = 'Reset code must be 6 characters.'; _loading = false; });
      return;
    }
    if (newPin.length < AppConstants.pinMinLength || newPin.length > AppConstants.pinMaxLength) {
      setState(() { _error = 'PIN must be ${AppConstants.pinMinLength}–${AppConstants.pinMaxLength} digits.'; _loading = false; });
      return;
    }
    if (newPin != confirm) {
      setState(() { _error = 'PIN confirmation does not match.'; _loading = false; });
      return;
    }

    try {
      final storage        = SecureStorageService.instance;
      final devicePublicId = await storage.getDevicePublicId();
      if (devicePublicId == null) throw Exception('Device not activated.');

      if (!await NetworkService.instance.isOnline()) {
        setState(() {
          _error = 'Internet required for PIN reset. Ask your admin for a reset code, then try again when online.';
          _loading = false;
        });
        return;
      }

      final response = await NetworkService.instance.dio.post('/app/auth/pin-reset', data: {
        'userId':    userId,
        'deviceId':  devicePublicId,
        'resetCode': code,
        'newPin':    newPin,
      });

      final pinHash = response.data['data']['pinHash'] as String? ??
          SecureStorageService.hashPin(newPin);

      final now = DateTime.now().millisecondsSinceEpoch;
      await LocalDatabase.instance.update('users', {
        'pin_hash':    pinHash,
        'updated_at':  now,
        'sync_status': 'synced',
      }, where: 'id = ?', whereArgs: [userId]);

      await AppLogger.instance.info(LogEvent.pinReset, detail: 'PIN reset for user $userId');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PIN updated successfully. You can log in now.'),
          backgroundColor: AppTheme.success,
        ));
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Reset failed. Check the code and try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset PIN')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Enter the one-time reset code from your administrator, then choose a new PIN.',
                  style: TextStyle(color: AppTheme.textSecond, fontSize: 13),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  value: _selectedUserId,
                  decoration: const InputDecoration(labelText: 'Staff member'),
                  items: _users.map((u) => DropdownMenuItem(
                    value: u['id'] as String,
                    child: Text('${u['name']} (${u['role']})'),
                  )).toList(),
                  onChanged: (v) => setState(() => _selectedUserId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Reset code',
                    hintText: '6-character code from admin',
                  ),
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newPinCtrl,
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
                    : const Text('Update PIN'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
