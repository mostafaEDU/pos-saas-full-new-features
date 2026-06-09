import 'package:flutter/material.dart';

import '../../../core/auth/secure_storage_service.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/database/local_database.dart';
import '../../../shared/theme/app_theme.dart';
import '../../inventory/services/inventory_service.dart';
import '../../sales/services/sales_service.dart';
import '../../sales/screens/pin_login_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading        = true;
  int _todaySalesCount = 0;
  int _todayRevenue    = 0;
  int _todayRefunds    = 0;
  int _pendingSync     = 0;
  DateTime? _lastSync;
  List<dynamic> _lowStock    = [];
  List<Map<String, dynamic>> _recentSales = [];
  String _businessName = '';
  bool _syncing        = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await Future.wait([
      _loadStats(),
      _loadLowStock(),
      _loadRecentSales(),
    ]);
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _loadStats() async {
    final name     = await SecureStorageService.instance.getBusinessName() ?? '';
    final lastSync = await SecureStorageService.instance.getLastSyncAt();
    final pending  = await SyncService.instance.pendingCount();
    final sales    = await SalesService.instance.todaySales();

    final completed = sales.where((s) => s['status'] == 'COMPLETED').toList();
    final refunded  = sales.where((s) => s['status'] == 'REFUNDED').toList();
    final revenue   = completed.fold<int>(0, (sum, s) => sum + (s['total'] as int));
    final refundAmt = refunded.fold<int>(0, (sum, s) => sum + (s['total'] as int));

    setState(() {
      _businessName    = name;
      _lastSync        = lastSync;
      _pendingSync     = pending;
      _todaySalesCount = completed.length;
      _todayRevenue    = revenue;
      _todayRefunds    = refundAmt;
    });

  }

  Future<void> _loadLowStock() async {
    final low = await InventoryService.instance.getLowStockProducts();
    if (!mounted) return;
    setState(() => _lowStock = low);
  }

  Future<void> _loadRecentSales() async {
    final sales = await SalesService.instance.todaySales();
    if (!mounted) return;
    setState(() => _recentSales = sales.take(8).toList());
  }

  Future<void> _manualSync() async {
    setState(() => _syncing = true);
    await SyncService.instance.sync();
    await _load();
    setState(() => _syncing = false);
  }

  Color get _syncColor {
    if (_pendingSync == 0) return AppTheme.success;
    if (_lastSync == null) return AppTheme.danger;
    final hours = DateTime.now().difference(_lastSync!).inHours;
    if (hours > 72) return AppTheme.danger;
    if (hours > 24) return AppTheme.warning;
    return AppTheme.warning;
  }

  String get _syncLabel {
    if (_lastSync == null) return 'Never synced';
    final diff = DateTime.now().difference(_lastSync!);
    if (diff.inMinutes < 1)  return 'Just synced';
    if (diff.inHours < 1)    return '${diff.inMinutes}m ago';
    if (diff.inHours < 24)   return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _load,
            child: CustomScrollView(
              slivers: [
                // ── App bar ────────────────────────────────────────────────
                SliverAppBar(
                  floating: true,
                  title: Row(
                    children: [
                      const Icon(Icons.store_outlined, size: 20, color: AppTheme.primary),
                      const SizedBox(width: 8),
                      Text(_businessName),
                      const SizedBox(width: 6),
                      const Text('— Dashboard',
                        style: TextStyle(color: AppTheme.textSecond, fontWeight: FontWeight.w400)),
                    ],
                  ),
                  actions: [
                    // Sync indicator
                    InkWell(
                      onTap: _manualSync,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            _syncing
                              ? const SizedBox(
                                  width: 14, height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(Icons.sync, size: 16, color: _syncColor),
                            const SizedBox(width: 6),
                            Text(_syncLabel,
                              style: TextStyle(fontSize: 12, color: _syncColor)),
                            if (_pendingSync > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.warning,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text('$_pendingSync pending',
                                  style: const TextStyle(fontSize: 11, color: Colors.white)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${SessionState.userName} (${SessionState.userRole})',
                      style: AppText.small),
                    const SizedBox(width: 16),
                  ],
                ),

                SliverPadding(
                  padding: const EdgeInsets.all(24),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([

                      // ── Stat cards ─────────────────────────────────────
                      Row(
                        children: [
                          _StatCard(
                            label: "Today's sales",
                            value: formatAFN(_todayRevenue),
                            sub: '$_todaySalesCount transactions',
                            icon: Icons.payments_outlined,
                            color: AppTheme.primary,
                          ),
                          const SizedBox(width: 16),
                          _StatCard(
                            label: 'Refunds today',
                            value: formatAFN(_todayRefunds),
                            sub: '${_recentSales.where((s) => s['status'] == 'REFUNDED').length} refunded',
                            icon: Icons.undo_outlined,
                            color: _todayRefunds > 0 ? AppTheme.warning : AppTheme.textSecond,
                          ),
                          const SizedBox(width: 16),
                          _StatCard(
                            label: 'Low stock alerts',
                            value: '${_lowStock.length}',
                            sub: 'products need restocking',
                            icon: Icons.inventory_2_outlined,
                            color: _lowStock.isNotEmpty ? AppTheme.danger : AppTheme.success,
                          ),
                          const SizedBox(width: 16),
                          _StatCard(
                            label: 'Pending backup',
                            value: '$_pendingSync',
                            sub: _syncLabel,
                            icon: Icons.cloud_upload_outlined,
                            color: _syncColor,
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── Bottom two panels ──────────────────────────────
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Recent sales
                          Expanded(
                            flex: 3,
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text("Today's sales", style: AppText.h3),
                                        Text('${_recentSales.length} shown', style: AppText.small),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    if (_recentSales.isEmpty)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(vertical: 24),
                                        child: Center(
                                          child: Text('No sales yet today',
                                            style: TextStyle(color: AppTheme.textSecond)),
                                        ),
                                      )
                                    else
                                      ..._recentSales.map((s) => _SaleRow(sale: s)),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(width: 16),

                          // Low stock
                          Expanded(
                            flex: 2,
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.warning_amber_outlined,
                                          size: 16, color: AppTheme.warning),
                                        const SizedBox(width: 6),
                                        const Text('Low stock', style: AppText.h3),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    if (_lowStock.isEmpty)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(vertical: 24),
                                        child: Center(
                                          child: Text('All products well stocked ✓',
                                            style: TextStyle(color: AppTheme.success)),
                                        ),
                                      )
                                    else
                                      ..._lowStock.map((p) => _LowStockRow(product: p)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
    );
  }
}

// ── Widgets ───────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      )),
                    Text(label, style: AppText.small),
                    Text(sub,
                      style: const TextStyle(fontSize: 11, color: AppTheme.textSecond)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaleRow extends StatelessWidget {
  final Map<String, dynamic> sale;
  const _SaleRow({required this.sale});

  @override
  Widget build(BuildContext context) {
    final isRefund = sale['status'] == 'REFUNDED';
    final time = DateTime.fromMillisecondsSinceEpoch(sale['created_at'] as int);
    final timeStr = '${time.hour.toString().padLeft(2,'0')}:${time.minute.toString().padLeft(2,'0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 6, height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isRefund ? AppTheme.warning : AppTheme.success,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(timeStr, style: AppText.small),
          ),
          if (isRefund)
            const _StatusChip('Refund', AppTheme.warning)
          else
            const _StatusChip('Cash', AppTheme.success),
          const SizedBox(width: 10),
          Text(
            formatAFN(sale['total'] as int),
            style: AppText.body.copyWith(
              fontWeight: FontWeight.w600,
              color: isRefund ? AppTheme.textSecond : AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusChip(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _LowStockRow extends StatelessWidget {
  final Product product;
  const _LowStockRow({required this.product});

  @override
  Widget build(BuildContext context) {
    final qty     = product.stockQty;
    final isOut   = qty <= 0;
    final color   = isOut ? AppTheme.danger : AppTheme.warning;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name,
                  style: AppText.body.copyWith(fontWeight: FontWeight.w500),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
                Text(isOut ? 'Out of stock' : 'Only $qty left',
                  style: TextStyle(fontSize: 11, color: color)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('$qty', style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
