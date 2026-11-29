import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/charts.dart';
import '../common/notifications_screen.dart';
import '../common/providers.dart';
import 'user_detail_screen.dart';
import 'payments_screen.dart';

class DashboardScreen extends ConsumerWidget {
  final void Function(int) onOpenTab;
  const DashboardScreen({super.key, required this.onOpenTab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dashboardProvider);
    final unread = (ref.watch(notificationsProvider).value?['unread'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('dashboard')),
        actions: [
          IconButton(
            icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_none)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(apiProvider).get('/admin/dashboard', query: {'refresh': 'true'});
          return ref.refresh(dashboardProvider.future);
        },
        child: AsyncView<Json>(
          value: d,
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (d) => _Body(d: d, onOpenTab: onOpenTab),
        ),
      ),
    );
  }
}

void openUser(BuildContext context, String id) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserDetailScreen(userId: id)));

class _Body extends StatelessWidget {
  final Json d;
  final void Function(int) onOpenTab;
  const _Body({required this.d, required this.onOpenTab});

  @override
  Widget build(BuildContext context) {
    final u = d['users'] as Json;
    final rev = d['revenue'] as Json;
    final g = d['growth'] as Json;
    final c = d['coaching'] as Json;
    final cur = rev['currency'] ?? 'IQD';
    final mom = rev['monthOverMonthPct'] as num?;
    final pending = (d['pendingRequests'] as List).cast<Json>();
    final expiring = (d['expiringSoon'] as List).cast<Json>();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
      if (pending.isNotEmpty) ...[
        SectionTitle('${t('new_requests')} (${pending.length})'),
        ...pending.take(5).map((p) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                color: warnColor.withValues(alpha: .12),
                onTap: () => openUser(context, p['id']),
                child: Row(children: [
                  Avatar(name: p['name']),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['name'], style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${p['phone']} · ${fmtDate(p['createdAt'], currentLocale)}', style: Theme.of(context).textTheme.bodySmall),
                  ])),
                  FilledButton.tonal(onPressed: () => openUser(context, p['id']), child: Text(t('review'))),
                ]),
              ),
            )),
      ],
      SectionTitle(t('business')),
      StatGrid(children: [
        StatTile(label: t('revenue_this_month'), value: money(rev['thisMonth'], currency: cur), icon: Icons.payments_outlined, sub: mom == null ? null : '${mom >= 0 ? '▲' : '▼'} ${mom.abs()}% ${t('vs_last_month')}', color: okColor, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaymentsScreen()))),
        StatTile(label: t('mrr'), value: money(rev['mrr'], currency: cur), icon: Icons.autorenew, color: infoColor),
        StatTile(label: t('renewal_forecast_30d'), value: money(rev['forecastRenewalRevenue30d'], currency: cur), icon: Icons.trending_up, sub: '${t('potential')}: ${money(rev['potentialRenewalRevenue30d'], currency: cur)}', color: Colors.teal),
        StatTile(label: t('revenue_ytd'), value: money(rev['ytd'], currency: cur), icon: Icons.calendar_month, sub: '${t('all_time')}: ${money(rev['allTime'], currency: cur)}'),
        StatTile(label: t('arpu'), value: money(rev['arpu'], currency: cur), icon: Icons.person_outline, sub: t('per_month')),
        StatTile(label: t('ltv'), value: money(rev['ltv'], currency: cur), icon: Icons.diamond_outlined),
        StatTile(label: t('renewal_rate'), value: g['renewalRate'] == null ? '-' : '${g['renewalRate']}%', icon: Icons.replay, color: scoreColor(g['renewalRate'])),
        StatTile(label: t('churn_30d'), value: g['churnRate30d'] == null ? '-' : '${g['churnRate30d']}%', icon: Icons.person_remove_outlined, sub: '${g['churned30d']} ${t('subscribers_count')}', color: badColor),
        StatTile(label: t('discounts_this_month'), value: money(rev['discountsThisMonth'], currency: cur), icon: Icons.local_offer_outlined, color: warnColor),
        StatTile(label: t('avg_subscription'), value: g['avgSubscriptionMonths'] == null ? '-' : '${g['avgSubscriptionMonths']} ${t('months')}', icon: Icons.timelapse),
      ]),
      SectionTitle(t('revenue_12_months')),
      AppCard(child: SimpleBarChart(bars: (rev['byMonth'] as List).map((m) => (m['month'] as String, (m['revenue'] as num).toDouble())).toList(), fmt: (v) => v >= 1000000 ? '${(v / 1000000).toStringAsFixed(1)}M' : v >= 1000 ? '${(v / 1000).round()}K' : v.round().toString())),
      SectionTitle(t('subscribers')),
      StatGrid(children: [
        StatTile(label: t('status_ACTIVE'), value: '${u['active']}', icon: Icons.verified_user_outlined, color: okColor, onTap: () => onOpenTab(1)),
        StatTile(label: t('status_PENDING'), value: '${u['pending']}', icon: Icons.hourglass_top, color: warnColor, onTap: () => onOpenTab(1)),
        StatTile(label: t('status_FROZEN'), value: '${u['frozen']}', icon: Icons.ac_unit, color: infoColor),
        StatTile(label: t('status_EXPIRED'), value: '${(u['expired'] as num) + (u['stopped'] as num)}', icon: Icons.timer_off_outlined, color: badColor),
        StatTile(label: t('new_this_month'), value: '${u['newThisMonth']}', icon: Icons.person_add_alt),
        StatTile(label: t('without_course'), value: '${u['withoutCourse']}', icon: Icons.assignment_late_outlined, color: (u['withoutCourse'] as num) > 0 ? badColor : okColor, onTap: () => onOpenTab(2)),
      ]),
      SectionTitle(t('signups_vs_renewals')),
      AppCard(
        child: Column(children: [
          SimpleBarChart(bars: (g['newSubsByMonth'] as List).map((m) => (m['month'] as String, (m['new'] as num).toDouble())).toList(), height: 140),
          Text(t('new_subscriptions'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          SimpleBarChart(bars: (g['newSubsByMonth'] as List).map((m) => (m['month'] as String, (m['renewals'] as num).toDouble())).toList(), height: 140, color: infoColor),
          Text(t('renewals'), style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      if ((g['planMix'] as List).isNotEmpty) ...[
        SectionTitle(t('plan_mix')),
        AppCard(
          child: Column(
            children: (g['planMix'] as List).map((p) {
              final total = (g['planMix'] as List).fold<num>(0, (a, x) => a + x['count']);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  SizedBox(width: 80, child: Text('${p['months']} ${t('months')}')),
                  Expanded(child: LinearProgressIndicator(value: p['count'] / total, minHeight: 10, borderRadius: BorderRadius.circular(8))),
                  SizedBox(width: 40, child: Text('${p['count']}', textAlign: TextAlign.end)),
                ]),
              );
            }).toList(),
          ),
        ),
      ],
      if (expiring.isNotEmpty) ...[
        SectionTitle(t('expiring_7_days')),
        ...expiring.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                onTap: () => openUser(context, e['user']['id']),
                child: Row(children: [
                  Avatar(name: e['user']['name']),
                  const SizedBox(width: 12),
                  Expanded(child: Text(e['user']['name'], style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text('${e['daysLeft']} ${t('days')}', style: const TextStyle(color: warnColor, fontWeight: FontWeight.w700)),
                ]),
              ),
            )),
      ],
      SectionTitle(t('coaching')),
      StatGrid(children: [
        StatTile(label: t('avg_adherence_7d'), value: c['avgAdherence7d'] == null ? '-' : '${c['avgAdherence7d']}%', icon: Icons.track_changes, color: scoreColor(c['avgAdherence7d'])),
        StatTile(label: t('total_weight_lost'), value: '${c['totalWeightLostKg']} kg', icon: Icons.trending_down, color: okColor),
        StatTile(label: t('meals_logged_today'), value: '${c['mealsLoggedToday']}', icon: Icons.restaurant),
        StatTile(label: t('workouts_today'), value: '${c['workoutsDoneToday']}', icon: Icons.fitness_center),
        StatTile(label: t('labs_waiting_review'), value: '${c['labsWaitingReview']}', icon: Icons.biotech_outlined, color: (c['labsWaitingReview'] as num) > 0 ? warnColor : null),
        StatTile(label: t('unread_messages'), value: '${c['unreadMessages']}', icon: Icons.mark_chat_unread_outlined, onTap: () => onOpenTab(3)),
      ]),
      _UserList(title: t('churn_risk'), items: (c['churnRisk'] as List).cast<Json>(), trailing: (r) => Text('${r['churnRisk']}%', style: const TextStyle(color: badColor, fontWeight: FontWeight.w800)), subtitle: (r) => '${t('commitment')} ${r['adherence'] ?? '-'}% · ${t('inactive_for')} ${r['inactiveDays'] ?? '∞'} ${t('days')}'),
      _UserList(title: t('top_committed'), items: (c['topCommitted'] as List).cast<Json>(), trailing: (r) => ScoreRing(score: r['adherence'], size: 40), subtitle: (r) => '🔥 ${r['streak']} ${t('days')}'),
      _UserList(title: t('least_committed'), items: (c['leastCommitted'] as List).cast<Json>(), trailing: (r) => ScoreRing(score: r['adherence'], size: 40)),
      _UserList(title: t('inactive_users'), items: (c['inactive'] as List).cast<Json>(), trailing: (r) => Text(r['inactiveDays'] == null ? t('never') : '${r['inactiveDays']} ${t('days')}', style: const TextStyle(color: warnColor, fontWeight: FontWeight.w700))),
      _UserList(title: t('best_results'), items: (c['bestResults'] as List).cast<Json>(), trailing: (r) => Text('${r['weightChange']} kg', style: const TextStyle(color: okColor, fontWeight: FontWeight.w800)), subtitle: (r) => r['goalProgress'] == null ? '' : '${t('goal_progress')} ${r['goalProgress']}%'),
    ]);
  }
}

class _UserList extends StatelessWidget {
  final String title;
  final List<Json> items;
  final Widget Function(Json) trailing;
  final String Function(Json)? subtitle;
  const _UserList({required this.title, required this.items, required this.trailing, this.subtitle});
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(title),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: items
              .map((r) => ListTile(
                    leading: Avatar(url: r['user']['avatarUrl'], name: r['user']['name']),
                    title: Text(r['user']['name']),
                    subtitle: subtitle == null || subtitle!(r).isEmpty ? null : Text(subtitle!(r)),
                    trailing: trailing(r),
                    onTap: () => openUser(context, r['user']['id']),
                  ))
              .toList(),
        ),
      ),
    ]);
  }
}
