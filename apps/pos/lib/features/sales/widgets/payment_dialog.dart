import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/theme/app_theme.dart';
import '../services/sales_service.dart';

/// Full payment dialog shown when the cashier taps "Pay".
/// Handles:
///   - Cash tendered entry (optional but recommended)
///   - Change calculation displayed in real-time
///   - Receipt print / skip choice after payment confirmation
class PaymentDialog extends StatefulWidget {
  final int total;
  final List<CartItem> cartItems;

  const PaymentDialog({
    super.key,
    required this.total,
    required this.cartItems,
  });

  /// Returns true if the sale should be completed (user confirmed).
  static Future<PaymentResult?> show(
    BuildContext context, {
    required int total,
    required List<CartItem> cartItems,
  }) {
    return showDialog<PaymentResult>(
      context:   context,
      barrierDismissible: false,
      builder:   (_) => PaymentDialog(total: total, cartItems: cartItems),
    );
  }

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class PaymentResult {
  final bool confirmed;
  final int? amountTendered;
  final bool printReceipt;

  const PaymentResult({
    required this.confirmed,
    this.amountTendered,
    required this.printReceipt,
  });
}

class _PaymentDialogState extends State<PaymentDialog> {
  final _tenderedCtrl = TextEditingController();
  final _focusNode    = FocusNode();
  int? _tendered;
  bool _printReceipt = true;   // default: always print

  int get _change => _tendered != null
      ? (_tendered! - widget.total).clamp(0, _tendered!)
      : 0;

  bool get _exact     => _tendered == widget.total;
  bool get _sufficient => _tendered == null || _tendered! >= widget.total;

  @override
  void initState() {
    super.initState();
    _tenderedCtrl.addListener(() {
      final val = int.tryParse(_tenderedCtrl.text.replaceAll(',', ''));
      setState(() => _tendered = val);
    });
    // Auto-focus tendered field so cashier can type immediately
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _focusNode.requestFocus(),
    );
  }

  @override
  void dispose() {
    _tenderedCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!_sufficient) return;
    Navigator.pop(context, PaymentResult(
      confirmed:      true,
      amountTendered: _tendered,
      printReceipt:   _printReceipt,
    ));
  }

  void _cancel() {
    Navigator.pop(context, const PaymentResult(
      confirmed:    false,
      printReceipt: false,
    ));
  }

  // Quick-tender buttons: exact amount + common denominations above total
  List<int> get _quickAmounts {
    final denominations = [50, 100, 200, 500, 1000];
    final quick = <int>[];
    for (final d in denominations) {
      // Find smallest multiple of d that covers the total
      final multiple = ((widget.total / d).ceil()) * d;
      if (!quick.contains(multiple)) quick.add(multiple);
      if (quick.length >= 4) break;
    }
    // Always include exact at front
    return [widget.total, ...quick.where((a) => a != widget.total)].take(5).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [

              // ── Header ────────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: AppTheme.success.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.payments_outlined,
                      color: AppTheme.success, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('Payment — Cash',
                      style: AppText.h3),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _cancel,
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Total ─────────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Amount due',
                      style: TextStyle(fontSize: 13, color: AppTheme.textSecond)),
                    Text(
                      formatAFN(widget.total),
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Cash tendered field ───────────────────────────────────
              const Text('Cash received (optional)',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecond)),
              const SizedBox(height: 6),
              TextField(
                controller:   _tenderedCtrl,
                focusNode:    _focusNode,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  prefixText:  '؋  ',
                  prefixStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecond,
                  ),
                  hintText:    'Enter amount...',
                  errorText:   !_sufficient && _tendered != null
                      ? 'Amount is less than total'
                      : null,
                ),
                onSubmitted: (_) => _confirm(),
              ),
              const SizedBox(height: 10),

              // ── Quick tender buttons ──────────────────────────────────
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _quickAmounts.map((amount) {
                  final isExact    = amount == widget.total;
                  final isSelected = _tendered == amount;
                  return InkWell(
                    onTap: () {
                      _tenderedCtrl.text = amount.toString();
                      setState(() => _tendered = amount);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primary.withOpacity(0.12)
                            : isExact
                                ? AppTheme.success.withOpacity(0.08)
                                : AppTheme.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primary
                              : isExact
                                  ? AppTheme.success
                                  : AppTheme.border,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        isExact ? '${formatAFN(amount)} (exact)' : formatAFN(amount),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? AppTheme.primary
                              : isExact
                                  ? AppTheme.success
                                  : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              // ── Change display ────────────────────────────────────────
              if (_tendered != null && _sufficient && !_exact) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.success.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.success.withOpacity(0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Change to give',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.success,
                        )),
                      Text(
                        formatAFN(_change),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 14),

              // ── Print receipt toggle ──────────────────────────────────
              Row(
                children: [
                  Switch(
                    value:    _printReceipt,
                    onChanged: (v) => setState(() => _printReceipt = v),
                    activeColor: AppTheme.primary,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Print receipt',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          )),
                        Text('80mm thermal or any printer',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecond,
                          )),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // ── Action buttons ────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _cancel,
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _sufficient ? _confirm : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.success,
                        minimumSize: const Size(0, 52),
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 20),
                      label: Text(
                        _exact || _tendered == null
                            ? 'Confirm payment'
                            : 'Confirm  •  Change ${formatAFN(_change)}',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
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
