import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../services/customers_service.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _searchCtrl = TextEditingController();
  List<Customer> _customers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_search);
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({String? search}) async {
    setState(() => _loading = true);
    final list = await CustomersService.instance.getAll(search: search);
    if (!mounted) return;
    setState(() { _customers = list; _loading = false; });
  }

  Future<void> _search() async {
    await _load(search: _searchCtrl.text.trim());
  }

  void _showAddCustomer() {
    showDialog(
      context: context,
      builder: (_) => _AddCustomerDialog(onSaved: _load),
    );
  }

  void _showCustomerDetail(Customer customer) {
    showDialog(
      context: context,
      builder: (_) => _CustomerDetailDialog(customer: customer, onUpdated: _load),
    );
  }

  @override
  Widget build(BuildContext context) {
    final withDebt = _customers.where((c) => c.debtBalance > 0).length;
    final totalDebt = _customers.fold<int>(0, (s, c) => s + c.debtBalance);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Customers'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ElevatedButton.icon(
              onPressed: _showAddCustomer,
              icon: const Icon(Icons.person_add_outlined, size: 18),
              label: const Text('Add customer'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Summary bar ────────────────────────────────────────────────
          Container(
            color: AppTheme.surface,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search by name or phone...',
                      prefixIcon: Icon(Icons.search, size: 20),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                _SummaryChip(
                  label: '$withDebt customers with debt',
                  color: withDebt > 0 ? AppTheme.warning : AppTheme.success,
                ),
                const SizedBox(width: 12),
                _SummaryChip(
                  label: 'Total debt: ${formatAFN(totalDebt)}',
                  color: totalDebt > 0 ? AppTheme.danger : AppTheme.success,
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── Customer list ──────────────────────────────────────────────
          Expanded(
            child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _customers.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.people_outline, size: 64, color: AppTheme.border),
                        const SizedBox(height: 12),
                        const Text('No customers yet', style: TextStyle(color: AppTheme.textSecond)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _showAddCustomer,
                          child: const Text('Add first customer'),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: _customers.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _CustomerTile(
                      customer: _customers[i],
                      onTap: () => _showCustomerDetail(_customers[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Customer tile ─────────────────────────────────────────────────────────────

class _CustomerTile extends StatelessWidget {
  final Customer customer;
  final VoidCallback onTap;
  const _CustomerTile({required this.customer, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasDebt = customer.debtBalance > 0;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Avatar
              CircleAvatar(
                radius: 22,
                backgroundColor: AppTheme.primary.withOpacity(0.1),
                child: Text(
                  customer.name[0].toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(customer.name,
                      style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
                    if (customer.phone != null)
                      Text(customer.phone!, style: AppText.small),
                  ],
                ),
              ),
              // Debt badge
              if (hasDebt)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.danger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.danger.withOpacity(0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Owes', style: TextStyle(fontSize: 10, color: AppTheme.danger)),
                      Text(formatAFN(customer.debtBalance),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.danger,
                        )),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.success.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text('Clear',
                    style: TextStyle(fontSize: 12, color: AppTheme.success, fontWeight: FontWeight.w600)),
                ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: AppTheme.textSecond, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Customer detail dialog ────────────────────────────────────────────────────

class _CustomerDetailDialog extends StatefulWidget {
  final Customer customer;
  final VoidCallback onUpdated;
  const _CustomerDetailDialog({required this.customer, required this.onUpdated});

  @override
  State<_CustomerDetailDialog> createState() => _CustomerDetailDialogState();
}

class _CustomerDetailDialogState extends State<_CustomerDetailDialog> {
  List<Map<String, dynamic>> _history = [];
  bool _loadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final h = await CustomersService.instance.getDebtHistory(widget.customer.id);
    setState(() { _history = h; _loadingHistory = false; });
  }

  void _showPayment() {
    showDialog(
      context: context,
      builder: (_) => _RecordPaymentDialog(
        customer: widget.customer,
        onSaved: () {
          widget.onUpdated();
          Navigator.pop(context); // close detail dialog too
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppTheme.primary.withOpacity(0.1),
                    child: Text(c.name[0].toUpperCase(),
                      style: const TextStyle(
                        color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 18)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: AppText.h3),
                        if (c.phone != null) Text(c.phone!, style: AppText.small),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Debt balance
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.debtBalance > 0
                    ? AppTheme.danger.withOpacity(0.06)
                    : AppTheme.success.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: c.debtBalance > 0
                      ? AppTheme.danger.withOpacity(0.2)
                      : AppTheme.success.withOpacity(0.2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Current balance',
                          style: TextStyle(
                            fontSize: 12,
                            color: c.debtBalance > 0 ? AppTheme.danger : AppTheme.success,
                          )),
                        Text(
                          c.debtBalance > 0
                            ? 'Owes ${formatAFN(c.debtBalance)}'
                            : 'No outstanding debt',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: c.debtBalance > 0 ? AppTheme.danger : AppTheme.success,
                          ),
                        ),
                      ],
                    ),
                    if (c.debtBalance > 0)
                      ElevatedButton.icon(
                        onPressed: _showPayment,
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text('Record payment'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Transaction history
              const Text('Transaction history', style: AppText.h3),
              const SizedBox(height: 8),
              Expanded(
                child: _loadingHistory
                  ? const Center(child: CircularProgressIndicator())
                  : _history.isEmpty
                    ? const Center(
                        child: Text('No transactions yet', style: TextStyle(color: AppTheme.textSecond)),
                      )
                    : ListView.builder(
                        itemCount: _history.length,
                        itemBuilder: (_, i) {
                          final item  = _history[i];
                          final isCharge = item['type'] == 'CHARGE';
                          final time = DateTime.fromMillisecondsSinceEpoch(item['created_at'] as int);
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 14,
                              backgroundColor: (isCharge ? AppTheme.danger : AppTheme.success).withOpacity(0.1),
                              child: Icon(
                                isCharge ? Icons.arrow_upward : Icons.arrow_downward,
                                size: 14,
                                color: isCharge ? AppTheme.danger : AppTheme.success,
                              ),
                            ),
                            title: Text(
                              isCharge ? 'Debt added' : 'Payment received',
                              style: AppText.body,
                            ),
                            subtitle: Text(
                              '${time.day}/${time.month}/${time.year} ${time.hour.toString().padLeft(2,'0')}:${time.minute.toString().padLeft(2,'0')}'
                              '${item['note'] != null ? " — ${item['note']}" : ""}',
                              style: AppText.small,
                            ),
                            trailing: Text(
                              '${isCharge ? '+' : '-'} ${formatAFN(item['amount'] as int)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: isCharge ? AppTheme.danger : AppTheme.success,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Add customer dialog ───────────────────────────────────────────────────────

class _AddCustomerDialog extends StatefulWidget {
  final VoidCallback onSaved;
  const _AddCustomerDialog({required this.onSaved});

  @override
  State<_AddCustomerDialog> createState() => _AddCustomerDialogState();
}

class _AddCustomerDialogState extends State<_AddCustomerDialog> {
  final _nameCtrl    = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  final _addressCtrl = TextEditingController();
  bool _saving = false;

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await CustomersService.instance.create(
        name:    _nameCtrl.text.trim(),
        phone:   _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
        address: _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim(),
      );
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: \$e'), backgroundColor: const Color(0xFFEF4444)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Add new customer', style: AppText.h3),
              const SizedBox(height: 20),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Full name *'),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone number'),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _addressCtrl,
                decoration: const InputDecoration(labelText: 'Address'),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Record payment dialog ─────────────────────────────────────────────────────

class _RecordPaymentDialog extends StatefulWidget {
  final Customer customer;
  final VoidCallback onSaved;
  const _RecordPaymentDialog({required this.customer, required this.onSaved});

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  final _amtCtrl  = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _saving    = false;

  Future<void> _save() async {
    final amount = int.tryParse(_amtCtrl.text.trim());
    if (amount == null || amount <= 0) return;
    setState(() => _saving = true);
    try {
      await CustomersService.instance.recordPayment(
        customerId: widget.customer.id,
        amount:     amount,
        note:       _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      );
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: const Color(0xFFEF4444)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Record payment — ${widget.customer.name}', style: AppText.h3),
              const SizedBox(height: 4),
              Text('Outstanding: ${formatAFN(widget.customer.debtBalance)}',
                style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
              const SizedBox(height: 20),
              TextField(
                controller: _amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Amount paid (AFN) *',
                  prefixText: '؋  ',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Confirm'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final Color color;
  const _SummaryChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w500)),
    );
  }
}
