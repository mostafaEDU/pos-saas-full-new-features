import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';

import '../../../core/auth/secure_storage_service.dart';
import '../../../core/database/local_database.dart';
import '../../sales/screens/pin_login_screen.dart';
import 'receipt_model.dart';
import 'receipt_number_service.dart';
import 'receipt_pdf_builder.dart';
import 'sales_service.dart';

class ReceiptService {
  ReceiptService._();
  static final ReceiptService instance = ReceiptService._();

  /// Print the receipt immediately after a sale completes.
  /// [cartItems]     — the cart that was just sold
  /// [sale]          — the completed Sale returned by SalesService
  /// [amountTendered] — optional: how much cash the customer gave
  Future<void> printAfterSale({
    required Sale sale,
    required List<CartItem> cartItems,
    int? amountTendered,
  }) async {
    final data = await _buildReceiptData(
      sale:            sale,
      cartItems:       cartItems,
      amountTendered:  amountTendered,
    );
    await _print(data);
  }

  /// Reprint any past sale by its ID (from the sales history screen).
  Future<void> reprintSale(String saleId) async {
    final db   = LocalDatabase.instance;
    final rows = await db.query('sales', where: 'id = ?', whereArgs: [saleId]);
    if (rows.isEmpty) return;

    final saleRow = rows.first;
    final itemRows = await db.query(
      'sale_items', where: 'sale_id = ?', whereArgs: [saleId]);

    final lineItems = itemRows.map((i) => ReceiptLineItem(
      name:      i['product_name'] as String,
      quantity:  i['quantity']   as int,
      unitPrice: i['unit_price'] as int,
      discount:  i['discount']   as int,
      lineTotal: i['total']      as int,
    )).toList();

    final businessConfig = await _getBusinessConfig();

    // For reprints we use the original created_at timestamp
    final data = ReceiptData(
      receiptNumber:  await _getOrCreateReceiptNumber(saleId),
      issuedAt:       DateTime.fromMillisecondsSinceEpoch(saleRow['created_at'] as int),
      businessName:   businessConfig['name']!,
      businessAddress: businessConfig['address'],
      businessPhone:  businessConfig['phone'],
      cashierName:    await _resolveUserName(saleRow['user_id'] as String),
      items:          lineItems,
      subtotal:       saleRow['subtotal']     as int,
      discountAmount: saleRow['discount_amt'] as int,
      total:          saleRow['total']        as int,
      paymentMethod:  'Cash',
      footerNote:     businessConfig['receipt_footer'],
    );

    await _print(data);
  }

  /// Show a print preview dialog (useful for manager receipt review).
  Future<void> preview({
    required Sale sale,
    required List<CartItem> cartItems,
  }) async {
    final data = await _buildReceiptData(sale: sale, cartItems: cartItems);
    final doc  = await ReceiptPdfBuilder.build(data);
    final bytes = await doc.save();

    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name:     data.receiptNumber,
      format:   const PdfPageFormat(
        80  * PdfPageFormat.mm,
        200 * PdfPageFormat.mm, // placeholder — actual height is dynamic
        marginAll: 4 * PdfPageFormat.mm,
      ),
    );
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  Future<ReceiptData> _buildReceiptData({
    required Sale sale,
    required List<CartItem> cartItems,
    int? amountTendered,
  }) async {
    final businessConfig = await _getBusinessConfig();
    final receiptNumber  = await ReceiptNumberService.instance.next();

    // Save the receipt number against this sale so reprints use the same number
    await _saveReceiptNumber(sale.id, receiptNumber);

    final lineItems = cartItems.map((item) => ReceiptLineItem(
      name:      item.productName,
      quantity:  item.quantity,
      unitPrice: item.unitPrice,
      discount:  item.discount,
      lineTotal: item.total,
    )).toList();

    final change = amountTendered != null
        ? (amountTendered - sale.total).clamp(0, amountTendered)
        : null;

    return ReceiptData(
      receiptNumber:   receiptNumber,
      issuedAt:        sale.createdAt,
      businessName:    businessConfig['name']!,
      businessAddress: businessConfig['address'],
      businessPhone:   businessConfig['phone'],
      cashierName:     SessionState.userName,
      items:           lineItems,
      subtotal:        sale.subtotal,
      discountAmount:  sale.discountAmt,
      total:           sale.total,
      paymentMethod:   'Cash',
      amountTendered:  amountTendered,
      changeGiven:     change,
      footerNote:      businessConfig['receipt_footer'],
    );
  }

  Future<void> _print(ReceiptData data) async {
    final doc   = await ReceiptPdfBuilder.build(data);
    final bytes = await doc.save();

    // printing package handles printer selection dialog on Windows
    // and direct print on Android
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name:     data.receiptNumber,
      // For thermal printers — 80mm width, dynamic height
      format: const PdfPageFormat(
        80  * PdfPageFormat.mm,
        297 * PdfPageFormat.mm, // A4 height used as max; actual is clipped by content
        marginAll: 4 * PdfPageFormat.mm,
      ),
      usePrinterSettings: true, // lets cashier choose printer on first run
    );
  }

  Future<Map<String, String?>> _getBusinessConfig() async {
    final storage = SecureStorageService.instance;
    final db      = LocalDatabase.instance;

    final name    = await storage.getBusinessName() ?? 'Business';
    final address = await _configVal(db, 'business_address');
    final phone   = await _configVal(db, 'business_phone');
    final footer  = await _configVal(db, 'receipt_footer');

    return {
      'name':           name,
      'address':        address,
      'phone':          phone,
      'receipt_footer': footer,
    };
  }

  Future<String?> _configVal(LocalDatabase db, String key) async {
    final row = await db.query('config', where: 'key = ?', whereArgs: [key]);
    if (row.isEmpty) return null;
    return row.first['value'] as String?;
  }

  Future<String> _resolveUserName(String userId) async {
    final db   = LocalDatabase.instance;
    final rows = await db.query('users', where: 'id = ?', whereArgs: [userId]);
    if (rows.isEmpty) return 'Cashier';
    return rows.first['name'] as String;
  }

  /// Receipt numbers are stored in config keyed by sale ID so reprints
  /// always show the original receipt number, not a new one.
  Future<void> _saveReceiptNumber(String saleId, String receiptNumber) async {
    final db = LocalDatabase.instance;
    await db.insert('config', {
      'key':   'receipt_num_$saleId',
      'value': receiptNumber,
    });
  }

  Future<String> _getOrCreateReceiptNumber(String saleId) async {
    final db  = LocalDatabase.instance;
    final row = await db.query(
      'config', where: 'key = ?', whereArgs: ['receipt_num_$saleId']);
    if (row.isNotEmpty) return row.first['value'] as String;
    // Fallback: generate a new one for very old sales before this feature
    return ReceiptNumberService.instance.next();
  }
}
