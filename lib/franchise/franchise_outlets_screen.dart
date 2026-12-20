import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FranchiseOutletsScreen extends StatefulWidget {
  const FranchiseOutletsScreen({super.key});
  @override
  State<FranchiseOutletsScreen> createState() => _FranchiseOutletsScreenState();
}

class _FranchiseOutletsScreenState extends State<FranchiseOutletsScreen> {
  final supabase = Supabase.instance.client;
  final _df = DateFormat('dd MMM yyyy');
  final _iso = DateFormat('yyyy-MM-dd');
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await supabase
          .from('franchise_agreements')
          .select('*, branches(name, address, phone)')
          .order('start_date', ascending: false);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(d);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  String _pct(dynamic v) {
    final d = double.tryParse('$v') ?? 0;
    return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toString();
  }

  DateTime _d(dynamic v) {
    final d = DateTime.parse('$v');
    return DateTime.utc(d.year, d.month, d.day);
  }

  Future<DateTime?> _pick(BuildContext ctx, DateTime init) => showDatePicker(
        context: ctx,
        initialDate: init,
        firstDate: DateTime(2020),
        lastDate: DateTime(2045),
      );

  // ---------------- add ----------------
  Future<void> _add() async {
    final name = TextEditingController();
    final address = TextEditingController();
    final phone = TextEditingController();
    final owner = TextEditingController();
    final years = TextEditingController(text: '5');
    final aos = TextEditingController(text: '50');
    final salary = TextEditingController(text: '100');
    final due = TextEditingController(text: '1');
    final n = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    DateTime start = DateTime.utc(n.year, n.month, n.day);
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> save() async {
          final y = int.tryParse(years.text.trim());
          final a = double.tryParse(aos.text.trim());
          final s = double.tryParse(salary.text.trim());
          final dd = int.tryParse(due.text.trim());
          if (name.text.trim().isEmpty || owner.text.trim().isEmpty) {
            setD(() => err = 'Enter the outlet name and the franchisee name');
            return;
          }
          if (y == null || y < 1 || a == null || a < 0 || a > 100 || s == null || s < 0 || s > 100 ||
              dd == null || dd < 1 || dd > 28) {
            setD(() => err = 'Check the numbers: years, percentages (0–100) and due day (1–28)');
            return;
          }
          setD(() {
            busy = true;
            err = null;
          });
          try {
            await supabase.rpc('create_franchise', params: {
              'p_name': name.text.trim(),
              'p_address': address.text.trim(),
              'p_phone': phone.text.trim(),
              'p_franchisee': owner.text.trim(),
              'p_start': _iso.format(start),
              'p_years': y,
              'p_aos_pct': a,
              'p_salary_pct': s,
              'p_due_day': dd,
            });
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            setD(() {
              busy = false;
              err = e is PostgrestException ? e.message : '$e';
            });
          }
        }

        return AlertDialog(
          title: const Text('Add franchise outlet'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Outlet name (becomes a branch)')),
                TextField(controller: address, decoration: const InputDecoration(labelText: 'Address')),
                TextField(controller: phone, decoration: const InputDecoration(labelText: 'Phone')),
                TextField(controller: owner, decoration: const InputDecoration(labelText: 'Franchisee name')),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final p = await _pick(ctx, start);
                    if (p != null) setD(() => start = DateTime.utc(p.year, p.month, p.day));
                  },
                  child: Text('Agreement starts: ${_df.format(start)}'),
                ),
                TextField(
                  controller: years,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Term (years)'),
                ),
                TextField(
                  controller: aos,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'AOS share of profit (%)',
                    helperText: 'Franchisee gets the rest',
                  ),
                ),
                TextField(
                  controller: salary,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Salary + incentive counted before the split (%)',
                    helperText: '100 = whole salary is deducted, then profit is split',
                  ),
                ),
                TextField(
                  controller: due,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Statement due day of month (1–28)'),
                ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: const TextStyle(color: Colors.red)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'Saving…' : 'Create')),
          ],
        );
      }),
    );
    _load();
  }

  // ---------------- edit ----------------
  Future<void> _edit(Map<String, dynamic> r) async {
    final owner = TextEditingController(text: '${r['franchisee_name']}');
    final aos = TextEditingController(text: _pct(r['aos_share_pct']));
    final salary = TextEditingController(text: _pct(r['salary_in_pool_pct']));
    final due = TextEditingController(text: '${r['statement_due_day'] ?? 1}');
    final note = TextEditingController(text: '${r['note'] ?? ''}');
    DateTime end = _d(r['end_date']);
    String status = '${r['status']}';
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> save() async {
          final a = double.tryParse(aos.text.trim());
          final s = double.tryParse(salary.text.trim());
          final dd = int.tryParse(due.text.trim());
          if (owner.text.trim().isEmpty || a == null || a < 0 || a > 100 || s == null || s < 0 || s > 100 ||
              dd == null || dd < 1 || dd > 28) {
            setD(() => err = 'Check the name, percentages (0–100) and due day (1–28)');
            return;
          }
          setD(() {
            busy = true;
            err = null;
          });
          try {
            await supabase.from('franchise_agreements').update({
              'franchisee_name': owner.text.trim(),
              'aos_share_pct': a,
              'franchisee_share_pct': 100 - a,
              'salary_in_pool_pct': s,
              'statement_due_day': dd,
              'end_date': _iso.format(end),
              'status': status,
              'note': note.text.trim().isEmpty ? null : note.text.trim(),
            }).eq('branch_id', r['branch_id']);
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            setD(() {
              busy = false;
              err = e is PostgrestException ? e.message : '$e';
            });
          }
        }

        return AlertDialog(
          title: Text('${(r['branches'] as Map?)?['name'] ?? 'Outlet'}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(controller: owner, decoration: const InputDecoration(labelText: 'Franchisee name')),
                TextField(
                  controller: aos,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'AOS share of profit (%)'),
                ),
                TextField(
                  controller: salary,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Salary + incentive counted before the split (%)'),
                ),
                TextField(
                  controller: due,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Statement due day (1–28)'),
                ),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('Draft')),
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(value: 'terminated', child: Text('Terminated')),
                  ],
                  onChanged: (v) => setD(() => status = v ?? status),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final p = await _pick(ctx, end);
                    if (p != null) setD(() => end = DateTime.utc(p.year, p.month, p.day));
                  },
                  child: Text('Agreement ends: ${_df.format(end)}'),
                ),
                TextField(controller: note, decoration: const InputDecoration(labelText: 'Note')),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Changes apply to months that are not finalised yet. Finalised months keep their saved figures.',
                      style: TextStyle(color: Colors.grey, fontSize: 12)),
                ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: const TextStyle(color: Colors.red)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'Saving…' : 'Save')),
          ],
        );
      }),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Franchise Outlets')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_business),
        label: const Text('Add outlet'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 90), children: [
                    if (_rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('No franchise outlets yet. Tap Add outlet.')),
                      ),
                    for (final r in _rows)
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.storefront)),
                          title: Text('${(r['branches'] as Map?)?['name'] ?? ''} — ${r['franchisee_name']}'),
                          subtitle: Text(
                            '${_df.format(_d(r['start_date']))} to ${_df.format(_d(r['end_date']))}\n'
                            'AOS ${_pct(r['aos_share_pct'])}% / Franchisee ${_pct(r['franchisee_share_pct'])}%'
                            ' • salary counted ${_pct(r['salary_in_pool_pct'])}%'
                            ' • statement due day ${r['statement_due_day']}',
                          ),
                          isThreeLine: true,
                          trailing: Chip(label: Text('${r['status']}')),
                          onTap: () => _edit(r),
                        ),
                      ),
                  ]),
                ),
    );
  }
}
