import 'package:uuid/uuid.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/app_logger.dart';
import '../../../core/auth/secure_storage_service.dart';

class Product {
  final String id;
  final String businessId;
  final String? categoryId;
  final String? supplierId;
  final String name;
  final String? barcode;
  final int shelfPrice;     // AFN, whole integer
  final int? costPrice;
  final int stockQty;
  final int? lowStockAt;
  final DateTime? expiryDate;
  final bool isActive;
  final String? categoryName;
  final String? supplierName;
  final String? imageUrl;
  final String? imageLocalPath;

  const Product({
    required this.id,
    required this.businessId,
    this.categoryId,
    this.supplierId,
    required this.name,
    this.barcode,
    required this.shelfPrice,
    this.costPrice,
    required this.stockQty,
    this.lowStockAt,
    this.expiryDate,
    required this.isActive,
    this.categoryName,
    this.supplierName,
    this.imageUrl,
    this.imageLocalPath,
  });

  bool get isLowStock => lowStockAt != null && stockQty <= lowStockAt!;
  bool get isOutOfStock => stockQty <= 0;

  factory Product.fromMap(Map<String, dynamic> m) => Product(
    id:           m['id'] as String,
    businessId:   m['business_id'] as String,
    categoryId:   m['category_id'] as String?,
    supplierId:   m['supplier_id'] as String?,
    name:         m['name'] as String,
    barcode:      m['barcode'] as String?,
    shelfPrice:   m['shelf_price'] as int,
    costPrice:    m['cost_price'] as int?,
    stockQty:     m['stock_qty'] as int,
    lowStockAt:   m['low_stock_at'] as int?,
    expiryDate:   m['expiry_date'] != null
        ? DateTime.fromMillisecondsSinceEpoch(m['expiry_date'] as int)
        : null,
    isActive:     (m['is_active'] as int) == 1,
    categoryName: m['category_name'] as String?,
    supplierName: m['supplier_name'] as String?,
    imageUrl:       m['image_url'] as String?,
    imageLocalPath: m['image_local_path'] as String?,
  );
}

class InventoryService {
  InventoryService._();
  static final InventoryService instance = InventoryService._();

  final _db      = LocalDatabase.instance;
  final _storage = SecureStorageService.instance;
  final _log     = AppLogger.instance;
  final _uuid    = const Uuid();

  // ── Products ───────────────────────────────────────────────────────────────

  Future<List<Product>> searchProducts(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    final like = '%$q%';
    final rows = await _db.rawQuery('''
      SELECT p.*, c.name AS category_name, s.name AS supplier_name
      FROM products p
      LEFT JOIN categories c ON c.id = p.category_id
      LEFT JOIN suppliers s  ON s.id = p.supplier_id
      WHERE p.is_active = 1
        AND (p.name LIKE ? OR p.barcode LIKE ? OR p.barcode = ?)
      ORDER BY
        CASE
          WHEN p.barcode = ? THEN 0
          WHEN p.barcode LIKE ? THEN 1
          WHEN p.name LIKE ? THEN 2
          ELSE 3
        END,
        p.name ASC
      LIMIT 50
    ''', [like, like, q, q, '$q%', like]);
    return rows.map(Product.fromMap).toList();
  }

