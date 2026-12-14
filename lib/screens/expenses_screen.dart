import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

const _expenseStatuses = <String>['all', 'pending', 'approved', 'rejected'];

/// Admin expense ledger (web admin → Finance → Expenses).
///
/// Pending expenses can be approved or rejected from the list; the create
/// dialog records a new expense against a category and date.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  static const _pageSize = 25;

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _expenses = const [];
  int _total = 0;
  int _page = 1;
  int _pages = 1;
  String _status = 'all';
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
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final target = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{'page': '$target', 'limit': '$_pageSize'};
      if (_status != 'all') query['status'] = _status;
      final search = _searchController.text.trim();
      if (search.isNotEmpty) query['search'] = search;
      final response = asJsonMap(
        await widget.session.api.get('/api/finance/expenses', query: query),
      );
      final rows = response['expenses'];
      if (!mounted) return;
      final nextPage = asInt(response['page']);
      final nextPages = asInt(response['pages']);
      setState(() {
        _expenses = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
        _total = asInt(response['total']);
        _page = nextPage < 1 ? 1 : nextPage;
        _pages = nextPages < 1 ? 1 : nextPages;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load expenses.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(page: 1);
    });
    setState(() {});
  }

  Future<void> _create() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _ExpenseEditor(session: widget.session),
    );
    if (saved != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _load(page: 1);
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Expense recorded.')));
  }

  Future<void> _setStatus(Map<String, dynamic> expense, String status) async {
    final id = expense['_id']?.toString() ?? '';
    if (id.isEmpty || _busyId != null) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.patch(
        '/api/finance/expenses/$id',
        body: {'status': status},
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await _load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            status == 'approved' ? 'Expense approved.' : 'Expense rejected.',
          ),
        ),
      );
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not update the expense.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(Map<String, dynamic> expense) async {
    final description = expense['description']?.toString() ?? 'this expense';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text('"$description" will be removed from the ledger.'),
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
    final id = expense['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    setState(() => _busyId = id);
    try {
      await widget.session.api.delete('/api/finance/expenses/$id');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await _load(page: _expenses.length == 1 && _page > 1 ? _page - 1 : _page);
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Expense deleted.')));
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not delete the expense.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.expenses'))),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _expenses.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _expenses.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _load(page: 1),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search description or category',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              _load(page: 1);
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _busyId == null ? _create : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final status in _expenseStatuses) ...[
                  ChoiceChip(
                    label: Text(
                      status == 'all'
                          ? 'All'
                          : status[0].toUpperCase() + status.substring(1),
                    ),
                    showCheckmark: false,
                    selected: _status == status,
                    onSelected: (_) {
                      setState(() => _status = status);
                      _load(page: 1);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '$_total expense${_total == 1 ? '' : 's'}',
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(),
            child: _expenses.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: const [
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'No expenses',
                        message: 'Recorded business expenses and their approval status appear here.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
                    itemCount: _expenses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _expenseCard(context, _expenses[index]),
                  ),
          ),
        ),
        if (_pages > 1) _pager(),
      ],
    );
  }

  Widget _expenseCard(BuildContext context, Map<String, dynamic> expense) {
    final colors = Theme.of(context).colorScheme;
    final id = expense['_id']?.toString() ?? '';
    final busy = _busyId == id;
    final status = expense['status']?.toString() ?? 'pending';
    final pending = status == 'pending';
    final category = expense['category']?.toString().trim() ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense['description']?.toString() ?? 'Expense',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        category.isEmpty ? 'General' : category,
                        formatDate(expense['date']),
                      ].join(' · '),
                      style: TextStyle(
                        color: Colors.blueGrey.shade600,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatMoney(expense['amount']),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  StatusPill(label: status.isEmpty ? 'pending' : status),
                ],
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  pending ? 'Awaiting approval' : 'Decision recorded',
                  style: TextStyle(
                    color: Colors.blueGrey.shade500,
                    fontSize: 10.5,
                  ),
                ),
              ),
              if (pending)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => _setStatus(expense, 'approved'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFF137A49),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Approve'),
                ),
              if (pending)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => _setStatus(expense, 'rejected'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: colors.error,
                  ),
                  icon: const Icon(Icons.close_rounded, size: 17),
                  label: const Text('Reject'),
                ),
              IconButton(
                tooltip: 'Delete expense',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : () => _delete(expense),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: Colors.blueGrey.shade400,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pager() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous page',
            onPressed: _loading || _page <= 1
                ? null
                : () => _load(page: _page - 1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              'Page $_page of $_pages',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: _loading || _page >= _pages
                ? null
                : () => _load(page: _page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _ExpenseEditor extends StatefulWidget {
  const _ExpenseEditor({required this.session});

  final AdminSession session;

  @override
  State<_ExpenseEditor> createState() => _ExpenseEditorState();
}

class _ExpenseEditorState extends State<_ExpenseEditor> {
  final _description = TextEditingController();
  final _category = TextEditingController();
  final _amount = TextEditingController();
  DateTime _date = DateTime.now();
  String _status = 'pending';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _category.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _error = 'Description is required.');
      return;
    }
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.api.post(
        '/api/finance/expenses',
        body: {
          'description': description,
          'category': _category.text.trim().isEmpty
              ? 'General'
              : _category.text.trim(),
          'amount': amount,
          'date': _date.toIso8601String(),
          'status': _status,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = exception.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not record the expense.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Record expense',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _description,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _category,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        hintText: 'General',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _amount,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixText: 'CFA ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Expense date',
                      style: TextStyle(
                        color: Colors.blueGrey.shade700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _saving ? null : _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(formatDate(_date.toIso8601String())),
                  ),
                ],
              ),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'pending', child: Text('Pending')),
                  DropdownMenuItem(value: 'approved', child: Text('Approved')),
                  DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _status = value ?? 'pending'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
