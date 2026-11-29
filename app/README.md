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
مشروع Firebase: `health-coach-mm-2611`. ملف `android/app/google-services.json` و `ios/Runner/GoogleService-Info.plist` موجودان في المستودع.
- على iOS: افتح `ios/Runner.xcworkspace` في Xcode واسحب `GoogleService-Info.plist` إلى مجموعة Runner (Add to target)، وفعّل Push Notifications وارفع مفتاح APNs في إعدادات Firebase.
- على الخادم: متغير `FIREBASE_SERVICE_ACCOUNT` في Railway يحمل مفتاح حساب الخدمة (JSON).

## البنية
- `lib/core` — الاتصال بالـ API، الجلسة، الثيم، الترجمة، Socket.IO، الإشعارات.
- `lib/features/auth` — الدخول، OTP، التسجيل (3 خطوات).
- `lib/features/user` — اليوم، الكورس، التقدم، الصور، التحاليل، مؤقت التمرين، الملف الشخصي.
- `lib/features/admin` — لوحة المؤشرات، المشتركون، صفحة المشترك، محرر الكورس والقوالب، المكتبات، المدفوعات، الإشعار الجماعي، التقارير الأسبوعية PDF.
- `lib/features/chat` — المحادثة الفورية مع الملفات والصور.
