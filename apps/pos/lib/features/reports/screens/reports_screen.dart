import 'package:flutter/material.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../core/license/license_service.dart';
import '../services/report_query_service.dart';
import '../widgets/report_widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateRange _range = DateRange.thisMonth();
  bool _loadingCaps = true;
  LicenseCapabilities? _caps;

  // All report data
  SalesOverview?          _overview;
  List<DailyRevenue>      _dailyRevenue    = [];
  List<HourlyRevenue>     _hourlyRevenue   = [];
  List<TopProduct>        _topProducts     = [];
  List<TopProduct>        _worstProducts   = [];
  List<CustomerDebtSummary> _debtors       = [];
  int                     _debtPayments    = 0;
  List<CashierPerformance> _cashiers       = [];
  List<BranchSummary>     _branches        = [];
  DeliveryReport?         _delivery;
  List<ShiftSessionReport> _sessions       = [];
  List<Map<String, dynamic>> _inventory    = [];

  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadCapabilities();
  }

  Future<void> _loadCapabilities() async {
    final status = await LicenseService.instance.validateLocally();
    setState(() {
      _caps         = status.capabilities;
      _loadingCaps  = false;
    });
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final svc = ReportQueryService.instance;

    // Run queries concurrently then apply results with mounted check
    final results = await Future.wait([
      svc.getSalesOverview(_range),
      svc.getDailyRevenue(_range),
      svc.getHourlyRevenue(_range),
      svc.getTopProducts(_range),
      svc.getTopProducts(_range, ascending: true, limit: 5),
      svc.getCustomerDebtSummary(),
      svc.getDebtPaymentsInPeriod(_range),
      svc.getCashierPerformance(_range),
      svc.getInventorySnapshot(),
    ]);

    if (!mounted) return;
    setState(() {
      _overview      = results[0] as SalesOverview;
      _dailyRevenue  = results[1] as List<DailyRevenue>;
      _hourlyRevenue = results[2] as List<HourlyRevenue>;
      _topProducts   = results[3] as List<TopProduct>;
      _worstProducts = results[4] as List<TopProduct>;
      _debtors       = results[5] as List<CustomerDebtSummary>;
      _debtPayments  = results[6] as int;
      _cashiers      = results[7] as List<CashierPerformance>;
      _inventory     = results[8] as List<Map<String, dynamic>>;
    });

    if (_caps?.branchManagementEnabled == true) {
      final branches = await svc.getBranchSummary(_range);
      if (mounted) setState(() => _branches = branches);
    }
    if (_caps?.deliveryEnabled == true) {
      final delivery = await svc.getDeliveryReport(_range);
      if (mounted) setState(() => _delivery = delivery);
    }
    if (_caps?.shiftReportsEnabled == true) {
      final sessions = await svc.getShiftSessions(_range);
      if (mounted) setState(() => _sessions = sessions);
    }

    if (mounted) setState(() => _loading = false);
  }

  void _onRangeChanged(DateRange r) {
    setState(() => _range = r);
    _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      body: _loadingCaps
        ? const Center(child: CircularProgressIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [

                // ── Date filter ────────────────────────────────────────
                DateRangePicker(range: _range, onChanged: _onRangeChanged),
                const SizedBox(height: 20),

                // ── 1. Sales overview ──────────────────────────────────
                _SalesOverviewSection(overview: _overview, loading: _loading),
                const SizedBox(height: 20),

                // ── 2. Revenue chart ───────────────────────────────────
                _RevenueChartSection(
                  daily:  _dailyRevenue,
                  hourly: _hourlyRevenue,
                  loading: _loading,
                ),
                const SizedBox(height: 20),

                // ── 3. Top products ────────────────────────────────────
                _TopProductsSection(
                  top:     _topProducts,
                  worst:   _worstProducts,
                  loading: _loading,
                ),
                const SizedBox(height: 20),

                // ── 4. Inventory health ────────────────────────────────
                _InventorySection(inventory: _inventory, loading: _loading),
                const SizedBox(height: 20),

                // ── 5. Customer debt ───────────────────────────────────
                _DebtSection(
                  debtors:  _debtors,
                  payments: _debtPayments,
                  loading:  _loading,
                ),
                const SizedBox(height: 20),

                // ── 6. Cashier performance ─────────────────────────────
                _CashierSection(cashiers: _cashiers, loading: _loading),
                const SizedBox(height: 20),

                // ── 7. Branch comparison (Pro+) ────────────────────────
                if (_caps?.branchManagementEnabled == true)
                  _BranchSection(branches: _branches, loading: _loading)
                else
                  const PlanGate(featureName: 'Branch comparison'),
                const SizedBox(height: 20),

                // ── 8. Delivery report (Pro+) ──────────────────────────
                if (_caps?.deliveryEnabled == true)
                  _DeliverySection(report: _delivery, loading: _loading)
                else
                  const PlanGate(featureName: 'Delivery report'),
                const SizedBox(height: 20),

                // ── 9. Shift sessions (Pro+) ───────────────────────────
                if (_caps?.shiftReportsEnabled == true)
                  _ShiftSection(sessions: _sessions, loading: _loading)
                else
                  const PlanGate(featureName: 'Shift session reports'),

                const SizedBox(height: 40),
              ],
            ),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section widgets
// ─────────────────────────────────────────────────────────────────────────────

// ── 1. Sales overview ─────────────────────────────────────────────────────────

class _SalesOverviewSection extends StatelessWidget {
  final SalesOverview? overview;
  final bool loading;
  const _SalesOverviewSection({required this.overview, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(title: 'Sales overview'),
        if (loading || overview == null)
          const ReportLoadingCard()
        else
          Column(
            children: [
              Row(children: [
                Expanded(child: ReportStatCard(
                  label:     'Net revenue',
                  value:     formatAFN(overview!.netRevenue),
                  sub:       '${overview!.totalTransactions} transactions',
                  icon:      Icons.payments_outlined,
                  iconColor: AppTheme.primary,
                )),
                const SizedBox(width: 12),
                Expanded(child: ReportStatCard(
                  label:     'Avg. sale value',
                  value:     formatAFN(overview!.avgSaleValue.round()),
                  icon:      Icons.trending_up_outlined,
                  iconColor: AppTheme.success,
                )),
                const SizedBox(width: 12),
                Expanded(child: ReportStatCard(
                  label:     'Total discounts given',
                  value:     formatAFN(overview!.totalDiscount),
                  sub:       'Across all sales',
                  icon:      Icons.local_offer_outlined,
                  iconColor: AppTheme.warning,
                )),
                const SizedBox(width: 12),
                Expanded(child: ReportStatCard(
                  label:     'Refunds',
                  value:     formatAFN(overview!.refundAmount),
                  sub:       '${overview!.totalRefunds} refunded',
                  icon:      Icons.undo_outlined,
                  iconColor: overview!.totalRefunds > 0
                      ? AppTheme.danger : AppTheme.textSecond,
                )),
              ]),
            ],
          ),
      ],
    );
  }
}

