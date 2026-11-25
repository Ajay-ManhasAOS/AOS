import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'xsell_providers.dart';

class AgeRulesTab extends ConsumerWidget {
  const AgeRulesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(ageRulesProvider);
    final services = ref.watch(servicesProvider).valueOrNull ?? [];
    String nm(String id) => services
        .firstWhere((s) => s['id'] == id, orElse: () => {'name': '?'})['name'];

    return Scaffold(
      floatingActionButton: FloatingActionButton(
          onPressed: () => _edit(context, ref),
          child: const Icon(Icons.add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Scan now'),
              onPressed: () async {
                final n = await db.rpc('xsell_age_scan');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$n new follow-ups created')));
                }
              },
            ),
          ),
        ),
        Expanded(
          child: rules.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (rows) => ListView(children: [
              for (final r in rows)
                Card(
                  child: ListTile(
                    title: Text('${r['name']}  ·  age ${r['age_years']}'),
                    subtitle: Text(
                        'Offer ${nm(r['offer_service_id'])} · starts ${r['lead_days']} days before, open ${r['expiry_days']} days after'
                        '${r['skip_if_has'] != null ? '\nSkip if customer already has ${r['skip_if_has']}' : ''}'),
                    trailing: r['is_active'] == true
                        ? null
                        : const Chip(label: Text('Off')),
                    onTap: () => _edit(context, ref, rule: r),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref,
      {Map<String, dynamic>? rule}) async {
    final services = await ref.read(servicesProvider.future);
    if (!context.mounted) return;
    final name = TextEditingController(text: rule?['name'] ?? '');
    final age = TextEditingController(text: '${rule?['age_years'] ?? 18}');
    final lead = TextEditingController(text: '${rule?['lead_days'] ?? 90}');
    final exp = TextEditingController(text: '${rule?['expiry_days'] ?? 180}');
    final pitch = TextEditingController(text: rule?['pitch'] ?? '');
    String? offer = rule?['offer_service_id'];
    String skip = rule?['skip_if_has'] ?? '';
    var active = rule?['is_active'] ?? true;
    String? err;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return AlertDialog(
          title: Text(rule == null ? 'New age rule' : 'Edit age rule'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Rule name')),
                TextField(
                    controller: age,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'At age (years)')),
                TextField(
                    controller: lead,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Start offering this many days before')),
                TextField(
                    controller: exp,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Keep open this many days after')),
                const SizedBox(height: 12),
                DropdownMenu<String>(
                  label: const Text('Offer service'),
                  width: 420,
                  enableFilter: true,
                  requestFocusOnTap: true,
                  initialSelection: offer,
                  dropdownMenuEntries: [
                    for (final s in services)
                      DropdownMenuEntry(
                          value: s['id'] as String, label: s['name'] as String)
                  ],
                  onSelected: (v) => offer = v,
                ),
                DropdownButtonFormField<String>(
                  value: skip,
                  decoration: const InputDecoration(
                      labelText: 'Skip customers who already have'),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Nothing')),
                    DropdownMenuItem(value: 'aadhaar_number', child: Text('Aadhaar')),
                    DropdownMenuItem(value: 'pan_number', child: Text('PAN')),
                    DropdownMenuItem(value: 'voter_id', child: Text('Voter ID')),
                  ],
                  onChanged: (v) => set(() => skip = v ?? ''),
                ),
                TextField(
                    controller: pitch,
                    decoration:
                        const InputDecoration(labelText: 'Pitch for operator')),
                SwitchListTile(
                    title: const Text('Active'),
                    value: active,
                    onChanged: (v) => set(() => active = v)),
                if (err != null)
                  Text(err!, style: const TextStyle(color: Colors.red)),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty || offer == null) {
                  set(() => err = 'Enter a name and pick the offer service');
                  return;
                }
                final row = {
                  'name': name.text.trim(),
                  'age_years': int.tryParse(age.text) ?? 18,
                  'lead_days': int.tryParse(lead.text) ?? 90,
                  'expiry_days': int.tryParse(exp.text) ?? 180,
                  'offer_service_id': offer,
                  'skip_if_has': skip.isEmpty ? null : skip,
                  'pitch': pitch.text.trim(),
                  'is_active': active,
                };
                if (rule == null) {
                  await db.from('xsell_age_rules').insert(row);
                } else {
                  await db.from('xsell_age_rules').update(row).eq('id', rule['id']);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        );
      }),
    );
    ref.invalidate(ageRulesProvider);
  }
}