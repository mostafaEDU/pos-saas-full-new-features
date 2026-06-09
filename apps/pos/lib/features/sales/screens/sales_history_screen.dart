import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../core/database/local_database.dart';
import '../services/receipt_service.dart';
import '../services/sales_service.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  List<Map<String, dynamic>> _sales = [];
  bool _loading = true;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final db = LocalDatabase.instance;
    final startOfDay = DateTime.now()
        .copyWith(hour: 0, minute: 0, second: 0, millisecond: 0)
        .millisecondsSinceEpoch;

    final rows = await db.rawQuery('''
      SELECT
        s.*,
        u.name  AS cashier_name,
        c.name  AS customer_name,
        (SELECT COUNT(*) FROM sale_items si WHERE si.sale_id = s.id) AS item_count
      FROM sales s
      LEFT JOIN users     u ON u.id = s.user_id
      LEFT JOIN customers c ON c.id = s.customer_id
      WHERE s.created_at >= ?
        AND s.status != 'HELD'
      ORDER BY s.created_at DESC
    ''', [startOfDay]);

    if (!mounted) return;
    setState(() { _sales = rows; _loading = false; });
  }

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'completed') return _sales.where((s) => s['status'] == 'COMPLETED').toList();
    if (_filter == 'refunded')  return _sales.where((s) => s['status'] == 'REFUNDED').toList();
    return _sales;
  }

  int get _todayRevenue => _sales
      .where((s) => s['status'] == 'COMPLETED')
      .fold(0, (sum, s) => sum + (s['total'] as int));

  // ── Refund ────────────────────────────────────────────────────────────────

  Future<void> _refundSale(Map<String, dynamic> sale) async {
    if (sale['status'] == 'REFUNDED') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This sale has already been refunded.')));
      return;
    }

    final reasonCtrl = TextEditingController();
    final confirmed  = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Refund sale', style: AppText.h3),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Sale summary
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Total: ${formatAFN(sale['total'] as int)}',
                    style: AppText.h3.copyWith(color: AppTheme.primary)),
                  const SizedBox(height: 4),
                  Text('${sale['item_count']} item(s)',
                    style: AppText.small),
                  Text('Cashier: ${sale['cashier_name'] ?? 'Unknown'}',
                    style: AppText.small),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('This will restore stock for all refunded items.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecond)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Reason for refund *',
                hintText:  'e.g. Damaged item, wrong product...',
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.warning),
            onPressed: () {
              if (reasonCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Confirm refund'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await SalesService.instance.refundSale(
        sale['id'] as String,
        reason: reasonCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Row(children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 10),
            Text('Refund processed — ${formatAFN(sale['total'] as int)} returned'),
          ]),
          backgroundColor: AppTheme.success,
        ));
        _load();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Refund failed: $e'),
        backgroundColor: AppTheme.danger,
      ));
    }
  }

  // ── Reprint ───────────────────────────────────────────────────────────────

  Future<void> _reprintReceipt(String saleId) async {
    try {
      await ReceiptService.instance.reprintSale(saleId);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Print failed: $e'),
          backgroundColor: AppTheme.danger));
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Sales history'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh'),
            ),
          ),
        ],
      ),
      body: Column(children: [
        // Summary strip
        Container(
          color: AppTheme.surface,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: Row(children: [
            _SummaryTile(label: "Today's revenue",
              value: formatAFN(_todayRevenue), color: AppTheme.primary),
            const SizedBox(width: 32),
            _SummaryTile(label: 'Transactions',
              value: '${_sales.where((s) => s['status'] == 'COMPLETED').length}',
              color: AppTheme.textPrimary),
            const SizedBox(width: 32),
            _SummaryTile(label: 'Refunds',
              value: '${_sales.where((s) => s['status'] == 'REFUNDED').length}',
              color: AppTheme.warning),
            const Spacer(),
            _FilterTab('All',       'all',       _filter, (v) => setState(() => _filter = v)),
            _FilterTab('Completed', 'completed', _filter, (v) => setState(() => _filter = v)),
            _FilterTab('Refunded',  'refunded',  _filter, (v) => setState(() => _filter = v)),
          ]),
        ),
        const Divider(height: 1),

        // Sales table
        Expanded(
          child: _loading
            ? const Center(child: CircularProgressIndicator())
            : filtered.isEmpty
              ? Center(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.receipt_long_outlined, size: 64, color: AppTheme.border),
                    const SizedBox(height: 12),
                    Text(_filter == 'all' ? 'No sales yet today'
                      : 'No $_filter sales today',
                      style: const TextStyle(color: AppTheme.textSecond)),
                  ],
                ))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Card(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Table(
                        columnWidths: const {
                          0: FixedColumnWidth(110), // Receipt
                          1: FixedColumnWidth(110), // Time
                          2: FlexColumnWidth(2),    // Cashier
                          3: FlexColumnWidth(2),    // Customer
                          4: FixedColumnWidth(55),  // Items
                          5: FixedColumnWidth(115), // Total
                          6: FixedColumnWidth(90),  // Status
                          7: FixedColumnWidth(100), // Actions
                        },
                        children: [
                          TableRow(
                            decoration: const BoxDecoration(color: AppTheme.background),
                            children: [
                              'Receipt #', 'Time', 'Cashier', 'Customer',
                              'Items', 'Total', 'Status', '',
                            ].map((h) => Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              child: Text(h, style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w600,
                                color: AppTheme.textSecond, letterSpacing: 0.4)),
                            )).toList(),
                          ),
                          ...filtered.map((sale) {
                            final time = DateTime.fromMillisecondsSinceEpoch(
                              sale['created_at'] as int);
                            final isRefund    = sale['status'] == 'REFUNDED';
                            final canRefund   = !isRefund;

                            return TableRow(
                              decoration: BoxDecoration(
                                color: isRefund
                                  ? AppTheme.warning.withOpacity(0.03)
                                  : AppTheme.surface,
                                border: const Border(
                                  bottom: BorderSide(color: AppTheme.border)),
                              ),
                              children: [
                                // Receipt #
                                _TableCell(child: FutureBuilder<String>(
                                  future: _getReceiptNumber(sale['id'] as String),
                                  builder: (_, snap) => Text(snap.data ?? '—',
                                    style: AppText.mono.copyWith(fontSize: 11)),
                                )),
                                // Time
                                _TableCell(child: Text(
                                  '${time.hour.toString().padLeft(2,'0')}:'
                                  '${time.minute.toString().padLeft(2,'0')}:'
                                  '${time.second.toString().padLeft(2,'0')}',
                                  style: AppText.small)),
                                // Cashier
                                _TableCell(child: Text(
                                  sale['cashier_name'] as String? ?? '—',
                                  style: AppText.body)),
                                // Customer
                                _TableCell(child: Text(
                                  sale['customer_name'] as String? ?? 'Walk-in',
                                  style: AppText.small.copyWith(
                                    color: sale['customer_name'] != null
                                      ? AppTheme.textPrimary
                                      : AppTheme.textSecond))),
                                // Item count
                                _TableCell(center: true, child: Text(
                                  '${sale['item_count']}', style: AppText.body)),
                                // Total
                                _TableCell(child: Text(
                                  formatAFN(sale['total'] as int),
                                  style: AppText.body.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: isRefund
                                      ? AppTheme.textSecond : AppTheme.primary))),
                                // Status
                                _TableCell(child: _StatusBadge(
                                  status:     sale['status'] as String,
                                  syncStatus: sale['sync_status'] as String,
                                )),
                                // Actions
                                _TableCell(child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Refund button — only for completed sales
                                    if (canRefund)
                                      Tooltip(
                                        message: 'Refund this sale',
                                        child: IconButton(
                                          icon: const Icon(Icons.undo, size: 17),
                                          color: AppTheme.warning,
                                          onPressed: () => _refundSale(sale),
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 32, minHeight: 32),
                                        ),
                                      ),
                                    // Reprint
                                    Tooltip(
                                      message: 'Reprint receipt',
                                      child: IconButton(
                                        icon: const Icon(Icons.print_outlined, size: 17),
                                        color: AppTheme.textSecond,
                                        onPressed: () => _reprintReceipt(
                                          sale['id'] as String),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 32, minHeight: 32),
                                      ),
                                    ),
                                  ],
                                )),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }

  Future<String> _getReceiptNumber(String saleId) async {
    final db  = LocalDatabase.instance;
    final row = await db.query('config',
      where: 'key = ?', whereArgs: ['receipt_num_$saleId']);
    return row.isEmpty ? '—' : row.first['value'] as String;
  }
}

