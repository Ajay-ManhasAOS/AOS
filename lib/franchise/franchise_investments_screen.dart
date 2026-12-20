import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FranchiseInvestmentsScreen extends StatefulWidget {
  const FranchiseInvestmentsScreen({super.key});
  @override
  State<FranchiseInvestmentsScreen> createState() => _FranchiseInvestmentsScreenState();
}

class _FranchiseInvestmentsScreenState extends State<FranchiseInvestmentsScreen> {
  final supabase = Supabase.instance.client;
  final _money = NumberFormat('#,##0.##');
  final _df = DateFormat('dd MMM yyyy');
  final _iso = DateFormat('yyyy-MM-dd');

  static const _cats = [
    'Computer systems',
    'Printer/scanner',
    'Furniture',
    'Signage',
    'Electrical/network setup',
    'Shop security deposit',
    'Initial working capital',
    'Other',
  ];
  static const _equipment = {
    'Computer systems',
    'Printer/scanner',
    'Furniture',
    'Signage',
    'Electrical/network setup',
  };

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _outlets = [];
  String? _branchId;
  List<Map<String, dynamic>> _items = [];
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    _today = DateTime.utc(n.year, n.month, n.day);
    _load();
  }

  double _n(dynamic v) => double.tryParse('$v') ?? 0;
  String _rs(dynamic v) => '₹${_money.format(_n(v))}';
  String _plain(dynamic v) {
    final d = _n(v);
    return d == 0 ? '' : (d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toString());
  }

  DateTime _d(dynamic v) {
    final d = DateTime.parse('$v');
    return DateTime.utc(d.year, d.month, d.day);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_outlets.isEmpty) {
        final a = await supabase.from('franchise_agreements').select('branch_id, branches(name)');
        _outlets = List<Map<String, dynamic>>.from(a);
        if (_outlets.isNotEmpty) _branchId ??= _outlets.first['branch_id'] as String;
      }
      if (_branchId == null) {
        setState(() => _loading = false);
        return;
      }
      final items = await supabase
          .from('franchise_investments')
          .select()
          .eq('branch_id', _branchId!)
          .order('item_date', ascending: false);
      setState(() {
        _items = List<Map<String, dynamic>>.from(items);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _form({Map<String, dynamic>? ex}) async {
    final desc = TextEditingController(text: '${ex?['description'] ?? ''}');
    final aos = TextEditingController(text: ex == null ? '' : _plain(ex['aos_amount']));
    final fr = TextEditingController(text: ex == null ? '' : _plain(ex['franchisee_amount']));
    final ref = TextEditingController(text: '${ex?['reference'] ?? ''}');
    String category = '${ex?['category'] ?? _cats.first}';
    DateTime date = ex == null ? _today : _d(ex['item_date']);
    DateTime? warranty;
    bool asAsset = ex == null;
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> save() async {
          final a = double.tryParse(aos.text.trim().isEmpty ? '0' : aos.text.trim());
          final f = double.tryParse(fr.text.trim().isEmpty ? '0' : fr.text.trim());
          if (desc.text.trim().isEmpty) {
            setD(() => err = 'Describe the item');
            return;
          }
          if (a == null || f == null || a < 0 || f < 0 || a + f <= 0) {
            setD(() => err = 'Enter what AOS paid and/or what the franchisee paid');
            return;
          }
          setD(() {
            busy = true;
            err = null;
          });
          try {
            final row = {
              'branch_id': _branchId,
              'item_date': _iso.format(date),
              'category': category,
              'description': desc.text.trim(),
              'aos_amount': a,
              'franchisee_amount': f,
              'reference': ref.text.trim().isEmpty ? null : ref.text.trim(),
            };
            if (ex == null) {
              String? assetId;
              if (asAsset && _equipment.contains(category)) {
                final asset = await supabase.from('assets').insert({
                  'branch_id': _branchId,
                  'description': desc.text.trim(),
                  'purchase_date': _iso.format(date),
                  'warranty_expiry': warranty == null ? null : _iso.format(warranty!),
                  'value': a + f,
                }).select('id').single();
                assetId = asset['id'] as String;
              }
              await supabase.from('franchise_investments').insert({...row, 'asset_id': assetId});
            } else {
              await supabase.from('franchise_investments').update(row).eq('id', ex['id']);
            }
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            setD(() {
              busy = false;
              err = e is PostgrestException ? e.message : '$e';
            });
          }
        }

        Future<void> remove() async {
          final ok = await showDialog<bool>(
            context: ctx,
            builder: (c2) => AlertDialog(
              title: const Text('Delete this item?'),
              content: const Text('The linked asset record (if any) is kept.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('No')),
                FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Delete')),
              ],
            ),
          );
          if (ok != true) return;
          try {
            await supabase.from('franchise_investments').delete().eq('id', ex!['id']);
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            setD(() => err = e is PostgrestException ? e.message : '$e');
          }
        }

        return AlertDialog(
          title: Text(ex == null ? 'Add investment' : 'Edit investment'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  margin: const EdgeInsets.only(bottom: 8),
                  color: Colors.amber.shade50,
                  child: const Text(
                    'Setup and equipment only. Running costs (rent, electricity, internet) go under Expenses.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [for (final c in _cats) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setD(() => category = v ?? category),
                ),
                TextField(controller: desc, decoration: const InputDecoration(labelText: 'Item / description')),
                TextField(
                  controller: aos,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Paid by AOS (₹)'),
                ),
                TextField(
                  controller: fr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Paid by franchisee (₹)'),
                ),
                TextField(controller: ref, decoration: const InputDecoration(labelText: 'Bill / receipt reference')),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final p = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2045),
                    );
                    if (p != null) setD(() => date = DateTime.utc(p.year, p.month, p.day));
                  },
                  child: Text('Date: ${_df.format(date)}'),
                ),
                if (ex == null && _equipment.contains(category)) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Also add to the Assets register'),
                    value: asAsset,
                    onChanged: (v) => setD(() => asAsset = v ?? false),
                  ),
                  if (asAsset)
                    OutlinedButton(
                      onPressed: () async {
                        final p = await showDatePicker(
                          context: ctx,
                          initialDate: warranty ?? date.add(const Duration(days: 365)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2045),
                        );
                        if (p != null) setD(() => warranty = DateTime.utc(p.year, p.month, p.day));
                      },
                      child: Text(warranty == null ? 'Warranty expiry (optional)' : 'Warranty until ${_df.format(warranty!)}'),
                    ),
                ],
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(err!, style: const TextStyle(color: Colors.red)),
                  ),
              ]),
            ),
          ),
          actions: [
            if (ex != null) TextButton(onPressed: busy ? null : remove, child: const Text('Delete')),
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
    final sumA = _items.fold<double>(0, (s, r) => s + _n(r['aos_amount']));
    final sumF = _items.fold<double>(0, (s, r) => s + _n(r['franchisee_amount']));
    final total = sumA + sumF;
    final pA = total == 0 ? 0 : sumA * 100 / total;
    final pF = total == 0 ? 0 : sumF * 100 / total;
    final byCat = <String, List<double>>{};
    for (final r in _items) {
      final l = byCat.putIfAbsent('${r['category']}', () => [0, 0]);
      l[0] += _n(r['aos_amount']);
      l[1] += _n(r['franchisee_amount']);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Franchise Investments')),
      floatingActionButton: _branchId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _form(),
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : _outlets.isEmpty
                  ? const Center(child: Text('No franchise outlet yet. Add one under Franchise Outlets.'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 90), children: [
                        if (_outlets.length > 1)
                          DropdownButton<String>(
                            value: _branchId,
                            isExpanded: true,
                            items: [
                              for (final o in _outlets)
                                DropdownMenuItem(
                                  value: o['branch_id'] as String,
                                  child: Text('${(o['branches'] as Map?)?['name'] ?? ''}'),
                                ),
                            ],
                            onChanged: (v) {
                              setState(() => _branchId = v);
                              _load();
                            },
                          ),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(children: [
                              _row('Total invested', _rs(total), bold: true),
                              _row('AOS  (${pA.toStringAsFixed(1)}%)', _rs(sumA)),
                              _row('Franchisee  (${pF.toStringAsFixed(1)}%)', _rs(sumF)),
                            ]),
                          ),
                        ),
                        if (byCat.isNotEmpty)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('By category', style: TextStyle(fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                for (final c in _cats)
                                  if (byCat.containsKey(c))
                                    _row(c, 'AOS ${_rs(byCat[c]![0])}  •  Fr. ${_rs(byCat[c]![1])}'),
                              ]),
                            ),
                          ),
                        if (_items.isEmpty)
                          const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing recorded yet.'))),
                        for (final r in _items)
                          Card(
                            child: ListTile(
                              title: Text('${r['description']}'),
                              subtitle: Text(
                                '${r['category']} • ${_df.format(_d(r['item_date']))}\n'
                                'AOS ${_rs(r['aos_amount'])}  •  Franchisee ${_rs(r['franchisee_amount'])}'
                                '${(r['reference'] ?? '').toString().isEmpty ? '' : '  •  ${r['reference']}'}',
                              ),
                              isThreeLine: true,
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(_rs(r['total']), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  if (r['asset_id'] != null)
                                    const Text('asset', style: TextStyle(fontSize: 11, color: Colors.grey)),
                                ],
                              ),
                              onTap: () => _form(ex: r),
                            ),
                          ),
                      ]),
                    ),
    );
  }

  Widget _row(String k, String v, {bool bold = false}) {
    final st = TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(k, style: st)), Text(v, style: st)]),
    );
  }
}