// ── 2. Revenue chart ──────────────────────────────────────────────────────────

class _RevenueChartSection extends StatefulWidget {
  final List<DailyRevenue>  daily;
  final List<HourlyRevenue> hourly;
  final bool loading;
  const _RevenueChartSection({
    required this.daily,
    required this.hourly,
    required this.loading,
  });

  @override
  State<_RevenueChartSection> createState() => _RevenueChartSectionState();
}

class _RevenueChartSectionState extends State<_RevenueChartSection> {
  bool _showHourly = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportSectionHeader(
          title: 'Revenue over time',
          trailing: Row(
            children: [
              _ChartToggle('By day',  !_showHourly, () => setState(() => _showHourly = false)),
              const SizedBox(width: 6),
              _ChartToggle('By hour',  _showHourly, () => setState(() => _showHourly = true)),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: widget.loading
              ? const ReportLoadingCard()
              : _showHourly
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Peak trading hours', style: AppText.small),
                      const SizedBox(height: 12),
                      SimpleBarChart(
                        height: 180,
                        barColor: AppTheme.primary,
                        bars: widget.hourly.map((h) => BarData(
                          label:       '${h.hour}h',
                          value:       h.revenue,
                          highlighted: _isPeak(h, widget.hourly),
                        )).toList(),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Daily revenue (AFN)', style: AppText.small),
                      const SizedBox(height: 12),
                      SimpleBarChart(
                        height: 180,
                        barColor: AppTheme.primary,
                        bars: widget.daily.map((d) => BarData(
                          label: '${d.date.day}/${d.date.month}',
                          value: d.revenue,
                        )).toList(),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  bool _isPeak(HourlyRevenue h, List<HourlyRevenue> all) {
    if (all.isEmpty) return false;
    final maxRev = all.map((x) => x.revenue).reduce((a, b) => a > b ? a : b);
    return maxRev > 0 && h.revenue == maxRev;
  }
}

class _ChartToggle extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _ChartToggle(this.label, this.active, this.onTap);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? AppTheme.primary : AppTheme.border),
        ),
        child: Text(label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : AppTheme.textSecond,
          )),
      ),
    );
  }
}

