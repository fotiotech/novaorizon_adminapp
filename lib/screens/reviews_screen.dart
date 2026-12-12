import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Admin review moderation (`/api/reviews`).
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _reviews = [];
  int _total = 0;
  int? _ratingFilter;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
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
          '/api/reviews',
          query: {'page': '1', 'limit': '100'},
        ),
      );
      final rows = response['reviews'];
      if (!mounted) return;
      setState(() {
        _reviews = rows is List ? rows.map(asJsonMap).toList() : [];
        _total = asInt(response['total']);
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load reviews.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _visibleReviews {
    final query = _searchController.text.trim().toLowerCase();
    return _reviews.where((review) {
      if (_ratingFilter != null && asInt(review['rating']) != _ratingFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      final haystack = [
        review['productName'],
        review['userName'],
        review['userEmail'],
        review['reviewText'],
      ].whereType<Object>().map((value) => value.toString().toLowerCase());
      return haystack.any((value) => value.contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _reviews.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _reviews.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    final visible = _visibleReviews;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search product, customer or text',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        showCheckmark: false,
                        selected: _ratingFilter == null,
                        onSelected: (_) => setState(() => _ratingFilter = null),
                      ),
                      const SizedBox(width: 6),
                      for (final rating in [5, 4, 3, 2, 1]) ...[
                        ChoiceChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('$rating'),
                              const Icon(
                                Icons.star_rounded,
                                size: 14,
                                color: Color(0xFFF4B740),
                              ),
                            ],
                          ),
                          showCheckmark: false,
                          selected: _ratingFilter == rating,
                          onSelected: (_) =>
                              setState(() => _ratingFilter = rating),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              Text(
                '${visible.length} of $_total reviews',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      EmptyState(
                        icon: Icons.rate_review_outlined,
                        title: 'No reviews found',
                        message: 'Try another search or rating filter.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _ReviewCard(
                      review: visible[index],
                      onTap: () => _showReview(visible[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showReview(Map<String, dynamic> review) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _ReviewDetails(
        session: widget.session,
        review: review,
        onDeleted: () {
          Navigator.of(sheetContext).pop();
          _load();
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Review deleted.')));
        },
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review, required this.onTap});

  final Map<String, dynamic> review;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rating = asInt(review['rating']);
    final userName = (review['userName']?.toString().trim().isNotEmpty ?? false)
        ? review['userName'].toString()
        : 'Customer';
    final productName =
        (review['productName']?.toString().trim().isNotEmpty ?? false)
        ? review['productName'].toString()
        : 'Product';
    final text = review['reviewText']?.toString() ?? '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    child: Text(
                      userName.substring(0, 1).toUpperCase(),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.blueGrey.shade600,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _Stars(rating: rating),
                ],
              ),
              if (text.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
              const SizedBox(height: 6),
              Text(
                formatDate(review['createdAt']),
                style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewDetails extends StatefulWidget {
  const _ReviewDetails({
    required this.session,
    required this.review,
    required this.onDeleted,
  });

  final AdminSession session;
  final Map<String, dynamic> review;
  final VoidCallback onDeleted;

  @override
  State<_ReviewDetails> createState() => _ReviewDetailsState();
}

class _ReviewDetailsState extends State<_ReviewDetails> {
  bool _deleting = false;
  String? _error;

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete review?'),
        content: const Text(
          'The review is removed from the storefront and product rating. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.session.api.delete('/api/reviews/${widget.review['_id']}');
      if (!mounted) return;
      widget.onDeleted();
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = 'Could not delete the review. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    final userName = review['userName']?.toString() ?? 'Customer';
    final userEmail = review['userEmail']?.toString() ?? '';
    final productName = review['productName']?.toString() ?? 'Product';
    final text = review['reviewText']?.toString() ?? '';
    final media = review['mediaUrl'] is List
        ? (review['mediaUrl'] as List).map((item) => item.toString()).toList()
        : <String>[];
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          4,
          22,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    productName,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                _Stars(rating: asInt(review['rating'])),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              userEmail.isEmpty ? userName : '$userName · $userEmail',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12.5),
            ),
            const SizedBox(height: 4),
            Text(
              formatDate(review['createdAt']),
              style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 11.5),
            ),
            const SizedBox(height: 16),
            Text(text, style: const TextStyle(fontSize: 14.5, height: 1.4)),
            if (media.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Attachments',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              for (final url in media)
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 12,
                  ),
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: _deleting ? null : _delete,
                icon: _deleting
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(_deleting ? 'Deleting…' : 'Delete review'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating});

  final int rating;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var index = 1; index <= 5; index++)
        Icon(
          index <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
          size: 16,
          color: const Color(0xFFF4B740),
        ),
    ],
  );
}
