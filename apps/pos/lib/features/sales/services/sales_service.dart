import 'package:uuid/uuid.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/app_logger.dart';
import '../../../core/auth/secure_storage_service.dart';

// ── Cart item (in-memory during checkout) ─────────────────────────────────────

class CartItem {
  final String productId;
  final String productName;
  final int unitPrice;
  int quantity;
  int discount; // per-item discount in AFN

  CartItem({
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    this.discount = 0,
  });

  int get total => (unitPrice - discount) * quantity;
}

// ── Sale model ────────────────────────────────────────────────────────────────

class SaleItem {
  final String id;
  final String saleId;
  final String productId;
  final String productName;
  final int unitPrice;
  final int quantity;
  final int discount;
  final int total;

  const SaleItem({
    required this.id,
    required this.saleId,
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    required this.discount,
    required this.total,
  });
}

class Sale {
  final String id;
  final String businessId;
  final String branchId;
  final String userId;
  final String? customerId;
  final String status;
  final String paymentMethod;
  final int subtotal;
  final int discountAmt;
  final int total;
  final String? note;
  final DateTime createdAt;
  final String syncStatus;
  final List<SaleItem> items;

  const Sale({
    required this.id,
    required this.businessId,
    required this.branchId,
    required this.userId,
    this.customerId,
    required this.status,
    required this.paymentMethod,
    required this.subtotal,
    required this.discountAmt,
    required this.total,
    this.note,
    required this.createdAt,
    required this.syncStatus,
    required this.items,
  });
}

// ── Sales service ─────────────────────────────────────────────────────────────

class SalesService {
  SalesService._();
  static final SalesService instance = SalesService._();

  final _db      = LocalDatabase.instance;
  final _storage = SecureStorageService.instance;
  final _log     = AppLogger.instance;
  final _uuid    = const Uuid();

  /// Complete a sale from a cart. Writes sale + items + inventory movements atomically.
  Future<Sale> completeSale({
    required List<CartItem> items,
    required String userId,
    String? customerId,
    int orderDiscount = 0,
    String? note,
  }) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured. Please re-activate the device.');
    final branchId   = (await _storage.getBranchId()) ?? '';
    if (branchId.isEmpty) throw Exception('Branch not configured. Please re-activate the device.');
    final now        = DateTime.now().millisecondsSinceEpoch;
    final saleId     = _uuid.v4();

    final subtotal = items.fold(0, (sum, i) => sum + (i.unitPrice * i.quantity));
    final itemDiscounts = items.fold(0, (sum, i) => sum + (i.discount * i.quantity));
    final total = subtotal - itemDiscounts - orderDiscount;

    await _db.transaction((txn) async {
      // Insert sale
      await txn.insert('sales', {
        'id':             saleId,
        'business_id':    businessId,
        'branch_id':      branchId,
        'user_id':        userId,
        'customer_id':    customerId,
        'status':         'COMPLETED',
        'payment_method': 'CASH',
        'subtotal':       subtotal,
        'discount_amt':   itemDiscounts + orderDiscount,
        'total':          total,
        'note':           note,
        'created_at':     now,
        'sync_status':    'pending',
      });

      // Insert items and reduce stock
      for (final item in items) {
        final itemId = _uuid.v4();
        await txn.insert('sale_items', {
          'id':           itemId,
          'sale_id':      saleId,
          'product_id':   item.productId,
          'product_name': item.productName,
          'unit_price':   item.unitPrice,
          'quantity':     item.quantity,
          'discount':     item.discount,
          'total':        item.total,
        });

        // Reduce stock (delta)
        await txn.rawUpdate(
          'UPDATE products SET stock_qty = stock_qty + ?, updated_at = ? WHERE id = ?',
          [-item.quantity, now, item.productId],
        );

        // Record inventory movement
        await txn.insert('inventory_movements', {
          'id':          _uuid.v4(),
          'business_id': businessId,
          'product_id':  item.productId,
          'branch_id':   branchId,
          'type':        'SALE',
          'delta':       -item.quantity,
          'sale_id':     saleId,
          'created_at':  now,
          'sync_status': 'pending',
        });
      }
    });

