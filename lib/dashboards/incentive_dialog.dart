import 'package:flutter/material.dart';

/// Returns true to pay with the incentive, false without it, null if cancelled.
Future<bool?> confirmPayroll(
  BuildContext context, {
  required String name,
  required String month,
  required double salary,
  required double incentive,
}) {
  var give = true;
  return showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) {
        final total = salary + (give ? incentive : 0);
        return AlertDialog(
          title: const Text('Confirm Payment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$name, $month'),
              Text('Salary: ₹${salary.toStringAsFixed(2)}'),
              if (incentive > 0)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Give incentive ₹${incentive.toStringAsFixed(2)}'),
                  value: give,
                  onChanged: (v) => setState(() => give = v),
                ),
              Text('Total: ₹${total.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(c, give), child: const Text('Mark Paid')),
          ],
        );
      },
    ),
  );
}
