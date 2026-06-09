import '../../../core/database/local_database.dart';
import '../../../core/auth/secure_storage_service.dart';

// ── Date range helper ──────────────────────────────────────────────────────────

class DateRange {
  final DateTime from;
  final DateTime to;

  const DateRange({required this.from, required this.to});

  int get fromMs => from.millisecondsSinceEpoch;

  // to = end of the selected day (23:59:59.999)
  int get toMs => DateTime(to.year, to.month, to.day, 23, 59, 59, 999)
      .millisecondsSinceEpoch;

  static DateRange today() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    return DateRange(from: start, to: now);
  }

  static DateRange last7Days() {
    final now = DateTime.now();
    return DateRange(from: now.subtract(const Duration(days: 6)), to: now);
  }

  static DateRange thisMonth() {
    final now = DateTime.now();
    return DateRange(from: DateTime(now.year, now.month, 1), to: now);
  }

  static DateRange last30Days() {
    final now = DateTime.now();
    return DateRange(from: now.subtract(const Duration(days: 29)), to: now);
  }
}

// ── Result models ──────────────────────────────────────────────────────────────

class SalesOverview {
  final int totalRevenue;
  final int totalTransactions;
  final int totalRefunds;
  final int refundAmount;
  final int netRevenue;
  final int totalDiscount;
  final double avgSaleValue;

  const SalesOverview({
    required this.totalRevenue,
    required this.totalTransactions,
    required this.totalRefunds,
    required this.refundAmount,
    required this.netRevenue,
    required this.totalDiscount,
    required this.avgSaleValue,
  });
}

class DailyRevenue {
  final DateTime date;
  final int revenue;
  final int transactions;

  const DailyRevenue({
    required this.date,
    required this.revenue,
    required this.transactions,
  });
}

class HourlyRevenue {
  final int hour;   // 0–23
  final int revenue;
  final int transactions;

  const HourlyRevenue({
    required this.hour,
    required this.revenue,
    required this.transactions,
  });
}

class TopProduct {
  final String productId;
  final String productName;
  final int qtySold;
  final int revenue;
  final int costRevenue;   // cost_price * qty sold
  final int grossProfit;   // revenue - costRevenue

  const TopProduct({
    required this.productId,
    required this.productName,
    required this.qtySold,
    required this.revenue,
    required this.costRevenue,
    required this.grossProfit,
  });

  double get marginPct => revenue == 0 ? 0 : (grossProfit / revenue) * 100;
}

class CustomerDebtSummary {
  final String customerId;
  final String customerName;
  final String? customerPhone;
  final int outstandingDebt;
  final int totalCharged;
  final int totalPaid;

  const CustomerDebtSummary({
    required this.customerId,
    required this.customerName,
    this.customerPhone,
    required this.outstandingDebt,
    required this.totalCharged,
    required this.totalPaid,
  });
}

class CashierPerformance {
  final String userId;
  final String userName;
  final int totalSales;
  final int totalRevenue;
  final int totalRefunds;
  final double avgSaleValue;
  final double refundRate;

  const CashierPerformance({
    required this.userId,
    required this.userName,
    required this.totalSales,
    required this.totalRevenue,
    required this.totalRefunds,
    required this.avgSaleValue,
    required this.refundRate,
  });
}

class BranchSummary {
  final String branchId;
  final String branchName;
  final int revenue;
  final int transactions;
  final int avgSaleValue;

  const BranchSummary({
    required this.branchId,
    required this.branchName,
    required this.revenue,
    required this.transactions,
    required this.avgSaleValue,
  });
}

class DeliveryReport {
  final int totalOrders;
  final int completedOrders;
  final int pendingOrders;
  final int failedOrders;
  final int totalDeliveryFeeRevenue;
  final int avgDeliveryFee;

  const DeliveryReport({
    required this.totalOrders,
    required this.completedOrders,
    required this.pendingOrders,
    required this.failedOrders,
    required this.totalDeliveryFeeRevenue,
    required this.avgDeliveryFee,
  });
}

class ShiftSessionReport {
  final String sessionId;
  final String cashierName;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int openingCash;
  final int closingCash;
  final int revenue;
  final int transactions;
  final int discrepancy;   // closingCash - (openingCash + revenue)

