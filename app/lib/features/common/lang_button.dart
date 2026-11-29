import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';

class LangButton extends ConsumerWidget {
  const LangButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(prefsProvider);
    return TextButton(
      onPressed: () => ref.read(prefsProvider.notifier).setLocale(p.locale == 'ar' ? 'en' : 'ar'),
      child: Text(p.locale == 'ar' ? 'English' : 'العربية'),
    );
  }
}
