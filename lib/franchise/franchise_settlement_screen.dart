import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FranchiseSettlementScreen extends StatefulWidget {
  const FranchiseSettlementScreen({super.key});
  @override
  State<FranchiseSettlementScreen> createState() => _FranchiseSettlementScreenState();
}

class _FranchiseSettlementScreenState extends State<FranchiseSettlementScreen> {
  final supabase = Supabase.instance.client;
  final _money = NumberFormat('#,##0.00');
  final _df = DateFormat('dd MMM yyyy');
  final _mf = DateFormat('MMMM yyyy');
  final _iso = DateFormat('yyyy-MM-dd');

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _agreements = [];
  String? _branchId;
  late DateTime _month; // first day of month
  late DateTime _today;
  Map<String, dynamic>? _calc;
  List<Map<String, dynamic>> _settled = [];
  List<Map<String, dynamic>> _payments = [];

  @override
  void initState() {
    super.initState();
    final n = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    _today = DateTime.utc(n.year, n.month, n.day);
    _month = DateTime.utc(n.year, n.month, 1);
    _load();
  }

  double _n(dynamic v) => double.tryParse('$v') ?? 0;
  String _rs(dynamic v) {
    final d = _n(v);
    return '${d < 0 ? '-' : ''}₹${_money.format(d.abs())}';
  }

  Map<String, dynamic>? get _agreement {
    for (final a in _agreements) {
      if (a['branch_id'] == _branchId) return a;
    }
    return null;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_agreements.isEmpty) {
        final a = await supabase
            .from('franchise_agreements')
            .select('branch_id, franchisee_name, statement_due_day, status, branches(name)');
        _agreements = List<Map<String, dynamic>>.from(a);
        if (_agreements.isNotEmpty) _branchId ??= _agreements.first['branch_id'] as String;
      }
      if (_branchId == null) {
        setState(() => _loading = false);
        return;
      }
      final calc = await supabase.rpc('franchise_settlement_calc',
          params: {'p_branch': _branchId, 'p_month': _iso.format(_month)});
      final settled = await supabase
          .from('franchise_settlements')
          .select()
          .eq('branch_id', _branchId!)
          .order('month');
      final pays = await supabase
          .from('franchise_payments')
          .select()
          .eq('branch_id', _branchId!)
          .order('paid_on', ascending: false);
      setState(() {
        _calc = Map<String, dynamic>.from(calc as Map);
        _settled = List<Map<String, dynamic>>.from(settled);
        _payments = List<Map<String, dynamic>>.from(pays);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  void _shift(int delta) {
    setState(() => _month = DateTime.utc(_month.year, _month.month + delta, 1));
    _load();
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(String fn, String confirm) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_mf.format(_month)),
        content: Text(confirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc(fn, params: {'p_branch': _branchId, 'p_month': _iso.format(_month)});
      await _load();
    } catch (e) {
      _snack(e is PostgrestException ? e.message : '$e');
    }
  }

  Future<void> _addPayment() async {
    final amt = TextEditingController();
    final ref = TextEditingController();
    String method = 'bank_transfer';
    DateTime date = _today;
    String? err;
    bool busy = false;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> save() async {
          final a = double.tryParse(amt.text.trim());
          if (a == null || a <= 0) {
            setD(() => err = 'Enter the amount paid');
            return;
          }
          setD(() {
            busy = true;
            err = null;
          });
          try {
            await supabase.from('franchise_payments').insert({
              'branch_id': _branchId,
              'paid_on': _iso.format(date),
              'amount': a,
              'method': method,
              'reference': ref.text.trim().isEmpty ? null : ref.text.trim(),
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
          title: const Text('Payment to franchisee'),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: amt,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount paid (₹)'),
              ),
              DropdownButtonFormField<String>(
                value: method,
                decoration: const InputDecoration(labelText: 'Method'),
                items: const [
                  DropdownMenuItem(value: 'bank_transfer', child: Text('Bank transfer')),
                  DropdownMenuItem(value: 'upi', child: Text('UPI')),
                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                ],
                onChanged: (v) => setD(() => method = v ?? method),
              ),
              TextField(controller: ref, decoration: const InputDecoration(labelText: 'Reference (optional)')),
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
                child: Text('Paid on: ${_df.format(date)}'),
              ),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: const TextStyle(color: Colors.red)),
                ),
            ]),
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