  /// Exact barcode lookup — used by USB scanner wedge (types barcode + Enter).
  Future<Product?> getByBarcode(String barcode) async {
    final rows = await _db.rawQuery('''
      SELECT p.*, c.name AS category_name, s.name AS supplier_name
      FROM products p
      LEFT JOIN categories c ON c.id = p.category_id
      LEFT JOIN suppliers s  ON s.id = p.supplier_id
      WHERE p.barcode = ? AND p.is_active = 1
      LIMIT 1
    ''', [barcode]);
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<List<Product>> getAllProducts({String? categoryId}) async {
    final rows = await _db.rawQuery('''
      SELECT p.*, c.name AS category_name, s.name AS supplier_name
      FROM products p
      LEFT JOIN categories c ON c.id = p.category_id
      LEFT JOIN suppliers s  ON s.id = p.supplier_id
      WHERE p.is_active = 1
        ${categoryId != null ? 'AND p.category_id = ?' : ''}
      ORDER BY p.name ASC
    ''', categoryId != null ? [categoryId] : []);
    return rows.map(Product.fromMap).toList();
  }

  Future<List<Product>> getLowStockProducts() async {
    final rows = await _db.rawQuery('''
      SELECT p.*, c.name AS category_name, s.name AS supplier_name
      FROM products p
      LEFT JOIN categories c ON c.id = p.category_id
      LEFT JOIN suppliers s  ON s.id = p.supplier_id
      WHERE p.is_active = 1
        AND p.low_stock_at IS NOT NULL
        AND p.stock_qty <= p.low_stock_at
      ORDER BY p.stock_qty ASC
    ''');
    return rows.map(Product.fromMap).toList();
  }

  Future<String> createProduct({
    required String name,
    required int shelfPrice,
    String? barcode,
    int? costPrice,
    int stockQty = 0,
    int? lowStockAt,
    String? categoryId,
    String? supplierId,
    DateTime? expiryDate,
  }) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured. Please re-activate the device.');
    final branchId   = (await _storage.getBranchId()) ?? '';
    if (branchId.isEmpty) throw Exception('Branch not configured. Please re-activate the device.');
    final now        = DateTime.now().millisecondsSinceEpoch;
    final id         = _uuid.v4();

    await _db.transaction((txn) async {
      await txn.insert('products', {
        'id':           id,
        'business_id':  businessId,
        'category_id':  categoryId,
        'supplier_id':  supplierId,
        'name':         name,
        'barcode':      barcode,
        'shelf_price':  shelfPrice,
        'cost_price':   costPrice,
        'stock_qty':    stockQty,
        'low_stock_at': lowStockAt,
        'expiry_date':  expiryDate?.millisecondsSinceEpoch,
        'is_active':    1,
        'created_at':   now,
        'updated_at':   now,
        'sync_status':  'pending',
      });

      if (stockQty > 0) {
        await txn.insert('inventory_movements', {
          'id':          _uuid.v4(),
          'business_id': businessId,
          'product_id':  id,
          'branch_id':   branchId,
          'type':        'INITIAL',
          'delta':       stockQty,
          'note':        'Initial stock',
          'created_at':  now,
          'sync_status': 'pending',
        });
      }
    });

    return id;
  }

  Future<void> adjustStock({
    required String productId,
    required int delta,
    required String reason,
  }) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured. Please re-activate the device.');
    final branchId   = (await _storage.getBranchId()) ?? '';
    if (branchId.isEmpty) throw Exception('Branch not configured. Please re-activate the device.');
    final now        = DateTime.now().millisecondsSinceEpoch;

    await _db.transaction((txn) async {
      await txn.rawUpdate(
        'UPDATE products SET stock_qty = stock_qty + ?, updated_at = ? WHERE id = ?',
        [delta, now, productId],
      );
      await txn.insert('inventory_movements', {
        'id':          _uuid.v4(),
        'business_id': businessId,
        'product_id':  productId,
        'branch_id':   branchId,
        'type':        'ADJUSTMENT',
        'delta':       delta,
        'note':        reason,
        'created_at':  now,
        'sync_status': 'pending',
      });
    });

    await _log.info(LogEvent.inventoryAdjusted,
      detail: 'Product $productId: delta $delta — $reason');
  }

  // ── Categories ─────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getCategories() =>
      _db.query('categories', orderBy: 'name ASC');

  Future<void> createCategory({required String name}) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured.');
    await _db.insert('categories', {
      'id':          _uuid.v4(),
      'business_id': businessId,
      'name':        name.trim(),
      'created_at':  DateTime.now().millisecondsSinceEpoch,
      'sync_status': 'pending',
    });
  }

  Future<void> updateCategory({required String id, required String name}) async {
    await _db.update('categories', {'name': name.trim()},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCategory(String id) async {
    // Unlink products that use this category before deleting
    await _db.update('products', {'category_id': null},
        where: 'category_id = ?', whereArgs: [id]);
    await _db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  // ── Suppliers ──────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getSuppliers() =>
      _db.query('suppliers', where: 'is_active = ?', whereArgs: [1], orderBy: 'name ASC');

  Future<void> createSupplier({
    required String name,
    String? address,
    String? contactPerson,
    String? contactPhone,
    String? notes,
  }) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured.');
    await _db.insert('suppliers', {
      'id':             _uuid.v4(),
      'business_id':    businessId,
      'name':           name.trim(),
      'address':        address,
      'contact_person': contactPerson,
      'contact_phone':  contactPhone,
      'notes':          notes,
      'is_active':      1,
      'created_at':     DateTime.now().millisecondsSinceEpoch,
      'sync_status':    'pending',
    });
  }

  Future<void> updateSupplier({
    required String id,
    required String name,
    String? address,
    String? contactPerson,
    String? contactPhone,
    String? notes,
  }) async {
    await _db.update('suppliers', {
      'name':           name.trim(),
      'address':        address,
      'contact_person': contactPerson,
      'contact_phone':  contactPhone,
      'notes':          notes,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteSupplier(String id) async {
    // Soft delete — keeps referential integrity with existing products
    await _db.update('suppliers', {'is_active': 0},
        where: 'id = ?', whereArgs: [id]);
  }
}
