import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'xsell_providers.dart';

class GroupsTab extends ConsumerWidget {
  const GroupsTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
          onPressed: () => showGroupDialog(context, ref),
          child: const Icon(Icons.add)),
      body: groups.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (rows) => ListView(children: [
          for (final g in rows)
            Card(
              child: ListTile(
                title: Text(g['name']),
                subtitle: Text(
                    '${(g['service_group_members'] as List).length} services · offer open ${g['window_days']} days'),
                trailing: g['is_active'] == true
                    ? null
                    : const Chip(label: Text('Off')),
                onTap: () => showGroupDialog(context, ref, group: g),
              ),
            ),
        ]),
      ),
    );
  }
}

Future<void> showGroupDialog(BuildContext context, WidgetRef ref,
    {Map<String, dynamic>? group}) async {
  final services = await ref.read(servicesProvider.future);
  if (!context.mounted) return;
  final name = TextEditingController(text: group?['name'] ?? '');
  final days = TextEditingController(text: '${group?['window_days'] ?? 7}');
  final pitch = TextEditingController(text: group?['pitch'] ?? '');
  var active = group?['is_active'] ?? true;
  final picked = <String>{
    for (final m in (group?['service_group_members'] as List? ?? []))
      m['service_id'] as String
  };
  var q = '';

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final shown = services
          .where((s) => s['name'].toString().toLowerCase().contains(q))
          .toList();
      return AlertDialog(
        title: Text(group == null ? 'New group' : 'Edit group'),
        content: SizedBox(
          width: 480,
          height: 540,
          child: Column(children: [
            TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Group name')),
            TextField(
                controller: days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Keep offer open (days)')),
            TextField(
                controller: pitch,
                decoration: const InputDecoration(
                    labelText: 'Pitch for operator')),
            SwitchListTile(
                title: const Text('Active'),
                value: active,
                onChanged: (v) => set(() => active = v)),
            TextField(
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Search services'),
                onChanged: (v) => set(() => q = v.toLowerCase())),
            Expanded(
              child: ListView(children: [
                for (final s in shown)
                  CheckboxListTile(
                    dense: true,
                    title: Text(s['name']),
                    value: picked.contains(s['id']),
                    onChanged: (v) => set(() =>
                        v! ? picked.add(s['id']) : picked.remove(s['id'])),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final row = {
                'name': name.text.trim(),
                'window_days': int.tryParse(days.text) ?? 7,
                'pitch': pitch.text.trim(),
                'is_active': active,
              };
              if (row['name'] == '') return;
              final String id;
              if (group == null) {
                id = (await db
                    .from('service_groups')
                    .insert(row)
                    .select('id')
                    .single())['id'];
              } else {
                id = group['id'];
                await db.from('service_groups').update(row).eq('id', id);
              }
              await db.from('service_group_members').delete().eq('group_id', id);
              if (picked.isNotEmpty) {
                await db.from('service_group_members').insert([
                  for (final s in picked) {'group_id': id, 'service_id': s}
                ]);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      );
    }),
  );
  ref.invalidate(groupsProvider);
  ref.invalidate(unmappedProvider);
}