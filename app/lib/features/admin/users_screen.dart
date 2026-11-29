import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'dashboard_screen.dart' show openUser;

class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});
  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  String status = '';
  String q = '';
  String sort = 'recent';
  List<Json> items = [];
  int total = 0, page = 1;
  bool loading = true, more = false;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    if (!append) {
      page = 1;
      setState(() => loading = true);
    }
    try {
      final r = await ref.read(apiProvider).get('/admin/users', query: {'status': status, 'q': q, 'sort': sort, 'page': page, 'pageSize': 30});
      final list = (r['items'] as List).cast<Json>();
      if (!mounted) return;
      setState(() {
        if (append) {
          items.addAll(list);
        } else {
          items = list;
        }
        total = (r['total'] as num).toInt();
        loading = false;
        more = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        toast(context, errorText(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final statuses = ['', 'PENDING', 'ACTIVE', 'FROZEN', 'EXPIRED', 'STOPPED', 'REJECTED'];
    return Scaffold(
      appBar: AppBar(
        title: Text('${t('subscribers')} ($total)'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            initialValue: sort,
            onSelected: (v) {
              sort = v;
              _load();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'recent', child: Text(t('sort_recent'))),
              PopupMenuItem(value: 'name', child: Text(t('sort_name'))),
              PopupMenuItem(value: 'active', child: Text(t('sort_last_active'))),
            ],
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search_name_phone'), isDense: true),
            onChanged: (v) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 350), () {
                q = v.trim();
                _load();
              });
            },
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: statuses
                .map((s) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(s.isEmpty ? t('all') : t('status_$s')),
                        selected: status == s,
                        onSelected: (_) {
                          status = s;
                          _load();
                        },
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: items.isEmpty
                      ? ListView(children: [EmptyState(icon: Icons.people_outline, text: t('no_subscribers'))])
                      : NotificationListener<ScrollNotification>(
                          onNotification: (n) {
                            if (!more && items.length < total && n.metrics.pixels > n.metrics.maxScrollExtent - 200) {
                              more = true;
                              page++;
                              _load(append: true);
                            }
                            return false;
                          },
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (c, i) {
                              final u = items[i];
                              final sub = u['subscription'] as Json?;
                              return AppCard(
                                padding: const EdgeInsets.all(12),
                                onTap: () async {
                                  openUser(context, u['id']);
                                },
                                child: Row(children: [
                                  Avatar(url: u['avatarUrl'], name: u['name'], online: u['online'] == true),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(u['name'], style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text(u['phone'], textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.bodySmall),
                                      const SizedBox(height: 4),
                                      Row(children: [
                                        StatusChip(u['status']),
                                        if (sub != null && sub['daysLeft'] != null) ...[
                                          const SizedBox(width: 6),
                                          Text('${sub['daysLeft']} ${t('days_left_short')}', style: TextStyle(fontSize: 12, color: (sub['daysLeft'] as num) <= 7 ? warnColor : null)),
                                        ],
                                      ]),
                                    ]),
                                  ),
                                  if (u['adherence7'] != null) ScoreRing(score: u['adherence7'], size: 44),
                                ]),
                              );
                            },
                          ),
                        ),
                ),
        ),
      ]),
    );
  }
}
