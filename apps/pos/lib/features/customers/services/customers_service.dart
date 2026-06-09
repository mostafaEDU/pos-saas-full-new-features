import 'package:uuid/uuid.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/app_logger.dart';
import '../../../core/auth/secure_storage_service.dart';

class Customer {
  final String id;
  final String businessId;
  final String name;
  final String? phone;
  final String? address;
  final String? notes;
  final bool isActive;
  final int debtBalance; // derived from debt_events, AFN

  const Customer({
    required this.id,
    required this.businessId,
    required this.name,
    this.phone,
    this.address,
    this.notes,
    required this.isActive,
    this.debtBalance = 0,
  });

  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
    id:           m['id'] as String,
    businessId:   m['business_id'] as String,
    name:         m['name'] as String,
    phone:        m['phone'] as String?,
    address:      m['address'] as String?,
    notes:        m['notes'] as String?,
    isActive:     (m['is_active'] as int) == 1,
    debtBalance:  (m['debt_balance'] as int?) ?? 0,
  );
}

class CustomersService {
  CustomersService._();
  static final CustomersService instance = CustomersService._();

  final _db      = LocalDatabase.instance;
  final _storage = SecureStorageService.instance;
  final _log     = AppLogger.instance;
  final _uuid    = const Uuid();

  /// All customers with their current debt balance (derived from events).
  Future<List<Customer>> getAll({String? search}) async {
    final whereClause = search != null && search.isNotEmpty
      ? "AND (c.name LIKE '%$search%' OR c.phone LIKE '%$search%')"
      : '';

    final rows = await _db.rawQuery('''
      SELECT c.*,
        COALESCE(
          (SELECT SUM(CASE WHEN de.type = 'CHARGE'  THEN  de.amount
                           WHEN de.type = 'PAYMENT' THEN -de.amount
                           ELSE 0 END)
           FROM debt_events de WHERE de.customer_id = c.id),
          0
        ) AS debt_balance
      FROM customers c
      WHERE c.is_active = 1 $whereClause
      ORDER BY c.name ASC
    ''');
    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer?> getById(String id) async {
    final rows = await _db.rawQuery('''
      SELECT c.*,
        COALESCE(
          (SELECT SUM(CASE WHEN de.type = 'CHARGE'  THEN  de.amount
                           WHEN de.type = 'PAYMENT' THEN -de.amount
                           ELSE 0 END)
           FROM debt_events de WHERE de.customer_id = c.id),
          0
        ) AS debt_balance
      FROM customers c
      WHERE c.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    return Customer.fromMap(rows.first);
  }

  Future<Customer> create({
    required String name,
    String? phone,
    String? address,
    String? notes,
  }) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured. Please re-activate the device.');
    final now        = DateTime.now().millisecondsSinceEpoch;
    final id         = _uuid.v4();

    await _db.insert('customers', {
      'id':          id,
      'business_id': businessId,
      'name':        name,
      'phone':       phone,
      'address':     address,
      'notes':       notes,
      'is_active':   1,
      'created_at':  now,
      'updated_at':  now,
      'sync_status': 'pending',
    });

    return (await getById(id))!;
  }

  /// Record a debt payment. Amount is positive (reducing the debt).
  Future<void> recordPayment({
    required String customerId,
    required int amount,
    String? note,
  }) async {
    final businessId = (await _storage.getBusinessId()) ?? '';
    if (businessId.isEmpty) throw Exception('Business not configured. Please re-activate the device.');
    final now        = DateTime.now().millisecondsSinceEpoch;

    await _db.insert('debt_events', {
      'id':          _uuid.v4(),
      'business_id': businessId,
      'customer_id': customerId,
      'type':        'PAYMENT',
      'amount':      amount,
      'note':        note,
      'created_at':  now,
      'sync_status': 'pending',
    });

    await _log.info(LogEvent.debtPayment,
      detail: 'Customer $customerId paid $amount AFN');
  }

  /// All debt events for a customer (for the ledger view).
  Future<List<Map<String, dynamic>>> getDebtHistory(String customerId) =>
      _db.query(
        'debt_events',
        where:     'customer_id = ?',
        whereArgs: [customerId],
        orderBy:   'created_at DESC',
      );
}