// ── 3. Top products ───────────────────────────────────────────────────────────

class _TopProductsSection extends StatefulWidget {
  final List<TopProduct> top;
  final List<TopProduct> worst;
  final bool loading;
  const _TopProductsSection({
    required this.top,
    required this.worst,
    required this.loading,
  });

  @override
  State<_TopProductsSection> createState() => _TopProductsSectionState();
}

class _TopProductsSectionState extends State<_TopProductsSection> {
  bool _showRevenue = true; // toggle between revenue and qty

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportSectionHeader(
          title: 'Product performance',
          trailing: Row(children: [
            _ChartToggle('By revenue', _showRevenue,  () => setState(() => _showRevenue = true)),
            const SizedBox(width: 6),
            _ChartToggle('By qty',    !_showRevenue, () => setState(() => _showRevenue = false)),
          ]),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Best sellers
            Expanded(
              flex: 3,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.trending_up, size: 16, color: AppTheme.success),
                        const SizedBox(width: 6),
                        const Text('Best sellers', style: AppText.h3),
                      ]),
                      const SizedBox(height: 16),
                      if (widget.loading)
                        const ReportLoadingCard()
                      else if (widget.top.isEmpty)
                        const ReportEmptyCard()
                      else
                        ...widget.top.take(10).toList().asMap().entries.map((e) {
                          final i   = e.key;
                          final p   = e.value;
                          final top = widget.top.first;
                          final frac = _showRevenue
                              ? (top.revenue > 0 ? p.revenue / top.revenue : 0.0)
                              : (top.qtySold > 0 ? p.qtySold / top.qtySold : 0.0);
                          return HorizontalRankBar(
                            rank:           i + 1,
                            label:          p.productName,
                            primaryValue:   _showRevenue
                                ? formatAFN(p.revenue)
                                : '${p.qtySold} sold',
                            secondaryValue: _showRevenue
                                ? '${p.qtySold} sold'
                                : formatAFN(p.revenue),
                            fraction:       frac.toDouble(),
                            color:          AppTheme.primary,
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Gross profit table
            Expanded(
              flex: 2,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.account_balance_wallet_outlined,
                          size: 16, color: AppTheme.primary),
                        const SizedBox(width: 6),
                        const Text('Gross profit', style: AppText.h3),
                      ]),
                      const SizedBox(height: 4),
                      const Text('Revenue minus cost price', style: AppText.small),
                      const SizedBox(height: 16),
                      if (widget.loading)
                        const ReportLoadingCard()
                      else if (widget.top.isEmpty)
                        const ReportEmptyCard()
                      else ...[
                        // Table header
                        Row(children: const [
                          Expanded(child: Text('Product', style: AppText.small)),
                          SizedBox(width: 70,
                            child: Text('Profit', style: AppText.small,
                              textAlign: TextAlign.right)),
                          SizedBox(width: 50,
                            child: Text('Margin', style: AppText.small,
                              textAlign: TextAlign.right)),
                        ]),
                        const Divider(height: 12),
                        // Top 8 by profit
                        ...([...widget.top]
                          ..sort((a, b) => b.grossProfit.compareTo(a.grossProfit)))
                          .take(8).map((p) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(children: [
                              Expanded(child: Text(p.productName,
                                style: AppText.body, overflow: TextOverflow.ellipsis)),
                              SizedBox(width: 70, child: Text(
                                formatAFN(p.grossProfit),
                                style: AppText.body.copyWith(
                                  color: p.grossProfit > 0
                                      ? AppTheme.success : AppTheme.danger,
                                  fontWeight: FontWeight.w700,
                                ),
                                textAlign: TextAlign.right,
                              )),
                              SizedBox(width: 50, child: Text(
                                '${p.marginPct.toStringAsFixed(0)}%',
                                style: const TextStyle(fontSize: 12,
                                  color: AppTheme.textSecond),
                                textAlign: TextAlign.right,
                              )),
                            ]),
                          )),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        // Worst performers
        if (!widget.loading && widget.worst.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.trending_down, size: 16, color: AppTheme.warning),
                    const SizedBox(width: 6),
                    const Text('Slowest movers', style: AppText.h3),
                    const SizedBox(width: 6),
                    const Text('(lowest revenue in period)', style: AppText.small),
                  ]),
                  const SizedBox(height: 12),
                  Row(
                    children: widget.worst.map((p) => Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.warning.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppTheme.warning.withOpacity(0.2)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.productName,
                              style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Text('${p.qtySold} sold',
                              style: const TextStyle(
                                fontSize: 11, color: AppTheme.textSecond)),
                            Text(formatAFN(p.revenue),
                              style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700,
                                color: AppTheme.warning)),
                          ],
                        ),
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── 4. Inventory ──────────────────────────────────────────────────────────────

