import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../dashboards/customer_detail_screen.dart';

class InsurancePoliciesScreen extends StatefulWidget {
  const InsurancePoliciesScreen({super.key});
  @override
  State<InsurancePoliciesScreen> createState() => _InsurancePoliciesScreenState();
}

class _InsurancePoliciesScreenState extends State<InsurancePoliciesScreen> {
  final supabase = Supabase.instance.client;
  final _df = DateFormat('dd MMM yyyy');
  final _iso = DateFormat('yyyy-MM-dd');
  bool _loading = true;
  String? _error;
  bool _isAdmin = false;
  String? _myBranch;
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _branches = [];
  String _filter = 'expected';
  late DateTime _today;

  static const _products = ['Two-wheeler', 'Car', 'Commercial vehicle', 'Health', 'Life', 'Other'];
  static const _methods = ['bank_transfer', 'upi', 'cash', 'card'];

  @override
  void initState() {
    super.initState();
    final n = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    _today = DateTime.utc(n.year, n.month, n.day);
    _load();
  }

  double _n(dynamic v) => double.tryParse('$v') ?? 0;
  String _rs(dynamic v) => '₹${NumberFormat('#,##0.##').format(_n(v))}';
  DateTime? _d(dynamic v) {
    if (v == null) return null;
    final d = DateTime.parse('$v');
    return DateTime.utc(d.year, d.month, d.day);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final role = await supabase.rpc('my_role');
      final br = await supabase.rpc('my_branch');
      final rows = await supabase
          .from('commission_receivables')
          .select('*, customers(name, mobile_number)')
          .order('sale_date', ascending: false);
      var branches = <Map<String, dynamic>>[];
      if (role == 'admin') {
        final b = await supabase.from('branches').select('id, name').order('name');
        branches = List<Map<String, dynamic>>.from(b);
      }
      setState(() {
        _isAdmin = role == 'admin';
        _myBranch = br?.toString();
        _rows = List<Map<String, dynamic>>.from(rows);
        _branches = branches;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  // expected / overdue (more than 35 days since sale and still unpaid) / received / written_off
  String _status(Map<String, dynamic> r) {
    final s = (r['status'] ?? 'expected').toString();
    if (s != 'expected') return s;
    final sale = _d(r['sale_date']);
    if (sale != null && _today.difference(sale).inDays > 35) return 'overdue';
    return 'expected';
  }

  Color _color(String s) {
    switch (s) {
      case 'received':
        return Colors.green.shade700;
      case 'overdue':
        return Colors.red;
      case 'written_off':
        return Colors.grey;
      default:
        return Colors.orange.shade800;
    }
  }

  String _label(String s) {
    switch (s) {
      case 'received':
        return 'Received';
      case 'overdue':
        return 'Overdue';
      case 'written_off':
        return 'Written off';
      default:
        return 'Expected';
    }
  }

  Future<void> _openCustomer(String id) async {
    try {
      final c = await supabase.from('customers').select().eq('id', id).single();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CustomerDetailScreen(customer: Map<String, dynamic>.from(c))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open customer: $e')));
    }
  }

  // ---------------- add policy ----------------
  Future<void> _addPolicy() async {
    Map<String, dynamic>? customer;
    String product = _products.first;
    bool firmPaid = false;
    DateTime saleDate = _today;
    DateTime? expiry;
    String? branchId = _myBranch ?? (_branches.isNotEmpty ? _branches.first['id'].toString() : null);
    final vehicle = TextEditingController();
    final ref = TextEditingController();
    final insurer = TextEditingController();
    final premium = TextEditingController();
    final commission = TextEditingController();
    final collected = TextEditingController();
    final note = TextEditingController();
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> pickDate(bool isSale) async {
          final init = isSale ? saleDate : (expiry ?? _today.add(const Duration(days: 365)));
          final p = await showDatePicker(
            context: ctx,
            initialDate: init,
            firstDate: DateTime(2020),
            lastDate: DateTime(2035),
          );
          if (p != null) {
            setD(() {
              final v = DateTime.utc(p.year, p.month, p.day);
              if (isSale) {
                saleDate = v;
              } else {
                expiry = v;
              }
            });
          }
        }

        Future<void> save() async {
          final prem = double.tryParse(premium.text.trim());
          final com = double.tryParse(commission.text.trim());
          if (customer == null) {
            setD(() => err = 'Choose a customer');
            return;
          }
          if (prem == null || com == null) {
            setD(() => err = 'Enter premium and expected commission');
            return;
          }
          if (branchId == null) {
            setD(() => err = 'Choose a branch');
            return;
          }
          setD(() {
            busy = true;
            err = null;
          });
          try {
            await supabase.from('commission_receivables').insert({
              'customer_id': customer!['id'],
              'branch_id': branchId,
              'insurer': insurer.text.trim().isEmpty ? 'Turtlemint' : insurer.text.trim(),
              'product': product,
              'vehicle_number': vehicle.text.trim().isEmpty ? null : vehicle.text.trim().toUpperCase(),
              'turtlemint_ref': ref.text.trim().isEmpty ? null : ref.text.trim(),
              'sale_date': _iso.format(saleDate),
              'expiry_date': expiry == null ? null : _iso.format(expiry!),
              'premium': prem,
              'commission_expected': com,
              'expected_on': _iso.format(saleDate.add(const Duration(days: 30))),
              'premium_paid_by': firmPaid ? 'firm' : 'customer_direct',
              'premium_paid_to_insurer': firmPaid ? prem : 0,
              'premium_collected_from_customer':
                  firmPaid ? (double.tryParse(collected.text.trim()) ?? prem) : 0,
              'note': note.text.trim().isEmpty ? null : note.text.trim(),
            });
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            setD(() {
              busy = false;
              err = e is PostgrestException ? e.message : e.toString();
            });
          }
        }

        return AlertDialog(
          title: const Text('Add insurance policy'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.person_search),
                    label: Text(customer == null
                        ? 'Choose customer'
                        : '${customer!['name']}  (${customer!['mobile_number'] ?? ''})'),
                    onPressed: () async {
                      final c = await showDialog<Map<String, dynamic>>(
                        context: ctx,
                        builder: (_) => const _CustomerPicker(),
                      );
                      if (c != null) setD(() => customer = c);
                    },
                  ),
                  if (_isAdmin && _branches.isNotEmpty)
                    DropdownButtonFormField<String>(
                      value: branchId,
                      decoration: const InputDecoration(labelText: 'Branch'),
                      items: [
                        for (final b in _branches)
                          DropdownMenuItem(value: b['id'].toString(), child: Text('${b['name']}')),
                      ],
                      onChanged: (v) => setD(() => branchId = v),
                    ),
                  DropdownButtonFormField<String>(
                    value: product,
                    decoration: const InputDecoration(labelText: 'Product'),
                    items: [for (final p in _products) DropdownMenuItem(value: p, child: Text(p))],
                    onChanged: (v) => setD(() => product = v ?? product),
                  ),
                  TextField(
                    controller: vehicle,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Vehicle number (if any)'),
                  ),
                  TextField(
                    controller: ref,
                    decoration: const InputDecoration(labelText: 'Turtlemint ref (last 5 digits)'),
                  ),
                  TextField(
                    controller: insurer,
                    decoration: const InputDecoration(labelText: 'Insurer (optional)'),
                  ),
                  TextField(
                    controller: premium,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Premium (₹)'),
                  ),
                  TextField(
                    controller: commission,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Expected commission (₹)'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('We paid the premium (customer paid us)'),
                    value: firmPaid,
                    onChanged: (v) => setD(() => firmPaid = v ?? false),
                  ),
                  if (firmPaid)
                    TextField(
                      controller: collected,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Customer paid us (₹)',
                        helperText: 'Leave blank if same as premium',
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => pickDate(true),
                        child: Text('Sale: ${_df.format(saleDate)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => pickDate(false),
                        child: Text(expiry == null ? 'Policy expiry' : _df.format(expiry!)),
                      ),
                    ),
                  ]),
                  TextField(
                    controller: note,
                    decoration: const InputDecoration(labelText: 'Note (optional)'),
                  ),
                  if (err != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(err!, style: const TextStyle(color: Colors.red)),
                    ),
                ],
              ),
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

