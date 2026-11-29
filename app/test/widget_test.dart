import 'package:flutter_test/flutter_test.dart';
import 'package:health_coach/core/i18n.dart';

void main() {
  test('translations switch with locale', () {
    currentLocale = 'ar';
    expect(t('save'), 'حفظ');
    currentLocale = 'en';
    expect(t('save'), 'Save');
    expect(t('unknown_key'), 'unknown_key');
  });
}
