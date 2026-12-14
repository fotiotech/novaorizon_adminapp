import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Mobile parity screens for web-admin modules that had no mobile UI:
/// finance, invoices, contact messages, payment settings and analytics.
/// Each screen is pushed from the new drill-down drawer in `business_shell`.

/* ------------------------------------------------------------------ */
/* Finance                                                             */
/* ------------------------------------------------------------------ */

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _transactions = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.session.api.get('/api/finance/stats'),
        widget.session.api.get('/api/finance/transactions', query: {
          'timeRange': 'month',
        }),
      ]);
      final stats = asJsonMap(results[0]);
      final rows = results[1];
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _transactions = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load finance data.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.finance'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _MetricCard(
                          label: 'Revenue',
                          value: formatMoney(_stats['totalRevenue']),
                          icon: Icons.trending_up_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricCard(
                          label: 'Paid orders',
                          value: asInt(_stats['totalOrders']).toString(),
                          icon: Icons.receipt_long_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricCard(
                          label: 'Avg. order',
                          value: formatMoney(_stats['avgOrderValue']),
                          icon: Icons.analytics_outlined,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricCard(
                          label: 'Refunds',
                          value: formatMoney(_stats['refunds']),
                          icon: Icons.replay_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Transactions',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_transactions.isEmpty)
                    const EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'No transactions this month',
                      message:
                          'Income and refund ledger rows will appear here once payments are recorded.',
                    )
                  else
                    for (final transaction in _transactions)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Icon(
                              transaction['type'] == 'refund'
                                  ? Icons.replay_rounded
                                  : Icons.arrow_downward_rounded,
                              size: 18,
                            ),
                          ),
                          title: Text(
                            transaction['description']?.toString() ??
                                transaction['orderNumber']?.toString() ??
                                'Transaction',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              transaction['type'],
                              transaction['status'],
                              formatDate(transaction['date']),
                            ].whereType<String>().join(' · '),
                          ),
                          trailing: Text(
                            formatMoney(transaction['amount']),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Invoices                                                            */
/* ------------------------------------------------------------------ */

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<Map<String, dynamic>> _invoices = const [];
  int _total = 0;
  String _status = 'all';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{'page': '1', 'limit': '50'};
      if (_status != 'all') query['status'] = _status;
      final response = asJsonMap(
        await widget.session.api.get('/api/invoices', query: query),
      );
      final rows = response['invoices'];
      if (!mounted) return;
      setState(() {
        _invoices = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
        _total = asInt(response['total']);
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load invoices.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> invoice, String status) async {
    final number = invoice['invoiceNumber']?.toString() ?? '';
    if (number.isEmpty) return;
    try {
      await widget.session.api.patch(
        '/api/invoices/${Uri.encodeComponent(number)}/status',
        body: {'status': status},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invoice marked $status.')),
      );
      await _load();
    } on ApiException catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(exception.message)));
    }
  }

  void _openInvoice(Map<String, dynamic> invoice) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    invoice['invoiceNumber']?.toString() ?? 'Invoice',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text('Order ${invoice['orderNumber'] ?? '—'}'),
            const SizedBox(height: 12),
            _DetailRow('Status', invoice['status']?.toString() ?? '—'),
            _DetailRow(
              'Customer',
              [
                invoice['firstName'],
                invoice['lastName'],
              ].whereType<Object>().join(' ').trim().isEmpty
                  ? (invoice['email']?.toString() ?? '—')
                  : [
                      invoice['firstName'],
                      invoice['lastName'],
                    ].where((value) => value != null).join(' '),
            ),
            _DetailRow('Issued', formatDate(invoice['issuedAt'])),
            _DetailRow('Subtotal', formatMoney(invoice['subtotal'])),
            _DetailRow('Tax', formatMoney(invoice['tax'])),
            _DetailRow('Shipping', formatMoney(invoice['shippingCost'])),
            _DetailRow('Discount', formatMoney(invoice['discount'])),
            _DetailRow('Total', formatMoney(invoice['total'])),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final status in ['issued', 'paid', 'cancelled'])
                  if (status != invoice['status'])
                    OutlinedButton(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await _setStatus(invoice, status);
                      },
                      child: Text('Mark $status'),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.invoices')),
        actions: [
          DropdownButton<String>(
            value: _status,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All')),
              DropdownMenuItem(value: 'issued', child: Text('Issued')),
              DropdownMenuItem(value: 'paid', child: Text('Paid')),
              DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _status = value);
              _load();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(message: _error!, onRetry: _load)
          : _invoices.isEmpty
          ? const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No invoices',
              message: 'Invoices are created automatically when an order is paid.',
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                itemCount: _invoices.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                      child: Text(
                        '$_total invoice${_total == 1 ? '' : 's'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    );
                  }
                  final invoice = _invoices[index - 1];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      onTap: () => _openInvoice(invoice),
                      title: Text(invoice['invoiceNumber']?.toString() ?? '—'),
                      subtitle: Text(
                        '${invoice['orderNumber'] ?? ''} · ${formatDate(invoice['issuedAt'])}',
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatMoney(invoice['total']),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            invoice['status']?.toString() ?? '',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Contact messages                                                    */
/* ------------------------------------------------------------------ */

class ContactMessagesScreen extends StatefulWidget {
  const ContactMessagesScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<ContactMessagesScreen> createState() => _ContactMessagesScreenState();
}

class _ContactMessagesScreenState extends State<ContactMessagesScreen> {
  List<Map<String, dynamic>> _messages = const [];
  String _status = 'all';
  bool _loading = true;
  String? _error;

  static const _statuses = ['all', 'new', 'read', 'replied', 'archived'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{'page': '1', 'limit': '60'};
      if (_status != 'all') query['status'] = _status;
      final response = asJsonMap(
        await widget.session.api.get('/api/contact', query: query),
      );
      final rows = response['messages'];
      if (!mounted) return;
      setState(() {
        _messages = rows is List
            ? rows.map(asJsonMap).toList()
            : const <Map<String, dynamic>>[];
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load messages.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus(
    Map<String, dynamic> message,
    String status,
  ) async {
    final id = message['_id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      await widget.session.api.patch(
        '/api/contact/${Uri.encodeComponent(id)}/status',
        body: {'status': status},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Marked $status.')));
      await _load();
    } on ApiException catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(exception.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This permanently removes the enquiry.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final id = message['_id']?.toString() ?? '';
    try {
      await widget.session.api.delete('/api/contact/${Uri.encodeComponent(id)}');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Message deleted.')));
      await _load();
    } on ApiException catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(exception.message)));
    }
  }

  void _openMessage(Map<String, dynamic> message) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message['subject']?.toString() ?? 'Message',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${message['name'] ?? ''} · ${message['email'] ?? ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Text(
              message['message']?.toString() ?? '',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final status in _statuses)
                  if (status != 'all' && status != message['status'])
                    OutlinedButton(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await _updateStatus(message, status);
                      },
                      child: Text('Mark $status'),
                    ),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await _delete(message);
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.messages')),
        actions: [
          DropdownButton<String>(
            value: _status,
            underline: const SizedBox.shrink(),
            items: _statuses
                .map(
                  (status) => DropdownMenuItem(
                    value: status,
                    child: Text(status == 'all' ? 'All' : status),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() => _status = value);
              _load();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(message: _error!, onRetry: _load)
          : _messages.isEmpty
          ? const EmptyState(
              icon: Icons.mark_email_unread_outlined,
              title: 'No messages',
              message: 'Storefront enquiries will appear here.',
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final message = _messages[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      onTap: () => _openMessage(message),
                      title: Text(
                        message['subject']?.toString() ?? 'Message',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${message['name'] ?? ''} · ${formatDate(message['createdAt'])}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: StatusPill(
                        label: message['status']?.toString() ?? 'new',
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Payment settings (safe subset)                                      */
/* ------------------------------------------------------------------ */

class PaymentSettingsScreen extends StatefulWidget {
  const PaymentSettingsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<PaymentSettingsScreen> createState() => _PaymentSettingsScreenState();
}

class _PaymentSettingsScreenState extends State<PaymentSettingsScreen> {
  Map<String, dynamic>? _settings;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool _codEnabled = true;
  final _codMinimum = TextEditingController();
  final _codFee = TextEditingController();
  bool _bankEnabled = false;
  final _bankName = TextEditingController();
  final _bankAccountName = TextEditingController();
  final _bankAccountNumber = TextEditingController();
  final _currency = TextEditingController();
  final _currencySymbol = TextEditingController();
  String _defaultMethod = 'cash_on_delivery';
  bool _testMode = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codMinimum.dispose();
    _codFee.dispose();
    _bankName.dispose();
    _bankAccountName.dispose();
    _bankAccountNumber.dispose();
    _currency.dispose();
    _currencySymbol.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = asJsonMap(
        await widget.session.api.get('/api/payment-settings'),
      );
      final cod = asJsonMap(settings['cashOnDelivery']);
      final bank = asJsonMap(settings['bankTransfer']);
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _codEnabled = cod['enabled'] != false;
        _codMinimum.text = (cod['minimumOrder'] ?? '').toString();
        _codFee.text = (cod['fee'] ?? '').toString();
        _bankEnabled = bank['enabled'] == true;
        _bankName.text = bank['bankName']?.toString() ?? '';
        _bankAccountName.text = bank['accountName']?.toString() ?? '';
        _bankAccountNumber.text = bank['accountNumber']?.toString() ?? '';
        _currency.text = settings['currency']?.toString() ?? 'XAF';
        _currencySymbol.text = settings['currencySymbol']?.toString() ?? 'CFA';
        _defaultMethod =
            settings['defaultMethod']?.toString() ?? 'cash_on_delivery';
        _testMode = settings['testMode'] == true;
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load payment settings.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'cashOnDelivery': {
          'enabled': _codEnabled,
          'minimumOrder': double.tryParse(_codMinimum.text.trim()) ?? 0,
          'fee': double.tryParse(_codFee.text.trim()) ?? 0,
          'instructions': asJsonMap(_settings?['cashOnDelivery'])['instructions'],
        },
        'bankTransfer': {
          'enabled': _bankEnabled,
          'bankName': _bankName.text.trim(),
          'accountName': _bankAccountName.text.trim(),
          'accountNumber': _bankAccountNumber.text.trim(),
          'swift': asJsonMap(_settings?['bankTransfer'])['swift'],
          'instructions':
              asJsonMap(_settings?['bankTransfer'])['instructions'],
        },
        'currency': _currency.text.trim().toUpperCase(),
        'currencySymbol': _currencySymbol.text.trim(),
        'defaultMethod': _defaultMethod,
        'testMode': _testMode,
      };
      await widget.session.api.patch('/api/payment-settings', body: body);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment settings saved.')),
      );
      await _load();
    } on ApiException catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(exception.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('screen.paymentSettings'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? LoadError(message: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cash on delivery'),
                  subtitle: const Text('Allow customers to pay on delivery.'),
                  value: _codEnabled,
                  onChanged: (value) => setState(() => _codEnabled = value),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codMinimum,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Minimum order',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _codFee,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'COD fee'),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 32),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bank transfer'),
                  value: _bankEnabled,
                  onChanged: (value) => setState(() => _bankEnabled = value),
                ),
                TextField(
                  controller: _bankName,
                  decoration: const InputDecoration(labelText: 'Bank name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _bankAccountName,
                  decoration: const InputDecoration(labelText: 'Account name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _bankAccountNumber,
                  decoration: const InputDecoration(
                    labelText: 'Account number',
                  ),
                ),
                const Divider(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _currency,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _currencySymbol,
                        decoration: const InputDecoration(
                          labelText: 'Symbol',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _defaultMethod,
                  decoration: const InputDecoration(
                    labelText: 'Default payment method',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'cash_on_delivery',
                      child: Text('Cash on delivery'),
                    ),
                    DropdownMenuItem(
                      value: 'bank_transfer',
                      child: Text('Bank transfer'),
                    ),
                    DropdownMenuItem(
                      value: 'card',
                      child: Text('Card (web configuration)'),
                    ),
                    DropdownMenuItem(
                      value: 'mobile_money',
                      child: Text('Mobile money (web configuration)'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _defaultMethod = value);
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Test mode'),
                  value: _testMode,
                  onChanged: (value) => setState(() => _testMode = value),
                ),
                const SizedBox(height: 8),
                Text(
                  'Card and mobile-money provider keys are managed in the web admin '
                  '(Payments → Gateways) to avoid clearing stored secrets from the phone.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save payment settings'),
                ),
              ],
            ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Analytics                                                           */
/* ------------------------------------------------------------------ */

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('screen.analytics')),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Sales'),
            Tab(text: 'Customers'),
            Tab(text: 'Inventory'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _AnalyticsTab(
            session: widget.session,
            path: '/api/analytics/orders',
            icon: Icons.shopping_bag_outlined,
          ),
          _AnalyticsTab(
            session: widget.session,
            path: '/api/analytics/users',
            icon: Icons.people_outline_rounded,
          ),
          _AnalyticsTab(
            session: widget.session,
            path: '/api/analytics/products',
            icon: Icons.inventory_2_outlined,
          ),
        ],
      ),
    );
  }
}

class _AnalyticsTab extends StatefulWidget {
  const _AnalyticsTab({
    required this.session,
    required this.path,
    required this.icon,
  });

  final AdminSession session;
  final String path;
  final IconData icon;

  @override
  State<_AnalyticsTab> createState() => _AnalyticsTabState();
}

class _AnalyticsTabState extends State<_AnalyticsTab>
    with AutomaticKeepAliveClientMixin {
  Map<String, dynamic> _data = const {};
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = asJsonMap(
        await widget.session.api.get(
          widget.path,
          query: {'range': '30'},
        ),
      );
      if (!mounted) return;
      setState(() => _data = data);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load analytics.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return LoadError(message: _error!, onRetry: _load);

    final entries = _data.entries.toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Row(
            children: [
              Icon(widget.icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Last 30 days',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            const EmptyState(
              icon: Icons.insights_outlined,
              title: 'No analytics yet',
              message: 'Data appears once orders and visitors are recorded.',
            )
          else
            for (final entry in entries)
              _AnalyticsEntry(label: entry.key, value: entry.value),
        ],
      ),
    );
  }
}

class _AnalyticsEntry extends StatelessWidget {
  const _AnalyticsEntry({required this.label, required this.value});

  final String label;
  final dynamic value;

  @override
  Widget build(BuildContext context) {
    String display;
    if (value is num) {
      display = value is int ? value.toString() : formatMoney(value);
    } else if (value is List) {
      display = '${value.length} item${value.length == 1 ? '' : 's'}';
    } else if (value is Map) {
      display = '${value.length} field${value.length == 1 ? '' : 's'}';
    } else if (value == null) {
      display = '—';
    } else {
      display = value.toString();
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(_humanize(label)),
        trailing: Text(
          display,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Small shared widgets                                                */
/* ------------------------------------------------------------------ */

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colors.primary),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

String _humanize(String value) {
  final spaced = value.replaceAllMapped(
    RegExp(r'([a-z])([A-Z])'),
    (match) => '${match[1]} ${match[2]}',
  );
  final words = spaced.replaceAll('_', ' ').split(' ');
  return words
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(' ');
}

// Keep the jsonEncode import meaningful for debug-friendly analytics payloads.
String debugAnalytics(Map<String, dynamic> value) => jsonEncode(value);
