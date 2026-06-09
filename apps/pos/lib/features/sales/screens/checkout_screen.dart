import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/display/customer_display_window_service.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/product_thumbnail.dart';
import '../../../core/auth/secure_storage_service.dart';
import '../services/sales_service.dart';
import '../services/receipt_service.dart';
import '../widgets/payment_dialog.dart';
import '../../inventory/services/inventory_service.dart';
import '../../customers/services/customers_service.dart';
import 'pin_login_screen.dart';
import 'customer_display_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final List<CartItem> _cart = [];
  final _searchCtrl   = TextEditingController();
  final _searchFocus  = FocusNode();
  List<Product> _searchResults = [];
  bool _searching = false;
  Timer? _searchDebounce;
  DateTime? _lastKeyTime;

  bool get _dualDisplaySupported =>
      CustomerDisplayWindowService.instance.isSupported;

  // Customer selection — null means walk-in
  Customer? _selectedCustomer;

  // Order-level discount in AFN
  int _orderDiscount = 0;

  int get _subtotal     => _cart.fold(0, (s, i) => s + (i.unitPrice * i.quantity));
  int get _itemDiscounts => _cart.fold(0, (s, i) => s + (i.discount * i.quantity));
  int get _total        => (_subtotal - _itemDiscounts - _orderDiscount).clamp(0, 999999999);

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ── Product search ────────────────────────────────────────────────────────

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 200), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    setState(() => _searching = true);
    final results = await InventoryService.instance.searchProducts(q);
    if (!mounted) return;
    setState(() { _searchResults = results; _searching = false; });
  }

  /// Handle USB barcode scanner (rapid digits + Enter) or manual Enter.
  Future<void> _submitSearch() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;

    final byBarcode = await InventoryService.instance.getByBarcode(q);
    if (byBarcode != null) {
      _addToCart(byBarcode);
      return;
    }

    final results = await InventoryService.instance.searchProducts(q);
    if (!mounted) return;

    if (results.length == 1) {
      _addToCart(results.first);
      return;
    }

    setState(() { _searchResults = results; _searching = false; });
    if (results.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('No product found for "$q"'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  KeyEventResult _handleSearchKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final now = DateTime.now();
    final isRapid = _lastKeyTime != null &&
        now.difference(_lastKeyTime!).inMilliseconds < 50;
    _lastKeyTime = now;

    if (event.logicalKey == LogicalKeyboardKey.enter) {
      _submitSearch();
      return KeyEventResult.handled;
    }

    // Scanner wedges type digits very fast — defer search until Enter.
    if (isRapid && event.character != null &&
        RegExp(r'[0-9]').hasMatch(event.character!)) {
      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  void _addToCart(Product product) {
    setState(() {
      final existing = _cart.indexWhere((i) => i.productId == product.id);
      if (existing >= 0) {
        _cart[existing].quantity++;
      } else {
        _cart.add(CartItem(
          productId:   product.id,
          productName: product.name,
          unitPrice:   product.shelfPrice,
          quantity:    1,
        ));
      }
      _searchCtrl.clear();
      _searchResults = [];
      _searchFocus.requestFocus();
    });
    _updateDisplay();
  }

  void _removeFromCart(int index) {
    setState(() => _cart.removeAt(index));
    _updateDisplay();
  }

  void _changeQty(int index, int delta) {
    setState(() {
      _cart[index].quantity += delta;
      if (_cart[index].quantity <= 0) _cart.removeAt(index);
    });
    _updateDisplay();
  }

  // ── Customer picker ───────────────────────────────────────────────────────

  Future<void> _pickCustomer() async {
    final result = await showDialog<Customer?>(
      context: context,
      builder: (_) => const _CustomerPickerDialog(),
    );
    // result == null means dialog was dismissed without choice
    // result == _walkIn sentinel means explicit walk-in selection
    if (result == _CustomerPickerDialog.walkIn) {
      setState(() => _selectedCustomer = null);
    } else if (result != null) {
      setState(() => _selectedCustomer = result);
    }
  }

  // ── Discount ──────────────────────────────────────────────────────────────

  Future<void> _setDiscount() async {
    final ctrl = TextEditingController(
      text: _orderDiscount > 0 ? _orderDiscount.toString() : '');
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Order discount', style: AppText.h3),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Discount amount (AFN)',
            prefixText: '؋  ',
          ),
          onSubmitted: (_) => Navigator.pop(ctx, int.tryParse(ctrl.text) ?? 0),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 0),
            child: const Text('Remove discount',
              style: TextStyle(color: AppTheme.danger)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim()) ?? 0),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (result != null) setState(() => _orderDiscount = result.clamp(0, _subtotal));
  }

  // ── Complete sale ─────────────────────────────────────────────────────────

  Future<void> _completeSale() async {
    if (_cart.isEmpty) return;
    if (SessionState.userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Session expired. Please lock and log in again.')));
      return;
    }

    final result = await PaymentDialog.show(
      context,
      total:     _total,
      cartItems: List.from(_cart),
    );
    if (result == null || !result.confirmed) return;

    try {
      final sale = await SalesService.instance.completeSale(
        items:         _cart,
        userId:        SessionState.userId,
        customerId:    _selectedCustomer?.id,
        orderDiscount: _orderDiscount,
      );

      if (result.printReceipt && mounted) {
        await ReceiptService.instance.printAfterSale(
          sale:           sale,
          cartItems:      List.from(_cart),
          amountTendered: result.amountTendered,
        );
      }

      if (mounted) {
        CustomerDisplayNotifier.instance.showComplete(sale.total);
        _showSaleSuccess(sale.total);
        setState(() {
          _cart.clear();
          _orderDiscount    = 0;
          _selectedCustomer = null;
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sale failed: $e'), backgroundColor: AppTheme.danger));
    }
  }

  void _showSaleSuccess(int total) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.check_circle, color: Colors.white),
        const SizedBox(width: 10),
        Text('Sale completed — ${formatAFN(total)}'),
      ]),
      backgroundColor: AppTheme.success,
      duration: const Duration(seconds: 2),
    ));
  }

  Future<void> _holdOrder() async {
    if (_cart.isEmpty) return;
    await SalesService.instance.holdOrder(_cart, customerId: _selectedCustomer?.id);
    if (mounted) {
      setState(() { _cart.clear(); _orderDiscount = 0; _selectedCustomer = null; });
      CustomerDisplayNotifier.instance.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order held'), duration: Duration(seconds: 1)));
    }
  }

  /// Push current cart state to the customer display window.
  void _updateDisplay() {
    final storage = SecureStorageService.instance;
    storage.getBusinessName().then((name) {
      CustomerDisplayNotifier.instance.update(CustomerDisplayState(
        items:        List.from(_cart),
        total:        _total,
        discount:     _orderDiscount + _itemDiscounts,
        businessName: name ?? 'POS SaaS',
      ));
    });
  }

  Future<void> _openCustomerDisplay() async {
    if (_dualDisplaySupported) {
      await CustomerDisplayWindowService.instance.ensureOpen();
      _updateDisplay();
    } else if (Platform.isAndroid || Platform.isIOS) {
      // Tablets use a single screen — no separate customer monitor.
      return;
    } else if (mounted) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const CustomerDisplayScreen(),
        fullscreenDialog: true,
      ));
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchFocus.requestFocus();
      if (_dualDisplaySupported) {
        CustomerDisplayWindowService.instance.ensureOpen();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Row(children: [
        // ── Left — product search area ────────────────────────────────────
        Expanded(
          flex: 5,
          child: Column(children: [
            // Top bar
            Container(
              color: AppTheme.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.point_of_sale, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(SessionState.userName, style: AppText.h3)),
                // Barcode / product search
                SizedBox(
                  width: 320,
                  child: Focus(
                    autofocus: true,
                    onKeyEvent: _handleSearchKey,
                    child: TextField(
                      controller:  _searchCtrl,
                      focusNode:   _searchFocus,
                      decoration: const InputDecoration(
                        hintText:   'Search product or scan barcode...',
                        prefixIcon: Icon(Icons.search, size: 20),
                        isDense:    true,
                      ),
                    ),
                  ),
                ),
                if (_dualDisplaySupported) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Open customer display on second monitor',
                    child: IconButton(
                      icon: const Icon(Icons.tv_outlined, size: 20),
                      onPressed: _openCustomerDisplay,
                    ),
                  ),
                ],
                IconButton(
                  icon: const Icon(Icons.logout, size: 20),
                  tooltip: 'Lock screen',
                  onPressed: () {
                    SessionState.clear();
                    Navigator.of(context).pushReplacementNamed('/login');
                  },
                ),
              ]),
            ),
            const Divider(height: 1),

            // Product grid or empty state
            Expanded(
              child: _searching
                ? const Center(child: CircularProgressIndicator())
                : _searchResults.isNotEmpty
                  ? _ProductGrid(products: _searchResults, onTap: _addToCart)
                  : const Center(child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search, size: 64, color: AppTheme.border),
                        SizedBox(height: 12),
                        Text('Search or scan a product to begin',
                          style: TextStyle(color: AppTheme.textSecond)),
                      ],
                    )),
            ),
          ]),
        ),

        // ── Right — cart ──────────────────────────────────────────────────
        Container(
          width: 400,
          decoration: const BoxDecoration(
            color: AppTheme.surface,
            border: Border(left: BorderSide(color: AppTheme.border)),
          ),
          child: Column(children: [

            // Cart header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.border))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Cart (${_cart.length})', style: AppText.h3),
                  if (_cart.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() {
                        _cart.clear(); _orderDiscount = 0; _selectedCustomer = null;
                      }),
                      child: const Text('Clear',
                        style: TextStyle(color: AppTheme.danger)),
                    ),
                ],
              ),
            ),

            // ── Customer selector ─────────────────────────────────────────
            InkWell(
              onTap: _pickCustomer,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.border))),
                child: Row(children: [
                  Icon(
                    _selectedCustomer != null
                      ? Icons.person : Icons.person_outline,
                    size: 18,
                    color: _selectedCustomer != null
                      ? AppTheme.primary : AppTheme.textSecond,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _selectedCustomer?.name ?? 'Walk-in customer  (tap to select)',
                      style: TextStyle(
                        fontSize: 13,
                        color: _selectedCustomer != null
                          ? AppTheme.textPrimary : AppTheme.textSecond,
                        fontWeight: _selectedCustomer != null
                          ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 16, color: AppTheme.textSecond),
                ]),
              ),
            ),

            // Cart items
            Expanded(
              child: _cart.isEmpty
                ? const Center(child: Text('Cart is empty',
                    style: TextStyle(color: AppTheme.textSecond)))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _cart.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _CartItemTile(
                      item: _cart[i],
                      onRemove: () => _removeFromCart(i),
                      onQtyChange: (d) => _changeQty(i, d),
                    ),
                  ),
            ),

            // Totals + actions
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppTheme.border))),
              child: Column(children: [
                _TotalRow('Subtotal', _subtotal),
                if (_itemDiscounts > 0)
                  _TotalRow('Item discounts', -_itemDiscounts, color: AppTheme.success),

                // Order discount row — tappable to set discount
                InkWell(
                  onTap: _cart.isNotEmpty ? _setDiscount : null,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(children: [
                          const Text('Order discount',
                            style: TextStyle(fontSize: 14, color: AppTheme.textPrimary)),
                          const SizedBox(width: 6),
                          Icon(Icons.edit_outlined,
                            size: 13,
                            color: _cart.isNotEmpty
                              ? AppTheme.primary : AppTheme.border),
                        ]),
                        Text(
                          _orderDiscount > 0
                            ? '-${formatAFN(_orderDiscount)}' : 'tap to set',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: _orderDiscount > 0
                              ? AppTheme.success : AppTheme.textSecond,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const Divider(height: 20),
                _TotalRow('Total', _total, large: true),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _cart.isEmpty ? null : _holdOrder,
                      icon: const Icon(Icons.pause_circle_outline, size: 18),
                      label: const Text('Hold'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _cart.isEmpty ? null : _completeSale,
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: Text('Pay ${_cart.isEmpty ? '' : formatAFN(_total)}'),
                    ),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ── Customer picker dialog ────────────────────────────────────────────────────

class _CustomerPickerDialog extends StatefulWidget {
  // Sentinel value returned when user picks "Walk-in"
  static final Customer walkIn = Customer(
    id: '__walkin__', businessId: '', name: 'Walk-in', isActive: true);

  const _CustomerPickerDialog();

  @override
  State<_CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends State<_CustomerPickerDialog> {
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
    final list = await CustomersService.instance.getAll(search: search);
    if (!mounted) return;
    setState(() { _customers = list; _loading = false; });
  }

  Future<void> _search() async => _load(search: _searchCtrl.text.trim());

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Column(children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Select customer', style: AppText.h3),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Walk-in button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, _CustomerPickerDialog.walkIn),
              icon: const Icon(Icons.person_outline, size: 18),
              label: const Text('Walk-in customer (no account)'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44)),
            ),
          ),

          const Divider(height: 1),

          // Search
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search by name or phone...',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
              ),
            ),
          ),

          // List
          Expanded(
            child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _customers.isEmpty
                ? const Center(child: Text('No customers found',
                    style: TextStyle(color: AppTheme.textSecond)))
                : ListView.builder(
                    itemCount: _customers.length,
                    itemBuilder: (_, i) {
                      final c = _customers[i];
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 18,
                          backgroundColor: AppTheme.primary.withOpacity(0.1),
                          child: Text(c.name[0].toUpperCase(),
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.w700)),
                        ),
                        title: Text(c.name, style: AppText.body),
                        subtitle: c.phone != null
                          ? Text(c.phone!, style: AppText.small) : null,
                        trailing: c.debtBalance > 0
                          ? Text('Owes ${formatAFN(c.debtBalance)}',
                              style: const TextStyle(
                                fontSize: 12, color: AppTheme.danger,
                                fontWeight: FontWeight.w600))
                          : null,
                        onTap: () => Navigator.pop(context, c),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ── Product grid ──────────────────────────────────────────────────────────────

class _ProductGrid extends StatelessWidget {
  final List<Product> products;
  final void Function(Product) onTap;
  const _ProductGrid({required this.products, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200, childAspectRatio: 1.15,
        crossAxisSpacing: 10, mainAxisSpacing: 10,
      ),
      itemCount: products.length,
      itemBuilder: (_, i) {
        final p = products[i];
        return Material(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onTap(p),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: p.isOutOfStock
                  ? AppTheme.danger.withOpacity(0.4)
                  : p.isLowStock ? AppTheme.warning.withOpacity(0.4)
                  : AppTheme.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(children: [
                    ProductThumbnail(
                      imageLocalPath: p.imageLocalPath,
                      imageUrl:       p.imageUrl,
                      name:           p.name,
                      size:           40,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(p.name,
                        style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                  if (p.barcode != null)
                    Text(p.barcode!,
                      style: AppText.small.copyWith(fontFamily: 'monospace'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(formatAFN(p.shelfPrice),
                      style: AppText.body.copyWith(
                        color: AppTheme.primary, fontWeight: FontWeight.w700)),
                    Text('Stock: ${p.stockQty}',
                      style: AppText.small.copyWith(
                        color: p.isOutOfStock ? AppTheme.danger
                          : p.isLowStock ? AppTheme.warning
                          : AppTheme.textSecond)),
                  ]),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Cart item tile ────────────────────────────────────────────────────────────

class _CartItemTile extends StatelessWidget {
  final CartItem item;
  final VoidCallback onRemove;
  final void Function(int) onQtyChange;
  const _CartItemTile({required this.item, required this.onRemove, required this.onQtyChange});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.productName,
              style: AppText.body.copyWith(fontWeight: FontWeight.w500),
              maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(formatAFN(item.unitPrice), style: AppText.small),
          ]),
        ),
        Row(children: [
          _QtyBtn(Icons.remove, () => onQtyChange(-1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text('${item.quantity}',
              style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
          ),
          _QtyBtn(Icons.add, () => onQtyChange(1)),
        ]),
        const SizedBox(width: 10),
        Text(formatAFN(item.total),
          style: AppText.body.copyWith(fontWeight: FontWeight.w700, color: AppTheme.primary)),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: onRemove,
          child: const Icon(Icons.close, size: 18, color: AppTheme.textSecond)),
      ]),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyBtn(this.icon, this.onTap);

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 28, height: 28,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.border),
      ),
      child: Icon(icon, size: 16, color: AppTheme.textPrimary),
    ),
  );
}

class _TotalRow extends StatelessWidget {
  final String label;
  final int amount;
  final bool large;
  final Color? color;
  const _TotalRow(this.label, this.amount, {this.large = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: large ? AppText.h3 : AppText.body),
          Text(
            amount < 0 ? '-${formatAFN(-amount)}' : formatAFN(amount),
            style: (large ? AppText.h3 : AppText.body).copyWith(
              color: color ?? (large ? AppTheme.primary : AppTheme.textPrimary),
              fontWeight: large ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
