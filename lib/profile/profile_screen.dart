import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../xsell/xsell_providers.dart';

String _d(DateTime t) => t.toIso8601String().substring(0, 10);

const _marital = ['Single', 'Married', 'Widowed', 'Divorced'];
const _langs = ['Punjabi', 'Hindi', 'English', 'Other'];
const _cls = {
  'two_wheeler': 'Two-wheeler',
  'four_wheeler': 'Four-wheeler',
  'commercial': 'Commercial',
};
const _vehTypes = [
  'Vehicle insurance', 'PUCC', 'Fitness certificate', 'Road tax', 'Permit', 'RC'
];

int? _ageOf(Map<String, dynamic> m) {
  final now = DateTime.now();
  if (m['dob'] != null) {
    final b = DateTime.parse(m['dob']);
    var a = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) a--;
    return a;
  }
  if (m['approx_birth_year'] != null) {
    return now.year - (m['approx_birth_year'] as int);
  }
  return null;
}

bool _applies(Map<String, dynamic> q, int? age) {
  final mn = q['min_age'] as int?;
  final mx = q['max_age'] as int?;
  if (age == null || (mn == null && mx == null)) return true;
  return (mn == null || age >= mn) && (mx == null || age <= mx);
}

final _questionsP = FutureProvider.autoDispose<Rows>((ref) async => Rows.from(
    await db
        .from('profile_questions')
        .select()
        .eq('is_active', true)
        .order('sort_order')));

final _customerP = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) async =>
        await db.from('customers').select().eq('id', id).single());

final _familyP =
    FutureProvider.autoDispose.family<Rows, String>((ref, id) async => Rows.from(
        await db
            .from('family_members')
            .select()
            .eq('head_customer_id', id)
            .eq('is_active', true)
            .order('created_at')));

final _answersP =
    FutureProvider.autoDispose.family<Rows, String>((ref, id) async => Rows.from(
        await db.from('profile_answers').select().eq('customer_id', id)));

final _vehiclesP =
    FutureProvider.autoDispose.family<Rows, String>((ref, id) async => Rows.from(
        await db
            .from('vehicles')
            .select()
            .eq('customer_id', id)
            .eq('is_active', true)
            .order('created_at')));

final _historyP =
    FutureProvider.autoDispose.family<Rows, String>((ref, id) async => Rows.from(
        await db
            .from('service_requests')
            .select('created_at,status,amount,services(name)')
            .eq('customer_id', id)
            .order('created_at', ascending: false)
            .limit(30)));

final _offersP =
    FutureProvider.autoDispose.family<Rows, String>((ref, id) async {
  final today = _d(DateTime.now());
  return Rows.from(await db
      .from('xsell_opportunities')
      .select('id,kind,due_date,detail,offer:services!offer_service_id(name)')
      .eq('customer_id', id)
      .inFilter('status', ['open', 'contacted'])
      .lte('due_date', today));
});

class ProfileScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> customer;
  const ProfileScreen({super.key, required this.customer});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String get cid => widget.customer['id'] as String;

  void _refresh() {
    ref.invalidate(_answersP(cid));
    ref.invalidate(_familyP(cid));
    ref.invalidate(_vehiclesP(cid));
    ref.invalidate(_customerP(cid));
    ref.invalidate(_offersP(cid));
    ref.invalidate(customerExpiriesProvider(cid));
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  Color _dateColor(DateTime d) {
    final days = d.difference(DateTime.now()).inDays;
    return days < 0 ? Colors.red : (days <= 30 ? Colors.orange : Colors.green);
  }

  Widget _card(String title, List<Widget> children, {Widget? action}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 16))),
              if (action != null) action,
            ]),
            const SizedBox(height: 6),
            ...children,
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final qs = ref.watch(_questionsP).valueOrNull ?? <Map<String, dynamic>>[];
    final fam = ref.watch(_familyP(cid)).valueOrNull ?? <Map<String, dynamic>>[];
    final ans = ref.watch(_answersP(cid)).valueOrNull ?? <Map<String, dynamic>>[];
    final veh = ref.watch(_vehiclesP(cid)).valueOrNull ?? <Map<String, dynamic>>[];
    final exp =
        ref.watch(customerExpiriesProvider(cid)).valueOrNull ?? <Map<String, dynamic>>[];
    final hist = ref.watch(_historyP(cid)).valueOrNull ?? <Map<String, dynamic>>[];
    final offers = ref.watch(_offersP(cid)).valueOrNull ?? <Map<String, dynamic>>[];
    final cust = ref.watch(_customerP(cid)).valueOrNull ?? widget.customer;

    List<Map<String, dynamic>> forType(String t) =>
        qs.where((q) => q['applies_to'] == t).toList();

    return Scaffold(
      appBar: AppBar(title: Text('Profile · ${cust['name'] ?? ''}')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        if (offers.isNotEmpty) _offersCard(offers),
        _basicsCard(cust),
        _card('Customer & household', [
          for (final q in [...forType('customer'), ...forType('household')])
            _qRow(q, null, ans),
        ]),
        _membersSection('Spouse', 'spouse', ['spouse'], fam, forType('spouse'), ans, exp),
        _membersSection('Children', 'child', ['child'], fam, forType('child'), ans, exp),
        _membersSection('Senior citizens', 'senior', ['parent', 'grandparent'], fam,
            forType('senior'), ans, exp),
        _vehiclesCard(veh, exp),
        _historyCard(hist),
      ]),
    );
  }

  // ---------- offers ----------
  Widget _offersCard(Rows offers) => Card(
        color: Colors.amber.shade50,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Offer today',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            const SizedBox(height: 6),
            for (final o in offers)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                    '• ${o['offer']?['name'] ?? ''}'
                    '${(o['detail'] ?? '').toString().isNotEmpty ? '\n   ${o['detail']}' : ''}'),
              ),
          ]),
        ),
      );

  // ---------- basics ----------
  Widget _basicsCard(Map<String, dynamic> c) {
    final v = c['profile_verified_at'] as String?;
    final rem = c['reminders_ok'];
    return _card(
      'Basics',
      [
        Text('Occupation: ${c['occupation'] ?? '—'}'),
        Text('Marital status: ${c['marital_status'] ?? '—'}'),
        Text('Second mobile / WhatsApp: ${c['alt_mobile'] ?? '—'}'),
        Text('Language: ${c['preferred_language'] ?? '—'}'),
        Text('OK to send reminders: ${rem == null ? 'not asked' : (rem == true ? 'yes' : 'no')}'),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
              child: Text(
                  v == null ? 'Never verified' : 'Last verified: ${v.substring(0, 10)}',
                  style: const TextStyle(color: Colors.grey))),
          TextButton(
            onPressed: () async {
              await db.from('customers').update({
                'profile_verified_at': DateTime.now().toUtc().toIso8601String(),
                'profile_verified_by': db.auth.currentUser?.id,
              }).eq('id', cid);
              _refresh();
            },
            child: const Text('Mark verified'),
          ),
        ]),
      ],
      action: TextButton.icon(
          icon: const Icon(Icons.edit, size: 18),
          label: const Text('Edit'),
          onPressed: () => _editBasics(c)),
    );
  }

  Future<void> _editBasics(Map<String, dynamic> c) async {
    final occ = TextEditingController(text: '${c['occupation'] ?? ''}');
    final alt = TextEditingController(text: '${c['alt_mobile'] ?? ''}');
    String? marital = _marital.contains(c['marital_status']) ? c['marital_status'] : null;
    String? lang = _langs.contains(c['preferred_language']) ? c['preferred_language'] : null;
    String rem = c['reminders_ok'] == null ? '' : (c['reminders_ok'] == true ? 'yes' : 'no');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Basics'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: occ,
                    decoration: const InputDecoration(labelText: 'Occupation')),
                DropdownButtonFormField<String>(
                  value: marital,
                  decoration: const InputDecoration(labelText: 'Marital status'),
                  items: [for (final s in _marital) DropdownMenuItem(value: s, child: Text(s))],
                  onChanged: (v) => set(() => marital = v),
                ),
                TextField(
                    controller: alt,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Second mobile / WhatsApp')),
                DropdownButtonFormField<String>(
                  value: lang,
                  decoration: const InputDecoration(labelText: 'Preferred language'),
                  items: [for (final s in _langs) DropdownMenuItem(value: s, child: Text(s))],
                  onChanged: (v) => set(() => lang = v),
                ),
                DropdownButtonFormField<String>(
                  value: rem,
                  decoration: const InputDecoration(labelText: 'OK to send reminders (SMS / WhatsApp)'),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Not asked')),
                    DropdownMenuItem(value: 'yes', child: Text('Yes')),
                    DropdownMenuItem(value: 'no', child: Text('No')),
                  ],
                  onChanged: (v) => set(() => rem = v ?? ''),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await db.from('customers').update({
                  'occupation': occ.text.trim().isEmpty ? null : occ.text.trim(),
                  'marital_status': marital,
                  'alt_mobile': alt.text.trim().isEmpty ? null : alt.text.trim(),
                  'preferred_language': lang,
                  'reminders_ok': rem.isEmpty ? null : rem == 'yes',
                }).eq('id', cid);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    _refresh();
  }

  // ---------- questions ----------
  Widget _qRow(Map<String, dynamic> q, String? memberId, Rows ans) {
    final a = ans.firstWhere(
        (x) => x['question_id'] == q['id'] && x['member_id'] == memberId,
        orElse: () => <String, dynamic>{});
    final type = q['answer_type'];
    Widget control;

    if (type == 'yes_no') {
      final v = (a['value_text'] ?? '').toString().toLowerCase();
      control = SegmentedButton<String>(
        emptySelectionAllowed: true,
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 'yes', label: Text('Yes')),
          ButtonSegment(value: 'no', label: Text('No')),
        ],
        selected: (v == 'yes' || v == 'no') ? {v} : <String>{},
        onSelectionChanged: (s) =>
            _save(q, memberId, a, text: s.isEmpty ? null : s.first),
      );
    } else if (type == 'choice') {
      final opts = List<String>.from(q['choices'] ?? []);
      final cur = a['value_text'] as String?;
      control = SizedBox(
        width: 240,
        child: DropdownButton<String>(
          isExpanded: true,
          value: opts.contains(cur) ? cur : null,
          hint: const Text('Not asked'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Not asked')),
            for (final o in opts) DropdownMenuItem(value: o, child: Text(o)),
          ],
          onChanged: (v) =>
              _save(q, memberId, a, text: (v == null || v.isEmpty) ? null : v),
        ),
      );
    } else if (type == 'date') {
      control = TextButton(
        onPressed: () async {
          final p = await showDatePicker(
              context: context,
              initialDate: a['value_date'] != null
                  ? DateTime.parse(a['value_date'])
                  : DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100));
          if (p != null) _save(q, memberId, a, date: _d(p));
        },
        child: Text(a['value_date'] ?? 'Add date'),
      );
    } else {
      final shown = type == 'number' ? a['value_number'] : a['value_text'];
      control = TextButton(
        onPressed: () => _editValue(q, memberId, a),
        child: Text(shown == null ? 'Add' : '$shown',
            overflow: TextOverflow.ellipsis),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text('${q['label']}')),
        control,
      ]),
    );
  }

  Future<void> _editValue(
      Map<String, dynamic> q, String? memberId, Map<String, dynamic> a) async {
    final isNum = q['answer_type'] == 'number';
    final t = TextEditingController(
        text: isNum ? '${a['value_number'] ?? ''}' : '${a['value_text'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${q['label']}'),
        content: TextField(
          controller: t,
          autofocus: true,
          maxLines: isNum ? 1 : 3,
          keyboardType: isNum ? TextInputType.number : TextInputType.text,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final s = t.text.trim();
    if (isNum) {
      await _save(q, memberId, a, number: s.isEmpty ? null : num.tryParse(s));
    } else {
      await _save(q, memberId, a, text: s.isEmpty ? null : s);
    }
  }

  Future<void> _save(Map<String, dynamic> q, String? memberId,
      Map<String, dynamic> a, {String? text, String? date, num? number}) async {
    try {
      final empty = text == null && date == null && number == null;
      if (empty) {
        if (a['id'] != null) {
          await db.from('profile_answers').delete().eq('id', a['id']);
        }
      } else {
        final row = <String, dynamic>{
          'value_text': text,
          'value_date': date,
          'value_number': number,
          'answered_at': DateTime.now().toUtc().toIso8601String(),
          'answered_by': db.auth.currentUser?.id,
        };
        if (a['id'] != null) {
          await db.from('profile_answers').update(row).eq('id', a['id']);
        } else {
          row['customer_id'] = cid;
          row['member_id'] = memberId;
          row['question_id'] = q['id'];
          await db.from('profile_answers').insert(row);
        }
      }
    } catch (e) {
      _snack('Could not save: $e');
    }
    _refresh();
  }

  // ---------- family ----------
  Widget _membersSection(String title, String kind, List<String> relations,
      Rows fam, Rows qs, Rows ans, Rows exp) {
    final members = fam.where((m) => relations.contains(m['relation'])).toList();
    return _card(
      title,
      [
        if (members.isEmpty)
          const Text('None added', style: TextStyle(color: Colors.grey)),
        for (final m in members) ...[
          const Divider(),
          _memberHeader(m, kind, exp),
          for (final q in qs.where((q) => _applies(q, _ageOf(m))))
            _qRow(q, m['id'] as String, ans),
        ],
      ],
      action: TextButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add'),
          onPressed: () => _editMember(kind)),
    );
  }

  Widget _memberHeader(Map<String, dynamic> m, String kind, Rows exp) {
    final age = _ageOf(m);
    final approx = m['dob'] == null && m['approx_birth_year'] != null;
    Widget? lifeBtn;
    if (kind == 'senior') {
      final ref0 = '${m['name']}'.toUpperCase();
      final hit = exp.where((e) =>
          e['expiry_types']?['name'] == 'Life certificate' &&
          '${e['reference'] ?? ''}' == ref0).toList();
      final existing = hit.isEmpty ? null : hit.first;
      lifeBtn = Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.event, size: 18),
          label: Text(existing == null
              ? 'Life certificate due date'
              : 'Life certificate due: ${existing['expiry_date']}'),
          onPressed: () => _dateDialog(
              existing: existing,
              typeNames: const ['Life certificate'],
              reference: '${m['name']}'),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text('${m['name']}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
            '${m['relation']}${age != null ? ' · age ${approx ? '~' : ''}$age' : ''}'
            '${m['linked_customer_id'] != null ? ' · is our customer' : ''}'),
        trailing: IconButton(
            icon: const Icon(Icons.edit, size: 18),
            onPressed: () => _editMember(kind, m: m)),
      ),
      if (lifeBtn != null) lifeBtn,
    ]);
  }

  Future<void> _editMember(String kind, {Map<String, dynamic>? m}) async {
    String relation = m?['relation'] ?? (kind == 'senior' ? 'parent' : kind);
    final name = TextEditingController(text: '${m?['name'] ?? ''}');
    final year = TextEditingController(text: '${m?['approx_birth_year'] ?? ''}');
    final mobile = TextEditingController();
    final note = TextEditingController(text: '${m?['note'] ?? ''}');
    DateTime? dob = m?['dob'] != null ? DateTime.parse(m!['dob']) : null;
    String? err;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(m == null ? 'Add family member' : 'Edit family member'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (kind == 'senior')
                  DropdownButtonFormField<String>(
                    value: relation,
                    decoration: const InputDecoration(labelText: 'Relation'),
                    items: const [
                      DropdownMenuItem(value: 'parent', child: Text('Parent / in-law')),
                      DropdownMenuItem(value: 'grandparent', child: Text('Grandparent')),
                    ],
                    onChanged: (v) => set(() => relation = v ?? 'parent'),
                  ),
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name *')),
                const SizedBox(height: 8),
                Row(children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.cake),
                    label: Text(dob == null ? 'Date of birth' : _d(dob!)),
                    onPressed: () async {
                      final p = await showDatePicker(
                          context: ctx,
                          initialDate: dob ?? DateTime(2010),
                          firstDate: DateTime(1920),
                          lastDate: DateTime.now());
                      if (p != null) set(() => dob = p);
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: year,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'or approx. birth year')),
                  ),
                ]),
                if (m == null || m['linked_customer_id'] == null)
                  TextField(
                      controller: mobile,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Their mobile, if already our customer')),
                TextField(
                    controller: note,
                    decoration: const InputDecoration(labelText: 'Note')),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: const TextStyle(color: Colors.red)),
                  ),
              ]),
            ),
          ),
          actions: [
            if (m != null)
              TextButton(
                onPressed: () async {
                  await db
                      .from('family_members')
                      .update({'is_active': false}).eq('id', m['id']);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Remove'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty) {
                  set(() => err = 'Enter a name');
                  return;
                }
                final row = <String, dynamic>{
                  'head_customer_id': cid,
                  'relation': relation,
                  'name': name.text.trim(),
                  'dob': dob == null ? null : _d(dob!),
                  'approx_birth_year': int.tryParse(year.text.trim()),
                  'note': note.text.trim().isEmpty ? null : note.text.trim(),
                };
                try {
                  final mob = mobile.text.trim();
                  if (mob.isNotEmpty) {
                    final hit = await db
                        .from('customers')
                        .select('id')
                        .eq('mobile_number', mob)
                        .ilike('name', name.text.trim())
                        .neq('id', cid)
                        .limit(1);
                    if (hit.isNotEmpty) {
                      row['linked_customer_id'] = hit.first['id'];
                      _snack('Linked to existing customer');
                    }
                  }
                  if (m == null) {
                    await db.from('family_members').insert(row);
                  } else {
                    await db.from('family_members').update(row).eq('id', m['id']);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  set(() => err = 'Could not save: $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    _refresh();
  }

  // ---------- vehicles ----------
  Widget _vehiclesCard(Rows veh, Rows exp) {
    return _card(
      'Vehicles',
      [
        if (veh.isEmpty)
          const Text('None added', style: TextStyle(color: Colors.grey)),
        for (final v in veh) ...[
          const Divider(),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${_cls[v['vehicle_class']] ?? ''} · ${v['vehicle_number']}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: (v['make_model'] ?? '').toString().isEmpty
                ? null
                : Text('${v['make_model']}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, size: 18),
              tooltip: 'Remove vehicle',
              onPressed: () async {
                await db.from('vehicles').update({'is_active': false}).eq('id', v['id']);
                _refresh();
              },
            ),
          ),
          for (final e in exp.where((e) => e['vehicle_id'] == v['id']))
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 16),
              leading: Icon(Icons.event,
                  color: _dateColor(DateTime.parse(e['expiry_date']))),
              title: Text('${e['expiry_types']?['name'] ?? ''}'),
              subtitle: Text('${e['expiry_date']}'),
              onTap: () => _dateDialog(
                  existing: e,
                  typeNames: _vehTypes,
                  reference: '${v['vehicle_number']}',
                  vehicleId: v['id'] as String),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add date (insurance, PUCC ...)'),
              onPressed: () => _dateDialog(
                  typeNames: _vehTypes,
                  reference: '${v['vehicle_number']}',
                  vehicleId: v['id'] as String),
            ),
          ),
        ],
      ],
      action: TextButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add vehicle'),
          onPressed: _addVehicle),
    );
  }

  Future<void> _addVehicle() async {
    String cls = 'two_wheeler';
    final num = TextEditingController();
    final model = TextEditingController();
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Add vehicle'),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                value: cls,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  for (final e in _cls.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value))
                ],
                onChanged: (v) => set(() => cls = v ?? cls),
              ),
              TextField(
                  controller: num,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Vehicle number *')),
              TextField(
                  controller: model,
                  decoration: const InputDecoration(labelText: 'Make / model (optional)')),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(color: Colors.red)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (num.text.trim().isEmpty) {
                  set(() => err = 'Enter the vehicle number');
                  return;
                }
                try {
                  await db.from('vehicles').insert({
                    'customer_id': cid,
                    'vehicle_class': cls,
                    'vehicle_number': num.text.trim().toUpperCase(),
                    'make_model': model.text.trim().isEmpty ? null : model.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  set(() => err = 'Could not save (already added?): $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    _refresh();
  }

  Future<void> _dateDialog({
    Map<String, dynamic>? existing,
    required List<String> typeNames,
    required String reference,
    String? vehicleId,
  }) async {
    final all = await ref.read(expiryTypesProvider.future);
    final types = all.where((t) => typeNames.contains(t['name'])).toList();
    if (!mounted) return;
    String? typeId = existing?['expiry_type_id'] as String? ??
        (types.length == 1 ? types.first['id'] as String : null);
    DateTime? date =
        existing != null ? DateTime.parse(existing['expiry_date']) : null;
    String? err;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(existing == null ? 'Add due date' : 'Edit due date'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                value: types.any((t) => t['id'] == typeId) ? typeId : null,
                decoration: const InputDecoration(labelText: 'What expires'),
                items: [
                  for (final t in types)
                    DropdownMenuItem(value: t['id'] as String, child: Text('${t['name']}'))
                ],
                onChanged: existing == null ? (v) => set(() => typeId = v) : null,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(date == null ? 'Pick expiry date' : _d(date!)),
                onPressed: () async {
                  final p = await showDatePicker(
                      context: ctx,
                      initialDate: date ?? DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100));
                  if (p != null) set(() => date = p);
                },
              ),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(color: Colors.red)),
                ),
            ]),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await db
                      .from('customer_expiries')
                      .update({'is_active': false}).eq('id', existing['id']);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Remove'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (typeId == null || date == null) {
                  set(() => err = 'Pick what expires and the date');
                  return;
                }
                final row = <String, dynamic>{
                  'customer_id': cid,
                  'expiry_type_id': typeId,
                  'reference': reference.toUpperCase(),
                  'expiry_date': _d(date!),
                  'vehicle_id': vehicleId,
                };
                try {
                  if (existing == null) {
                    await db.from('customer_expiries').insert(row);
                  } else {
                    await db
                        .from('customer_expiries')
                        .update(row)
                        .eq('id', existing['id']);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  set(() => err = 'Could not save (already recorded?): $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    ref.invalidate(customerExpiriesProvider(cid));
  }

  // ---------- history ----------
  Widget _historyCard(Rows hist) => _card('Service history', [
        if (hist.isEmpty)
          const Text('No services yet', style: TextStyle(color: Colors.grey)),
        for (final h in hist)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${h['services']?['name'] ?? ''}'),
            subtitle: Text(
                '${'${h['created_at']}'.substring(0, 10)} · ${h['status']} · ₹${h['amount']}'),
          ),
      ]);
}