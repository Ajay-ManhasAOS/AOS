import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'customer_detail_screen.dart';

enum ApplicationFilter { pending, underProcess, overdue }

class ApplicationListScreen extends StatefulWidget {
  final ApplicationFilter filter;
  const ApplicationListScreen({super.key, required this.filter});

  @override
  State<ApplicationListScreen> createState() => _ApplicationListScreenState();
}

class _ApplicationListScreenState extends State<ApplicationListScreen> {
  final supabase = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _title {
    switch (widget.filter) {
      case ApplicationFilter.pending:
        return 'Pending applications';
      case ApplicationFilter.underProcess:
        return 'Under process';
      case ApplicationFilter.overdue:
        return 'Overdue (open over 7 days)';
    }
  }

  // Whole days since the application was created, counted in India time.
  int _daysOpen(String iso) {
    final created = DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30));
    final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(created.year, created.month, created.day))
        .inDays;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      var q = supabase
          .from('service_requests')
          .select('id, status, created_at, application_number, notes, quantity, customers(*), services(name)')
          .eq('operator_id', uid);
      if (widget.filter == ApplicationFilter.pending) {
        q = q.eq('status', 'initiated');
      } else if (widget.filter == ApplicationFilter.underProcess) {
        q = q.eq('status', 'under_process');
      } else {
        q = q.or('status.eq.initiated,status.eq.under_process');
      }
      final data = await q.order('created_at');
      var rows = List<Map<String, dynamic>>.from(data);
      if (widget.filter == ApplicationFilter.overdue) {
        rows = rows.where((r) => _daysOpen(r['created_at'] as String) > 7).toList();
      }
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e is PostgrestException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  Color _dot(int days) {
    if (days > 7) return Colors.red;
    if (days > 3) return Colors.orange;
    return Colors.green;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('${_rows.length} application${_rows.length == 1 ? '' : 's'} • oldest first',
                            style: const TextStyle(color: Colors.grey)),
                      ),
                      if (_rows.isEmpty)
                        const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing here.'))),
                      for (final r in _rows) _row(r),
                    ],
                  ),
                ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final customer = r['customers'] == null ? null : Map<String, dynamic>.from(r['customers'] as Map);
    final name = (customer?['name'] ?? 'Unknown customer').toString();
    final mobile = (customer?['mobile_number'] ?? '').toString();
    final service = (r['services']?['name'] ?? '').toString();
    final qty = (r['quantity'] as num?)?.toInt() ?? 1;
    final app = (r['application_number'] ?? '').toString();
    final days = _daysOpen(r['created_at'] as String);
    final applied = DateFormat('dd MMM').format(
        DateTime.parse(r['created_at'] as String).toUtc().add(const Duration(hours: 5, minutes: 30)));
    final status = r['status'] == 'initiated' ? 'Pending' : 'Under process';

    return Card(
      child: ListTile(
        leading: Icon(Icons.circle, color: _dot(days), size: 16),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '$service${qty > 1 ? ' × $qty' : ''}\n'
          '$mobile${app.isEmpty ? '' : ' • App no: $app'} • Applied $applied',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('$days d', style: TextStyle(fontWeight: FontWeight.bold, color: _dot(days))),
            Text(status, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        onTap: customer == null
            ? null
            : () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => CustomerDetailScreen(customer: customer)),
                ).then((_) => _load()),
      ),
    );
  }
}
