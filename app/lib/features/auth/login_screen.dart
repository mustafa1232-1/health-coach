import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/lang_button.dart';
import 'otp_screen.dart';
import 'signup_screen.dart';
import 'admin_login_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final phone = TextEditingController();
  bool busy = false;

  Future<void> _continue() async {
    if (phone.text.trim().length < 10) return toast(context, t('err_invalid_phone'), error: true);
    setState(() => busy = true);
    try {
      final r = await ref.read(apiProvider).post('/auth/otp/send', {'phone': phone.text.trim(), 'purpose': 'login'});
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => OtpScreen(phone: r['phone'], requestId: r['requestId'], dev: r['dev'] == true, purpose: 'login')));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'user_not_found') {
        final go = await confirm(context, t('no_account_create'), title: t('new_here'));
        if (go && mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => SignupScreen(phone: phone.text.trim())));
      } else if (e.code == 'use_password_login') {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminLoginScreen(phone: phone.text.trim())));
      } else {
        toast(context, errorText(e), error: true);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(actions: const [LangButton()]),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  height: 96,
                  width: 96,
                  alignment: Alignment.center,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
                  child: Icon(Icons.favorite_rounded, size: 48, color: cs.primary),
                ),
                Text(t('app_name'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(t('login_subtitle'), textAlign: TextAlign.center, style: TextStyle(color: cs.outline)),
                const SizedBox(height: 32),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: t('phone'), hintText: '07XX XXX XXXX', prefixIcon: const Icon(Icons.phone_iphone)),
                  onSubmitted: (_) => _continue(),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: busy ? null : _continue, child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('continue'))),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SignupScreen(phone: phone.text.trim()))),
                  child: Text(t('create_account')),
                ),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminLoginScreen(phone: phone.text.trim()))),
                  child: Text(t('coach_login')),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
