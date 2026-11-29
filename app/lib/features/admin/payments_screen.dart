import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/charts.dart';
import '../common/providers.dart';
import 'dashboard_screen.dart' show openUser;

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});
  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  DateTimeRange range = DateTimeRange(start: DateTime(DateTime.now().year, DateTime.now().month, 1), end: DateTime.now());
  Json? data;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).get('/admin/payments', query: {'from': ymd(range.start), 'to': ymd(range.end), 'pageSize': 100});
      if (mounted) setState(() => data = r as Json);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final dash = ref.watch(dashboardProvider).value;
    return Scaffold(
      appBar: AppBar(title: Text(t('payments_revenue'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (dash != null) ...[
          AppCard(child: SimpleBarChart(bars: (dash['revenue']['byMonth'] as List).map((m) => (m['month'] as String, (m['revenue'] as num).toDouble())).toList(), fmt: (v) => v >= 1000000 ? '${(v / 1000000).toStringAsFixed(1)}M' : v >= 1000 ? '${(v / 1000).round()}K' : v.round().toString())),
          const SizedBox(height: 12),
        ],
        OutlinedButton.icon(
          icon: const Icon(Icons.date_range),
          label: Text('${fmtDate(range.start, currentLocale)} → ${fmtDate(range.end, currentLocale)}'),
          onPressed: () async {
            final r = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now(), initialDateRange: range);
            if (r != null) {
              range = r;
              _load();
            }
          },
        ),
        const SizedBox(height: 12),
        if (loading)
          const Center(child: CircularProgressIndicator())
        else if (data != null) ...[
          StatGrid(children: [
            StatTile(label: t('total'), value: money(data!['total']), icon: Icons.payments_outlined, color: okColor),
            StatTile(label: t('payments_count'), value: '${data!['count']}', icon: Icons.receipt_long),
            ...(data!['byMethod'] as List).map((m) => StatTile(label: t('pm_${m['method']}'), value: money(m['amount']), icon: Icons.account_balance_wallet_outlined)),
          ]),
          SectionTitle(t('payments')),
          ...(data!['items'] as List).map((p) => ListTile(
                leading: const CircleAvatar(child: Icon(Icons.receipt_long, size: 20)),
                title: Text('${p['user']['name']} · ${money(p['amount'])}'),
                subtitle: Text('${fmtDate(p['paidAt'], currentLocale)} · ${t('pm_${p['method']}')}${p['subscription'] != null ? ' · ${p['subscription']['months']} ${t('months')}' : ''}'),
                onTap: () => openUser(context, p['user']['id']),
              )),
        ],
      ]),
    );
  }
}
