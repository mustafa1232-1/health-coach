import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/options.dart';
import 'otp_screen.dart';

class SignupScreen extends ConsumerStatefulWidget {
  final String phone;
  const SignupScreen({super.key, this.phone = ''});
  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  int step = 0;
  bool busy = false;
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>(), GlobalKey<FormState>()];
  late final phone = TextEditingController(text: widget.phone);
  final name = TextEditingController();
  final address = TextEditingController();
  final height = TextEditingController();
  final weight = TextEditingController();
  final target = TextEditingController();
  final conditions = TextEditingController();
  final allergies = TextEditingController();
  final meds = TextEditingController();
  final injuries = TextEditingController();
  final notes = TextEditingController();
  String? gender;
  DateTime? birth;
  String goal = 'lose_weight';
  String activity = 'light';

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? t('required') : null;
  String? _num(String? v, num min, num max) {
    final n = num.tryParse((v ?? '').trim());
    if (n == null) return t('required');
    if (n < min || n > max) return t('invalid_value');
    return null;
  }

  Future<void> _next() async {
    if (!_forms[step].currentState!.validate()) return;
    if (step < 2) return setState(() => step++);
    setState(() => busy = true);
    try {
      final data = {
        'name': name.text.trim(),
        'address': address.text.trim(),
        'gender': gender,
        'birthDate': birth == null ? null : ymd(birth!),
        'heightCm': num.tryParse(height.text.trim()),
        'weightKg': num.tryParse(weight.text.trim()),
        'targetWeightKg': num.tryParse(target.text.trim()),
        'goal': goal,
        'activityLevel': activity,
        'healthConditions': conditions.text.trim(),
        'allergies': allergies.text.trim(),
        'medications': meds.text.trim(),
        'injuries': injuries.text.trim(),
        'notes': notes.text.trim(),
        'locale': currentLocale,
      };
      final r = await ref.read(apiProvider).post('/auth/otp/send', {'phone': phone.text.trim(), 'purpose': 'signup'});
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => OtpScreen(phone: r['phone'], requestId: r['requestId'], dev: r['dev'] == true, purpose: 'signup', signupData: data)));
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {String? Function(String?)? validator, TextInputType? type, int lines = 1, IconData? icon, String? suffix}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          validator: validator,
          keyboardType: type,
          maxLines: lines,
          decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon), suffixText: suffix),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final steps = [
      Form(
        key: _forms[0],
        child: Column(children: [
          _field(name, t('full_name'), validator: _req, icon: Icons.person_outline),
          _field(phone, t('phone'), validator: (v) => (v ?? '').trim().length < 10 ? t('err_invalid_phone') : null, type: TextInputType.phone, icon: Icons.phone_iphone),
          _field(address, t('address'), validator: _req, icon: Icons.location_on_outlined),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegmentedButton<String>(
              segments: [ButtonSegment(value: 'MALE', label: Text(t('male')), icon: const Icon(Icons.male)), ButtonSegment(value: 'FEMALE', label: Text(t('female')), icon: const Icon(Icons.female))],
              selected: {if (gender != null) gender!},
              emptySelectionAllowed: true,
              onSelectionChanged: (s) => setState(() => gender = s.isEmpty ? null : s.first),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cake_outlined),
            title: Text(t('birth_date')),
            subtitle: Text(birth == null ? t('not_set') : fmtDate(birth, currentLocale)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: birth ?? DateTime(1995), firstDate: DateTime(1930), lastDate: DateTime.now());
              if (d != null) setState(() => birth = d);
            },
          ),
        ]),
      ),
      Form(
        key: _forms[1],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _field(height, t('height'), validator: (v) => _num(v, 50, 260), type: TextInputType.number, icon: Icons.height, suffix: 'cm'),
          _field(weight, t('weight'), validator: (v) => _num(v, 20, 400), type: const TextInputType.numberWithOptions(decimal: true), icon: Icons.monitor_weight_outlined, suffix: 'kg'),
          _field(target, t('target_weight'), validator: (v) => (v ?? '').isEmpty ? null : _num(v, 20, 400), type: const TextInputType.numberWithOptions(decimal: true), icon: Icons.flag_outlined, suffix: 'kg'),
          Text(t('goal'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: goals.map((g) => ChoiceChip(label: Text(t('goal_$g')), selected: goal == g, onSelected: (_) => setState(() => goal = g))).toList()),
          const SizedBox(height: 16),
          Text(t('activity_level'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: activityLevels.map((g) => ChoiceChip(label: Text(t('activity_$g')), selected: activity == g, onSelected: (_) => setState(() => activity = g))).toList()),
        ]),
      ),
      Form(
        key: _forms[2],
        child: Column(children: [
          _field(conditions, t('health_conditions'), lines: 2, icon: Icons.medical_information_outlined),
          _field(allergies, t('allergies'), lines: 2, icon: Icons.no_food_outlined),
          _field(meds, t('medications'), lines: 2, icon: Icons.medication_outlined),
          _field(injuries, t('injuries'), lines: 2, icon: Icons.healing_outlined),
          _field(notes, t('notes_for_coach'), lines: 3, icon: Icons.notes),
        ]),
      ),
    ];
    final titles = [t('signup_step_personal'), t('signup_step_body'), t('signup_step_health')];
    return Scaffold(
      appBar: AppBar(title: Text(t('create_account'))),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Row(
              children: List.generate(3, (i) => Expanded(child: Container(height: 5, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: i <= step ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(4))))),
            ),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Align(alignment: AlignmentDirectional.centerStart, child: Text(titles[step], style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)))),
          Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: steps[step])),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              if (step > 0) Expanded(child: OutlinedButton(onPressed: () => setState(() => step--), child: Text(t('back')))),
              if (step > 0) const SizedBox(width: 12),
              Expanded(flex: 2, child: FilledButton(onPressed: busy ? null : _next, child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(step < 2 ? t('next') : t('send_request')))),
            ]),
          ),
        ]),
      ),
    );
  }
}
