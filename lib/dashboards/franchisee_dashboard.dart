import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../change_password_screen.dart';
import '../franchise/franchise_statement_screen.dart';
import 'data_export_screen.dart';
import 'expenses_screen.dart';
import 'leaves_screen.dart';

class FranchiseeDashboard extends StatelessWidget {
  const FranchiseeDashboard({super.key});

  Widget _tile(BuildContext context, IconData icon, Color color, String title,
          String subtitle, Widget Function() screen) =>
      Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withOpacity(0.12),
            child: Icon(icon, color: color),
          ),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => screen())),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.indigo.shade50,
      appBar: AppBar(
        title: const Text('Franchise Dashboard'),
        backgroundColor: Colors.indigo.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.lock_reset),
            tooltip: 'Change Password',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => Supabase.instance.client.auth.signOut(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _tile(context, Icons.receipt_long, Colors.indigo, 'Monthly Statements',
              'Your share, payments received and balance',
              () => const FranchiseStatementScreen()),
          _tile(context, Icons.assessment, Colors.green.shade700, 'Outlet Reports',
              'Sales and expenses of your outlet',
              () => const DataExportScreen()),
          _tile(context, Icons.receipt, Colors.blue, 'Expenses',
              'Review and approve outlet expenses', () => const ExpensesScreen()),
          _tile(context, Icons.event_busy, Colors.deepOrange, 'Leaves',
              'Review and approve staff leave requests', () => const LeavesScreen()),
        ],
      ),
    );
  }
}
