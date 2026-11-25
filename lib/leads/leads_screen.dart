import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../xsell/xsell_providers.dart';
import '../dashboards/customer_detail_screen.dart';

String _d(DateTime t) => t.toIso8601String().substring(0, 10);

final leadsProvider =
    FutureProvider.autoDispose.family<Rows, String>((ref, filter) async {
  final today = _d(DateTime.now());
  final base = db.from('leads').select(
      '*, interest:services!interested_service_id(name), customer:customers!customer_id(name)');
  switch (filter) {
    case 'due':
      return Rows.from(await base
          .inFilter('status', ['new', 'contacted'])
          .or('next_followup.lte.$today,status.eq.new')
          .order('next_followup', ascending: true, nullsFirst: true));
    case 'open':
      return Rows.from(await base
          .inFilter('status', ['new', 'contacted'])
          .order('next_followup', ascending: true, nullsFirst: false));
    default:
      return Rows.from(
          await base.eq('status', filter).order('updated_at', ascending: false));
  }
});

final activitiesProvider =
    FutureProvider.autoDispose.family<Rows, String>((ref, leadId) async =>
        Rows.from(await db
            .from('lead_activities')
            .select('*, staff(name)')
            .eq('lead_id', leadId)
            .order('created_at', ascending: false)));

const _sources = ['Walk-in', 'Phone call', 'Referral', 'WhatsApp', 'Social media', 'Other'];

Future<DateTime?> _pick(BuildContext c, DateTime? init, DateTime first, DateTime last) =>
    showDatePicker(
        context: c,
        initialDate: init ?? DateTime.now(),
        firstDate: first,
        lastDate: last);

