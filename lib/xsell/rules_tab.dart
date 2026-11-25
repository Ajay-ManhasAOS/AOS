import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'xsell_providers.dart';

class RulesTab extends ConsumerWidget {
  const RulesTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesProvider);
    final services = ref.watch(servicesProvider).valueOrNull ?? [];
    final cats = ref.watch(categoriesProvider).valueOrNull ?? [];
    String nm(Rows l, String? id) =>
        l.firstWhere((x) => x['id'] == id, orElse: () => {'name': '?'})['name'];

    return Scaffold(
      floatingActionButton: FloatingActionButton(
          onPressed: () => showRuleDialog(context, ref),
          child: const Icon(Icons.add)),
      body: rules.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (rows) => ListView(children: [
          for (final r in rows)
            Card(
              child: ListTile(
                title: Text(
                    '${r['trigger_service_id'] != null ? nm(services, r['trigger_service_id']) : 'Any in ${nm(cats, r['trigger_category_id'])}'}  →  ${nm(services, r['offer_service_id'])}'),
                subtitle: Text(r['kind'] == 'renewal'
                    ? 'Renewal every ${r['delay_days']} days, remind ${r['remind_before_days']} days early'
                    : 'Follow-up after ${r['delay_days']} days'),
                trailing: r['is_active'] == true
                    ? null
                    : const Chip(label: Text('Off')),
                onTap: () => showRuleDialog(context, ref, rule: r),
              ),
            ),
        ]),
      ),
    );
  }
}

Widget _pick(String label, Rows items, String? value, void Function(String?) on) =>
    DropdownMenu<String>(
      label: Text(label),
      width: 440,
      enableFilter: true,
      requestFocusOnTap: true,
      initialSelection: value,
      dropdownMenuEntries: [
        for (final i in items)
          DropdownMenuEntry(value: i['id'] as String, label: i['name'] as String)
      ],
      onSelected: on,
    );

Future<void> showRuleDialog(BuildContext context, WidgetRef ref,
    {Map<String, dynamic>? rule}) async {
  final services = await ref.read(servicesProvider.future);
  final cats = await ref.read(categoriesProvider.future);
  if (!context.mounted) return;
  var kind = rule?['kind'] ?? 'follow_up';
  var byCategory = rule?['trigger_category_id'] != null;
  String? trigger = rule?['trigger_service_id'] ?? rule?['trigger_category_id'];
  String? offer = rule?['offer_service_id'];
  var active = rule?['is_active'] ?? true;
  final delay = TextEditingController(text: '${rule?['delay_days'] ?? 30}');
  final remind = TextEditingController(text: '${rule?['remind_before_days'] ?? 0}');
  final expiry = TextEditingController(text: '${rule?['expiry_days'] ?? 60}');
  final pitch = TextEditingController(text: rule?['pitch'] ?? '');
  String? err;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return AlertDialog(
        title: Text(rule == null ? 'New rule' : 'Edit rule'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'follow_up', label: Text('Follow-up')),
                  ButtonSegment(value: 'renewal', label: Text('Renewal')),
                ],
                selected: {kind},
                onSelectionChanged: (s) => set(() => kind = s.first),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('When service')),
                  ButtonSegment(value: true, label: Text('When any in category')),
                ],
                selected: {byCategory},
                onSelectionChanged: (s) => set(() {
                  byCategory = s.first;
                  trigger = null;
                }),
              ),
              const SizedBox(height: 12),
              _pick(byCategory ? 'Trigger category' : 'Trigger service',
                  byCategory ? cats : services, trigger, (v) => trigger = v),
              const SizedBox(height: 12),
              _pick('Offer service', services, offer, (v) => offer = v),
              TextField(
                  controller: delay,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: kind == 'renewal'
                          ? 'Repeat every (days)'
                          : 'Offer after (days)')),
              if (kind == 'renewal')
                TextField(
                    controller: remind,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Remind this many days early')),
              TextField(
                  controller: expiry,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Keep open after due date (days)')),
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
              if (trigger == null || offer == null) {
                set(() => err = 'Pick both the trigger and the offer service');
                return;
              }
              final row = {
                'kind': kind,
                'trigger_service_id': byCategory ? null : trigger,
                'trigger_category_id': byCategory ? trigger : null,
                'offer_service_id': offer,
                'delay_days': int.tryParse(delay.text) ?? 0,
                'remind_before_days':
                    kind == 'renewal' ? int.tryParse(remind.text) ?? 0 : 0,
                'expiry_days': int.tryParse(expiry.text) ?? 60,
                'pitch': pitch.text.trim(),
                'is_active': active,
              };
              if (rule == null) {
                await db.from('xsell_rules').insert(row);
              } else {
                await db.from('xsell_rules').update(row).eq('id', rule['id']);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      );
    }),
  );
  ref.invalidate(rulesProvider);
  ref.invalidate(unmappedProvider);
}