import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FranchiseStatementScreen extends StatefulWidget {
  const FranchiseStatementScreen({super.key});
  @override
  State<FranchiseStatementScreen> createState() => _FranchiseStatementScreenState();
}

class _FranchiseStatementScreenState extends State<FranchiseStatementScreen> {
  final supabase = Supabase.instance.client;
  final _money = NumberFormat('#,##0.00');
  final _df = DateFormat('dd MMM yyyy');
  final _mf = DateFormat('MMMM yyyy');
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _settled = [];
  List<Map<String, dynamic>> _payments = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  double _n(dynamic v) => double.tryParse('$v') ?? 0;
  String _rs(dynamic v) {
    final d = _n(v);
    return '${d < 0 ? '-' : ''}₹${_money.format(d.abs())}';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await supabase.from('franchise_settlements').select().order('month', ascending: false);
      final p = await supabase.from('franchise_payments').select().order('paid_on', ascending: false);
      setState(() {
        _settled = List<Map<String, dynamic>>.from(s);
        _payments = List<Map<String, dynamic>>.from(p);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  Widget _line(String k, String v, {bool bold = false, Color? color}) {
    final st = TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(k, style: st)), Text(v, style: st)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalShare = _settled.fold<double>(0, (s, r) => s + _n(r['franchisee_share']));
    final totalPaid = _payments.fold<double>(0, (s, r) => s + _n(r['amount']));
    final balance = totalShare - totalPaid;
    final shortfall = _settled.isEmpty ? 0.0 : _n(_settled.first['deficit_after']);
    return Scaffold(
      appBar: AppBar(title: const Text('Monthly Statements')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(12), children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(children: [
                          _line('Your share (finalised months)', _rs(totalShare)),
                          _line('Paid to you', '-${_rs(totalPaid)}'),
                          const Divider(),
                          _line('Balance to receive', _rs(balance),
                              bold: true, color: balance > 0.005 ? Colors.indigo : Colors.green.shade700),
                          if (shortfall > 0)
                            _line('Joint capital shortfall to refill', _rs(shortfall), color: Colors.red),
                        ]),
                      ),
                    ),
                    if (_settled.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('No monthly statement has been issued yet.')),
                      ),
                    for (final r in _settled)
                      Card(
                        child: ExpansionTile(
                          title: Text(_mf.format(DateTime.parse('${r['month']}'))),
                          subtitle: Text('Your share ${_rs(r['franchisee_share'])}'),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          children: [
                            _line('Eligible revenue', _rs(r['eligible_revenue'])),
                            _line('Salary + incentive', '-${_rs(r['salary_in_pool'])}'),
                            _line('Approved expenses', '-${_rs(r['expenses_total'])}'),
                            const Divider(),
                            _line('Result for the month', _rs(r['pool']), bold: true),
                            if (_n(r['deficit_before']) > 0)
                              _line('Shortfall brought forward', _rs(r['deficit_before'])),
                            if (_n(r['loss_draw']) > 0)
                              _line('Loss covered from joint capital', _rs(r['loss_draw']), color: Colors.red),
                            if (_n(r['restored']) > 0)
                              _line('Used to refill joint capital', '-${_rs(r['restored'])}'),
                            _line('Distributable profit', _rs(r['distributable'])),
                            _line('AOS share', _rs(r['aos_share'])),
                            _line('Your share', _rs(r['franchisee_share']), bold: true, color: Colors.indigo),
                          ],
                        ),
                      ),
                    if (_payments.isNotEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Payments received', style: TextStyle(fontWeight: FontWeight.bold)),
                            for (final p in _payments)
                              _line('${_df.format(DateTime.parse('${p['paid_on']}'))}  (${p['method']})',
                                  _rs(p['amount'])),
                          ]),
                        ),
                      ),
                  ]),
                ),
    );
  }
}
