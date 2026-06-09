import 'package:flutter/material.dart';

import 'shared/theme/app_theme.dart';
import 'features/sales/screens/pin_login_screen.dart';
import 'features/dashboard/screens/dashboard_screen.dart';
import 'features/sales/screens/checkout_screen.dart';
import 'features/inventory/screens/inventory_screen.dart';
import 'features/customers/screens/customers_screen.dart';
import 'features/sales/screens/sales_history_screen.dart';
import 'features/reports/screens/reports_screen.dart';
import 'features/sales/screens/change_pin_screen.dart';

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool managerOnly;
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.managerOnly = false,
  });
}

const _navItems = [
  _NavItem(icon: Icons.dashboard_outlined,    activeIcon: Icons.dashboard,     label: 'Dashboard',     managerOnly: true),
  _NavItem(icon: Icons.point_of_sale_outlined, activeIcon: Icons.point_of_sale, label: 'Checkout'),
  _NavItem(icon: Icons.inventory_2_outlined,   activeIcon: Icons.inventory_2,   label: 'Inventory',     managerOnly: true),
  _NavItem(icon: Icons.people_outline,         activeIcon: Icons.people,         label: 'Customers'),
  _NavItem(icon: Icons.receipt_long_outlined,  activeIcon: Icons.receipt_long,  label: 'Sales history', managerOnly: true),
  _NavItem(icon: Icons.bar_chart_outlined,     activeIcon: Icons.bar_chart,     label: 'Reports',       managerOnly: true),
];

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 1;

  List<_NavItem> get _visibleItems => SessionState.isManager
      ? _navItems
      : _navItems.where((i) => !i.managerOnly).toList();

  Widget _buildPage(int index) {
    final label = _visibleItems[index].label;
    return switch (label) {
      'Dashboard'     => const DashboardScreen(),
      'Checkout'      => const CheckoutScreen(),
      'Inventory'     => const InventoryScreen(),
      'Customers'     => const CustomersScreen(),
      'Sales history' => const SalesHistoryScreen(),
      'Reports'       => const ReportsScreen(),
      _               => const CheckoutScreen(),
    };
  }

  @override
  void initState() {
    super.initState();
    if (!SessionState.isManager) _currentIndex = 0;
  }

  @override
  Widget build(BuildContext context) {
    final items     = _visibleItems;
    final safeIndex = _currentIndex.clamp(0, items.length - 1);

    return Scaffold(
      body: Row(
        children: [
          // ── Sidebar ──────────────────────────────────────────────────────
          NavigationRail(
            backgroundColor:            const Color(0xFF1E1D4C),
            selectedIndex:              safeIndex,
            onDestinationSelected:      (i) => setState(() => _currentIndex = i),
            labelType:                  NavigationRailLabelType.all,
            minWidth:                   80,
            selectedIconTheme:          const IconThemeData(color: Colors.white, size: 24),
            unselectedIconTheme:        const IconThemeData(color: Color(0xFF8093F8), size: 22),
            selectedLabelTextStyle:     const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
            unselectedLabelTextStyle:   const TextStyle(color: Color(0xFF8093F8), fontSize: 11),
            // leading: logo
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.point_of_sale, color: Colors.white, size: 24),
              ),
            ),
            // trailing: user avatar + lock button
            // Must be a plain Widget, NOT Expanded — NavigationRail sizes it automatically
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: '${SessionState.userName} (${SessionState.userRole})',
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppTheme.primary,
                    child: Text(
                      SessionState.userName.isNotEmpty
                          ? SessionState.userName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                IconButton(
                  icon: const Icon(Icons.pin_outlined, color: Color(0xFF8093F8), size: 20),
                  tooltip: 'Change PIN',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ChangePinScreen()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.lock_outline, color: Color(0xFF8093F8), size: 20),
                  tooltip: 'Lock screen',
                  onPressed: () {
                    SessionState.clear();
                    Navigator.of(context).pushReplacementNamed('/login');
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
            destinations: items.map((item) => NavigationRailDestination(
              icon:         Icon(item.icon),
              selectedIcon: Icon(item.activeIcon),
              label:        Text(item.label),
              padding:      const EdgeInsets.symmetric(vertical: 4),
            )).toList(),
          ),

          const VerticalDivider(width: 1, thickness: 1, color: Color(0xFF303281)),

          Expanded(child: _buildPage(safeIndex)),
        ],
      ),
    );
  }
}