  Widget _line(String k, String v, {bool bold = false, Color? color, String? hint}) {
    final st = TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: st),
            if (hint != null) Text(hint, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ]),
        ),
        Text(v, style: st),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Franchise Settlement')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : _agreements.isEmpty || _calc == null
                  ? const Center(child: Text('No franchise agreement found.'))
                  : RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  Widget _body() {
    final c = _calc!;
    final a = _agreement!;
    final finalised = c['finalised'] == true;
    final nextStart = DateTime.utc(_month.year, _month.month + 1, 1);
    final over = !nextStart.isAfter(_today);
    final dueDay = (a['statement_due_day'] as num?)?.toInt() ?? 1;
    final due = DateTime.utc(_month.year, _month.month + 1, dueDay);
    final loss = _n(c['loss_draw']);
    final restored = _n(c['restored']);
    final payable = _n(c['franchisee_share']);
    final totalShare = _settled.fold<double>(0, (s, r) => s + _n(r['franchisee_share']));
    final totalPaid = _payments.fold<double>(0, (s, r) => s + _n(r['amount']));
    final balance = totalShare - totalPaid;
    final warns = <String>[];
    if (!finalised) {
      if (_n(c['staff_without_payroll']) > 0) {
        warns.add('${c['staff_without_payroll']} staff at this outlet have no payroll run for the month yet.');
      }
      if (_n(c['pending_expenses']) > 0) {
        warns.add('${c['pending_expenses']} expense(s) at this outlet are still pending approval.');
      }
      if (c['earlier_months_open'] == true) warns.add('An earlier month is not finalised yet.');
      if (!over) warns.add('This month is not over yet. Figures are live.');
    }
    final bName = (a['branches'] as Map?)?['name'] ?? '';

    return ListView(padding: const EdgeInsets.all(12), children: [
      Card(
        child: ListTile(
          title: Text('$bName — ${a['franchisee_name']}'),
          subtitle: Text('Statement for ${_mf.format(_month)} due ${_df.format(due)}'),
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
        Text(_mf.format(_month), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
        const SizedBox(width: 8),
        Chip(
          label: Text(finalised ? 'Finalised' : 'Open'),
          backgroundColor: finalised ? Colors.green.shade100 : Colors.orange.shade100,
        ),
      ]),
      for (final w in warns)
        Card(
          color: Colors.orange.shade50,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              const Icon(Icons.warning_amber, color: Colors.orange),
              const SizedBox(width: 8),
              Expanded(child: Text(w)),
            ]),
          ),
        ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            _line('Eligible revenue', _rs(c['eligible_revenue']), hint: 'Service charge received, after govt fees'),
            _line('Salary + incentive', '-${_rs(c['salary_in_pool'])}',
                hint: 'Outlet staff, as paid through payroll'),
            _line('Approved expenses', '-${_rs(c['expenses_total'])}'),
            const Divider(),
            _line('Result for the month', _rs(c['pool']), bold: true, color: _n(c['pool']) < 0 ? Colors.red : null),
            if (_n(c['deficit_before']) > 0)
              _line('Pool shortfall brought forward', _rs(c['deficit_before'])),
            if (loss > 0) ...[
              _line('Loss covered from the joint capital', _rs(loss), color: Colors.red),
              _line('  AOS 50% / Franchisee 50%',
                  '${_rs(c['loss_aos_share'])} / ${_rs(c['loss_franchisee_share'])}'),
            ],
            if (restored > 0) _line('Used to refill the joint capital', '-${_rs(restored)}'),
            _line('Distributable profit', _rs(c['distributable']), bold: true),
            const Divider(),
            _line('AOS share', _rs(c['aos_share'])),
            _line('Franchisee share (AOS pays)', _rs(payable), bold: true, color: Colors.indigo),
            if (_n(c['deficit_after']) > 0)
              _line('Pool shortfall carried forward', _rs(c['deficit_after']), color: Colors.red),
          ]),
        ),
      ),
      if (!finalised)
        FilledButton.icon(
          icon: const Icon(Icons.lock),
          label: const Text('Finalise this month'),
          onPressed: over
              ? () => _run('franchise_settlement_finalize',
                  'Lock these figures? You can reopen the latest month later if needed.')
              : null,
        )
      else
        OutlinedButton.icon(
          icon: const Icon(Icons.lock_open),
          label: const Text('Reopen this month'),
          onPressed: () => _run('franchise_settlement_reopen',
              'Reopen this month? Only the latest finalised month can be reopened.'),
        ),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Owed to franchisee (finalised months)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            _line('Total share', _rs(totalShare)),
            _line('Paid so far', '-${_rs(totalPaid)}'),
            const Divider(),
            _line('Balance to pay', _rs(balance), bold: true, color: balance > 0.005 ? Colors.red : Colors.green.shade700),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.payments),
                label: const Text('Record payment'),
                onPressed: _addPayment,
              ),
            ),
          ]),
        ),
      ),
      if (_settled.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Finalised months', style: TextStyle(fontWeight: FontWeight.bold)),
              for (final r in _settled)
                _line(_mf.format(DateTime.parse('${r['month']}')),
                    'share ${_rs(r['franchisee_share'])}',
                    hint: 'Result ${_rs(r['pool'])} • AOS share ${_rs(r['aos_share'])}'),
            ]),
          ),
        ),
      if (_payments.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Payments made', style: TextStyle(fontWeight: FontWeight.bold)),
              for (final p in _payments)
                _line(_df.format(DateTime.parse('${p['paid_on']}')), _rs(p['amount']),
                    hint: '${p['method']}${(p['reference'] ?? '').toString().isEmpty ? '' : ' • ${p['reference']}'}'),
            ]),
          ),
        ),
      const SizedBox(height: 40),
    ]);
  }
}
