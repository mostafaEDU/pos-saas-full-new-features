import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/product_thumbnail.dart';
import '../../../features/sales/screens/pin_login_screen.dart';
import '../services/inventory_service.dart';
import '../services/product_image_service.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Inventory'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.textSecond,
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Products'),
            Tab(icon: Icon(Icons.category_outlined),    text: 'Categories'),
            Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Suppliers'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _ProductsTab(),
          _CategoriesTab(),
          _SuppliersTab(),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// PRODUCTS TAB
// ═══════════════════════════════════════════════════════════════════════════

class _ProductsTab extends StatefulWidget {
  const _ProductsTab();

  @override
  State<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<_ProductsTab> {
  final _searchCtrl = TextEditingController();
  List<Product> _products  = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _suppliers  = [];
  String? _selectedCategory;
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

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final cats  = await InventoryService.instance.getCategories();
    final sups  = await InventoryService.instance.getSuppliers();
    final prods = await InventoryService.instance.getAllProducts(
        categoryId: _selectedCategory);
    if (!mounted) return;
    setState(() {
      _categories = cats;
      _suppliers  = sups;
      _products   = prods;
      _loading    = false;
    });
  }

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) { _load(); return; }
    final results = await InventoryService.instance.searchProducts(q);
    if (!mounted) return;
    setState(() => _products = results);
  }

  void _showAddProduct() {
    showDialog(
      context: context,
      builder: (_) => _AddProductDialog(categories: _categories, suppliers: _suppliers, onSaved: _load),
    );
  }

  void _showAdjustStock(Product product) {
    if (!SessionState.isManager) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only managers can adjust stock.')));
      return;
    }
    showDialog(
      context: context,
      builder: (_) => _StockAdjustDialog(product: product, onSaved: _load),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter bar
        Container(
          color: AppTheme.surface,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Search products or scan barcode...',
                    prefixIcon: Icon(Icons.search, size: 20),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String?>(
                value: _selectedCategory,
                hint: const Text('All categories'),
                underline: const SizedBox(),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All categories')),
                  ..._categories.map((c) => DropdownMenuItem(
                    value: c['id'] as String,
                    child: Text(c['name'] as String),
                  )),
                ],
                onChanged: (v) { setState(() => _selectedCategory = v); _load(); },
              ),
              const SizedBox(width: 12),
              if (SessionState.isManager)
                ElevatedButton.icon(
                  onPressed: _showAddProduct,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add product'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Summary
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          color: AppTheme.background,
          child: Row(children: [
            Text('${_products.length} products', style: AppText.small),
            const SizedBox(width: 16),
            if (_products.any((p) => p.isLowStock))
              Row(children: [
                const Icon(Icons.warning_amber, size: 14, color: AppTheme.warning),
                const SizedBox(width: 4),
                Text(
                  '${_products.where((p) => p.isLowStock).length} low stock',
                  style: const TextStyle(fontSize: 12, color: AppTheme.warning),
                ),
              ]),
          ]),
        ),
        // Table
        Expanded(
          child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _products.isEmpty
              ? const Center(child: Text('No products found',
                  style: TextStyle(color: AppTheme.textSecond)))
              : _ProductTable(products: _products, onAdjustStock: _showAdjustStock),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// CATEGORIES TAB
// ═══════════════════════════════════════════════════════════════════════════

class _CategoriesTab extends StatefulWidget {
  const _CategoriesTab();

  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  List<Map<String, dynamic>> _categories = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final cats = await InventoryService.instance.getCategories();
    if (!mounted) return;
    setState(() { _categories = cats; _loading = false; });
  }

  void _showAdd() {
    _showCategoryDialog();
  }

  void _showEdit(Map<String, dynamic> cat) {
    _showCategoryDialog(existing: cat);
  }

  void _showCategoryDialog({Map<String, dynamic>? existing}) {
    final ctrl = TextEditingController(text: existing?['name'] as String? ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(existing == null ? 'New category' : 'Edit category',
            style: AppText.h3),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Category name'),
          onSubmitted: (_) => Navigator.pop(ctx, ctrl.text),
        ),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    ).then((name) async {
      if (name == null || (name as String).trim().isEmpty) return;
      try {
        if (existing == null) {
          await InventoryService.instance.createCategory(name: name);
        } else {
          await InventoryService.instance.updateCategory(
              id: existing['id'] as String, name: name);
        }
        _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.danger));
      }
    });
  }

  Future<void> _delete(Map<String, dynamic> cat) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete category'),
        content: Text(
          'Delete "${cat['name']}"? Products using it will become uncategorised.'),
        actions: [
          OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await InventoryService.instance.deleteCategory(cat['id'] as String);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      floatingActionButton: SessionState.isManager
        ? FloatingActionButton.extended(
            onPressed: _showAdd,
            icon: const Icon(Icons.add),
            label: const Text('New category'),
            backgroundColor: AppTheme.primary,
          )
        : null,
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _categories.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.category_outlined, size: 64, color: AppTheme.border),
                  const SizedBox(height: 12),
                  const Text('No categories yet',
                      style: TextStyle(color: AppTheme.textSecond)),
                  if (SessionState.isManager) ...[
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: _showAdd, child: const Text('Add category')),
                  ],
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final cat = _categories[i];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFEEF0FF),
                      child: Icon(Icons.category_outlined,
                          color: AppTheme.primary, size: 20),
                    ),
                    title: Text(cat['name'] as String, style: AppText.body),
                    trailing: SessionState.isManager ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () => _showEdit(cat),
                          tooltip: 'Edit',
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 20, color: AppTheme.danger),
                          onPressed: () => _delete(cat),
                          tooltip: 'Delete',
                        ),
                      ],
                    ) : null,
                  ),
                );
              },
            ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SUPPLIERS TAB
