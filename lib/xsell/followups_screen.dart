import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'xsell_providers.dart';

class FollowupsScreen extends StatelessWidget {
  const FollowupsScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Follow-ups'),
            bottom: const TabBar(
                tabs: [Tab(text: 'Due now'), Tab(text: 'Next 14 days')]),
          ),
          body: const TabBarView(
              children: [_FollowupList(upcoming: false), _FollowupList(upcoming: true)]),
        ),
      );
}

const _kindLabels = {
  'affinity': 'Bought together',
  'follow_up': 'Follow-up',
  'renewal': 'Renewal',
  'milestone': 'Age milestone',
  'profile_gap': 'Profile gap',
};

class _FollowupList extends ConsumerStatefulWidget {
  final bool upcoming;
  const _FollowupList({required this.upcoming});
  @override
  ConsumerState<_FollowupList> createState() => _FollowupListState();
}

class _FollowupListState extends ConsumerState<_FollowupList>
    with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  String q = '';
  final Set<String> kinds = {};
  String status = 'all';
  String? branch;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _match(Map<String, dynamic> o) {
    if (kinds.isNotEmpty && !kinds.contains(o['kind'])) return false;
    if (status != 'all' && o['status'] != status) return false;
    if (branch != null && o['branches']?['name'] != branch) return false;
    if (q.isEmpty) return true;
    final hay = [
      o['customers']?['name'],
      o['customers']?['mobile_number'],
      o['offer']?['name'],
      o['source']?['services']?['name'],
      o['detail'],
      o['note'],
    ].map((e) => '${e ?? ''}'.toLowerCase()).join(' ');
    return hay.contains(q);
  }

  void _clear() {
    _search.clear();
    setState(() {
      q = '';
      kinds.clear();
      status = 'all';
      branch = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = ref.watch(followupsProvider(widget.upcoming));
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (all) {
        final presentKinds = <String>{for (final o in all) '${o['kind']}'};
        final branches = <String>{
          for (final o in all)
            if (o['branches']?['name'] != null) '${o['branches']['name']}'
        }.toList()
          ..sort();
        final rows = all.where(_match).toList();
        final filtering =
            q.isNotEmpty || kinds.isNotEmpty || status != 'all' || branch != null;

        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: 'Search name, mobile, service or note',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: q.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() => q = '');
                        }),
              ),
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final s in const [
                  ['all', 'All'],
                  ['open', 'Not contacted'],
                  ['contacted', 'Contacted'],
                ])
                  ChoiceChip(
                      label: Text(s[1]),
                      selected: status == s[0],
                      onSelected: (_) => setState(() => status = s[0])),
                if (presentKinds.length > 1) ...[
                  const SizedBox(width: 8),
                  for (final k in _kindLabels.keys.where(presentKinds.contains))
                    FilterChip(
                      label: Text(_kindLabels[k]!),
                      selected: kinds.contains(k),
                      onSelected: (on) => setState(() {
                        if (on) {
                          kinds.add(k);
                        } else {
                          kinds.remove(k);
                        }
                      }),
                    ),
                ],
                if (branches.length > 1)
                  DropdownButton<String?>(
                    value: branch,
                    hint: const Text('All branches'),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('All branches')),
                      for (final b in branches)
                        DropdownMenuItem<String?>(value: b, child: Text(b)),
                    ],
                    onChanged: (v) => setState(() => branch = v),
                  ),
                if (filtering)
                  TextButton.icon(
                    icon: const Icon(Icons.filter_alt_off, size: 18),
                    label: const Text('Clear'),
                    onPressed: _clear,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                  filtering
                      ? '${rows.length} of ${all.length}'
                      : '${all.length} follow-ups',
                  style: const TextStyle(color: Colors.grey)),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(all.isEmpty
                        ? 'Nothing here'
                        : 'Nothing matches the filters'))
                : RefreshIndicator(
                    onRefresh: () async =>
                        ref.refresh(followupsProvider(widget.upcoming).future),
                    child: ListView(
                        children: [for (final o in rows) _tile(context, ref, o)]),
                  ),
          ),
        ]);
      },
    );
  }

  Widget _tile(BuildContext context, WidgetRef ref, Map<String, dynamic> o) {
    final c = o['customers'] ?? {};
    final offer = o['offer']?['name'] ?? '?';
    final source = o['source']?['services']?['name'];
    final pitch = (o['xsell_rules']?['pitch'] ?? o['service_groups']?['pitch'] ?? '')
        .toString();
    final kind = {'affinity': 'Bought together', 'follow_up': 'Follow-up', 'renewal': 'Renewal', 'milestone': 'Age milestone', 'profile_gap': 'Profile gap'}[o['kind']];
    final contacted = o['status'] == 'contacted';
    final detail = (o['detail'] ?? '').toString();

    return Card(
      child: ListTile(
        isThreeLine: true,
        title: Text('${c['name'] ?? ''}  ·  ${c['mobile_number'] ?? ''}'),
        subtitle: Text('Offer: $offer\n'
            '${detail.isNotEmpty ? '$detail\n' : ''}'
            '$kind${source != null ? ' (after $source)' : ''} · due ${o['due_date']}'
            '${pitch.isNotEmpty ? '\n$pitch' : ''}'
            '${(o['note'] ?? '').toString().isNotEmpty ? '\nNote: ${o['note']}' : ''}'),
        trailing: Wrap(spacing: 0, children: [
          IconButton(
            tooltip: 'Copy mobile',
            icon: const Icon(Icons.copy, size: 20),
            onPressed: () => Clipboard.setData(
                ClipboardData(text: '${c['mobile_number'] ?? ''}')),
          ),
          IconButton(
            tooltip: 'Contacted',
            icon: Icon(Icons.phone_in_talk,
                size: 20, color: contacted ? Colors.green : null),
            onPressed: () => _ask(context, ref, o, 'contacted', 'Contacted - note (optional)'),
          ),
          IconButton(
            tooltip: 'Declined',
            icon: const Icon(Icons.block, size: 20),
            onPressed: () => _ask(context, ref, o, 'declined', 'Why declined?'),
          ),
        ]),
      ),
    );
  }

  Future<void> _ask(BuildContext context, WidgetRef ref, Map<String, dynamic> o,
      String status, String label) async {
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status == 'declined' ? 'Mark declined' : 'Mark contacted'),
        content: TextField(
            controller: t,
            autofocus: true,
            decoration: InputDecoration(labelText: label)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final text = t.text.trim();
    await db.from('xsell_opportunities').update({
      'status': status,
      if (status == 'contacted') 'contacted_at': DateTime.now().toUtc().toIso8601String(),
      if (status == 'contacted' && text.isNotEmpty) 'note': text,
      if (status == 'declined') 'decline_reason': text,
    }).eq('id', o['id']);
    ref.invalidate(followupsProvider(false));
    ref.invalidate(followupsProvider(true));
  }
}