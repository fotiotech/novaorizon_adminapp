import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Edits the French overrides of products (`translations.fr`) from the admin
/// app. English content stays canonical; every field is optional and falls
/// back to the base product content when empty.
class ProductTranslationsScreen extends StatefulWidget {
  const ProductTranslationsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ProductTranslationsScreen> createState() =>
      _ProductTranslationsScreenState();
}

class _ProductTranslationsScreenState extends State<ProductTranslationsScreen> {
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _products = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = asJsonMap(
        await widget.session.api.get(
          '/api/products',
          query: {
            'page': '1',
            'pageSize': '80',
            'sort': 'createdAt',
            'sortDir': 'desc',
            if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
          },
        ),
      );
      final rows = response['products'];
      if (!mounted) return;
      setState(() {
        _products = rows is List ? rows.map(asJsonMap).toList() : const [];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load products.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> _french(Map<String, dynamic> product) {
    final translations = product['translations'];
    return translations is Map && translations['fr'] is Map
        ? asJsonMap(translations['fr'])
        : const <String, dynamic>{};
  }

  bool _hasFrench(Map<String, dynamic> product) => _french(product).values.any(
    (value) => value is String && value.trim().isNotEmpty,
  );

  Future<void> _edit(Map<String, dynamic> product) async {
    final fr = _french(product);
    final name = TextEditingController(text: fr['name']?.toString() ?? '');
    final shortDescription = TextEditingController(
      text: fr['shortDescription']?.toString() ?? '',
    );
    final description = TextEditingController(
      text: fr['description']?.toString() ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('French translation'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nom (FR)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: shortDescription,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description courte (FR)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: description,
                minLines: 4,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: 'Description (FR)',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(t('common.saveChanges')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final frPayload = <String, dynamic>{
      if (name.text.trim().isNotEmpty) 'name': name.text.trim(),
      if (shortDescription.text.trim().isNotEmpty)
        'shortDescription': shortDescription.text.trim(),
      if (description.text.trim().isNotEmpty)
        'description': description.text.trim(),
    };
    try {
      await widget.session.api.patch(
        '/api/products/${product['_id']}',
        body: {
          'status': product['status']?.toString() ?? 'draft',
          'translations': {'fr': frPayload},
        },
      );
      if (!mounted) return;
      setState(() {
        for (var index = 0; index < _products.length; index++) {
          if (_products[index]['_id']?.toString() ==
              product['_id']?.toString()) {
            _products[index] = {
              ..._products[index],
              'translations': {'fr': frPayload},
            };
            break;
          }
        }
      });
    } on ApiException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(exception.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('nav.link.product-translations'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                labelText: t('common.search'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? LoadError(message: _error!, onRetry: _load)
                : _products.isEmpty
                ? EmptyState(
                    icon: Icons.translate_rounded,
                    title: 'No products yet',
                    message:
                        'Products appear here once they are created in the catalog.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                    itemCount: _products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final product = _products[index];
                      final french = _hasFrench(product);
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  product['name']?.toString() ??
                                      'Untitled product',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (french)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'FR',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            product['sku']?.toString().isNotEmpty == true
                                ? product['sku'].toString()
                                : '—',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: () => _edit(product),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
