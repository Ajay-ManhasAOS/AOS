import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../dashboards/customer_detail_screen.dart';

enum _Status { overdue, soon, valid, none }

class _Row {
  final String customerId;
  final String customerName;
  final String mobile;
  final String typeName;
  final String vehicleNumber;
  final String vehicleClass;
  final String makeModel;
  final String reference;
  final String note;
  final DateTime? expiry;
  final int windowDays;
  _Row({
    required this.customerId,
    required this.customerName,
    required this.mobile,
    required this.typeName,
    required this.vehicleNumber,
    required this.vehicleClass,
    required this.makeModel,
    required this.reference,
    required this.note,
    required this.expiry,
    required this.windowDays,
  });
}

class VehicleDataScreen extends StatefulWidget {
  const VehicleDataScreen({super.key});
  @override
  State<VehicleDataScreen> createState() => _VehicleDataScreenState();
}

class _VehicleDataScreenState extends State<VehicleDataScreen> {
  final supabase = Supabase.instance.client;
  final _df = DateFormat('dd MMM yyyy');
  bool _loading = true;
  String? _error;
  List<_Row> _all = [];
  List<String> _types = [];
  _Status? _statusFilter;
  String? _typeFilter;
  String _query = '';
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    _today = DateTime.utc(n.year, n.month, n.day);
    _load();
  }

  String _cls(String? c) {
    if (c == null || c.isEmpty) return '';
    final s = c.replaceAll('_', ' ');
    return s[0].toUpperCase() + s.substring(1);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final expiries = await supabase
          .from('customer_expiries')
          .select('id, customer_id, expiry_type_id, reference, expiry_date, note, vehicle_id')
          .eq('is_active', true);
      final types = await supabase.from('expiry_types').select('id, name, remind_before_days');
      final vehicles = await supabase
          .from('vehicles')
          .select('id, customer_id, vehicle_class, vehicle_number, make_model')
          .eq('is_active', true);
      final customers = await supabase.from('customers').select('id, name, mobile_number');

      final typeById = {for (final t in types) t['id'] as String: t};
      final vehById = {for (final v in vehicles) v['id'] as String: v};
      final custById = {for (final c in customers) c['id'] as String: c};

      final rows = <_Row>[];
      final vehiclesWithDates = <String>{};

      for (final e in expiries) {
        final cust = custById[e['customer_id']];
        final type = typeById[e['expiry_type_id']];
        final veh = e['vehicle_id'] == null ? null : vehById[e['vehicle_id']];
        if (e['vehicle_id'] != null) vehiclesWithDates.add(e['vehicle_id'] as String);
        final d = e['expiry_date'] == null ? null : DateTime.parse(e['expiry_date'] as String);
        final win = (type?['remind_before_days'] as num?)?.toInt() ?? 14;
        rows.add(_Row(
          customerId: e['customer_id'] as String,
          customerName: (cust?['name'] ?? 'Unknown').toString(),
          mobile: (cust?['mobile_number'] ?? '').toString(),
          typeName: (type?['name'] ?? 'Other').toString(),
          vehicleNumber: (veh?['vehicle_number'] ?? '').toString(),
          vehicleClass: _cls(veh?['vehicle_class'] as String?),
          makeModel: (veh?['make_model'] ?? '').toString(),
          reference: (e['reference'] ?? '').toString(),
          note: (e['note'] ?? '').toString(),
          expiry: d == null ? null : DateTime.utc(d.year, d.month, d.day),
          windowDays: win > 0 ? win : 14,
        ));
      }

      // Vehicles that have no date saved yet
      for (final v in vehicles) {
        if (vehiclesWithDates.contains(v['id'])) continue;
        final cust = custById[v['customer_id']];
        rows.add(_Row(
          customerId: v['customer_id'] as String,
          customerName: (cust?['name'] ?? 'Unknown').toString(),
          mobile: (cust?['mobile_number'] ?? '').toString(),
          typeName: 'No date saved',
          vehicleNumber: (v['vehicle_number'] ?? '').toString(),
          vehicleClass: _cls(v['vehicle_class'] as String?),
          makeModel: (v['make_model'] ?? '').toString(),
          reference: '',
          note: '',
          expiry: null,
          windowDays: 14,
        ));
      }

      rows.sort((a, b) {
        if (a.expiry == null && b.expiry == null) return a.customerName.compareTo(b.customerName);
        if (a.expiry == null) return 1;
        if (b.expiry == null) return -1;
        return a.expiry!.compareTo(b.expiry!);
      });

      setState(() {
        _all = rows;
        _types = types.map<String>((t) => (t['name'] ?? '').toString()).where((s) => s.isNotEmpty).toList()..sort();
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  int? _days(_Row r) => r.expiry?.difference(_today).inDays;

  _Status _status(_Row r) {
    final d = _days(r);
    if (d == null) return _Status.none;
    if (d < 0) return _Status.overdue;
    if (d <= r.windowDays) return _Status.soon;
    return _Status.valid;
  }

  Color _color(_Status s) {
    switch (s) {
      case _Status.overdue:
        return Colors.red;
      case _Status.soon:
        return Colors.orange.shade800;
      case _Status.valid:
        return Colors.green.shade700;
      case _Status.none:
        return Colors.grey;
    }
  }

  String _label(_Row r) {
    final d = _days(r);
    switch (_status(r)) {
      case _Status.overdue:
        return 'Overdue ${-d!} d';
      case _Status.soon:
        return d == 0 ? 'Due today' : 'Due in $d d';
      case _Status.valid:
        return 'Valid';
      case _Status.none:
        return 'No date';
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
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open customer: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final counts = {for (final s in _Status.values) s: 0};
    for (final r in _all) {
      counts[_status(r)] = counts[_status(r)]! + 1;
    }
    final shown = _all.where((r) {
      if (_statusFilter != null && _status(r) != _statusFilter) return false;
      if (_typeFilter != null && r.typeName != _typeFilter) return false;
      if (q.isEmpty) return true;
      return '${r.customerName} ${r.mobile} ${r.vehicleNumber} ${r.reference} ${r.typeName} ${r.makeModel}'
          .toLowerCase()
          .contains(q);
    }).toList();

    Widget chip(String label, _Status? s, int n) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text('$label $n'),
            selected: _statusFilter == s,
            onSelected: (_) => setState(() => _statusFilter = s),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Vehicles & Expiries')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            chip('All', null, _all.length),
                            chip('Overdue', _Status.overdue, counts[_Status.overdue]!),
                            chip('Due soon', _Status.soon, counts[_Status.soon]!),
                            chip('Valid', _Status.valid, counts[_Status.valid]!),
                            chip('No date', _Status.none, counts[_Status.none]!),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Search vehicle no., customer, mobile, reference',
                                isDense: true,
                              ),
                              onChanged: (v) => setState(() => _query = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DropdownButton<String?>(
                            value: _typeFilter,
                            hint: const Text('Type'),
                            items: [
                              const DropdownMenuItem<String?>(value: null, child: Text('All types')),
                              ..._types.map((t) => DropdownMenuItem<String?>(value: t, child: Text(t))),
                            ],
                            onChanged: (v) => setState(() => _typeFilter = v),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text('${shown.length} record${shown.length == 1 ? '' : 's'} • nearest date first',
                                  style: const TextStyle(color: Colors.grey)),
                            ),
                            if (shown.isEmpty)
                              const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing matches.'))),
                            for (final r in shown) _card(r),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _card(_Row r) {
    final st = _status(r);
    final vehicleLine = [
      if (r.vehicleNumber.isNotEmpty) r.vehicleNumber,
      if (r.vehicleClass.isNotEmpty) r.vehicleClass,
      if (r.makeModel.isNotEmpty) r.makeModel,
    ].join(' • ');
    final second = [
      if (r.mobile.isNotEmpty) r.mobile,
      if (r.reference.isNotEmpty) 'Ref: ${r.reference}',
      if (r.note.isNotEmpty) r.note,
    ].join(' • ');
    return Card(
      child: ListTile(
        leading: Icon(Icons.circle, color: _color(st), size: 16),
        title: Text(r.customerName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${r.typeName}${vehicleLine.isEmpty ? '' : '  |  $vehicleLine'}\n$second'),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(r.expiry == null ? '—' : _df.format(r.expiry!), style: const TextStyle(fontSize: 12)),
            Text(_label(r), style: TextStyle(fontWeight: FontWeight.bold, color: _color(st), fontSize: 12)),
          ],
        ),
        onTap: () => _openCustomer(r.customerId),
      ),
    );
  }
}