// ═══════════════════════════════════════════════════════════════════════════

class _SuppliersTab extends StatefulWidget {
  const _SuppliersTab();

  @override
  State<_SuppliersTab> createState() => _SuppliersTabState();
}

class _SuppliersTabState extends State<_SuppliersTab> {
  List<Map<String, dynamic>> _suppliers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final sups = await InventoryService.instance.getSuppliers();
      if (!mounted) return;
      setState(() { _suppliers = sups; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading suppliers: \$e'),
          backgroundColor: const Color(0xFFEF4444)));
    }
  }

  void _showDialog({Map<String, dynamic>? existing}) {
    showDialog(
      context: context,
      builder: (_) => _SupplierDialog(
        existing: existing,
        onSaved: _load,
      ),
    );
  }

  Future<void> _delete(Map<String, dynamic> sup) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remove supplier'),
        content: Text('Remove "${sup['name']}"? '
            'Existing products will keep the reference but the supplier will be hidden.'),
        actions: [
          OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await InventoryService.instance.deleteSupplier(sup['id'] as String);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      floatingActionButton: SessionState.isManager
        ? FloatingActionButton.extended(
            onPressed: () => _showDialog(),
            icon: const Icon(Icons.add),
            label: const Text('New supplier'),
            backgroundColor: AppTheme.primary,
          )
        : null,
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _suppliers.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.local_shipping_outlined,
                      size: 64, color: AppTheme.border),
                  const SizedBox(height: 12),
                  const Text('No suppliers yet',
                      style: TextStyle(color: AppTheme.textSecond)),
                  if (SessionState.isManager) ...[
                    const SizedBox(height: 16),
                    ElevatedButton(
                        onPressed: () => _showDialog(),
                        child: const Text('Add supplier')),
                  ],
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: _suppliers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final sup = _suppliers[i];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFE8F5E9),
                      child: Icon(Icons.local_shipping_outlined,
                          color: AppTheme.success, size: 20),
                    ),
                    title: Text(sup['name'] as String,
                        style: AppText.body.copyWith(fontWeight: FontWeight.w600)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (sup['contact_person'] != null)
                          Text(sup['contact_person'] as String, style: AppText.small),
                        if (sup['contact_phone'] != null)
                          Text(sup['contact_phone'] as String, style: AppText.small),
                        if (sup['address'] != null)
                          Text(sup['address'] as String, style: AppText.small),
                      ],
                    ),
                    isThreeLine: sup['contact_person'] != null && sup['contact_phone'] != null,
                    trailing: SessionState.isManager ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () => _showDialog(existing: sup),
                          tooltip: 'Edit',
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 20, color: AppTheme.danger),
                          onPressed: () => _delete(sup),
                          tooltip: 'Remove',
                        ),
                      ],
                    ) : null,
                  ),
                );
              },
            ),
    );
  }
}

