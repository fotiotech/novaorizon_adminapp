import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Mobile point-of-sale: search products, add them to the signed-in admin's
/// cart, take a walk-in customer's details and complete the sale.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _search = TextEditingController();
  final _customerName = TextEditingController();
  final _customerEmail = TextEditingController();
  final _customerPhone = TextEditingController();

  List<Map<String, dynamic>> _products = const [];
  Map<String, dynamic> _cart = const {};
  List<Map<String, dynamic>> _cartItems = const [];
  bool _loadingProducts = false;
  bool _loadingCart = true;
  bool _completing = false;
  String? _error;
  String _paymentMethod = 'cash';
  String? _lastReceiptNumber;

  String get _userId => widget.session.user?.id ?? '';

  @override
  void initState() {
    super.initState();
    _loadCart();
    _searchProducts();
  }

  @override
  void dispose() {
    _search.dispose();
    _customerName.dispose();
    _customerEmail.dispose();
    _customerPhone.dispose();
    super.dispose();
  }

  Future<void> _loadCart() async {
    setState(() {
      _loadingCart = true;
      _error = null;
    });
    try {
      final raw = await widget.session.api.get('/api/cart');
      final data = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
      final items = data['items'];
      if (!mounted) return;
      setState(() {
        _cart = data;
        _cartItems = items is List ? items.map(asJsonMap).toList() : const [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } finally {
      if (mounted) setState(() => _loadingCart = false);
    }
  }

  Future<void> _searchProducts() async {
    setState(() {
      _loadingProducts = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page': '1',
        'pageSize': '20',
        'sort': 'name',
        'sortDir': 'asc',
        'status': 'active',
      };
      final search = _search.text.trim();
      if (search.isNotEmpty) query['q'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/products', query: query),
      );
      final rows = response['products'];
      if (!mounted) return;
      setState(() {
        _products = rows is List ? rows.map(asJsonMap).toList() : const [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } finally {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  Future<void> _add(Map<String, dynamic> product) async {
    final id = product['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      await widget.session.api.post(
        '/api/cart/items',
        body: {'productId': id, 'quantity': 1},
      );
      await _loadCart();
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _updateQuantity(Map<String, dynamic> item, int quantity) async {
    final itemId = item['_id']?.toString() ?? '';
    if (itemId.isEmpty) return;
    try {
      if (quantity <= 0) {
        await widget.session.api.delete('/api/cart/items/$itemId');
      } else {
        await widget.session.api.patch(
          '/api/cart/items/$itemId',
          body: {'quantity': quantity},
        );
      }
      await _loadCart();
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _clearCart() async {
    if (_cartItems.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear cart?'),
        content: const Text('Remove every item from the current sale.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.session.api.delete('/api/cart');
      await _loadCart();
    } on ApiException catch (exception) {
      _snack(exception.message);
    }
  }

  Future<void> _completeSale() async {
    if (_userId.isEmpty) {
      _snack('Sign in again to complete a POS sale.');
      return;
    }
    if (_cartItems.isEmpty) {
      _snack('Add at least one product to the cart.');
      return;
    }
    setState(() {
      _completing = true;
      _error = null;
    });
    try {
      final nameParts = _customerName.text.trim().split(RegExp(r'\s+'));
      final result = asJsonMap(
        await widget.session.api.post(
          '/api/orders/pos',
          body: {
            'identifier': {'userId': _userId},
            'customer': {
              'firstName': nameParts.isNotEmpty && nameParts.first.isNotEmpty
                  ? nameParts.first
                  : 'Walk-in',
              'lastName': nameParts.length > 1
                  ? nameParts.sublist(1).join(' ')
                  : 'Customer',
              'email':
                  _customerEmail.text.trim().isEmpty
                      ? 'pos+${DateTime.now().millisecondsSinceEpoch}@novaorizon.local'
                      : _customerEmail.text.trim(),
              'phone': _customerPhone.text.trim(),
              'paymentMethod': _paymentMethod,
              'notes': 'POS sale',
            },
          },
        ),
      );
      final orderNumber = result['orderNumber']?.toString() ?? 'POS';
      if (!mounted) return;
      setState(() {
        _lastReceiptNumber = orderNumber;
        _customerName.clear();
        _customerEmail.clear();
        _customerPhone.clear();
      });
      await _loadCart();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Sale completed'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Order $orderNumber'),
              const SizedBox(height: 6),
              Text(
                'Payment: ${_paymentMethod == 'cash' ? 'Cash' : 'Mobile money (recorded)'}',
              ),
              if (_customerName.text.trim().isNotEmpty)
                Text('Customer: ${_customerName.text.trim()}'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('New sale'),
            ),
          ],
        ),
      );
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not complete the sale.');
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _stock(Map<String, dynamic> product) => asInt(product['quantity']);

  InputDecoration _decoration(String label) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      isDense: true,
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final subtotal = _num(_cart['subtotal']);
    final discount = _num(_cart['discount']);
    final total = _num(_cart['total']);
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.pos'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.errorContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
            TextField(
              controller: _search,
              decoration: _decoration('Search products'),
              onSubmitted: (_) => _searchProducts(),
              onChanged: (_) {
                setState(() {});
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _searchProducts,
                  icon: const Icon(Icons.search_rounded),
                  label: const Text('Search'),
                ),
                const Spacer(),
                if (_loadingProducts)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (_products.isNotEmpty) ...[
              const SizedBox(height: 4),
              for (final product in _products)
                if (_search.text.trim().isEmpty ||
                    (product['name']
                            ?.toString()
                            .toLowerCase()
                            .contains(_search.text.trim().toLowerCase()) ??
                        false))
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: 0.3,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product['name']?.toString() ?? 'Product',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${formatMoney(product['price'])} · ${_stock(product)} in stock',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton.filledTonal(
                          onPressed: () => _add(product),
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                  ),
            ],
            const SizedBox(height: 14),
            Text(
              'Current sale',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(18),
              ),
              child: _loadingCart
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _cartItems.isEmpty
                  ? const EmptyState(
                      icon: Icons.point_of_sale_outlined,
                      title: 'Cart is empty',
                      message: 'Search for products above and add them here.',
                    )
                  : Column(
                      children: [
                        for (final item in _cartItems)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item['name']?.toString() ?? 'Product',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        formatMoney(item['price']),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _updateQuantity(
                                    item,
                                    asInt(item['quantity']) - 1,
                                  ),
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                  ),
                                ),
                                Text(
                                  '${asInt(item['quantity'])}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _updateQuantity(
                                    item,
                                    asInt(item['quantity']) + 1,
                                  ),
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const Divider(height: 20),
                        _totalRow('Subtotal', subtotal),
                        if (discount > 0) _totalRow('Discount', -discount),
                        _totalRow('Total', total, bold: true),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _clearCart,
                            child: const Text('Clear cart'),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),
            Text(
              'Customer & payment',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _customerName,
                    textCapitalization: TextCapitalization.words,
                    decoration: _decoration('Customer name (optional)'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customerEmail,
                          keyboardType: TextInputType.emailAddress,
                          decoration: _decoration('Email (optional)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _customerPhone,
                          keyboardType: TextInputType.phone,
                          decoration: _decoration('Phone (optional)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _paymentMethod,
                    decoration: _decoration('Payment method'),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('Cash')),
                      DropdownMenuItem(
                        value: 'MobileMoney',
                        child: Text('Mobile money (recorded)'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _paymentMethod = value);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _completing || _cartItems.isEmpty
                  ? null
                  : _completeSale,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _completing
                    ? 'Completing sale…'
                    : 'Complete sale · ${formatMoney(total)}',
              ),
            ),
            if (_lastReceiptNumber != null) ...[
              const SizedBox(height: 10),
              Text(
                'Last sale: $_lastReceiptNumber',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, double value, {bool bold = false}) {
    final style = bold
        ? const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatMoney(value), style: style),
        ],
      ),
    );
  }
}
