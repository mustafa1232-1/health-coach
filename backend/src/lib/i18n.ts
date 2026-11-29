type Dict = Record<string, { ar: string; en: string }>;

/** Server-side strings used in notifications. {x} placeholders are replaced. */
const t: Dict = {
  activated_title: { ar: 'تم تفعيل حسابك 🎉', en: 'Your account is active 🎉' },
  activated_body: { ar: 'اشتراكك لمدة {months} شهر فعّال الآن. ابدأ رحلتك الصحية!', en: 'Your {months}-month subscription is active. Start your journey!' },
  rejected_title: { ar: 'طلب التسجيل', en: 'Signup request' },
  rejected_body: { ar: 'لم تتم الموافقة على طلبك. تواصل مع المدرب.', en: 'Your request was not approved. Please contact the coach.' },
  meal_title: { ar: 'حضّر وجبتك 🍽️', en: 'Prepare your meal 🍽️' },
  meal_body: { ar: 'ابدأ بتحضير {meal}. موعد وجبتك الساعة {time}', en: 'Start preparing {meal}. Your meal is at {time}' },
  exercise_title: { ar: 'وقت التمرين 💪', en: 'Workout time 💪' },
  exercise_body: { ar: 'تمرين {name} الساعة {time}. استعد!', en: '{name} at {time}. Get ready!' },
  sleep_title: { ar: 'استعد للنوم 😴', en: 'Get ready for bed 😴' },
  sleep_body: { ar: 'موعد نومك الساعة {time}. ابتعد عن الشاشات.', en: 'Bedtime is at {time}. Put the screens away.' },
  water_title: { ar: 'اشرب ماء 💧', en: 'Drink water 💧' },
  water_body: { ar: 'شربت {done} من {target} مل اليوم', en: 'You had {done} of {target} ml today' },
  mood_title: { ar: 'كيف كان يومك؟', en: 'How was your day?' },
  mood_body: { ar: 'سجّل مزاجك وطاقتك اليوم في ثوانٍ', en: 'Log your mood and energy in seconds' },
  weigh_title: { ar: 'وزن الأسبوع ⚖️', en: 'Weekly weigh-in ⚖️' },
  weigh_body: { ar: 'سجّل وزنك وقياساتك لهذا الأسبوع', en: 'Log your weight and measurements for this week' },
  expiring_title: { ar: 'اشتراكك ينتهي قريباً', en: 'Your subscription ends soon' },
  expiring_body: { ar: 'يتبقى {days} يوم على انتهاء اشتراكك. تواصل مع المدرب للتجديد.', en: '{days} days left in your subscription. Contact the coach to renew.' },
  expired_title: { ar: 'انتهى اشتراكك', en: 'Subscription ended' },
  expired_body: { ar: 'انتهى اشتراكك. تواصل مع المدرب للتجديد.', en: 'Your subscription has ended. Contact the coach to renew.' },
  frozen_title: { ar: 'تم تجميد اشتراكك', en: 'Subscription frozen' },
  frozen_body: { ar: 'تم تجميد اشتراكك مؤقتاً.', en: 'Your subscription has been paused.' },
  resumed_title: { ar: 'تم استئناف اشتراكك', en: 'Subscription resumed' },
  resumed_body: { ar: 'عاد اشتراكك فعّالاً. ينتهي في {date}', en: 'Your subscription is active again until {date}' },
  renewed_title: { ar: 'تم تجديد اشتراكك ✅', en: 'Subscription renewed ✅' },
  renewed_body: { ar: 'اشتراكك فعّال حتى {date}', en: 'Your subscription is active until {date}' },
  course_title: { ar: 'كورس جديد بانتظارك', en: 'New program ready' },
  course_body: { ar: 'أعدّ لك المدرب: {title}', en: 'Your coach prepared: {title}' },
  lab_title: { ar: 'تحاليل مطلوبة 🧪', en: 'Lab tests requested 🧪' },
  lab_body: { ar: 'طلب منك المدرب: {name}', en: 'Your coach requested: {name}' },
  lab_reviewed_title: { ar: 'تمت مراجعة تحليلك', en: 'Lab test reviewed' },
  lab_reviewed_body: { ar: '{name}: {comment}', en: '{name}: {comment}' },
  chat_title: { ar: 'رسالة من المدرب', en: 'Message from your coach' },
  coach_reminder_title: { ar: 'تذكير من المدرب', en: 'Reminder from your coach' },
  // admin side
  admin_new_signup_title: { ar: 'طلب اشتراك جديد', en: 'New signup request' },
  admin_new_signup_body: { ar: '{name} ({phone}) ينتظر التفعيل', en: '{name} ({phone}) is waiting for activation' },
  admin_chat_title: { ar: 'رسالة من {name}', en: 'Message from {name}' },
  admin_lab_title: { ar: 'تم رفع تحليل', en: 'Lab test uploaded' },
  admin_lab_body: { ar: '{name} رفع {test}', en: '{name} uploaded {test}' },
  admin_expiring_title: { ar: 'اشتراكات تنتهي قريباً', en: 'Subscriptions ending soon' },
  admin_expiring_body: { ar: '{count} مشترك ينتهي اشتراكهم خلال 3 أيام', en: '{count} subscribers end within 3 days' },
  admin_weekly_title: { ar: 'التقارير الأسبوعية جاهزة', en: 'Weekly reports ready' },
  admin_weekly_body: { ar: 'تم إنشاء تقارير {count} مشترك', en: 'Reports generated for {count} subscribers' },
};

export function tr(key: string, locale: string | null | undefined, vars: Record<string, string | number> = {}) {
  const e = t[key];
  if (!e) return key;
  let s = locale === 'en' ? e.en : e.ar;
  for (const [k, v] of Object.entries(vars)) s = s.split(`{${k}}`).join(String(v));
  return s;
}
