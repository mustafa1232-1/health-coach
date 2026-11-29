# تطبيق مدربي الصحي (Flutter)

تطبيق واحد للمشترك والمدرب (سوبر أدمن) — الواجهة تتغير حسب الدور بعد تسجيل الدخول. عربي (RTL) وإنجليزي، ووضع ليلي.

## التشغيل

```bash
flutter pub get
flutter run                                   # يتصل بخادم Railway تلقائياً
flutter run --dart-define=API_URL=http://10.0.2.2:4000   # خادم محلي (محاكي أندرويد)
```

بناء نسخة أندرويد:

```bash
flutter build apk --release
```

## الدخول
- **المشترك:** رقم الهاتف + رمز OTP (واتساب/SMS عبر baghdadscript). إلى أن يُضاف مفتاح الـ API يعمل الخادم بوضع تجربة والرمز هو `123456`.
- **المدرب:** زر "دخول المدرب" برقم الهاتف وكلمة المرور (متغيرات `ADMIN_PHONE` / `ADMIN_PASSWORD` على Railway).

## الإشعارات (Firebase)
الإشعارات داخل التطبيق والمحادثة الفورية تعمل بدون Firebase. لإشعارات الهاتف عندما يكون التطبيق مغلقاً:
1. أنشئ مشروع Firebase وأضف تطبيق Android (`com.example.health_coach` أو غيّر الـ applicationId) و iOS.
2. ضع `google-services.json` في `android/app/` و `GoogleService-Info.plist` في `ios/Runner/`، وفعّل إضافة `com.google.gms.google-services` في Gradle.
3. على Railway ضع متغير `FIREBASE_SERVICE_ACCOUNT` (محتوى JSON لحساب الخدمة).

## البنية
- `lib/core` — الاتصال بالـ API، الجلسة، الثيم، الترجمة، Socket.IO، الإشعارات.
- `lib/features/auth` — الدخول، OTP، التسجيل (3 خطوات).
- `lib/features/user` — اليوم، الكورس، التقدم، الصور، التحاليل، مؤقت التمرين، الملف الشخصي.
- `lib/features/admin` — لوحة المؤشرات، المشتركون، صفحة المشترك، محرر الكورس والقوالب، المكتبات، المدفوعات، الإشعار الجماعي، التقارير الأسبوعية PDF.
- `lib/features/chat` — المحادثة الفورية مع الملفات والصور.