class _InventorySection extends StatelessWidget {
  final List<Map<String, dynamic>> inventory;
  final bool loading;
  const _InventorySection({required this.inventory, required this.loading});

  @override
  Widget build(BuildContext context) {
    final lowStock  = inventory.where((p) {
      final qty  = p['stock_qty']  as int? ?? 0;
      final low  = p['low_stock_at'] as int?;
      return low != null && qty <= low && qty > 0;
    }).toList();
    final outOfStock = inventory.where((p) => (p['stock_qty'] as int? ?? 0) <= 0).toList();
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiring = inventory.where((p) {
      final exp = p['expiry_date'] as int?;
      if (exp == null) return false;
      final daysLeft = (exp - now) ~/ (1000 * 60 * 60 * 24);
      return daysLeft >= 0 && daysLeft <= 30;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(title: 'Inventory health'),
        if (loading)
          const ReportLoadingCard()
        else
          Column(
            children: [
              Row(children: [
                Expanded(child: ReportStatCard(
                  label:     'Out of stock',
                  value:     '${outOfStock.length}',
                  sub:       'products need restocking now',
                  icon:      Icons.remove_shopping_cart_outlined,
                  iconColor: outOfStock.isNotEmpty ? AppTheme.danger : AppTheme.success,
                )),
                const SizedBox(width: 12),
                Expanded(child: ReportStatCard(
                  label:     'Low stock',
                  value:     '${lowStock.length}',
                  sub:       'products below threshold',
                  icon:      Icons.inventory_2_outlined,
                  iconColor: lowStock.isNotEmpty ? AppTheme.warning : AppTheme.success,
                )),
                const SizedBox(width: 12),
                Expanded(child: ReportStatCard(
                  label:     'Expiring soon',
                  value:     '${expiring.length}',
                  sub:       'products expire within 30 days',
                  icon:      Icons.event_available_outlined,
                  iconColor: expiring.isNotEmpty ? AppTheme.warning : AppTheme.success,
                )),
              ]),
              if (outOfStock.isNotEmpty || lowStock.isNotEmpty) ...[
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Action required', style: AppText.h3),
                        const SizedBox(height: 12),
                        ...[...outOfStock, ...lowStock].take(10).map((p) {
                          final qty  = p['stock_qty'] as int? ?? 0;
                          final isOut = qty <= 0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(children: [
                              Container(
                                width: 8, height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isOut ? AppTheme.danger : AppTheme.warning,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(p['name'] as String,
                                style: AppText.body)),
                              Text(
                                isOut ? 'Out of stock' : 'Only $qty left',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isOut ? AppTheme.danger : AppTheme.warning,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ]),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

// ── 5. Customer debt ──────────────────────────────────────────────────────────

class _DebtSection extends StatelessWidget {
  final List<CustomerDebtSummary> debtors;
  final int payments;
  final bool loading;
  const _DebtSection({
    required this.debtors,
    required this.payments,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final totalDebt = debtors.fold(0, (sum, d) => sum + d.outstandingDebt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(title: 'Customer debt'),
        if (loading)
          const ReportLoadingCard()
        else
          Column(
            children: [
              Row(children: [
                Expanded(child: ReportStatCard(
                  label:     'Total outstanding',
                  value:     formatAFN(totalDebt),
                  sub:       '${debtors.length} customers with debt',
                  icon:      Icons.account_balance_outlined,
                  iconColor: totalDebt > 0 ? AppTheme.danger : AppTheme.success,
                )),
                const SizedBox(width: 12),
                Expanded(child: ReportStatCard(
                  label:     'Payments received',
                  value:     formatAFN(payments),
                  sub:       'In selected period',
                  icon:      Icons.payments_outlined,
                  iconColor: AppTheme.success,
                )),
              ]),
              if (debtors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Top debtors', style: AppText.h3),
                        const SizedBox(height: 12),
                        ...debtors.take(10).toList().asMap().entries.map((e) {
                          final i   = e.key;
                          final d   = e.value;
                          final max = debtors.first.outstandingDebt;
                          return HorizontalRankBar(
                            rank:           i + 1,
                            label:          d.customerName,
                            primaryValue:   formatAFN(d.outstandingDebt),
                            secondaryValue: d.customerPhone,
                            fraction:       max > 0
                                ? d.outstandingDebt / max : 0,
                            color:          AppTheme.danger,
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

// ── 6. Cashier performance ────────────────────────────────────────────────────

class _CashierSection extends StatelessWidget {
  final List<CashierPerformance> cashiers;
  final bool loading;
  const _CashierSection({required this.cashiers, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(title: 'Cashier performance'),
        if (loading)
          const ReportLoadingCard()
        else if (cashiers.isEmpty)
          const ReportEmptyCard()
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(2),
                  1: FixedColumnWidth(110),
                  2: FixedColumnWidth(90),
                  3: FixedColumnWidth(90),
                  4: FixedColumnWidth(80),
                },
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: AppTheme.background),
                    children: ['Cashier', 'Revenue', 'Avg. sale', 'Transactions', 'Refund %']
                      .map((h) => Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                        child: Text(h,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecond,
                          )),
                      )).toList(),
                  ),
                  ...cashiers.map((c) => TableRow(
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppTheme.border))),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                        child: Text(c.userName,
                          style: AppText.body.copyWith(
                            fontWeight: FontWeight.w600)),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                        child: Text(formatAFN(c.totalRevenue),
                          style: AppText.body.copyWith(
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w700)),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                        child: Text(formatAFN(c.avgSaleValue.round())),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                        child: Text('${c.totalSales}',
                          style: AppText.body),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                        child: Text(
                          '${c.refundRate.toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontSize: 13,
                            color: c.refundRate > 10
                                ? AppTheme.danger : AppTheme.textSecond,
                          )),
                      ),
                    ],
                  )),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── 7. Branch comparison ──────────────────────────────────────────────────────

class _BranchSection extends StatelessWidget {
  final List<BranchSummary> branches;
  final bool loading;
  const _BranchSection({required this.branches, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(
          title: 'Branch comparison',
          subtitle: 'Pro / Enterprise plan',
        ),
        if (loading)
          const ReportLoadingCard()
        else if (branches.isEmpty)
          const ReportEmptyCard(message: 'No branch data for this period')
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  // Bar chart
                  SimpleBarChart(
                    height: 160,
                    barColor: AppTheme.primary,
                    bars: branches.map((b) => BarData(
                      label: b.branchName,
                      value: b.revenue,
                    )).toList(),
                  ),
                  const SizedBox(height: 20),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  // Side-by-side table
                  Row(
                    children: branches.map((b) => Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.branchName,
                              style: AppText.h3,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 8),
                            _BranchStat('Revenue',      formatAFN(b.revenue)),
                            _BranchStat('Transactions', '${b.transactions}'),
                            _BranchStat('Avg. sale',    formatAFN(b.avgSaleValue)),
                          ],
                        ),
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _BranchStat extends StatelessWidget {
  final String label;
  final String value;
  const _BranchStat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppText.small),
          Text(value,
            style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── 8. Delivery report ────────────────────────────────────────────────────────

class _DeliverySection extends StatelessWidget {
  final DeliveryReport? report;
  final bool loading;
  const _DeliverySection({required this.report, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(
          title: 'Delivery revenue',
          subtitle: 'Pro / Enterprise plan',
        ),
        if (loading || report == null)
          const ReportLoadingCard()
        else
          Row(children: [
            Expanded(child: ReportStatCard(
              label:     'Delivery fee revenue',
              value:     formatAFN(report!.totalDeliveryFeeRevenue),
              sub:       'From ${report!.completedOrders} completed deliveries',
              icon:      Icons.delivery_dining_outlined,
              iconColor: AppTheme.primary,
            )),
            const SizedBox(width: 12),
            Expanded(child: ReportStatCard(
              label:     'Avg. delivery fee',
              value:     formatAFN(report!.avgDeliveryFee),
              icon:      Icons.receipt_outlined,
              iconColor: AppTheme.textSecond,
            )),
            const SizedBox(width: 12),
            Expanded(child: ReportStatCard(
              label:     'Pending deliveries',
              value:     '${report!.pendingOrders}',
              icon:      Icons.hourglass_empty_outlined,
              iconColor: report!.pendingOrders > 0
                  ? AppTheme.warning : AppTheme.success,
            )),
            const SizedBox(width: 12),
            Expanded(child: ReportStatCard(
              label:     'Failed deliveries',
              value:     '${report!.failedOrders}',
              icon:      Icons.cancel_outlined,
              iconColor: report!.failedOrders > 0
                  ? AppTheme.danger : AppTheme.success,
            )),
          ]),
      ],
    );
  }
}

// ── 9. Shift sessions ─────────────────────────────────────────────────────────

class _ShiftSection extends StatelessWidget {
  final List<ShiftSessionReport> sessions;
  final bool loading;
  const _ShiftSection({required this.sessions, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionHeader(
          title: 'Shift sessions',
          subtitle: 'Pro / Enterprise plan',
        ),
        if (loading)
          const ReportLoadingCard()
        else if (sessions.isEmpty)
          const ReportEmptyCard(message: 'No shift sessions in this period')
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(2),
                  1: FixedColumnWidth(140),
                  2: FixedColumnWidth(110),
                  3: FixedColumnWidth(110),
                  4: FixedColumnWidth(90),
                  5: FixedColumnWidth(100),
                },
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: AppTheme.background),
                    children: [
                      'Cashier', 'Date / time', 'Revenue',
                      'Transactions', 'Cash diff', 'Status',
                    ].map((h) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                      child: Text(h,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecond,
                        )),
                    )).toList(),
                  ),
                  ...sessions.map((s) {
                    final timeStr =
                        '${s.startedAt.day}/${s.startedAt.month} '
                        '${s.startedAt.hour.toString().padLeft(2, '0')}:'
                        '${s.startedAt.minute.toString().padLeft(2, '0')}';
                    final diff    = s.discrepancy;
                    final isOpen  = s.endedAt == null;

                    return TableRow(
                      decoration: BoxDecoration(
                        border: const Border(
                          bottom: BorderSide(color: AppTheme.border)),
                        color: s.hasDiscrepancy
                            ? AppTheme.danger.withOpacity(0.03) : null,
                      ),
                      children: [
                        _ShiftCell(
                          Text(s.cashierName,
                            style: AppText.body.copyWith(
                              fontWeight: FontWeight.w600))),
                        _ShiftCell(Text(timeStr, style: AppText.small)),
                        _ShiftCell(Text(formatAFN(s.revenue),
                          style: AppText.body.copyWith(
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w700))),
                        _ShiftCell(Text('${s.transactions}', style: AppText.body)),
                        _ShiftCell(Text(
                          isOpen ? '—' : (diff >= 0 ? '+${formatAFN(diff)}' : '-${formatAFN(-diff)}'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isOpen ? AppTheme.textSecond
                                : diff > 0 ? AppTheme.success
                                : diff < 0 ? AppTheme.danger
                                : AppTheme.textSecond,
                          ),
                        )),
                        _ShiftCell(_ShiftStatusBadge(isOpen: isOpen, hasIssue: s.hasDiscrepancy)),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ShiftCell extends StatelessWidget {
  final Widget child;
  const _ShiftCell(this.child);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: child,
    );
  }
}

class _ShiftStatusBadge extends StatelessWidget {
  final bool isOpen;
  final bool hasIssue;
  const _ShiftStatusBadge({required this.isOpen, required this.hasIssue});

  @override
  Widget build(BuildContext context) {
    final label = isOpen ? 'Open' : hasIssue ? 'Discrepancy' : 'Balanced';
    final color = isOpen ? AppTheme.primary
        : hasIssue ? AppTheme.danger : AppTheme.success;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w600,
        )),
    );
  }
}