class LeadsScreen extends ConsumerStatefulWidget {
  const LeadsScreen({super.key});
  @override
  ConsumerState<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends ConsumerState<LeadsScreen> {
  String filter = 'due';
  String q = '';

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(leadsProvider(filter));
    final today = _d(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('Leads')),
      floatingActionButton: FloatingActionButton(
          onPressed: () => _edit(), child: const Icon(Icons.add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(spacing: 8, children: [
            for (final f in const [
              ['due', 'Due'],
              ['open', 'All open'],
              ['converted', 'Converted'],
              ['lost', 'Lost'],
            ])
              ChoiceChip(
                  label: Text(f[1]),
                  selected: filter == f[0],
                  onSelected: (_) => setState(() => filter = f[0])),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Search name or mobile',
                border: OutlineInputBorder()),
            onChanged: (v) => setState(() => q = v.toLowerCase()),
          ),
        ),
        Expanded(
          child: data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (all) {
              final rows = all
                  .where((r) =>
                      q.isEmpty ||
                      '${r['name']}'.toLowerCase().contains(q) ||
                      '${r['mobile_number']}'.contains(q))
                  .toList();
              if (rows.isEmpty) return const Center(child: Text('Nothing here'));
              return ListView(children: [for (final r in rows) _tile(r, today)]);
            },
          ),
        ),
      ]),
    );
  }

  Widget _tile(Map<String, dynamic> r, String today) {
    final open = r['status'] == 'new' || r['status'] == 'contacted';
    final nf = r['next_followup'] as String?;
    final overdue = open && nf != null && nf.compareTo(today) < 0;
    final missing = [
      if (r['dob'] == null) 'DOB',
      if ((r['village_town_city'] ?? '').toString().isEmpty) 'Place',
      if (r['interested_service_id'] == null) 'Interest',
    ];
    final lines = [
      if (r['interest'] != null) 'Interested in: ${r['interest']['name']}',
      if ((r['source'] ?? '').toString().isNotEmpty) 'Source: ${r['source']}',
      if (nf != null && open) 'Follow-up: $nf${overdue ? '  (overdue)' : ''}',
      if (r['status'] == 'converted' && r['customer'] != null)
        'Customer: ${r['customer']['name']}',
      if (r['status'] == 'lost' && (r['lost_reason'] ?? '').toString().isNotEmpty)
        'Lost: ${r['lost_reason']}',
      if (open && missing.isNotEmpty) 'Missing: ${missing.join(', ')}',
    ];
    return Card(
      child: ListTile(
        isThreeLine: lines.length > 1,
        leading: Icon(open ? Icons.person_search : Icons.person_outline,
            color: overdue ? Colors.red : null),
        title: Text('${r['name']}  ·  ${r['mobile_number']}'),
        subtitle: Text(lines.join('\n')),
        trailing: IconButton(
          icon: const Icon(Icons.copy, size: 20),
          tooltip: 'Copy mobile',
          onPressed: () =>
              Clipboard.setData(ClipboardData(text: '${r['mobile_number']}')),
        ),
        onTap: () => _detail(r),
      ),
    );
  }

  Future<void> _detail(Map<String, dynamic> lead) async {
    final note = TextEditingController();
    DateTime? next =
        lead['next_followup'] != null ? DateTime.parse(lead['next_followup']) : null;
    final open = lead['status'] == 'new' || lead['status'] == 'contacted';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: Text('${lead['name']}  ·  ${lead['mobile_number']}'),
          content: SizedBox(
            width: 480,
            height: 520,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (lead['dob'] != null) Text('DOB: ${lead['dob']}'),
              if ((lead['village_town_city'] ?? '').toString().isNotEmpty)
                Text('Place: ${lead['village_town_city']}'),
              if (lead['interest'] != null)
                Text('Interested in: ${lead['interest']['name']}'),
              if ((lead['notes'] ?? '').toString().isNotEmpty)
                Text('Notes: ${lead['notes']}'),
              if (open) ...[
                const Divider(),
                TextField(
                    controller: note,
                    decoration: const InputDecoration(
                        labelText: 'What happened? (call / visit note)')),
                const SizedBox(height: 6),
                Row(children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event),
                    label: Text(next == null ? 'Next follow-up' : _d(next!)),
                    onPressed: () async {
                      final p = await _pick(ctx, next, DateTime.now(),
                          DateTime.now().add(const Duration(days: 730)));
                      if (p != null) set(() => next = p);
                    },
                  ),
                  const Spacer(),
                  FilledButton.tonal(
                    onPressed: () async {
                      if (note.text.trim().isEmpty && next == null) return;
                      await db.from('lead_activities').insert({
                        'lead_id': lead['id'],
                        'kind': 'contact',
                        'note': note.text.trim(),
                      });
                      await db.from('leads').update({
                        'status': 'contacted',
                        'next_followup': next == null ? null : _d(next!),
                        'updated_at': DateTime.now().toUtc().toIso8601String(),
                      }).eq('id', lead['id']);
                      note.clear();
                      ref.invalidate(activitiesProvider(lead['id']));
                      ref.invalidate(leadsProvider);
                      set(() {});
                    },
                    child: const Text('Save log'),
                  ),
                ]),
              ],
              const Divider(),
              const Text('History', style: TextStyle(fontWeight: FontWeight.w600)),
              Expanded(
                child: Consumer(builder: (c, r2, _) {
                  final acts = r2.watch(activitiesProvider(lead['id']));
                  return acts.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('$e'),
                    data: (rows) => rows.isEmpty
                        ? const Text('No activity yet')
                        : ListView(children: [
                            for (final a in rows)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('${a['note'] ?? a['kind']}'),
                                subtitle: Text(
                                    '${a['created_at'].toString().substring(0, 10)} · ${a['staff']?['name'] ?? ''}'),
                              ),
                          ]),
                  );
                }),
              ),
            ]),
          ),
          actions: [
            if (open)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _lost(lead);
                },
                child: const Text('Mark lost'),
              ),
            if (open)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _edit(lead: lead);
                },
                child: const Text('Edit'),
              ),
            if (open)
              FilledButton(
                onPressed: () async {
                  try {
                    final id = await db.rpc('lead_convert', params: {'p_lead': lead['id']});
                    final cust = await db.from('customers').select().eq('id', id).single();
                    ref.invalidate(leadsProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => CustomerDetailScreen(customer: cust)));
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('Could not convert: $e')));
                    }
                  }
                },
                child: const Text('Convert to customer'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        );
      }),
    );
    ref.invalidate(leadsProvider);
  }

  Future<void> _lost(Map<String, dynamic> lead) async {
    final why = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark lead as lost'),
        content: TextField(
            controller: why,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Reason')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    await db.from('leads').update({
      'status': 'lost',
      'lost_reason': why.text.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', lead['id']);
    await db.from('lead_activities').insert(
        {'lead_id': lead['id'], 'kind': 'lost', 'note': 'Lost: ${why.text.trim()}'});
    ref.invalidate(leadsProvider);
  }

  Future<void> _edit({Map<String, dynamic>? lead}) async {
    final services = await ref.read(servicesProvider.future);
    if (!mounted) return;
    final name = TextEditingController(text: lead?['name'] ?? '');
    final mobile = TextEditingController(text: lead?['mobile_number'] ?? '');
    final place = TextEditingController(text: lead?['village_town_city'] ?? '');
    final notes = TextEditingController(text: lead?['notes'] ?? '');
    DateTime? dob = lead?['dob'] != null ? DateTime.parse(lead!['dob']) : null;
    DateTime? next =
        lead?['next_followup'] != null ? DateTime.parse(lead!['next_followup']) : null;
    String? interest = lead?['interested_service_id'];
    String? source = lead?['source'];
    String? err;
    var dupOk = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: Text(lead == null ? 'New lead' : 'Edit lead'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name *')),
                TextField(
                    controller: mobile,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile number *')),
                TextField(
                    controller: place,
                    decoration:
                        const InputDecoration(labelText: 'Village / town (optional)')),
                const SizedBox(height: 8),
                Row(children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.cake),
                    label: Text(dob == null ? 'Date of birth' : _d(dob!)),
                    onPressed: () async {
                      final p = await _pick(
                          ctx, dob ?? DateTime(2000), DateTime(1920), DateTime.now());
                      if (p != null) set(() => dob = p);
                    },
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event),
                    label: Text(next == null ? 'Follow-up date' : _d(next!)),
                    onPressed: () async {
                      final p = await _pick(ctx, next, DateTime.now(),
                          DateTime.now().add(const Duration(days: 730)));
                      if (p != null) set(() => next = p);
                    },
                  ),
                ]),
                const SizedBox(height: 8),
                DropdownMenu<String>(
                  label: const Text('Interested in (optional)'),
                  width: 420,
                  enableFilter: true,
                  requestFocusOnTap: true,
                  initialSelection: interest,
                  dropdownMenuEntries: [
                    for (final s in services)
                      DropdownMenuEntry(
                          value: s['id'] as String, label: s['name'] as String)
                  ],
                  onSelected: (v) => interest = v,
                ),
                DropdownButtonFormField<String>(
                  value: source,
                  decoration: const InputDecoration(labelText: 'Source'),
                  items: [
                    for (final s in _sources) DropdownMenuItem(value: s, child: Text(s))
                  ],
                  onChanged: (v) => set(() => source = v),
                ),
                TextField(
                    controller: notes,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Notes')),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: const TextStyle(color: Colors.orange)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final m = mobile.text.trim();
                if (name.text.trim().isEmpty || m.isEmpty) {
                  set(() => err = 'Name and mobile are required');
                  return;
                }
                if (lead == null && !dupOk) {
                  final c = await db
                      .from('customers')
                      .select('name')
                      .eq('mobile_number', m)
                      .limit(1);
                  final l = await db
                      .from('leads')
                      .select('name')
                      .eq('mobile_number', m)
                      .inFilter('status', ['new', 'contacted']).limit(1);
                  if (c.isNotEmpty || l.isNotEmpty) {
                    set(() {
                      dupOk = true;
                      err = [
                            if (c.isNotEmpty) 'Already a customer: ${c.first['name']}',
                            if (l.isNotEmpty) 'Already an open lead: ${l.first['name']}',
                          ].join('. ') +
                          '. Tap Save again to add anyway.';
                    });
                    return;
                  }
                }
                final row = {
                  'name': name.text.trim(),
                  'mobile_number': m,
                  'village_town_city': place.text.trim(),
                  'dob': dob == null ? null : _d(dob!),
                  'next_followup': next == null ? null : _d(next!),
                  'interested_service_id': interest,
                  'source': source,
                  'notes': notes.text.trim(),
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                };
                try {
                  if (lead == null) {
                    await db.from('leads').insert(row);
                  } else {
                    await db.from('leads').update(row).eq('id', lead['id']);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  set(() => err = 'Could not save: $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      }),
    );
    ref.invalidate(leadsProvider);
  }
}