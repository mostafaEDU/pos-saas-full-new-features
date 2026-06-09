import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'receipt_model.dart';

/// Builds a receipt PDF sized for an 80mm thermal printer roll.
///
/// 80mm paper → usable width ≈ 72mm (after margins).
/// Height is dynamic — grows with the number of items.
/// The same PDF renders fine on a regular A4 printer too
/// (printing package handles scaling).

class ReceiptPdfBuilder {
  ReceiptPdfBuilder._();

  // 80mm thermal roll — standard width, dynamic height
  static const _pageWidth  = 80.0 * PdfPageFormat.mm;

  // Colours
  static const _black  = PdfColors.black;
  static const _grey   = PdfColor(0.420, 0.447, 0.502);
  static const _light  = PdfColor(0.953, 0.957, 0.965);
  static const _white  = PdfColors.white;

  // Font sizes (pt) — thermal printers render small text sharply
  static const _sizeTitle   = 13.0;
  static const _sizeMeta    = 8.0;
  static const _sizeBody    = 9.0;
  static const _sizeTotal   = 11.0;
  static const _sizeGrand   = 14.0;

  static Future<pw.Document> build(ReceiptData data) async {
    final doc = pw.Document(
      title:   data.receiptNumber,
      creator: 'POS SaaS',
    );

    // Calculate dynamic page height based on item count
    // Base: ~120mm for header + totals + footer
    // Each item row: ~10mm
    final itemHeight   = data.items.length * 10.0 * PdfPageFormat.mm;
    final pageHeight   = 120.0 * PdfPageFormat.mm + itemHeight;

    final format = PdfPageFormat(
      _pageWidth,
      pageHeight,
      marginAll: 4.0 * PdfPageFormat.mm,
    );

    doc.addPage(pw.Page(
      pageFormat: format,
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _buildHeader(data),
          _buildDivider(),
          _buildMeta(data),
          _buildDivider(),
          _buildItemsHeader(),
          ...data.items.map(_buildItemRow),
          _buildDivider(),
          _buildTotals(data),
          _buildDivider(),
          if (data.amountTendered != null) ...[
            _buildPaymentRow('Tendered', data.amountTendered!),
            _buildPaymentRow('Change',   data.changeGiven ?? 0),
            _buildDivider(),
          ],
          pw.SizedBox(height: 6),
          _buildFooter(data),
        ],
      ),
    ));

    return doc;
  }

  // ── Sections ──────────────────────────────────────────────────────────────

  static pw.Widget _buildHeader(ReceiptData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(height: 4),
        pw.Text(
          data.businessName,
          style: pw.TextStyle(
            fontSize: _sizeTitle,
            fontWeight: pw.FontWeight.bold,
          ),
          textAlign: pw.TextAlign.center,
        ),
        if (data.businessAddress != null) ...[
          pw.SizedBox(height: 2),
          pw.Text(
            data.businessAddress!,
            style: const pw.TextStyle(fontSize: _sizeMeta, color: _grey),
            textAlign: pw.TextAlign.center,
          ),
        ],
        if (data.businessPhone != null) ...[
          pw.SizedBox(height: 1),
          pw.Text(
            data.businessPhone!,
            style: const pw.TextStyle(fontSize: _sizeMeta, color: _grey),
            textAlign: pw.TextAlign.center,
          ),
        ],
        pw.SizedBox(height: 4),
      ],
    );
  }

  static pw.Widget _buildMeta(ReceiptData data) {
    final dateStr = _formatDate(data.issuedAt);
    final timeStr = _formatTime(data.issuedAt);

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Column(
        children: [
          _metaRow('Receipt',  data.receiptNumber),
          _metaRow('Date',     dateStr),
          _metaRow('Time',     timeStr),
          _metaRow('Cashier',  data.cashierName),
          _metaRow('Payment',  data.paymentMethod),
        ],
      ),
    );
  }

  static pw.Widget _metaRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
            style: const pw.TextStyle(fontSize: _sizeMeta, color: _grey)),
          pw.Text(value,
            style: pw.TextStyle(
              fontSize: _sizeMeta,
              fontWeight: pw.FontWeight.bold,
            )),
        ],
      ),
    );
  }

  static pw.Widget _buildItemsHeader() {
    return pw.Container(
      color: _light,
      padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      child: pw.Row(
        children: [
          pw.Expanded(
            flex: 5,
            child: pw.Text('ITEM',
              style: pw.TextStyle(
                fontSize: _sizeMeta,
                fontWeight: pw.FontWeight.bold,
                color: _grey,
              )),
          ),
          pw.SizedBox(
            width: 22,
            child: pw.Text('QTY',
              style: pw.TextStyle(
                fontSize: _sizeMeta,
                fontWeight: pw.FontWeight.bold,
                color: _grey,
              ),
              textAlign: pw.TextAlign.center),
          ),
          pw.SizedBox(
            width: 32,
            child: pw.Text('PRICE',
              style: pw.TextStyle(
                fontSize: _sizeMeta,
                fontWeight: pw.FontWeight.bold,
                color: _grey,
              ),
              textAlign: pw.TextAlign.right),
          ),
          pw.SizedBox(
            width: 36,
            child: pw.Text('TOTAL',
              style: pw.TextStyle(
                fontSize: _sizeMeta,
                fontWeight: pw.FontWeight.bold,
                color: _grey,
              ),
              textAlign: pw.TextAlign.right),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildItemRow(ReceiptLineItem item) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 2),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Product name — can wrap to second line
              pw.Expanded(
                flex: 5,
                child: pw.Text(
                  item.name,
                  style: pw.TextStyle(
                    fontSize: _sizeBody,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(
                width: 22,
                child: pw.Text(
                  '${item.quantity}',
                  style: const pw.TextStyle(fontSize: _sizeBody),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(
                width: 32,
                child: pw.Text(
                  _afn(item.unitPrice),
                  style: const pw.TextStyle(fontSize: _sizeBody),
                  textAlign: pw.TextAlign.right,
                ),
              ),
              pw.SizedBox(
                width: 36,
                child: pw.Text(
                  _afn(item.lineTotal),
                  style: pw.TextStyle(
                    fontSize: _sizeBody,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.right,
                ),
              ),
            ],
          ),
          // Show per-item discount if any
          if (item.discount > 0)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1),
              child: pw.Text(
                '  Discount: -${_afn(item.discount * item.quantity)}',
                style: const pw.TextStyle(fontSize: 7.5, color: _grey),
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _buildTotals(ReceiptData data) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Column(
        children: [
          // Subtotal (only shown if there's a discount, otherwise redundant)
          if (data.hasDiscount) ...[
            _totalRow('Subtotal', _afn(data.subtotal), bold: false),
            _totalRow('Discount', '-${_afn(data.discountAmount)}',
              bold: false, color: _grey),
            pw.SizedBox(height: 2),
          ],

          // Grand total — big and prominent
          pw.Container(
            color: _black,
            padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('TOTAL',
                  style: pw.TextStyle(
                    fontSize: _sizeGrand,
                    fontWeight: pw.FontWeight.bold,
                    color: _white,
                  )),
                pw.Text(_afn(data.total),
                  style: pw.TextStyle(
                    fontSize: _sizeGrand,
                    fontWeight: pw.FontWeight.bold,
                    color: _white,
                  )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _totalRow(
    String label,
    String value, {
    bool bold = true,
    PdfColor? color,
  }) {
    final style = pw.TextStyle(
      fontSize: _sizeTotal,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  static pw.Widget _buildPaymentRow(String label, int amount) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
            style: const pw.TextStyle(fontSize: _sizeBody, color: _grey)),
          pw.Text(_afn(amount),
            style: pw.TextStyle(
              fontSize: _sizeBody,
              fontWeight: pw.FontWeight.bold,
            )),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(ReceiptData data) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          data.footerNote ?? 'Thank you for your business!',
          style: const pw.TextStyle(fontSize: _sizeMeta, color: _grey),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 4),
        // Dashed cut line hint
        pw.Text(
          '- - - - - - - - - - - - - - - - - - -',
          style: const pw.TextStyle(fontSize: 7, color: _grey),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 4),
      ],
    );
  }

  static pw.Widget _buildDivider() {
    return pw.Divider(height: 6, thickness: 0.5, color: _grey);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// AFN whole number formatting: 1000 → ؋ 1,000
  static String _afn(int amount) {
    final s   = amount.toString();
    final buf = StringBuffer('؋ ');
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  static String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/'
      '${dt.month.toString().padLeft(2, '0')}/'
      '${dt.year}';

  static String _formatTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}:'
      '${dt.second.toString().padLeft(2, '0')}';
}
