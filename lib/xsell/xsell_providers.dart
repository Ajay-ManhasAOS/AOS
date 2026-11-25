import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final db = Supabase.instance.client;
typedef Rows = List<Map<String, dynamic>>;

final servicesProvider = FutureProvider<Rows>((ref) async => Rows.from(
    await db.from('services').select('id,name,category_id,is_active').order('name')));

final categoriesProvider = FutureProvider<Rows>((ref) async =>
    Rows.from(await db.from('service_categories').select('id,name').order('name')));

final groupsProvider = FutureProvider<Rows>((ref) async => Rows.from(await db
    .from('service_groups')
    .select('*, service_group_members(service_id)')
    .order('name')));

final rulesProvider = FutureProvider<Rows>((ref) async =>
    Rows.from(await db.from('xsell_rules').select().order('created_at')));

final unmappedProvider = FutureProvider<Rows>((ref) async => Rows.from(
    await db.from('v_xsell_unmapped_services').select().order('name')));

 final followupsProvider =
    FutureProvider.autoDispose.family<Rows, bool>((ref, upcoming) async {
  String d(DateTime t) => t.toIso8601String().substring(0, 10);
  final now = DateTime.now();
  final today = d(now);
  final base = db
      .from('xsell_opportunities')
      .select('id,kind,status,due_date,expires_on,note, detail,'
          'customers(name,mobile_number),branches(name),'
          'offer:services!offer_service_id(name),'
          'source:service_requests!source_request_id(services(name)),'
          'xsell_rules(pitch),service_groups(pitch)')
      .inFilter('status', ['open', 'contacted']);
  final res = upcoming
      ? await base
          .gt('due_date', today)
          .lte('due_date', d(now.add(const Duration(days: 14))))
          .order('due_date')
      : await base.lte('due_date', today).gte('expires_on', today).order('due_date');
  return Rows.from(res);
});

final expiryTypesProvider = FutureProvider<Rows>((ref) async => Rows.from(
    await db.from('expiry_types').select().eq('is_active', true).order('name')));

final customerExpiriesProvider =
    FutureProvider.family<Rows, String>((ref, customerId) async => Rows.from(
        await db
            .from('customer_expiries')
            .select('*, expiry_types(name, reference_label)')
            .eq('customer_id', customerId)
            .eq('is_active', true)
            .order('expiry_date')));

final ageRulesProvider = FutureProvider<Rows>((ref) async => Rows.from(
    await db.from('xsell_age_rules').select().order('age_years')));