class _SupplierDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;
  const _SupplierDialog({this.existing, required this.onSaved});

  @override
  State<_SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends State<_SupplierDialog> {
  final _nameCtrl    = TextEditingController();
  final _personCtrl  = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _notesCtrl   = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final e = widget.existing!;
      _nameCtrl.text    = e['name']           as String? ?? '';
      _personCtrl.text  = e['contact_person'] as String? ?? '';
      _phoneCtrl.text   = e['contact_phone']  as String? ?? '';
      _addressCtrl.text = e['address']        as String? ?? '';
      _notesCtrl.text   = e['notes']          as String? ?? '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _personCtrl.dispose(); _phoneCtrl.dispose();
    _addressCtrl.dispose(); _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      if (widget.existing == null) {
        await InventoryService.instance.createSupplier(
          name:          _nameCtrl.text,
          contactPerson: _personCtrl.text.isEmpty ? null : _personCtrl.text,
          contactPhone:  _phoneCtrl.text.isEmpty  ? null : _phoneCtrl.text,
          address:       _addressCtrl.text.isEmpty ? null : _addressCtrl.text,
          notes:         _notesCtrl.text.isEmpty   ? null : _notesCtrl.text,
        );
      } else {
        await InventoryService.instance.updateSupplier(
          id:            widget.existing!['id'] as String,
          name:          _nameCtrl.text,
          contactPerson: _personCtrl.text.isEmpty ? null : _personCtrl.text,
          contactPhone:  _phoneCtrl.text.isEmpty  ? null : _phoneCtrl.text,
          address:       _addressCtrl.text.isEmpty ? null : _addressCtrl.text,
          notes:         _notesCtrl.text.isEmpty   ? null : _notesCtrl.text,
        );
      }
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.danger));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.existing == null ? 'New supplier' : 'Edit supplier',
                  style: AppText.h3),
              const SizedBox(height: 20),
              TextField(controller: _nameCtrl,    autofocus: true,
                  decoration: const InputDecoration(labelText: 'Supplier name *')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: _personCtrl,
                    decoration: const InputDecoration(labelText: 'Contact person'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _phoneCtrl,
                    decoration: const InputDecoration(labelText: 'Phone'),
                    keyboardType: TextInputType.phone)),
              ]),
              const SizedBox(height: 12),
              TextField(controller: _addressCtrl,
                  decoration: const InputDecoration(labelText: 'Address')),
              const SizedBox(height: 12),
              TextField(controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
                  maxLines: 2),
              const SizedBox(height: 24),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Save'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// PRODUCT TABLE + DIALOGS (unchanged from before, kept here)
// ═══════════════════════════════════════════════════════════════════════════

class _ProductTable extends StatelessWidget {
  final List<Product> products;
  final void Function(Product) onAdjustStock;

  const _ProductTable({required this.products, required this.onAdjustStock});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Table(
            columnWidths: const {
              0: FlexColumnWidth(3),
              1: FlexColumnWidth(2),
              2: FixedColumnWidth(100),
              3: FixedColumnWidth(100),
              4: FixedColumnWidth(100),
              5: FixedColumnWidth(80),
            },
            children: [
              TableRow(
                decoration: const BoxDecoration(color: AppTheme.background),
                children: ['Product', 'Category', 'Shelf price', 'Stock', 'Status', '']
                  .map((h) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Text(h, style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600,
                      color: AppTheme.textSecond, letterSpacing: 0.5)),
                  )).toList(),
              ),
              ...products.map((p) => TableRow(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  border: const Border(bottom: BorderSide(color: AppTheme.border)),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(children: [
                      ProductThumbnail(
                        imageLocalPath: p.imageLocalPath,
                        imageUrl:       p.imageUrl,
                        name:           p.name,
                        size:           36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name,
                              style: AppText.body.copyWith(fontWeight: FontWeight.w500)),
                          if (p.barcode != null)
                            Text(p.barcode!, style: AppText.small.copyWith(fontFamily: 'monospace')),
                        ],
                      )),
                    ]),
                  ),
                  _Cell(p.categoryName ?? '—'),
                  _Cell(formatAFN(p.shelfPrice), bold: true, color: AppTheme.primary),
                  _Cell('${p.stockQty}',
                    color: p.isOutOfStock ? AppTheme.danger
                      : p.isLowStock ? AppTheme.warning
                      : AppTheme.textPrimary),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: _StockBadge(product: p),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: IconButton(
                      icon: const Icon(Icons.tune, size: 18),
                      tooltip: 'Adjust stock',
                      onPressed: () => onAdjustStock(p),
                    ),
                  ),
                ],
              )),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final String text;
  final bool bold;
  final Color? color;
  const _Cell(this.text, {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Text(text, style: TextStyle(
        fontSize: 14,
        fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
        color: color ?? AppTheme.textPrimary,
      )),
    );
  }
}

class _StockBadge extends StatelessWidget {
  final Product product;
  const _StockBadge({required this.product});

