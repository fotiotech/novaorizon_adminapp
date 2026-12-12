import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

class SellerRequestsScreen extends StatefulWidget {
  const SellerRequestsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<SellerRequestsScreen> createState() => _SellerRequestsScreenState();
}

class _SellerRequestsScreenState extends State<SellerRequestsScreen> {
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _productReviews = [];
  List<Map<String, dynamic>> _productEditRequests = [];
  final Map<String, TextEditingController> _notes = {};
  bool _loading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _notes.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        widget.session.api.get(
          '/api/sellers/admin/brand-requests',
          query: const {'status': 'pending'},
        ),
        widget.session.api.get('/api/products/review-queue'),
        widget.session.api.get('/api/products/edit-requests'),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = values[0] is List ? (values[0] as List).map(asJsonMap).toList() : [];
        _productReviews = values[1] is List ? (values[1] as List).map(asJsonMap).toList() : [];
        _productEditRequests = values[2] is List ? (values[2] as List).map(asJsonMap).toList() : [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load review requests.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  TextEditingController _note(String id) =>
      _notes.putIfAbsent(id, TextEditingController.new);

  Future<void> _review(Map<String, dynamic> request, String status) async {
    final id = request['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.patch(
        '/api/sellers/admin/brand-requests/${Uri.encodeComponent(id)}/review',
        body: {'status': status, 'note': _notes[id]?.text.trim() ?? ''},
      );
      _notes.remove(id)?.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'approved'
                  ? 'Brand approved.'
                  : 'Brand request rejected.',
            ),
          ),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reviewProduct(Map<String, dynamic> product, String action) async {
    final id = product['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.patch(
        '/api/products/${Uri.encodeComponent(id)}/review',
        body: {'action': action, 'note': _notes[id]?.text.trim() ?? ''},
      );
      _notes.remove(id)?.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(action == 'approve' ? 'Product approved.' : 'Product returned to the store for edits.')),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(exception.message)));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reviewProductEdit(Map<String, dynamic> request, String action) async {
    final id = request['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.patch(
        '/api/products/edit-requests/${Uri.encodeComponent(id)}/review',
        body: {'action': action, 'note': _notes[id]?.text.trim() ?? ''},
      );
      _notes.remove(id)?.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(action == 'approve' ? 'Shared product updated.' : 'Edit request returned to the store.')),
        );
      }
      await _load();
    } on ApiException catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(exception.message)));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _requests.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _requests.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            'MARKETPLACE',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Catalog & brand review',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Review new shared products, seller-proposed catalog corrections, and brand requests.',
            style: TextStyle(color: Colors.blueGrey.shade600, height: 1.4),
          ),
          const SizedBox(height: 14),
          if (_loading) const LinearProgressIndicator(),
          _sectionTitle(context, 'New products', _productReviews.length),
          if (_productReviews.isEmpty)
            const Card(child: ListTile(leading: Icon(Icons.inventory_2_outlined), title: Text('No products awaiting approval'))),
          for (final product in _productReviews) ...[
            _NewProductReviewCard(
              product: product,
              noteController: _note(product['_id']?.toString() ?? ''),
              busy: _busyId == product['_id']?.toString(),
              onReview: (action) => _reviewProduct(product, action),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 12),
          _sectionTitle(context, 'Seller edit requests', _productEditRequests.length),
          if (_productEditRequests.isEmpty)
            const Card(child: ListTile(leading: Icon(Icons.edit_note_rounded), title: Text('No product edit requests'))),
          for (final request in _productEditRequests) ...[
            _ProductEditReviewCard(
              request: request,
              noteController: _note(request['_id']?.toString() ?? ''),
              busy: _busyId == request['_id']?.toString(),
              onReview: (action) => _reviewProductEdit(request, action),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 12),
          _sectionTitle(context, 'Brand requests', _requests.length),
          if (_requests.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.sell_outlined,
                title: 'No pending brand requests',
                message: 'New requests from sellers will appear here.',
              ),
            ),
          for (final request in _requests) ...[
            _BrandRequestCard(
              request: request,
              noteController: _note(request['_id']?.toString() ?? ''),
              busy: _busyId == request['_id']?.toString(),
              onReview: (status) => _review(request, status),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title, int count) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        Badge(label: Text('$count')),
      ],
    ),
  );
}

class _NewProductReviewCard extends StatelessWidget {
  const _NewProductReviewCard({required this.product, required this.noteController, required this.busy, required this.onReview});
  final Map<String, dynamic> product;
  final TextEditingController noteController;
  final bool busy;
  final ValueChanged<String> onReview;

