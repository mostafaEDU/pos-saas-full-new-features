/// A self-contained snapshot of a sale for receipt rendering.
/// Decoupled from the Sale model so it can be reconstructed from DB
/// at any time (e.g. reprinting a past receipt).
class ReceiptData {
  final String receiptNumber;   // REC-000001
  final DateTime issuedAt;

  // Business info (from local config)
  final String businessName;
  final String? businessAddress;
  final String? businessPhone;

  // Cashier
  final String cashierName;

  // Items
  final List<ReceiptLineItem> items;

  // Totals — all AFN whole integers
  final int subtotal;
  final int discountAmount;  // 0 if no discount
  final int total;

  // Payment
  final String paymentMethod; // 'CASH'
  final int? amountTendered;  // optional — if cashier enters it
  final int? changeGiven;     // = amountTendered - total

  // Footer
  final String? footerNote;   // e.g. "Thank you for shopping with us!"

  const ReceiptData({
    required this.receiptNumber,
    required this.issuedAt,
    required this.businessName,
    this.businessAddress,
    this.businessPhone,
    required this.cashierName,
    required this.items,
    required this.subtotal,
    required this.discountAmount,
    required this.total,
    required this.paymentMethod,
    this.amountTendered,
    this.changeGiven,
    this.footerNote,
  });

  bool get hasDiscount => discountAmount > 0;
}

class ReceiptLineItem {
  final String name;
  final int quantity;
  final int unitPrice;   // AFN
  final int discount;    // per-item discount in AFN (0 if none)
  final int lineTotal;   // AFN

  const ReceiptLineItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.discount,
    required this.lineTotal,
  });
}
