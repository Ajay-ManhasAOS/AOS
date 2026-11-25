import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'xsell_providers.dart';

class UnmappedTab extends ConsumerWidget {
  const UnmappedTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(unmappedProvider);
    return rows.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (l) => l.isEmpty
          ? const Center(child: Text('Every active service is linked'))
          : ListView(children: [
              for (final s in l)
                ListTile(
                  title: Text(s['name']),
                  trailing: const Icon(Icons.add_link),
                  onTap: () async {
                    final groups = await ref.read(groupsProvider.future);
                    if (!context.mounted) return;
                    final gid = await showDialog<String>(
                      context: context,
                      builder: (ctx) => SimpleDialog(
                        title: Text('Add "${s['name']}" to group'),
                        children: [
                          for (final g in groups)
                            SimpleDialogOption(
                                onPressed: () => Navigator.pop(ctx, g['id']),
                                child: Text(g['name'])),
                        ],
                      ),
                    );
                    if (gid == null) return;
                    await db.from('service_group_members').insert(
                        {'group_id': gid, 'service_id': s['id']});
                    ref.invalidate(groupsProvider);
                    ref.invalidate(unmappedProvider);
                  },
                ),
            ]),
    );
  }
}