import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import '../../../core/display/customer_display_window_service.dart';
import '../../../shared/theme/app_theme.dart';
import '../services/sales_service.dart';

/// The customer-facing display — shown on a second monitor.
/// Opened as a separate window from the checkout screen.
/// Receives updates via a static notifier — no network, no database.

class CustomerDisplayState {
  final List<CartItem> items;
  final int total;
  final int discount;
  final String businessName;
  final bool saleComplete;

  const CustomerDisplayState({
    required this.items,
    required this.total,
    required this.discount,
    required this.businessName,
    this.saleComplete = false,
  });

  static const empty = CustomerDisplayState(
    items: [], total: 0, discount: 0, businessName: 'POS SaaS',
  );
}

/// Notifier that the checkout screen writes to whenever the cart changes.
/// The customer display window listens and rebuilds.
class CustomerDisplayNotifier extends ChangeNotifier {
  CustomerDisplayNotifier._();
  static final CustomerDisplayNotifier instance = CustomerDisplayNotifier._();

  CustomerDisplayState _state = CustomerDisplayState.empty;
  CustomerDisplayState get state => _state;

  void update(CustomerDisplayState newState) {
    _state = newState;
    notifyListeners();
    _broadcast();
  }

  void clear() {
    _state = CustomerDisplayState.empty;
    notifyListeners();
    _broadcast();
  }

  void showComplete(int total) {
    _state = CustomerDisplayState(
      items:        _state.items,
      total:        total,
      discount:     _state.discount,
      businessName: _state.businessName,
      saleComplete: true,
    );
    notifyListeners();
    _broadcast();

    // Auto-clear after 4 seconds
    Future.delayed(const Duration(seconds: 4), () {
      _state = CustomerDisplayState(
        items:        [],
        total:        0,
        discount:     0,
        businessName: _state.businessName,
        saleComplete: false,
      );
      notifyListeners();
      _broadcast();
    });
  }

  void applyRemote(Map<String, dynamic> json) {
    final items = (json['items'] as List<dynamic>? ?? []).map((i) {
      final m = i as Map<String, dynamic>;
      return CartItem(
        productId:   m['productId'] as String,
        productName: m['productName'] as String,
        unitPrice:   m['unitPrice'] as int,
        quantity:    m['quantity'] as int,
        discount:    m['discount'] as int? ?? 0,
      );
    }).toList();

    _state = CustomerDisplayState(
      items:        items,
      total:        json['total'] as int? ?? 0,
      discount:     json['discount'] as int? ?? 0,
      businessName: json['businessName'] as String? ?? 'POS SaaS',
      saleComplete: json['saleComplete'] as bool? ?? false,
    );
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
    'items': _state.items.map((i) => {
      'productId':   i.productId,
      'productName': i.productName,
      'unitPrice':   i.unitPrice,
      'quantity':    i.quantity,
      'discount':    i.discount,
    }).toList(),
    'total':        _state.total,
    'discount':     _state.discount,
    'businessName': _state.businessName,
    'saleComplete': _state.saleComplete,
  };

  void _broadcast() {
    CustomerDisplayWindowService.instance.broadcastState(toJson());
  }
}

class CustomerDisplayScreen extends StatefulWidget {
  const CustomerDisplayScreen({super.key});

  @override
  State<CustomerDisplayScreen> createState() => _CustomerDisplayScreenState();
}

class _CustomerDisplayScreenState extends State<CustomerDisplayScreen> {
  @override
  void initState() {
    super.initState();
    CustomerDisplayNotifier.instance.addListener(_onUpdate);
    DesktopMultiWindow.setMethodHandler((call, fromWindowId) async {
      if (call.method == 'update_display') {
        final raw = call.arguments as String?;
        if (raw != null) {
          CustomerDisplayNotifier.instance.applyRemote(
            jsonDecode(raw) as Map<String, dynamic>,
          );
        }
      }
      return null;
    });
  }

  @override
  void dispose() {
    CustomerDisplayNotifier.instance.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = CustomerDisplayNotifier.instance.state;

    return Scaffold(
      backgroundColor: const Color(0xFF1E1D4C),
      body: state.saleComplete
        ? _buildThankYou(state)
        : state.items.isEmpty
          ? _buildIdle(state.businessName)
          : _buildCart(state),
    );
  }

  // ── Idle screen ────────────────────────────────────────────────────────────

  Widget _buildIdle(String businessName) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100, height: 100,
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Icon(Icons.point_of_sale,
              color: Colors.white, size: 56),
          ),
          const SizedBox(height: 28),
          Text(businessName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            )),
          const SizedBox(height: 10),
          const Text('Welcome',
            style: TextStyle(color: Color(0xFF8093F8), fontSize: 18)),
        ],
      ),
    );
  }

  // ── Active cart ────────────────────────────────────────────────────────────

  Widget _buildCart(CustomerDisplayState state) {
    return Column(children: [
      // Header
      Container(
        color: AppTheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        child: Row(children: [
          const Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 24),
          const SizedBox(width: 12),
          Text('${state.items.length} item${state.items.length == 1 ? '' : 's'}',
            style: const TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
        ]),
      ),

      // Items list
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.all(24),
          itemCount: state.items.length,
          separatorBuilder: (_, __) =>
            const Divider(color: Color(0xFF303281), height: 16),
          itemBuilder: (_, i) {
            final item = state.items[i];
            return Row(children: [
              // Quantity badge
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text('${item.quantity}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16)),
                ),
              ),
              const SizedBox(width: 16),
              // Product name
              Expanded(
                child: Text(item.productName,
                  style: const TextStyle(
                    color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500)),
              ),
              // Line total
              Text(formatAFN(item.total),
                style: const TextStyle(
                  color: Color(0xFF8093F8),
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                )),
            ]);
          },
        ),
      ),

      // Total panel
      Container(
        color: const Color(0xFF111827),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(children: [
          if (state.discount > 0) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Subtotal',
                  style: TextStyle(color: Color(0xFF8093F8), fontSize: 16)),
                Text(formatAFN(state.total + state.discount),
                  style: const TextStyle(color: Color(0xFF8093F8), fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Discount',
                  style: TextStyle(color: Color(0xFF10B981), fontSize: 16)),
                Text('-${formatAFN(state.discount)}',
                  style: const TextStyle(color: Color(0xFF10B981), fontSize: 16)),
              ],
            ),
            const Divider(color: Color(0xFF303281), height: 20),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('TOTAL',
                style: TextStyle(
                  color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              Text(formatAFN(state.total),
                style: const TextStyle(
                  color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900,
                  letterSpacing: -1)),
            ],
          ),
        ]),
      ),
    ]);
  }

  // ── Thank you screen ───────────────────────────────────────────────────────

  Widget _buildThankYou(CustomerDisplayState state) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100, height: 100,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_circle_outline,
              color: Color(0xFF10B981), size: 64),
          ),
          const SizedBox(height: 28),
          Text(formatAFN(state.total),
            style: const TextStyle(
              color: Colors.white, fontSize: 52,
              fontWeight: FontWeight.w900, letterSpacing: -2)),
          const SizedBox(height: 12),
          const Text('Thank you for your purchase!',
            style: TextStyle(
              color: Color(0xFF8093F8), fontSize: 22, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