  // ---------------- settle (admin) ----------------
  Future<void> _settle(Map<String, dynamic> r) async {
    final amt = TextEditingController(text: _n(r['commission_expected']).toStringAsFixed(0));
    final tds = TextEditingController(text: '0');
    final into = TextEditingController();
    String method = 'bank_transfer';
    DateTime date = _today;
    String? err;
    bool busy = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> confirm() async {
          final a = double.tryParse(amt.text.trim());
          final t = double.tryParse(tds.text.trim()) ?? 0;
          if (a == null || a <= 0) {
            setD(() => err = 'Enter the amount actually received');
            return;
          }
          setD(() {
            busy = true;
            err = null;
          });
          try {
            await supabase.rpc('settle_commission', params: {
              'p_id': r['id'],
              'p_received': a,
              'p_tds': t,
              'p_received_on': _iso.format(date),
              'p_method': method,
              'p_into': into.text.trim().isEmpty ? null : into.text.trim(),
            });
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (e) {
            setD(() {
              busy = false;
              err = e is PostgrestException ? e.message : e.toString();
            });
          }
        }

        return AlertDialog(
          title: const Text('Mark commission received'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r['customers']?['name'] ?? ''} • ${r['product'] ?? ''} ${r['vehicle_number'] ?? ''}'),
                  Text('Expected ${_rs(r['commission_expected'])}',
                      style: const TextStyle(color: Colors.grey)),
                  TextField(
                    controller: amt,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount received in bank (₹)',
                      helperText: 'After TDS, as it reached your account',
                    ),
                  ),
                  TextField(
                    controller: tds,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'TDS deducted (₹, for your records)'),
                  ),
                  DropdownButtonFormField<String>(
                    value: method,
                    decoration: const InputDecoration(labelText: 'Received by'),
                    items: [for (final m in _methods) DropdownMenuItem(value: m, child: Text(m))],
                    onChanged: (v) => setD(() => method = v ?? method),
                  ),
                  TextField(
                    controller: into,
                    decoration: const InputDecoration(labelText: 'Into which account (optional)'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime(2026),
                        lastDate: DateTime(2035),
                      );
                      if (p != null) setD(() => date = DateTime.utc(p.year, p.month, p.day));
                    },
                    child: Text('Received on: ${_df.format(date)}'),
                  ),
                  if (err != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(err!, style: const TextStyle(color: Colors.red)),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: busy ? null : confirm, child: Text(busy ? 'Saving…' : 'Mark received')),
          ],
        );
      }),
    );
    _load();
  }

  void _detail(Map<String, dynamic> r) {
    final st = _status(r);
    final cust = r['customers'] as Map<String, dynamic>?;
    Widget line(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(k, style: const TextStyle(color: Colors.grey))),
            Expanded(child: Text(v)),
          ]),
        );
    final firm = r['premium_paid_by'] == 'firm';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(cust?['name']?.toString() ?? 'Policy'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            line('Mobile', '${cust?['mobile_number'] ?? ''}'),
            line('Product', '${r['product'] ?? ''}'),
            line('Vehicle', '${r['vehicle_number'] ?? '—'}'),
            line('Turtlemint ref', '${r['turtlemint_ref'] ?? '—'}'),
            line('Insurer', '${r['insurer'] ?? '—'}'),
            line('Sale date', r['sale_date'] == null ? '—' : _df.format(_d(r['sale_date'])!)),
            line('Policy expiry', r['expiry_date'] == null ? '—' : _df.format(_d(r['expiry_date'])!)),
            line('Premium', _rs(r['premium'])),
            line('Premium paid by', firm ? 'We paid (customer paid us)' : 'Customer, directly'),
            if (firm) line('Paid to insurer', _rs(r['premium_paid_to_insurer'])),
            if (firm) line('Collected from cust.', _rs(r['premium_collected_from_customer'])),
            line('Expected commission', _rs(r['commission_expected'])),
            line('Expected around', r['expected_on'] == null ? '—' : _df.format(_d(r['expected_on'])!)),
            line('Status', _label(st)),
            if (st == 'received') ...[
              line('Received', _rs(r['commission_received'])),
              line('TDS deducted', _rs(r['tds_deducted'])),
              line('Received on', r['received_on'] == null ? '—' : _df.format(_d(r['received_on'])!)),
              line('Into', '${r['received_into'] ?? '—'}'),
            ],
            if ((r['note'] ?? '').toString().isNotEmpty) line('Note', '${r['note']}'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _openCustomer(r['customer_id'] as String);
            },
            child: const Text('Open customer'),
          ),
          if (_isAdmin && (st == 'expected' || st == 'overdue'))
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _settle(r);
              },
              child: const Text('Mark received'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{'expected': 0, 'overdue': 0, 'received': 0, 'written_off': 0};
    double owed = 0, got = 0;
    for (final r in _rows) {
      final s = _status(r);
      counts[s] = (counts[s] ?? 0) + 1;
      if (s == 'expected' || s == 'overdue') owed += _n(r['commission_expected']);
      if (s == 'received') got += _n(r['commission_received']);
    }
    final shown = _rows.where((r) {
      if (_filter == 'all') return true;
      final s = _status(r);
      if (_filter == 'expected') return s == 'expected' || s == 'overdue';
      return s == _filter;
    }).toList();

    Widget chip(String label, String key, int n) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text('$label $n'),
            selected: _filter == key,
            onSelected: (_) => setState(() => _filter = key),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Insurance Policies')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPolicy,
        icon: const Icon(Icons.add),
        label: const Text('Add policy'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(children: [
                      Expanded(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Commission to receive', style: TextStyle(color: Colors.grey, fontSize: 12)),
                              Text(_rs(owed), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            ]),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Commission received', style: TextStyle(color: Colors.grey, fontSize: 12)),
                              Text(_rs(got), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            ]),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        chip('To receive', 'expected', (counts['expected'] ?? 0) + (counts['overdue'] ?? 0)),
                        chip('Overdue', 'overdue', counts['overdue'] ?? 0),
                        chip('Received', 'received', counts['received'] ?? 0),
                        chip('All', 'all', _rows.length),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                        children: [
                          if (shown.isEmpty)
                            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing here.'))),
                          for (final r in shown) _card(r),
                        ],
                      ),
                    ),
                  ),
                ]),
    );
  }

  Widget _card(Map<String, dynamic> r) {
    final st = _status(r);
    final cust = r['customers'] as Map<String, dynamic>?;
    final second = [
      '${r['product'] ?? ''}',
      if ((r['vehicle_number'] ?? '').toString().isNotEmpty) '${r['vehicle_number']}',
      if ((r['turtlemint_ref'] ?? '').toString().isNotEmpty) 'ref ${r['turtlemint_ref']}',
    ].join(' • ');
    final sale = _d(r['sale_date']);
    final expOn = _d(r['expected_on']);
    return Card(
      child: ListTile(
        leading: Icon(Icons.circle, color: _color(st), size: 16),
        title: Text(cust?['name']?.toString() ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('$second\nSold ${sale == null ? '—' : _df.format(sale)}'
            '${st == 'received' ? '' : '  •  due around ${expOn == null ? '—' : _df.format(expOn)}'}'),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(st == 'received' ? _rs(r['commission_received']) : _rs(r['commission_expected']),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(_label(st), style: TextStyle(color: _color(st), fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
        onTap: () => _detail(r),
      ),
    );
  }
}

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker();
  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  final supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _res = [];
  bool _busy = false;

  Future<void> _search(String q) async {
    final t = q.trim().replaceAll(',', ' ');
    if (t.length < 2) {
      setState(() => _res = []);
      return;
    }
    setState(() => _busy = true);
    try {
      final d = await supabase
          .from('customers')
          .select('id, name, mobile_number')
          .or('name.ilike.%$t%,mobile_number.ilike.%$t%')
          .limit(20);
      setState(() => _res = List<Map<String, dynamic>>.from(d));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Find customer'),
      content: SizedBox(
        width: 380,
        height: 360,
        child: Column(children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Name or mobile'),
            onChanged: _search,
          ),
          if (_busy) const LinearProgressIndicator(),
          Expanded(
            child: ListView(children: [
              for (final c in _res)
                ListTile(
                  title: Text('${c['name']}'),
                  subtitle: Text('${c['mobile_number'] ?? ''}'),
                  onTap: () => Navigator.pop(context, c),
                ),
            ]),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}
