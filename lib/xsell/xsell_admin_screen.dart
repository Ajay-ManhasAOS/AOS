import 'package:flutter/material.dart';
import 'groups_tab.dart';
import 'rules_tab.dart';
import 'unmapped_tab.dart';
import 'age_rules_tab.dart';

class XsellAdminScreen extends StatelessWidget {
  const XsellAdminScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Cross-sell setup'),
            bottom: const TabBar(tabs: [
              Tab(text: 'Groups'),
              Tab(text: 'Follow-ups & renewals'),
              Tab(text: 'Unmapped'),
              Tab(text: 'Age rules'),
            ]),
          ),
          body: const TabBarView(
              children: [GroupsTab(), RulesTab(), UnmappedTab(), AgeRulesTab()]),
        ),
      );
}