    await _log.info(LogEvent.saleCreated,
      detail: 'Sale $saleId — total: $total AFN, items: ${items.length}');

    return _fetchSale(saleId);
  }

  /// Refund a completed sale — restores stock.
  Future<void> refundSale(String saleId, {String? reason}) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured. Please re-activate the device.');
    final branchId   = (await _storage.getBranchId()) ?? '';
    if (branchId.isEmpty) throw Exception('Branch not configured. Please re-activate the device.');
    final now        = DateTime.now().millisecondsSinceEpoch;

    final items = await _db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [saleId],
    );

    await _db.transaction((txn) async {
      await txn.update(
        'sales',
        {'status': 'REFUNDED', 'sync_status': 'pending'},
        where: 'id = ?',
        whereArgs: [saleId],
      );

      for (final item in items) {
        // Restore stock
        await txn.rawUpdate(
          'UPDATE products SET stock_qty = stock_qty + ?, updated_at = ? WHERE id = ?',
          [item['quantity'], now, item['product_id']],
        );

        await txn.insert('inventory_movements', {
          'id':          _uuid.v4(),
          'business_id': businessId,
          'product_id':  item['product_id'],
          'branch_id':   branchId,
          'type':        'REFUND',
          'delta':       item['quantity'],
          'note':        reason,
          'sale_id':     saleId,
          'created_at':  now,
          'sync_status': 'pending',
        });
      }
    });

    await _log.info(LogEvent.saleRefunded, detail: 'Refund for sale $saleId');
  }

  /// Hold a cart for later (park order).
  Future<void> holdOrder(List<CartItem> items, {String? label, String? customerId}) async {
    await _db.insert('held_orders', {
      'id':          _uuid.v4(),
      'label':       label,
      'cart_json':   _cartToJson(items),
      'customer_id': customerId,
      'created_at':  DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<Map<String, dynamic>>> getHeldOrders() =>
      _db.query('held_orders', orderBy: 'created_at DESC');

  Future<void> deleteHeldOrder(String id) =>
      _db.delete('held_orders', where: 'id = ?', whereArgs: [id]);

  /// Recent sales (today).
  Future<List<Map<String, dynamic>>> todaySales() async {
    final startOfDay = DateTime.now()
        .copyWith(hour: 0, minute: 0, second: 0, millisecond: 0)
        .millisecondsSinceEpoch;
    return _db.query(
      'sales',
      where: 'created_at >= ? AND status != ?',
      whereArgs: [startOfDay, 'HELD'],
      orderBy: 'created_at DESC',
    );
  }

  Future<Sale> _fetchSale(String id) async {
    final rows = await _db.query('sales', where: 'id = ?', whereArgs: [id]);
    final row = rows.first;
    final items = await _db.query('sale_items', where: 'sale_id = ?', whereArgs: [id]);
    return Sale(
      id:            row['id'] as String,
      businessId:    row['business_id'] as String,
      branchId:      row['branch_id'] as String,
      userId:        row['user_id'] as String,
      customerId:    row['customer_id'] as String?,
      status:        row['status'] as String,
      paymentMethod: row['payment_method'] as String,
      subtotal:      row['subtotal'] as int,
      discountAmt:   row['discount_amt'] as int,
      total:         row['total'] as int,
      note:          row['note'] as String?,
      createdAt:     DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      syncStatus:    row['sync_status'] as String,
      items: items.map((i) => SaleItem(
        id:          i['id'] as String,
        saleId:      i['sale_id'] as String,
        productId:   i['product_id'] as String,
        productName: i['product_name'] as String,
        unitPrice:   i['unit_price'] as int,
        quantity:    i['quantity'] as int,
        discount:    i['discount'] as int,
        total:       i['total'] as int,
      )).toList(),
    );
  }

  String _cartToJson(List<CartItem> items) {
    return '[${items.map((i) => '{'
      '"productId":"${i.productId}",'
      '"productName":"${i.productName}",'
      '"unitPrice":${i.unitPrice},'
      '"quantity":${i.quantity},'
      '"discount":${i.discount}'
    '}').join(',')}]';
  }
}
