import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';

class AdminLoginScreen extends ConsumerStatefulWidget {
  final String phone;
  const AdminLoginScreen({super.key, this.phone = ''});
  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  late final phone = TextEditingController(text: widget.phone);
  final password = TextEditingController();
  bool busy = false, hide = true;

  Future<void> _login() async {
    setState(() => busy = true);
    try {
      final r = await ref.read(apiProvider).post('/auth/password-login', {'phone': phone.text.trim(), 'password': password.text});
      await ref.read(sessionProvider.notifier).setAuth(r['token'], r['user']);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('coach_login'))),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Icon(Icons.admin_panel_settings_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 24),
              TextField(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: t('phone'), prefixIcon: const Icon(Icons.phone_iphone))),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: hide,
                decoration: InputDecoration(
                  labelText: t('password'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide)),
                ),
                onSubmitted: (_) => _login(),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: busy ? null : _login, child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('login'))),
            ]),
          ),
        ),
      ),
    );
  }
}
