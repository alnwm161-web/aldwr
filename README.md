# ملعب البدور السباعي

تطبيق Flutter عربي لحجز الملعب وإدارته، مع واجهة RTL وربط Supabase للحجوزات والإعدادات والتحديثات اللحظية.

## إعداد Supabase

1. افتح مشروع Supabase ثم `SQL Editor`، والصق ونفّذ كامل الملف `supabase/schema.sql`. يمكن إعادة تشغيله بعد تحديث المخطط.
2. من `Authentication` أنشئ مستخدم مسؤول بالبريد وكلمة مرور.
3. انسخ UUID للمستخدم من `Authentication > Users`، ثم نفّذ الاستعلام التالي بعد استبدال القيمة:

   ```sql
   insert into public.admin_profiles (user_id, is_admin)
   values ('AUTH_USER_UUID', true)
   on conflict (user_id) do update set is_admin = true;
   ```

4. شغّل التطبيق. دخول الإدارة يبدأ بثلاث نقرات سريعة على اسم التطبيق ثم الرمز `1990`، ويتبعه تسجيل دخول حساب Supabase المسؤول.

رابط المشروع والمفتاح العام (publishable/anon) مهيآن في التطبيق. لا تضع مفتاح `sb_secret_` أو `service_role` في التطبيق أو المستودع. استبدل المفتاح العام إذا أُعيد تدويره، ويمكن تمرير القيم وقت البناء:

```powershell
flutter build web --release --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
```

المخطط يفعّل سياسات RLS ويضيف الجداول إلى `supabase_realtime`. أوقات الدوام العامة قابلة للتخصيص مع تجاوز أسبوعي لكل يوم، وإغلاقات استثنائية لتاريخ أو ساعات محددة. الأسعار معروضة بالدينار العراقي (د.ع). أرقام الحجز والشكاوى تُضاف كبذور أولية؛ راجعها وعدّلها من لوحة الإدارة.

## التشغيل والاختبارات

```powershell
flutter run -d chrome
flutter analyze
flutter build web --release
```

## ما يتطلب إعداداً خارج التطبيق

- يجب إنشاء مستخدم Supabase وتسجيله في `admin_profiles` كما سبق؛ الرمز `1990` وحده لا يمنح صلاحية الإدارة.
- التذكيرات عبر WhatsApp تحتاج حساب WhatsApp Business Cloud API ورقم أعمال معتمد، ورمز وصول، ومعرّف رقم الهاتف. أنشئ قالباً عربياً معتمداً بهذا النص وبالترتيب نفسه للمتغيرات:

  ```text
  مرحباً {{1}}، هذا تذكير {{2}} بموعدك في ملعب البدور السباعي بتاريخ {{3}} الساعة {{4}}. المبلغ: {{5}} د.ع.
  ```

- بعد تثبيت Supabase CLI، سجّل الدخول واربط المشروع وانشر الوظيفة:

  ```powershell
  supabase login
  supabase link --project-ref hctwopcpjkkldirgvetu
  supabase functions deploy send-booking-reminders
  ```

- أضف القيم التالية في `Supabase Dashboard > Edge Functions > Secrets`: `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID`, `WHATSAPP_TEMPLATE_NAME`, `WHATSAPP_TEMPLATE_LANGUAGE`, `WHATSAPP_GRAPH_API_VERSION`, و`REMINDER_CRON_SECRET`. يجب أن تطابق لغة القالب، واختر نسخة Graph مدعومة حالياً. ولإنشاء سر الجدولة محلياً في PowerShell:

  ```powershell
  $reminderSecret = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
  $reminderSecret
  ```

  ضع القيمة نفسها كـ `REMINDER_CRON_SECRET`، واستبدل placeholder `v_cron_secret` في `supabase/reminders_cron.sql` بها، ثم نفّذ الملف في SQL Editor. فعّل إضافات `pg_cron` و`pg_net` وVault إن لم تكن مفعّلة؛ هذا ينشئ مهمة كل دقيقة. الوظيفة تتحقق من سر الجدولة الخاص بها قبل معالجة أي طلب.
- يجب أن يوافق الزبون على التذكيرات من خانة الموافقة عند الحجز. لا تُرسل التذكيرات إلا للحجوزات الموافَق عليها؛ تُسجل المحاولات والأخطاء في `booking_reminders`.
- لا ترسل رمز WhatsApp أو أي مفتاح سري في المحادثة. المفتاح السري الذي أُرسل سابقاً ينبغي تدويره وإلغاؤه من لوحة Supabase.

مراجع الإعداد: [Supabase: جدولة Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions)، [Meta: WhatsApp Messages API](https://developers.facebook.com/docs/whatsapp/cloud-api/reference/messages).