  @override
  Widget build(BuildContext context) {
    final label = product.isOutOfStock ? 'Out of stock'
      : product.isLowStock ? 'Low stock' : 'In stock';
    final color = product.isOutOfStock ? AppTheme.danger
      : product.isLowStock ? AppTheme.warning : AppTheme.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TextStyle(
        fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _AddProductDialog extends StatefulWidget {
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> suppliers;
  final VoidCallback onSaved;
  const _AddProductDialog({
    required this.categories,
    required this.suppliers,
    required this.onSaved,
  });

  @override
  State<_AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends State<_AddProductDialog> {
  final _form        = GlobalKey<FormState>();
  final _nameCtrl    = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _priceCtrl   = TextEditingController();
  final _costCtrl    = TextEditingController();
  final _stockCtrl   = TextEditingController(text: '0');
  final _lowStockCtrl = TextEditingController();
  String? _categoryId;
  String? _supplierId;
  bool _saving = false;
  XFile? _pickedImage;
  final _picker = ImagePicker();

  @override
  void dispose() {
    _nameCtrl.dispose(); _barcodeCtrl.dispose();
    _priceCtrl.dispose(); _costCtrl.dispose();
    _stockCtrl.dispose(); _lowStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked != null) setState(() => _pickedImage = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final productId = await InventoryService.instance.createProduct(
        name:       _nameCtrl.text.trim(),
        barcode:    _barcodeCtrl.text.trim().isEmpty ? null : _barcodeCtrl.text.trim(),
        shelfPrice: int.parse(_priceCtrl.text.trim()),
        costPrice:  _costCtrl.text.trim().isEmpty ? null : int.parse(_costCtrl.text.trim()),
        stockQty:   int.tryParse(_stockCtrl.text.trim()) ?? 0,
        lowStockAt: _lowStockCtrl.text.trim().isEmpty ? null : int.parse(_lowStockCtrl.text.trim()),
        categoryId: _categoryId,
        supplierId: _supplierId,
      );
      if (_pickedImage != null) {
        final bytes = await _pickedImage!.readAsBytes();
        await ProductImageService.instance.attachBytes(productId, bytes);
      }
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.danger));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Add new product', style: AppText.h3),
                const SizedBox(height: 20),
                Row(children: [
                  if (_pickedImage != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(_pickedImage!.path),
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    const ProductThumbnail(name: '?', size: 56),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: Text(_pickedImage == null ? 'Add photo' : 'Change photo'),
                  ),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Product name *'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: TextFormField(
                    controller: _barcodeCtrl,
                    decoration: const InputDecoration(labelText: 'Barcode'),
                  )),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextFormField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Shelf price (AFN) *'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: TextFormField(
                    controller: _costCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Cost price (AFN)'),
                  )),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextFormField(
                    controller: _stockCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Opening stock'),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: TextFormField(
                    controller: _lowStockCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Low stock alert at'),
                  )),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: DropdownButtonFormField<String?>(
                    value: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('No category')),
                      ...widget.categories.map((c) => DropdownMenuItem(
                        value: c['id'] as String,
                        child: Text(c['name'] as String),
                      )),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: DropdownButtonFormField<String?>(
                    value: _supplierId,
                    decoration: const InputDecoration(labelText: 'Supplier'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('No supplier')),
                      ...widget.suppliers.map((s) => DropdownMenuItem(
                        value: s['id'] as String,
                        child: Text(s['name'] as String),
                      )),
                    ],
                    onChanged: (v) => setState(() => _supplierId = v),
                  )),
                ]),
                const SizedBox(height: 24),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Save product'),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StockAdjustDialog extends StatefulWidget {
  final Product product;
  final VoidCallback onSaved;
  const _StockAdjustDialog({required this.product, required this.onSaved});

  @override
  State<_StockAdjustDialog> createState() => _StockAdjustDialogState();
}

class _StockAdjustDialogState extends State<_StockAdjustDialog> {
  final _qtyCtrl    = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _add    = true;
  bool _saving = false;

  Future<void> _save() async {
    final qty = int.tryParse(_qtyCtrl.text.trim());
    if (qty == null || qty <= 0 || _reasonCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await InventoryService.instance.adjustStock(
        productId: widget.product.id,
        delta:     _add ? qty : -qty,
        reason:    _reasonCtrl.text.trim(),
      );
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.danger));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Adjust stock — ${widget.product.name}', style: AppText.h3),
              const SizedBox(height: 4),
              Text('Current stock: ${widget.product.stockQty}', style: AppText.small),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _add ? AppTheme.success.withOpacity(0.1) : null,
                    side: BorderSide(color: _add ? AppTheme.success : AppTheme.border),
                  ),
                  onPressed: () => setState(() => _add = true),
                  child: const Text('Add stock'),
                )),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: !_add ? AppTheme.danger.withOpacity(0.1) : null,
                    side: BorderSide(color: !_add ? AppTheme.danger : AppTheme.border),
                  ),
                  onPressed: () => setState(() => _add = false),
                  child: const Text('Remove stock'),
                )),
              ]),
              const SizedBox(height: 14),
              TextField(
                controller: _qtyCtrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  prefixText: _add ? '+  ' : '-  ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(labelText: 'Reason *'),
              ),
              const SizedBox(height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Confirm'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