// ── Widgets ───────────────────────────────────────────────────────────────────

class _SummaryTile extends StatelessWidget {
  final String label, value;
  final Color color;
  const _SummaryTile({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
      Text(label, style: AppText.small),
    ],
  );
}

class _FilterTab extends StatelessWidget {
  final String label, value, current;
  final void Function(String) onTap;
  const _FilterTab(this.label, this.value, this.current, this.onTap);

  @override
  Widget build(BuildContext context) {
    final active = current == value;
    return GestureDetector(
      onTap: () => onTap(value),
      child: Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? AppTheme.primary : AppTheme.border),
        ),
        child: Text(label, style: TextStyle(
          fontSize: 12, fontWeight: FontWeight.w600,
          color: active ? Colors.white : AppTheme.textSecond)),
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  final Widget child;
  final bool center;
  const _TableCell({required this.child, this.center = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    child: center ? Center(child: child)
      : Align(alignment: Alignment.centerLeft, child: child),
  );
}

class _StatusBadge extends StatelessWidget {
  final String status, syncStatus;
  const _StatusBadge({required this.status, required this.syncStatus});

  @override
  Widget build(BuildContext context) {
    final isRefund = status == 'REFUNDED';
    final color    = isRefund ? AppTheme.warning : AppTheme.success;
    final label    = isRefund ? 'Refunded' : 'Completed';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label, style: TextStyle(
          fontSize: 11, color: color, fontWeight: FontWeight.w600)),
      ),
      if (syncStatus == 'pending') ...[
        const SizedBox(width: 4),
        Tooltip(
          message: 'Not yet synced',
          child: Icon(Icons.cloud_upload_outlined, size: 13, color: AppTheme.warning)),
      ],
    ]);
  }
}