  @override
  Widget build(BuildContext context) {
    final seller = asJsonMap(product['createdBySellerId']);
    final category = asJsonMap(product['categoryId']);
    final brand = asJsonMap(product['brand']);
    final code = asJsonMap(product['productCode']);
    final name = product['name']?.toString() ?? 'Unnamed product';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('NEW PRODUCT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .7)),
          const SizedBox(height: 5),
          Text(name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${brand['name'] ?? 'Brand'} · ${category['name'] ?? 'Category'}${code['value'] == null ? '' : ' · ${code['value']}'}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
          Text('Submitted by ${seller['businessName'] ?? 'Seller'}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
          if ((product['description']?.toString() ?? '').isNotEmpty) ...[
            const Divider(height: 20),
            Text(product['description'].toString(), maxLines: 5, overflow: TextOverflow.ellipsis),
          ],
          TextField(controller: noteController, maxLength: 2000, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'Edit request note')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: busy ? null : () => onReview('request_edits'), child: const Text('Request edits'))),
            const SizedBox(width: 9),
            Expanded(child: FilledButton(onPressed: busy ? null : () => onReview('approve'), child: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Approve product'))),
          ]),
        ]),
      ),
    );
  }
}

class _ProductEditReviewCard extends StatelessWidget {
  const _ProductEditReviewCard({required this.request, required this.noteController, required this.busy, required this.onReview});
  final Map<String, dynamic> request;
  final TextEditingController noteController;
  final bool busy;
  final ValueChanged<String> onReview;

  @override
  Widget build(BuildContext context) {
    final product = asJsonMap(request['productId']);
    final seller = asJsonMap(request['sellerId']);
    final changes = asJsonMap(request['changes']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('SHARED PRODUCT CORRECTION', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .7)),
          const SizedBox(height: 5),
          Text(product['name']?.toString() ?? 'Shared product', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text('Submitted by ${seller['businessName'] ?? 'Seller'}', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
          const Divider(height: 20),
          for (final entry in changes.entries) ...[
            _ReviewLine(
              label: entry.key.replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match[1]}'),
              value: 'Current: ${_reviewValue(_currentEditValue(product, entry.key))}\nProposed: ${_reviewValue(entry.value)}',
            ),
          ],
          TextField(controller: noteController, maxLength: 2000, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'Request changes from store')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: busy ? null : () => onReview('request_edits'), child: const Text('Request edits'))),
            const SizedBox(width: 9),
            Expanded(child: FilledButton(onPressed: busy ? null : () => onReview('approve'), child: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Approve changes'))),
          ]),
        ]),
      ),
    );
  }
}

String _reviewValue(dynamic value) {
  if (value == null) return '—';
  if (value is List) return value.map(_reviewValue).where((item) => item != '—').join(', ');
  if (value is Map) {
    final map = asJsonMap(value);
    if (map.containsKey('value')) return _reviewValue(map['value']);
    if (map.containsKey('name')) return _reviewValue(map['name']);
    return map.entries.map((entry) => '${entry.key}: ${_reviewValue(entry.value)}').join(' · ');
  }
  return value.toString();
}

dynamic _currentEditValue(Map<String, dynamic> product, String key) {
  if ((key == 'type' || key == 'value') && product['productCode'] is Map) {
    return asJsonMap(product['productCode'])[key];
  }
  return product[key];
}

class _BrandRequestCard extends StatelessWidget {
  const _BrandRequestCard({
    required this.request,
    required this.noteController,
    required this.busy,
    required this.onReview,
  });

  final Map<String, dynamic> request;
  final TextEditingController noteController;
  final bool busy;
  final ValueChanged<String> onReview;

  @override
  Widget build(BuildContext context) {
    final seller = asJsonMap(request['sellerId']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BRAND REQUEST',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              request['brandName']?.toString() ?? 'Untitled request',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Submitted by ${seller['businessName'] ?? 'Seller'}',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
            ),
            const Divider(height: 20),
            _ReviewLine(
              label: 'Website',
              value: request['website']?.toString().isNotEmpty == true
                  ? request['website'].toString()
                  : 'Not provided',
            ),
            _ReviewLine(
              label: 'Evidence',
              value: request['evidenceUrl']?.toString().isNotEmpty == true
                  ? request['evidenceUrl'].toString()
                  : 'Not provided',
            ),
            if ((request['message']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(request['message'].toString()),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: noteController,
              maxLength: 1000,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Review note (optional)',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : () => onReview('rejected'),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: FilledButton(
                    onPressed: busy ? null : () => onReview('approved'),
                    child: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewLine extends StatelessWidget {
  const _ReviewLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
