import 'package:flutter/material.dart';

import 'package:dio/dio.dart';
import '../../../core/auth/secure_storage_service.dart';
import '../../../core/network/network_service.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/app_logger.dart';
import '../../../shared/theme/app_theme.dart';

class ActivationScreen extends StatefulWidget {
  final VoidCallback onActivated;
  const ActivationScreen({super.key, required this.onActivated});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final _licenseCtrl  = TextEditingController();
  final _branchCtrl   = TextEditingController();
  final _formKey      = GlobalKey<FormState>();
  bool _loading       = false;
  String _error       = '';
  String _step        = 'license'; // 'license' | 'branch' | 'done'

  // Fetched after license validation
  List<dynamic> _branches  = [];
  String? _selectedBranch;
  String _businessName     = '';

  @override
  void dispose() {
    _licenseCtrl.dispose();
    _branchCtrl.dispose();
    super.dispose();
  }

  Future<void> _validateLicense() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = ''; });

    try {
      final storage    = SecureStorageService.instance;
      final hardwareId = await storage.getOrCreateHardwareId();

      final response = await NetworkService.instance.dio.post(
        '/app/license/activate',
        data: {
          'licenseKey':  _licenseCtrl.text.trim().toUpperCase(),
          'hardwareId':  hardwareId,
          'platform':    'windows',
          'appVersion':  '1.0.0',
          'label':       'Windows POS',
        },
      );

      final data     = response.data['data'];
      final token    = data['licenseToken'] as String;
      final device   = data['device'] as Map<String, dynamic>;
      final business = data['business'] as Map<String, dynamic>;

      // Store license token and device identity
      await storage.setLicenseToken(token);
      await storage.setDevicePublicId(device['publicId'] as String);
      await storage.setLicenseKey(_licenseCtrl.text.trim().toUpperCase());

      _businessName = business['name'] as String;

      // All subsequent activation calls use the license token as Bearer auth.
      // A PIN session does not exist yet — the data routes accept the license token.
      final authHeaders = <String, String>{ 'Authorization': 'Bearer $token' };

      // Fetch branches for this business so user can pick theirs
      final branchRes = await NetworkService.instance.dio.get(
        '/app/branches',
        options: Options(headers: authHeaders),
      );
      _branches = branchRes.data['data'] as List<dynamic>;

      if (_branches.length == 1) {
        // Only one branch — select it automatically
        _selectedBranch = (_branches.first as Map<String, dynamic>)['id'] as String;
        await _finishActivation(business['id'] as String, token);
      } else {
        setState(() { _step = 'branch'; _loading = false; });
      }
    } catch (e) {
      setState(() {
        _error   = _friendlyError(e.toString());
        _loading = false;
      });
    }
  }

  Future<void> _finishActivation(String businessId, String licenseToken) async {
    final storage = SecureStorageService.instance;
    final branch  = _branches.firstWhere(
      (b) => (b as Map)['id'] == _selectedBranch,
    ) as Map<String, dynamic>;

    await storage.setBusinessContext(
      businessId:   businessId,
      businessName: _businessName,
      branchId:     _selectedBranch!,
    );

    // Fetch and cache initial data (products, categories, suppliers, users)
    await _seedLocalData(businessId, _selectedBranch!, licenseToken);

    setState(() { _step = 'done'; _loading = false; });

    await Future.delayed(const Duration(milliseconds: 800));
    widget.onActivated();
  }

  Future<void> _seedLocalData(String businessId, String branchId, String licenseToken) async {
    final dio     = NetworkService.instance.dio;
    final db      = LocalDatabase.instance;
    final now     = DateTime.now().millisecondsSinceEpoch;
    final headers = <String, String>{ 'Authorization': 'Bearer $licenseToken' };

    // Fetch users
    final usersRes = await dio.get('/app/data/users',
      queryParameters: { 'businessId': businessId, 'branchId': branchId },
      options: Options(headers: headers));
    final users = usersRes.data['data'] as List<dynamic>;
    for (final u in users) {
      final user = u as Map<String, dynamic>;
      await db.insert('users', {
        'id':          user['id'],
        'business_id': businessId,
        'branch_id':   user['branchId'],
        'name':        user['name'],
        'role':        user['role'],
        'pin_hash':    user['pinHash'],    // server sends SHA-256 hash
        'is_active':   user['isActive'] == true ? 1 : 0,
        'created_at':  now,
        'updated_at':  now,
        'sync_status': 'synced',
      });
    }

    // Fetch categories
    final catRes = await dio.get('/app/data/categories',
      queryParameters: { 'businessId': businessId },
      options: Options(headers: headers));
    final cats = catRes.data['data'] as List<dynamic>;
    for (final c in cats) {
      final cat = c as Map<String, dynamic>;
      await db.insert('categories', {
        'id':          cat['id'],
        'business_id': businessId,
        'name':        cat['name'],
        'created_at':  now,
        'sync_status': 'synced',
      });
    }

    // Fetch and cache branches
    final branchRes2 = await dio.get('/app/branches',
      queryParameters: { 'businessId': businessId },
      options: Options(headers: headers));
    final branches2 = branchRes2.data['data'] as List<dynamic>;
    for (final b in branches2) {
      final branch = b as Map<String, dynamic>;
      await db.insert('branches', {
        'id':          branch['id'],
        'business_id': businessId,
        'name':        branch['name'],
        'address':     branch['address'],
        'phone':       null,
        'is_active':   1,
        'created_at':  now,
        'sync_status': 'synced',
      });
    }

    // Fetch products
    final prodRes = await dio.get('/app/data/products',
      queryParameters: { 'businessId': businessId },
      options: Options(headers: headers));
    final prods = prodRes.data['data'] as List<dynamic>;
    for (final p in prods) {
      final prod = p as Map<String, dynamic>;
      await db.insert('products', {
        'id':           prod['id'],
        'business_id':  businessId,
        'category_id':  prod['categoryId'],
        'supplier_id':  prod['supplierId'],
        'name':         prod['name'],
        'barcode':      prod['barcode'],
        'image_url':    prod['imageUrl'],
        'shelf_price':  prod['shelfPrice'],
        'cost_price':   prod['costPrice'],
        'stock_qty':    prod['stockQty'],
        'low_stock_at': prod['lowStockAt'],
        'is_active':    prod['isActive'] == true ? 1 : 0,
        'created_at':   now,
        'updated_at':   now,
        'sync_status':  'synced',
      });
    }

    // Fetch customers
    final custRes = await dio.get('/app/data/customers',
      queryParameters: { 'businessId': businessId },
      options: Options(headers: headers));
    final custs = custRes.data['data'] as List<dynamic>;
    for (final c in custs) {
      final cust = c as Map<String, dynamic>;
      await db.insert('customers', {
        'id':          cust['id'],
        'business_id': businessId,
        'name':        cust['name'],
        'phone':       cust['phone'],
        'address':     cust['address'],
        'notes':       cust['notes'],
        'is_active':   cust['isActive'] == true ? 1 : 0,
        'created_at':  now,
        'updated_at':  now,
        'sync_status': 'synced',
      });
    }

    await AppLogger.instance.info(
      LogEvent.licenseValidated,
      detail: 'Activated — business: $businessId, branch: $branchId',
    );
  }

  String _friendlyError(String raw) {
    if (raw.contains('LICENSE_INVALID'))      return 'Invalid or inactive license key.';
    if (raw.contains('DEVICE_LIMIT'))         return 'Device limit reached. Contact support.';
    if (raw.contains('SocketException'))      return 'No internet connection. Connect and try again.';
    if (raw.contains('CONNECTION_REFUSED'))   return 'Cannot reach server. Check your connection.';
    if (raw.contains('UNAUTHORIZED'))         return 'Authorization failed — check your license token.';
    if (raw.contains('VALIDATION_ERROR'))     return 'Invalid request — check the license key format.';
    if (raw.contains('404'))                  return 'Server route not found (404) — check API URL.';
    if (raw.contains('500'))                  return 'Server error (500) — check backend logs.';
    // In debug mode, show the raw error so you can diagnose it
    assert(() {
      // ignore: avoid_print
      print('[Activation Error] $raw');
      return true;
    }());
    return 'Activation failed: $raw';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(36),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _step == 'done'
                  ? _buildDone()
                  : _step == 'branch'
                  ? _buildBranchPicker()
                  : _buildLicenseForm(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLicenseForm() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.shield_outlined, size: 48, color: AppTheme.primary),
          const SizedBox(height: 16),
          const Text('Activate POS', style: AppText.h2, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          const Text('Enter the license key provided by your administrator.',
            style: AppText.small, textAlign: TextAlign.center),
          const SizedBox(height: 28),

          if (_error.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.danger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.danger.withOpacity(0.3)),
              ),
              child: Text(_error,
                style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
            ),

          const Text('License key', style: AppText.small),
          const SizedBox(height: 6),
          TextFormField(
            controller: _licenseCtrl,
            decoration: const InputDecoration(
              hintText: 'LIC-XXXXXXXX',
              prefixIcon: Icon(Icons.vpn_key_outlined),
            ),
            textCapitalization: TextCapitalization.characters,
            validator: (v) => (v == null || v.trim().length < 6)
              ? 'Enter a valid license key' : null,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loading ? null : _validateLicense,
            child: _loading
              ? const SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Activate'),
          ),
        ],
      ),
    );
  }

  Widget _buildBranchPicker() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.store_outlined, size: 48, color: AppTheme.primary),
        const SizedBox(height: 16),
        Text(_businessName, style: AppText.h2, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        const Text('Select which branch this device belongs to.',
          style: AppText.small, textAlign: TextAlign.center),
        const SizedBox(height: 28),
        ..._branches.map((b) {
          final branch = b as Map<String, dynamic>;
          final id     = branch['id'] as String;
          final name   = branch['name'] as String;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: _selectedBranch == id
                  ? AppTheme.primary.withOpacity(0.08)
                  : null,
                side: BorderSide(
                  color: _selectedBranch == id ? AppTheme.primary : AppTheme.border,
                  width: _selectedBranch == id ? 2 : 1,
                ),
              ),
              onPressed: () => setState(() => _selectedBranch = id),
              child: Text(name),
            ),
          );
        }),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _selectedBranch == null || _loading ? null : () async {
            setState(() => _loading = true);
            final businessId = await SecureStorageService.instance.getBusinessId() ?? '';
            final tok = await SecureStorageService.instance.getLicenseToken() ?? '';
            await _finishActivation(businessId, tok);
          },
          child: _loading
            ? const SizedBox(
                width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Text('Confirm branch'),
        ),
      ],
    );
  }

  Widget _buildDone() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72, height: 72,
          decoration: BoxDecoration(
            color: AppTheme.success.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_circle_outline, size: 48, color: AppTheme.success),
        ),
        const SizedBox(height: 16),
        const Text('Activation complete!', style: AppText.h2),
        const SizedBox(height: 8),
        const Text('Loading your data...', style: AppText.small),
        const SizedBox(height: 20),
        const CircularProgressIndicator(),
      ],
    );
  }
}
