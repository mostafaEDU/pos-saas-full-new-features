import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../database/app_logger.dart';
import '../auth/secure_storage_service.dart';
import '../network/network_service.dart';
import '../../features/inventory/services/product_image_service.dart';

enum SyncResult { success, failed, skipped }

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  final _db      = LocalDatabase.instance;
  final _storage = SecureStorageService.instance;
  final _net     = NetworkService.instance;
  final _log     = AppLogger.instance;

  bool _isSyncing = false;

  /// Main sync entry point. Called automatically on:
  ///   - Internet connection restored
  ///   - App resume from background
  ///   - Every [AppConstants.syncInterval] timer tick
  ///   - App startup (before PIN screen, in background)
  Future<SyncResult> sync() async {
    if (_isSyncing) return SyncResult.skipped;
    if (!await _net.isOnline()) return SyncResult.skipped;

    _isSyncing = true;
    debugPrint('[Sync] Starting sync...');

    try {
      final devicePublicId = await _storage.getDevicePublicId();
      final hardwareId     = await _storage.getOrCreateHardwareId();

      if (devicePublicId == null) {
        debugPrint('[Sync] Device not activated — skipping');
        return SyncResult.skipped;
      }

      // ── Collect all pending records ───────────────────────────────────────
      final sales              = await _getPendingSales();
      final inventoryMovements = await _getPendingInventoryMovements();
      final debtEvents         = await _getPendingDebtEvents();
      final customers          = await _getPendingCustomers();
      final products           = await _getPendingProducts();
      final deliveries         = await _getPendingDeliveries();
      final shiftSessions      = await _getPendingShiftSessions();
      final logs               = await _getPendingLogs();

      final totalPending = sales.length + inventoryMovements.length +
          debtEvents.length + customers.length + products.length +
          deliveries.length + shiftSessions.length;

      if (totalPending == 0 && logs.isEmpty) {
        debugPrint('[Sync] Nothing to upload — refreshing catalog');
        try {
          final response = await _net.dio.post('/app/sync', data: {
            'devicePublicId': devicePublicId,
            'hardwareId':     hardwareId,
          });
          final catalog = response.data['data']['catalog'] as Map<String, dynamic>?;
          if (catalog != null) await _applyCatalogUpdates(catalog);
        } catch (e) {
          debugPrint('[Sync] Catalog refresh failed: $e');
        }
        await _refreshLicenseToken(devicePublicId, hardwareId);
        await _storage.setLastSyncAt(DateTime.now());
        return SyncResult.success;
      }

      debugPrint('[Sync] Uploading: '
          '${sales.length}s ${inventoryMovements.length}im '
          '${debtEvents.length}d ${customers.length}c '
          '${products.length}p ${deliveries.length}del '
          '${shiftSessions.length}ss ${logs.length}logs');

      // ── POST to backend ───────────────────────────────────────────────────
      final response = await _net.dio.post(
        '/app/sync',
        data: {
          'devicePublicId':     devicePublicId,
          'hardwareId':         hardwareId,
          'sales':              sales,
          'inventoryMovements': inventoryMovements,
          'debtEvents':         debtEvents,
          'customers':          customers,
          'products':           products,
          'deliveries':         deliveries,
          'shiftSessions':      shiftSessions,
          'logs':               logs,
        },
      );

      if (response.statusCode == 200) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final catalog = response.data['data']['catalog'] as Map<String, dynamic>?;
        if (catalog != null) {
          await _applyCatalogUpdates(catalog);
        }

        // ── Mark all records as synced ────────────────────────────────────
        await _markSynced('sales',
            sales.map((s) => s['id'] as String).toList(), now);
        await _markSynced('inventory_movements',
            inventoryMovements.map((m) => m['id'] as String).toList(), now);
        await _markSynced('debt_events',
            debtEvents.map((d) => d['id'] as String).toList(), now);
        await _markSynced('customers',
            customers.map((c) => c['id'] as String).toList(), now);
        await _markSynced('products',
            products.map((p) => p['id'] as String).toList(), now);
        await _markSynced('deliveries',
            deliveries.map((d) => d['id'] as String).toList(), now);
        await _markSynced('shift_sessions',
            shiftSessions.map((s) => s['id'] as String).toList(), now);
        await _markSynced('app_logs',
            logs.map((l) => l['id'] as String).toList(), now);

        // ── Refresh license token (extends grace window) ──────────────────
        await _refreshLicenseToken(devicePublicId, hardwareId);

        await _storage.setLastSyncAt(DateTime.now());
        await _log.info(LogEvent.syncSuccess,
            detail: 'sales:${sales.length} inv:${inventoryMovements.length} '
                'debt:${debtEvents.length} cust:${customers.length}');

        debugPrint('[Sync] Completed successfully');
        return SyncResult.success;
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('[Sync] Failed: $e');
      await _log.error(LogEvent.syncFailed, detail: e.toString());
      return SyncResult.failed;
    } finally {
      _isSyncing = false;
    }
  }

  // ── Data collectors ───────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _getPendingSales() async {
    final sales = await _db.query(
      'sales',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
    );

    final result = <Map<String, dynamic>>[];
    for (final sale in sales) {
      final items = await _db.query(
        'sale_items',
        where:     'sale_id = ?',
        whereArgs: [sale['id']],
      );
      result.add({
        'id':             sale['id'],
        'branchId':       sale['branch_id'],
        'userId':         sale['user_id'],
        'customerId':     sale['customer_id'],
        'sessionId':      sale['session_id'],
        'status':         sale['status'],
        'paymentMethod':  sale['payment_method'],
        'subtotal':       sale['subtotal'],
        'discountAmount': sale['discount_amt'],
        'total':          sale['total'],
        'note':           sale['note'],
        'createdAt':      _epochToIso(sale['created_at'] as int),
        'items': items.map((i) => {
          'id':          i['id'],
          'productId':   i['product_id'],
          'productName': i['product_name'],
          'unitPrice':   i['unit_price'],
          'quantity':    i['quantity'],
          'discount':    i['discount'],
          'total':       i['total'],
        }).toList(),
      });
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> _getPendingInventoryMovements() async {
    final rows = await _db.query(
      'inventory_movements',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
    );
    return rows.map((r) => {
      'id':        r['id'],
      'productId': r['product_id'],
      'branchId':  r['branch_id'],
      'type':      r['type'],
      'delta':     r['delta'],
      'note':      r['note'],
      'saleId':    r['sale_id'],
      'createdAt': _epochToIso(r['created_at'] as int),
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _getPendingDebtEvents() async {
    final rows = await _db.query(
      'debt_events',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
    );
    return rows.map((r) => {
      'id':         r['id'],
      'customerId': r['customer_id'],
      'saleId':     r['sale_id'],
      'type':       r['type'],
      'amount':     r['amount'],
      'note':       r['note'],
      'createdAt':  _epochToIso(r['created_at'] as int),
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _getPendingCustomers() async {
    final rows = await _db.query(
      'customers',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
    );
    return rows.map((r) => {
      'id':        r['id'],
      'name':      r['name'],
      'phone':     r['phone'],
      'address':   r['address'],
      'notes':     r['notes'],
      'createdAt': _epochToIso(r['created_at'] as int),
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _getPendingProducts() async {
    final rows = await _db.query(
      'products',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
    );
    return rows.map((r) => {
      'id':         r['id'],
      'name':       r['name'],
      'barcode':    r['barcode'],
      'shelfPrice': r['shelf_price'],
      'costPrice':  r['cost_price'],
      'stockQty':   r['stock_qty'],
      'lowStockAt': r['low_stock_at'],
      'categoryId': r['category_id'],
      'supplierId': r['supplier_id'],
      'imageUrl':   r['image_url'],
      'isActive':   r['is_active'] == 1,
      'createdAt':  _epochToIso(r['created_at'] as int),
    }).toList();
  }

  Future<void> _applyCatalogUpdates(Map<String, dynamic> catalog) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    final now        = DateTime.now().millisecondsSinceEpoch;

    final users = catalog['users'] as List<dynamic>? ?? [];
    for (final u in users) {
      final user = u as Map<String, dynamic>;
      final existing = await _db.query('users', where: 'id = ?', whereArgs: [user['id']]);
      if (existing.isEmpty) {
        await _db.insert('users', {
          'id':          user['id'],
          'business_id': businessId,
          'branch_id':   user['branchId'],
          'name':        user['name'],
          'role':        user['role'],
          'pin_hash':    user['pinHash'],
          'is_active':   user['isActive'] == true ? 1 : 0,
          'created_at':  now,
          'updated_at':  now,
          'sync_status': 'synced',
        });
      } else {
        await _db.update('users', {
          'name':        user['name'],
          'role':        user['role'],
          'pin_hash':    user['pinHash'],
          'branch_id':   user['branchId'],
          'is_active':   user['isActive'] == true ? 1 : 0,
          'updated_at':  now,
          'sync_status': 'synced',
        }, where: 'id = ?', whereArgs: [user['id']]);
      }
    }

    final products = catalog['products'] as List<dynamic>? ?? [];
    for (final p in products) {
      final prod = p as Map<String, dynamic>;
      final imageUrl = prod['imageUrl'] as String?;
      final existing = await _db.query('products', where: 'id = ?', whereArgs: [prod['id']]);
      if (existing.isEmpty) continue;

      await _db.update('products', {
        'name':         prod['name'],
        'barcode':      prod['barcode'],
        'shelf_price':  prod['shelfPrice'],
        'cost_price':   prod['costPrice'],
        'stock_qty':    prod['stockQty'],
        'low_stock_at': prod['lowStockAt'],
        'category_id':  prod['categoryId'],
        'supplier_id':  prod['supplierId'],
        if (imageUrl != null) 'image_url': imageUrl,
        'is_active':    prod['isActive'] == true ? 1 : 0,
        'updated_at':   now,
      }, where: 'id = ?', whereArgs: [prod['id']]);

      if (imageUrl != null && imageUrl.isNotEmpty) {
        final localPath = existing.first['image_local_path'] as String?;
        if (localPath == null || localPath.isEmpty) {
          await ProductImageService.instance.downloadCloudImage(
            prod['id'] as String, imageUrl,
          );
        }
      }
    }
  }

  Future<List<Map<String, dynamic>>> _getPendingDeliveries() async {
    final rows = await _db.query(
      'deliveries',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
    );
    return rows.map((r) => {
      'id':           r['id'],
      'saleId':       r['sale_id'],
      'customerName': r['customer_name'],
      'phone':        r['phone'],
      'address':      r['address'],
      'deliveryFee':  r['delivery_fee'],
      'status':       r['status'],
      'note':         r['note'],
      'createdAt':    _epochToIso(r['created_at'] as int),
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _getPendingShiftSessions() async {
    final rows = await _db.query(
      'shift_sessions',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'started_at ASC',
    );
    return rows.map((r) => {
      'id':          r['id'],
      'branchId':    r['branch_id'],
      'userId':      r['user_id'],
      'openingCash': r['opening_cash'],
      'closingCash': r['closing_cash'],
      'startedAt':   _epochToIso(r['started_at'] as int),
      'endedAt':     r['ended_at'] != null
          ? _epochToIso(r['ended_at'] as int) : null,
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _getPendingLogs() async {
    final rows = await _db.query(
      'app_logs',
      where:     'sync_status = ?',
      whereArgs: ['pending'],
      orderBy:   'created_at ASC',
      limit:     500,
    );
    return rows.map((r) => {
      'id':        r['id'],
      'branchId':  r['branch_id'],
      'level':     r['level'],
      'event':     r['event'],
      'detail':    r['detail'],
      'createdAt': _epochToIso(r['created_at'] as int),
    }).toList();
  }

  // ── Mark synced ───────────────────────────────────────────────────────────

  Future<void> _markSynced(String table, List<String> ids, int now) async {
    if (ids.isEmpty) return;
    final placeholders = List.filled(ids.length, '?').join(',');
    final database = await _db.db;
    await database.rawUpdate(
      'UPDATE $table SET sync_status = ?, synced_at = ? WHERE id IN ($placeholders)',
      ['synced', now, ...ids],
    );
  }

  // ── License token refresh ─────────────────────────────────────────────────

  Future<void> _refreshLicenseToken(String devicePublicId, String hardwareId) async {
    try {
      final response = await _net.dio.post('/app/license/refresh', data: {
        'devicePublicId': devicePublicId,
        'hardwareId':     hardwareId,
      });
      if (response.statusCode == 200) {
        final newToken = response.data['data']['licenseToken'] as String;
        await _storage.setLicenseToken(newToken);
        debugPrint('[Sync] License token refreshed');
      }
    } catch (e) {
      // Non-fatal — token still valid until grace window expires
      debugPrint('[Sync] License refresh skipped: $e');
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _epochToIso(int epochMs) =>
      DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true).toIso8601String();

  /// Total pending records — used for the sync badge in the dashboard.
  Future<int> pendingCount() async {
    int count = 0;
    for (final table in [
      'sales', 'inventory_movements', 'debt_events',
      'customers', 'products', 'deliveries', 'shift_sessions',
    ]) {
      final result = await _db.rawQuery(
        'SELECT COUNT(*) AS c FROM $table WHERE sync_status = ?', ['pending'],
      );
      count += (result.first['c'] as int?) ?? 0;
    }
    return count;
  }
}