  const ShiftSessionReport({
    required this.sessionId,
    required this.cashierName,
    required this.startedAt,
    this.endedAt,
    required this.openingCash,
    required this.closingCash,
    required this.revenue,
    required this.transactions,
    required this.discrepancy,
  });

  bool get hasDiscrepancy => discrepancy.abs() > 0;
}

// ── Query service ──────────────────────────────────────────────────────────────

class ReportQueryService {
  ReportQueryService._();
  static final ReportQueryService instance = ReportQueryService._();

  final _db      = LocalDatabase.instance;
  final _storage = SecureStorageService.instance;

  Future<String> get _businessId async =>
      (await _storage.getBusinessId()) ?? '';

  // ── 1. Sales overview ────────────────────────────────────────────────────

  Future<SalesOverview> getSalesOverview(DateRange range, {String? branchId}) async {
    final bizId = await _businessId;
    final branchFilter = branchId != null ? 'AND branch_id = ?' : '';
    final args = branchId != null
        ? [bizId, range.fromMs, range.toMs, branchId]
        : [bizId, range.fromMs, range.toMs];

    final row = await _db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN status = 'COMPLETED' THEN total ELSE 0 END), 0) AS revenue,
        COUNT(CASE WHEN status = 'COMPLETED' THEN 1 END)                        AS transactions,
        COUNT(CASE WHEN status = 'REFUNDED'  THEN 1 END)                        AS refunds,
        COALESCE(SUM(CASE WHEN status = 'REFUNDED' THEN total ELSE 0 END), 0)   AS refund_amt,
        COALESCE(SUM(discount_amt), 0)                                           AS total_discount
      FROM sales
      WHERE business_id = ?
        AND created_at BETWEEN ? AND ?
        AND status != 'HELD'
        $branchFilter
    ''', args);

    final r           = row.first;
    final revenue     = r['revenue']      as int? ?? 0;
    final transactions = r['transactions'] as int? ?? 0;
    final discount    = r['total_discount'] as int? ?? 0;

    return SalesOverview(
      totalRevenue:    revenue,
      totalTransactions: transactions,
      totalRefunds:    r['refunds']    as int? ?? 0,
      refundAmount:    r['refund_amt'] as int? ?? 0,
      netRevenue:      revenue - (r['refund_amt'] as int? ?? 0),
      totalDiscount:   discount,
      avgSaleValue:    transactions > 0 ? revenue / transactions : 0,
    );
  }

  // ── 2. Daily revenue breakdown ───────────────────────────────────────────

  Future<List<DailyRevenue>> getDailyRevenue(DateRange range, {String? branchId}) async {
    final bizId      = await _businessId;
    final branchFilter = branchId != null ? 'AND branch_id = ?' : '';
    final args       = branchId != null
        ? [bizId, range.fromMs, range.toMs, branchId]
        : [bizId, range.fromMs, range.toMs];

    final rows = await _db.rawQuery('''
      SELECT
        strftime('%Y-%m-%d', datetime(created_at / 1000, 'unixepoch')) AS day,
        SUM(CASE WHEN status = 'COMPLETED' THEN total ELSE 0 END)      AS revenue,
        COUNT(CASE WHEN status = 'COMPLETED' THEN 1 END)               AS txns
      FROM sales
      WHERE business_id = ?
        AND created_at BETWEEN ? AND ?
        AND status != 'HELD'
        $branchFilter
      GROUP BY day
      ORDER BY day ASC
    ''', args);

    return rows.map((r) {
      final parts = (r['day'] as String).split('-');
      return DailyRevenue(
        date:         DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2])),
        revenue:      r['revenue']  as int? ?? 0,
        transactions: r['txns']     as int? ?? 0,
      );
    }).toList();
  }

  // ── 3. Hourly revenue (peak hours) ──────────────────────────────────────

  Future<List<HourlyRevenue>> getHourlyRevenue(DateRange range, {String? branchId}) async {
    final bizId      = await _businessId;
    final branchFilter = branchId != null ? 'AND branch_id = ?' : '';
    final args       = branchId != null
        ? [bizId, range.fromMs, range.toMs, branchId]
        : [bizId, range.fromMs, range.toMs];

    final rows = await _db.rawQuery('''
      SELECT
        CAST(strftime('%H', datetime(created_at / 1000, 'unixepoch')) AS INTEGER) AS hour,
        SUM(CASE WHEN status = 'COMPLETED' THEN total ELSE 0 END)                 AS revenue,
        COUNT(CASE WHEN status = 'COMPLETED' THEN 1 END)                          AS txns
      FROM sales
      WHERE business_id = ?
        AND created_at BETWEEN ? AND ?
        AND status != 'HELD'
        $branchFilter
      GROUP BY hour
      ORDER BY hour ASC
    ''', args);

    // Fill all 24 hours — even zero-revenue ones
    final map = <int, HourlyRevenue>{ for (final r in rows) (r['hour'] as int? ?? 0) :
      HourlyRevenue(
        hour:         r['hour']         as int? ?? 0,
        revenue:      r['revenue']      as int? ?? 0,
        transactions: r['txns']         as int? ?? 0,
      )
    };
    return List.generate(24, (h) => map[h] ?? HourlyRevenue(hour: h, revenue: 0, transactions: 0));
  }

  // ── 4. Top products ──────────────────────────────────────────────────────

  Future<List<TopProduct>> getTopProducts(
    DateRange range, {
    String? branchId,
    int limit = 20,
    bool ascending = false,   // false = best sellers first
  }) async {
    final bizId       = await _businessId;
    final branchFilter = branchId != null ? 'AND s.branch_id = ?' : '';
    final args        = branchId != null
        ? [bizId, range.fromMs, range.toMs, branchId]
        : [bizId, range.fromMs, range.toMs];

    final rows = await _db.rawQuery('''
      SELECT
        si.product_id,
        si.product_name,
        SUM(si.quantity)                          AS qty_sold,
        SUM(si.total)                             AS revenue,
        SUM(si.quantity * COALESCE(p.cost_price, 0)) AS cost_revenue
      FROM sale_items si
      JOIN sales s  ON s.id  = si.sale_id
      LEFT JOIN products p ON p.id = si.product_id
      WHERE s.business_id = ?
        AND s.created_at BETWEEN ? AND ?
        AND s.status = 'COMPLETED'
        $branchFilter
      GROUP BY si.product_id, si.product_name
      ORDER BY revenue ${ascending ? 'ASC' : 'DESC'}
      LIMIT $limit
    ''', args);

    return rows.map((r) {
      final rev  = r['revenue']      as int? ?? 0;
      final cost = r['cost_revenue'] as int? ?? 0;
      return TopProduct(
        productId:    r['product_id']   as String,
        productName:  r['product_name'] as String,
        qtySold:      r['qty_sold']     as int? ?? 0,
        revenue:      rev,
        costRevenue:  cost,
        grossProfit:  rev - cost,
      );
    }).toList();
  }

  // ── 5. Customer debt summary ─────────────────────────────────────────────

  Future<List<CustomerDebtSummary>> getCustomerDebtSummary({int limit = 20}) async {
    final bizId = await _businessId;

    final rows = await _db.rawQuery('''
      SELECT
        c.id,
        c.name,
        c.phone,
        COALESCE(SUM(CASE WHEN de.type = 'CHARGE'  THEN  de.amount ELSE 0 END), 0) AS total_charged,
        COALESCE(SUM(CASE WHEN de.type = 'PAYMENT' THEN  de.amount ELSE 0 END), 0) AS total_paid
      FROM customers c
      LEFT JOIN debt_events de ON de.customer_id = c.id
      WHERE c.business_id = ?
        AND c.is_active = 1
      GROUP BY c.id, c.name, c.phone
      HAVING (total_charged - total_paid) > 0
      ORDER BY (total_charged - total_paid) DESC
      LIMIT $limit
    ''', [bizId]);

    return rows.map((r) {
      final charged = r['total_charged'] as int? ?? 0;
      final paid    = r['total_paid']    as int? ?? 0;
      return CustomerDebtSummary(
        customerId:      r['id']    as String,
        customerName:    r['name']  as String,
        customerPhone:   r['phone'] as String?,
        outstandingDebt: charged - paid,
        totalCharged:    charged,
        totalPaid:       paid,
      );
    }).toList();
  }

  // ── 6. Payments received in period ──────────────────────────────────────

  Future<int> getDebtPaymentsInPeriod(DateRange range) async {
    final bizId = await _businessId;
    final row   = await _db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0) AS total
      FROM debt_events
      WHERE business_id = ?
        AND type = 'PAYMENT'
        AND created_at BETWEEN ? AND ?
    ''', [bizId, range.fromMs, range.toMs]);
    return row.first['total'] as int? ?? 0;
  }

  // ── 7. Cashier performance ───────────────────────────────────────────────

  Future<List<CashierPerformance>> getCashierPerformance(
    DateRange range, {
    String? branchId,
  }) async {
    final bizId      = await _businessId;
    final branchFilter = branchId != null ? 'AND branch_id = ?' : '';
    final args       = branchId != null
        ? [bizId, range.fromMs, range.toMs, branchId]
        : [bizId, range.fromMs, range.toMs];

    final rows = await _db.rawQuery('''
      SELECT
        s.user_id,
        u.name                                                             AS user_name,
        COUNT(CASE WHEN s.status = 'COMPLETED' THEN 1 END)                AS total_sales,
        COALESCE(SUM(CASE WHEN s.status = 'COMPLETED' THEN s.total END), 0) AS revenue,
        COUNT(CASE WHEN s.status = 'REFUNDED' THEN 1 END)                 AS refunds
      FROM sales s
      LEFT JOIN users u ON u.id = s.user_id
      WHERE s.business_id = ?
        AND s.created_at BETWEEN ? AND ?
        AND s.status != 'HELD'
        $branchFilter
      GROUP BY s.user_id, u.name
      ORDER BY revenue DESC
    ''', args);

    return rows.map((r) {
      final sales   = r['total_sales'] as int? ?? 0;
      final revenue = r['revenue']     as int? ?? 0;
      final refunds = r['refunds']     as int? ?? 0;
      final total   = sales + refunds;
      return CashierPerformance(
        userId:        r['user_id']   as String,
        userName:      r['user_name'] as String? ?? 'Unknown',
        totalSales:    sales,
        totalRevenue:  revenue,
        totalRefunds:  refunds,
        avgSaleValue:  sales > 0 ? revenue / sales : 0,
        refundRate:    total > 0 ? (refunds / total) * 100 : 0,
      );
    }).toList();
  }

  // ── 8. Branch comparison (Pro+) ──────────────────────────────────────────

  Future<List<BranchSummary>> getBranchSummary(DateRange range) async {
    final bizId = await _businessId;

    final rows = await _db.rawQuery('''
      SELECT
        s.branch_id,
        b.name                                                              AS branch_name,
        COALESCE(SUM(CASE WHEN s.status = 'COMPLETED' THEN s.total END), 0) AS revenue,
        COUNT(CASE WHEN s.status = 'COMPLETED' THEN 1 END)                 AS transactions
      FROM sales s
      LEFT JOIN (SELECT id, name FROM branches) b ON b.id = s.branch_id
      WHERE s.business_id = ?
        AND s.created_at BETWEEN ? AND ?
        AND s.status != 'HELD'
      GROUP BY s.branch_id, b.name
      ORDER BY revenue DESC
    ''', [bizId, range.fromMs, range.toMs]);

    return rows.map((r) {
      final rev  = r['revenue']      as int? ?? 0;
      final txns = r['transactions'] as int? ?? 0;
      return BranchSummary(
        branchId:     r['branch_id']   as String,
        branchName:   r['branch_name'] as String? ?? 'Branch',
        revenue:      rev,
        transactions: txns,
        avgSaleValue: txns > 0 ? (rev / txns).round() : 0,
      );
    }).toList();
  }

  // ── 9. Delivery report (Pro+) ────────────────────────────────────────────

  Future<DeliveryReport> getDeliveryReport(DateRange range) async {
    // Delivery data joins through sales created_at
    final bizId = await _businessId;

    final rows = await _db.rawQuery('''
      SELECT
        d.status,
        COUNT(*)                    AS cnt,
        COALESCE(SUM(d.delivery_fee), 0) AS fee_total
      FROM deliveries d
      JOIN sales s ON s.id = d.sale_id
      WHERE s.business_id = ?
        AND s.created_at BETWEEN ? AND ?
      GROUP BY d.status
    ''', [bizId, range.fromMs, range.toMs]);

    int total = 0, completed = 0, pending = 0, failed = 0, feeTotal = 0;
    for (final r in rows) {
      final cnt = r['cnt'] as int? ?? 0;
      final fee = r['fee_total'] as int? ?? 0;
      total    += cnt;
      feeTotal += fee;
      final status = r['status']?.toString() ?? '';
      if (status == 'DELIVERED')      { completed += cnt; }
      else if (status == 'PENDING')   { pending   += cnt; }
      else if (status == 'FAILED')    { failed    += cnt; }
    }

    return DeliveryReport(
      totalOrders:              total,
      completedOrders:          completed,
      pendingOrders:            pending,
      failedOrders:             failed,
      totalDeliveryFeeRevenue:  feeTotal,
      avgDeliveryFee:           total > 0 ? (feeTotal / total).round() : 0,
    );
  }

  // ── 10. Shift sessions (Pro+) ────────────────────────────────────────────

  Future<List<ShiftSessionReport>> getShiftSessions(DateRange range, {String? branchId}) async {
    final bizId       = await _businessId;
    final branchFilter = branchId != null ? 'AND ss.branch_id = ?' : '';
    final args        = branchId != null
        ? [bizId, range.fromMs, range.toMs, branchId]
        : [bizId, range.fromMs, range.toMs];

    final rows = await _db.rawQuery('''
      SELECT
        ss.id,
        ss.branch_id,
        u.name                                                              AS cashier_name,
        ss.opening_cash,
        ss.closing_cash,
        ss.started_at,
        ss.ended_at,
        COALESCE(SUM(CASE WHEN s.status = 'COMPLETED' THEN s.total END), 0) AS revenue,
        COUNT(CASE WHEN s.status = 'COMPLETED' THEN 1 END)                  AS transactions
      FROM shift_sessions ss
      LEFT JOIN users u ON u.id = ss.user_id
      LEFT JOIN sales s ON s.session_id = ss.id
      WHERE ss.business_id = ?
        AND ss.started_at BETWEEN ? AND ?
        $branchFilter
      GROUP BY ss.id, ss.branch_id, u.name, ss.opening_cash, ss.closing_cash,
               ss.started_at, ss.ended_at
      ORDER BY ss.started_at DESC
    ''', args);

    return rows.map((r) {
      final opening    = r['opening_cash'] as int? ?? 0;
      final closing    = r['closing_cash'] as int? ?? 0;
      final revenue    = r['revenue']      as int? ?? 0;
      // Discrepancy: what's in the drawer vs what should be there
      final expected   = opening + revenue;
      final discrepancy = r['ended_at'] != null ? closing - expected : 0;

      return ShiftSessionReport(
        sessionId:    r['id']           as String,
        cashierName:  r['cashier_name'] as String? ?? 'Unknown',
        startedAt:    DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
        endedAt:      r['ended_at'] != null
            ? DateTime.fromMillisecondsSinceEpoch(r['ended_at'] as int)
            : null,
        openingCash:  opening,
        closingCash:  closing,
        revenue:      revenue,
        transactions: r['transactions'] as int? ?? 0,
        discrepancy:  discrepancy,
      );
    }).toList();
  }

  // ── Inventory snapshot ───────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getInventorySnapshot() async {
    final bizId = await _businessId;
    return _db.rawQuery('''
      SELECT
        p.id, p.name, p.barcode, p.shelf_price, p.cost_price,
        p.stock_qty, p.low_stock_at, p.expiry_date,
        c.name AS category_name
      FROM products p
      LEFT JOIN categories c ON c.id = p.category_id
      WHERE p.business_id = ? AND p.is_active = 1
      ORDER BY p.stock_qty ASC
    ''', [bizId]);
  }
}
