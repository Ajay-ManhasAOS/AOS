import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'xsell_providers.dart';

class CustomerExpiriesCard extends ConsumerWidget {
  final String customerId;
  const CustomerExpiriesCard({super.key, required this.customerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(customerExpiriesProvider(customerId));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('Due dates & renewals',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            const Spacer(),
            IconButton(
                icon: const Icon(Icons.add),
                onPressed: () => _edit(context, ref)),
          ]),
          data.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('$e'),
            data: (rows) => rows.isEmpty
                ? const Text('Nothing recorded')
                : Column(children: [
                    for (final r in rows) _row(context, ref, r),
                  ]),
          ),
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, Map<String, dynamic> r) {
    final d = DateTime.parse(r['expiry_date']);
    final days = d.difference(DateTime.now()).inDays;
    final color = days < 0
        ? Colors.red
        : days <= 30
            ? Colors.orange
            : Colors.green;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.event, color: color),
      title: Text(
          '${r['expiry_types']['name']}${(r['reference'] ?? '').toString().isNotEmpty ? ' · ${r['reference']}' : ''}'),
      subtitle: Text(
          '${r['expiry_date']}  (${days < 0 ? '${-days} days ago' : 'in $days days'})'),
      onTap: () => _edit(context, ref, row: r),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref,
      {Map<String, dynamic>? row}) async {
    final types = await ref.read(expiryTypesProvider.future);
    if (!context.mounted) return;
    String? typeId = row?['expiry_type_id'];
    DateTime? date = row != null ? DateTime.parse(row['expiry_date']) : null;
    final ref0 = TextEditingController(text: row?['reference'] ?? '');
    final note = TextEditingController(text: row?['note'] ?? '');
    String? err;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final type = types.where((t) => t['id'] == typeId).toList();
        final label = type.isNotEmpty
            ? (type.first['reference_label'] ?? 'Reference')
            : 'Reference';
        return AlertDialog(
          title: Text(row == null ? 'Add due date' : 'Edit due date'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                value: typeId,
                decoration: const InputDecoration(labelText: 'What expires'),
                items: [
                  for (final t in types)
                    DropdownMenuItem(
                        value: t['id'] as String, child: Text(t['name']))
                ],
                onChanged: row == null ? (v) => set(() => typeId = v) : null,
              ),
              TextField(
                  controller: ref0,
                  decoration: InputDecoration(labelText: label)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(date == null
                    ? 'Pick expiry date'
                    : date!.toIso8601String().substring(0, 10)),
                onPressed: () async {
                  final p = await showDatePicker(
                      context: ctx,
                      initialDate: date ?? DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100));
                  if (p != null) set(() => date = p);
                },
              ),
              TextField(
                  controller: note,
                  decoration: const InputDecoration(labelText: 'Note')),
              if (err != null)
                Text(err!, style: const TextStyle(color: Colors.red)),
            ]),
          ),
          actions: [
            if (row != null)
              TextButton(
                onPressed: () async {
                  await db
                      .from('customer_expiries')
                      .update({'is_active': false}).eq('id', row['id']);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Remove'),
              ),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (typeId == null || date == null) {
                  set(() => err = 'Pick what expires and the date');
                  return;
                }
                final data = {
                  'customer_id': customerId,
                  'expiry_type_id': typeId,
                  'reference': ref0.text.trim().toUpperCase(),
                  'expiry_date': date!.toIso8601String().substring(0, 10),
                  'note': note.text.trim(),
                };
                try {
                  if (row == null) {
                    await db.from('customer_expiries').insert(data);
                  } else {
                    await db
                        .from('customer_expiries')
                        .update(data)
                        .eq('id', row['id']);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  set(() => err = 'Could not save (already recorded?): $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      }),
    );
    ref.invalidate(customerExpiriesProvider(customerId));
  }
}