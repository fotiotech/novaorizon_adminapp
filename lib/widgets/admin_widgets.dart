import 'package:material_ui/material_ui.dart';

Map<String, dynamic> asJsonMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

int asInt(dynamic value) => int.tryParse(value?.toString() ?? '') ?? 0;

double asDouble(dynamic value) => double.tryParse(value?.toString() ?? '') ?? 0;

String formatMoney(dynamic value) {
  final amount = asDouble(value).round();
  final digits = amount.abs().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ' ',
  );
  return '${amount < 0 ? '-' : ''}CFA $grouped';
}

String formatDate(dynamic value) {
  if (value == null) return 'Date unavailable';
  final date = DateTime.tryParse(value.toString())?.toLocal();
  if (date == null) return 'Date unavailable';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final normalized = label.toLowerCase().replaceAll('_', ' ');
    final Color color;
    final Color background;
    if (['delivered', 'completed', 'paid', 'active'].contains(normalized)) {
      color = const Color(0xFF137A49);
      background = const Color(0xFFE8F6EE);
    } else if ([
      'cancelled',
      'canceled',
      'failed',
      'refunded',
      'inactive',
    ].contains(normalized)) {
      color = const Color(0xFFB42318);
      background = const Color(0xFFFFEFED);
    } else if (['shipped', 'processing', 'confirmed'].contains(normalized)) {
      color = const Color(0xFF175CD3);
      background = const Color(0xFFEAF2FF);
    } else {
      color = const Color(0xFF9A6700);
      background = const Color(0xFFFFF5D9);
    }
    final display = normalized.isEmpty
        ? 'Unknown'
        : normalized
              .split(' ')
              .map(
                (word) => word.isEmpty
                    ? word
                    : '${word[0].toUpperCase()}${word.substring(1)}',
              )
              .join(' ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        display,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 38,
              color: Color(0xFF7A8798),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.blueGrey.shade700),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 28),
      child: Column(
        children: [
          Icon(icon, size: 38, color: Colors.blueGrey.shade300),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.blueGrey.shade600),
          ),
        ],
      ),
    );
  }
}
