import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';

class OtpScreen extends ConsumerStatefulWidget {
  final String phone;
  final String requestId;
  final bool dev;
  final String purpose; // login | signup
  final Json? signupData;
  const OtpScreen({super.key, required this.phone, required this.requestId, required this.dev, required this.purpose, this.signupData});
  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final code = TextEditingController();
  late String requestId = widget.requestId;
  bool busy = false;
  int wait = 60;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    wait = 60;
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (tm) {
      if (!mounted) return tm.cancel();
      setState(() => wait--);
      if (wait <= 0) tm.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _verify() async {
    if (code.text.trim().length < 4) return;
    setState(() => busy = true);
    final api = ref.read(apiProvider);
    try {
      final r = widget.purpose == 'signup'
          ? await api.post('/auth/signup', {...?widget.signupData, 'requestId': requestId, 'code': code.text.trim()})
          : await api.post('/auth/login', {'requestId': requestId, 'code': code.text.trim()});
      await ref.read(sessionProvider.notifier).setAuth(r['token'], r['user']);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resend() async {
    final r = await runAction(context, () => ref.read(apiProvider).post('/auth/otp/send', {'phone': widget.phone, 'purpose': widget.purpose}));
    if (r != null) {
      requestId = r['requestId'];
      _startTimer();
      if (mounted) toast(context, t('code_sent'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('verify_phone'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(Icons.sms_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text(t('code_sent_to'), textAlign: TextAlign.center),
                Text(widget.phone, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                if (widget.dev)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.amber.withValues(alpha: .15), borderRadius: BorderRadius.circular(12)),
                    child: Text(t('dev_otp_hint'), textAlign: TextAlign.center),
                  ),
                const SizedBox(height: 24),
                TextField(
                  controller: code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontSize: 28, letterSpacing: 12, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(counterText: '', hintText: '••••••'),
                  onChanged: (v) {
                    if (v.length == 6) _verify();
                  },
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: busy ? null : _verify, child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(t('verify'))),
                const SizedBox(height: 8),
                TextButton(onPressed: wait > 0 ? null : _resend, child: Text(wait > 0 ? '${t('resend_in')} $wait' : t('resend_code'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
