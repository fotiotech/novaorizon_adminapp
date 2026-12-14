import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';

/// Admin notification inbox (`/api/notifications`) plus admin-wide announcements.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.session});

  final AdminSession session;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _notifications = [];
  int _unread = 0;
  int _total = 0;
  bool _unreadOnly = false;
  String? _error;
  bool _loading = true;
  bool _fetching = false;
  Timer? _autoRefresh;

  @override
  void initState() {
    super.initState();
    _load();
    _autoRefresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _refresh(background: true);
    });
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  Future<void> _load() => _refresh();

  /// Pulls the inbox. Background refreshes (the 30-second timer) do not toggle
  /// the loading state or replace the list on a transient failure.
  Future<void> _refresh({bool background = false}) async {
    if (_fetching) return;
    _fetching = true;
    if (!background) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final query = <String, String>{'limit': '60'};
      if (_unreadOnly) query['unread'] = 'true';
      final response = asJsonMap(
        await widget.session.api.get('/api/notifications', query: query),
      );
      final rows = response['notifications'];
      if (!mounted) return;
      setState(() {
        _notifications = rows is List ? rows.map(asJsonMap).toList() : [];
        _unread = asInt(response['unreadCount']);
        _total = asInt(response['total']);
        _error = null;
      });
    } on ApiException catch (exception) {
      if (mounted && !background) {
        setState(() => _error = exception.message);
      }
    } catch (_) {
      if (mounted && !background) {
        setState(() => _error = 'Could not load notifications.');
      }
    } finally {
      _fetching = false;
      if (mounted && !background) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(Map<String, dynamic> notification) async {
    if (notification['isRead'] == true) return;
    try {
      await widget.session.api.patch(
        '/api/notifications/${notification['_id']}/read',
      );
      if (!mounted) return;
      setState(() {
        notification['isRead'] = true;
        _unread = (_unread - 1).clamp(0, 1 << 31);
      });
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not mark the notification as read.');
    }
  }

  Future<void> _markAllRead() async {
    try {
      final response = asJsonMap(
        await widget.session.api.patch('/api/notifications/read-all'),
      );
      if (!mounted) return;
      for (final notification in _notifications) {
        notification['isRead'] = true;
      }
      setState(() {
        _unread = 0;
        if (_unreadOnly) {
          _notifications = [];
          _total = 0;
        }
      });
      _showSnack('Marked ${asInt(response['updated'])} as read.');
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not mark notifications as read.');
    }
  }

  Future<void> _delete(Map<String, dynamic> notification) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete notification?'),
        content: const Text('This removes it from your inbox only.'),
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
    try {
      await widget.session.api.delete(
        '/api/notifications/${notification['_id']}',
      );
      if (!mounted) return;
      setState(() {
        _notifications = [
          for (final item in _notifications)
            if (item['_id'] != notification['_id']) item,
        ];
        _total = (_total - 1).clamp(0, 1 << 31);
        if (notification['isRead'] != true) {
          _unread = (_unread - 1).clamp(0, 1 << 31);
        }
      });
    } on ApiException catch (exception) {
      if (mounted) _showSnack(exception.message);
    } catch (_) {
      if (mounted) _showSnack('Could not delete the notification.');
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showDetails(Map<String, dynamic> notification) {
    _markRead(notification);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _NotificationDetails(
        notification: notification,
        onDelete: () {
          Navigator.of(sheetContext).pop();
          _delete(notification);
        },
      ),
    );
  }

  Future<void> _announce() async {
    final messageController = TextEditingController();
    String kind = 'system';
    String? dialogError;
    bool sending = false;

    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Send announcement',
                style: Theme.of(sheetContext).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Delivered to every active admin inbox.',
                style: TextStyle(
                  color: Colors.blueGrey.shade600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Kind'),
                items: const [
                  DropdownMenuItem(value: 'system', child: Text('System')),
                  DropdownMenuItem(value: 'order', child: Text('Order')),
                  DropdownMenuItem(value: 'payment', child: Text('Payment')),
                  DropdownMenuItem(
                    value: 'promotion',
                    child: Text('Promotion'),
                  ),
                  DropdownMenuItem(value: 'product', child: Text('Product')),
                ],
                onChanged: sending
                    ? null
                    : (value) => setSheetState(() => kind = value ?? 'system'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: messageController,
                maxLines: 4,
                maxLength: 500,
                enabled: !sending,
                decoration: const InputDecoration(
                  labelText: 'Message',
                  alignLabelWithHint: true,
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 6),
                Text(
                  dialogError!,
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: sending
                          ? null
                          : () => Navigator.of(sheetContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: sending
                          ? null
                          : () async {
                              final message = messageController.text.trim();
                              if (message.isEmpty) {
                                setSheetState(
                                  () => dialogError =
                                      'Write a message to announce.',
                                );
                                return;
                              }
                              setSheetState(() {
                                sending = true;
                                dialogError = null;
                              });
                              try {
                                final response = asJsonMap(
                                  await widget.session.api.post(
                                    '/api/notifications/send',
                                    body: {'kind': kind, 'message': message},
                                  ),
                                );
                                if (!sheetContext.mounted) return;
                                Navigator.of(sheetContext).pop(true);
                                _showSnack(
                                  'Announcement sent to ${asInt(response['count'])} admins.',
                                );
                              } on ApiException catch (exception) {
                                setSheetState(() {
                                  sending = false;
                                  dialogError = exception.message;
                                });
                              } catch (_) {
                                setSheetState(() {
                                  sending = false;
                                  dialogError =
                                      'Could not send the announcement.';
                                });
                              }
                            },
                      child: sending
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Send'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    messageController.dispose();
    if (sent == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _notifications.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _notifications.isEmpty) {
      return LoadError(message: _error!, onRetry: _load);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _unread > 0 ? '$_unread unread of $_total' : '$_total total',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_unread > 0)
                TextButton(
                  onPressed: _markAllRead,
                  child: const Text('Mark all read'),
                ),
              IconButton(
                tooltip: 'Send announcement',
                onPressed: _announce,
                icon: const Icon(Icons.campaign_outlined),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('All'),
                showCheckmark: false,
                selected: !_unreadOnly,
                onSelected: (_) {
                  setState(() => _unreadOnly = false);
                  _load();
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Unread${_unread > 0 ? ' ($_unread)' : ''}'),
                showCheckmark: false,
                selected: _unreadOnly,
                onSelected: (_) {
                  setState(() => _unreadOnly = true);
                  _load();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _notifications.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      EmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: _unreadOnly
                            ? 'No unread notifications'
                            : 'Inbox is empty',
                        message: 'Order, payment, promotion and system updates appear here.',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: _notifications.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final notification = _notifications[index];
                      return _NotificationCard(
                        notification: notification,
                        onTap: () => _showDetails(notification),
                        onDelete: () => _delete(notification),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

IconData _typeIcon(String type) {
  switch (type) {
    case 'order':
      return Icons.receipt_long_outlined;
    case 'payment':
      return Icons.payments_outlined;
    case 'promotion':
      return Icons.percent_rounded;
    case 'product':
      return Icons.inventory_2_outlined;
    default:
      return Icons.info_outline_rounded;
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> notification;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final type = notification['type']?.toString() ?? 'system';
    final isUnread = notification['isRead'] != true;
    final title = notification['title']?.toString().trim();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: isUnread
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Colors.blueGrey.withValues(alpha: 0.08),
                    child: Icon(
                      _typeIcon(type),
                      size: 18,
                      color: isUnread
                          ? Theme.of(context).colorScheme.primary
                          : Colors.blueGrey.shade400,
                    ),
                  ),
                  if (isUnread)
                    Positioned(
                      right: 1,
                      top: 1,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.error,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if ((title ?? '').isNotEmpty)
                      Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: isUnread
                              ? FontWeight.w800
                              : FontWeight.w700,
                        ),
                      ),
                    Text(
                      notification['message']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: isUnread
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        type.toUpperCase(),
                        if ((notification['orderNumber']?.toString() ?? '')
                            .isNotEmpty)
                          '#${notification['orderNumber']}',
                        formatDate(notification['timestamp']),
                      ].join(' · '),
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: Colors.blueGrey.shade400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationDetails extends StatelessWidget {
  const _NotificationDetails({
    required this.notification,
    required this.onDelete,
  });

  final Map<String, dynamic> notification;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final type = notification['type']?.toString() ?? 'system';
    final title = notification['title']?.toString() ?? '';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  child: Icon(_typeIcon(type), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? 'Notification' : title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        [
                          type.toUpperCase(),
                          formatDate(notification['timestamp']),
                        ].join(' · '),
                        style: TextStyle(
                          color: Colors.blueGrey.shade600,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SelectableText(
              notification['message']?.toString() ?? '',
              style: const TextStyle(fontSize: 14.5, height: 1.45),
            ),
            if ((notification['orderNumber']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'Order #${notification['orderNumber']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Delete notification'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
