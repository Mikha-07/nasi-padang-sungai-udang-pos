import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

const brandOrange = Color(0xffb83c16);
const brandTeal = Color(0xff176a70);
const paper = Color(0xfffff8ef);

void notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> attempt(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) {
      notice(
        context,
        e
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('Invalid argument(s): ', ''),
      );
    }
  }
}

Uint8List? photoBytes(String? encoded) {
  if (encoded == null || encoded.isEmpty) return null;
  try {
    return base64Decode(encoded);
  } catch (_) {
    return null;
  }
}

class FoodPhoto extends StatelessWidget {
  final String? encoded;
  final double size;
  const FoodPhoto({super.key, this.encoded, this.size = 56});
  @override
  Widget build(BuildContext context) {
    final bytes = photoBytes(encoded);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: bytes == null
            ? const ColoredBox(
                color: Color(0xffd9efeb),
                child: Icon(Icons.restaurant, color: brandTeal),
              )
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(Icons.restaurant),
              ),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  final String title, subtitle;
  final Widget? action;
  const Heading(this.title, this.subtitle, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
        ?action,
      ],
    ),
  );
}

class EmptyMessage extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Widget? action;
  const EmptyMessage(
    this.icon,
    this.title,
    this.subtitle, {
    super.key,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: brandTeal),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(subtitle, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

Future<String?> reasonDialog(
  BuildContext context,
  String title,
  String action,
) async {
  String reason = '';
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(title),
        content: TextField(
          onChanged: (value) => reason = value,
          autofocus: true,
          maxLength: 200,
          decoration: InputDecoration(labelText: 'Reason', errorText: error),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.trim().isEmpty) {
                set(() => error = 'Enter a reason.');
                return;
              }
              Navigator.pop(ctx, reason.trim());
            },
            child: Text(action),
          ),
        ],
      ),
    ),
  );
  return result;
}

class RecordCard extends StatelessWidget {
  final String title, subtitle, trailing;
  final IconData icon;
  final Color? color;
  final VoidCallback? onTap;
  const RecordCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.icon = Icons.receipt_long,
    this.color,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Card(
    color: color,
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      onTap: onTap,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Text(
        trailing,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    ),
  );
}
