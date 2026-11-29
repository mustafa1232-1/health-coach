import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/options.dart';
import '../common/providers.dart';

/// Activate (or renew) a subscription: months, price, discount (fixed / percent), payment.
Future<bool> showSubscriptionSheet(BuildContext context, WidgetRef ref, String userId, {required bool renew}) async {
  final r = await showAppSheet<bool>(context, title: renew ? t('renew_subscription') : t('activate_account'), builder: (c) => _SubForm(userId: userId, renew: renew));
  return r == true;
}

class _SubForm extends ConsumerStatefulWidget {
  final String userId;
  final bool renew;
  const _SubForm({required this.userId, required this.renew});
  @override
  ConsumerState<_SubForm> createState() => _SubFormState();
}

class _SubFormState extends ConsumerState<_SubForm> {
  final months = TextEditingController(text: '1');
  final price = TextEditingController();
  final discount = TextEditingController(text: '0');
  final paid = TextEditingController();
  final note = TextEditingController();
  String discountType = 'NONE';
  String method = 'cash';
  bool recordPayment = true;
  DateTime start = DateTime.now();
  bool busy = false;

  int get base => int.tryParse(price.text.replaceAll(',', '')) ?? 0;
  double get dv => double.tryParse(discount.text) ?? 0;
  int get finalPrice {
    var f = base.toDouble();
    if (discountType == 'FIXED') f = base - dv;
    if (discountType == 'PERCENT') f = base - base * dv.clamp(0, 100) / 100;
    return f < 0 ? 0 : f.round();
  }

  void _pickPlan(Json p) {
    setState(() {
      months.text = '${p['months']}';
      price.text = '${p['price']}';
    });
  }

  Future<void> _submit() async {
    final m = int.tryParse(months.text);
    if (m == null || m < 1) return toast(context, t('invalid_value'), error: true);
    setState(() => busy = true);
    final body = {
      'months': m,
      'basePrice': base,
      'discountType': discountType,
      'discountValue': discountType == 'NONE' ? 0 : dv,
      'startDate': ymd(start),
      'notes': note.text.trim(),
      'recordPayment': recordPayment,
      'payment': {'method': method, if (paid.text.isNotEmpty) 'amount': int.tryParse(paid.text.replaceAll(',', ''))},
    };
    final r = await runAction(context, () => ref.read(apiProvider).post('/admin/users/${widget.userId}/${widget.renew ? 'renew' : 'activate'}', body), success: widget.renew ? t('renewed') : t('activated'));
    if (!mounted) return;
    setState(() => busy = false);
    if (r != null) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(pricePlansProvider).value ?? [];
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      if (plans.isNotEmpty) ...[
        Text(t('quick_plans'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: plans.where((p) => p['isActive'] == true).map((p) => ActionChip(label: Text('${p['months']} ${t('months')} · ${money(p['price'])}'), onPressed: () => _pickPlan(p))).toList(),
        ),
        const SizedBox(height: 16),
      ],
      Row(children: [
        Expanded(child: TextField(controller: months, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: t('months_count')))),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: TextField(controller: price, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: t('price'), suffixText: 'IQD'))),
      ]),
      const SizedBox(height: 16),
      Text(t('discount'), style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        segments: [ButtonSegment(value: 'NONE', label: Text(t('no_discount'))), ButtonSegment(value: 'FIXED', label: Text(t('cash_discount'))), ButtonSegment(value: 'PERCENT', label: Text(t('percent_discount')))],
        selected: {discountType},
        onSelectionChanged: (s) => setState(() => discountType = s.first),
      ),
      if (discountType != 'NONE') ...[
        const SizedBox(height: 10),
        TextField(controller: discount, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: t('discount_value'), suffixText: discountType == 'PERCENT' ? '%' : 'IQD')),
      ],
      const SizedBox(height: 12),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(t('start_date')),
        subtitle: Text(widget.renew ? t('renew_start_hint') : fmtDate(start, currentLocale)),
        trailing: Text(fmtDate(start, currentLocale)),
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: start, firstDate: DateTime.now().subtract(const Duration(days: 60)), lastDate: DateTime.now().add(const Duration(days: 365)));
          if (d != null) setState(() => start = d);
        },
      ),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: recordPayment, onChanged: (v) => setState(() => recordPayment = v), title: Text(t('record_payment'))),
      if (recordPayment)
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: method,
              decoration: InputDecoration(labelText: t('payment_method')),
              items: paymentMethods.map((m) => DropdownMenuItem(value: m, child: Text(t('pm_$m')))).toList(),
              onChanged: (v) => setState(() => method = v!),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: paid, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('amount_paid'), hintText: '$finalPrice'))),
        ]),
      const SizedBox(height: 10),
      TextField(controller: note, decoration: InputDecoration(labelText: t('note_optional'))),
      const SizedBox(height: 16),
      AppCard(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Column(children: [
          Row(children: [Text(t('price')), const Spacer(), Text(money(base))]),
          if (discountType != 'NONE') Row(children: [Text(t('discount')), const Spacer(), Text('- ${money(base - finalPrice)}')]),
          const Divider(),
          Row(children: [Text(t('final_price'), style: const TextStyle(fontWeight: FontWeight.w800)), const Spacer(), Text(money(finalPrice), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))]),
        ]),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: busy ? null : _submit, icon: const Icon(Icons.check), label: Text(widget.renew ? t('renew') : t('activate_and_notify'))),
    ]);
  }
}
