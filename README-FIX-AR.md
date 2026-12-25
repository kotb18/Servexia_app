# Servexia — إصلاح صور الويب + تحسين تصميم شاشة الكمبيوتر

> تاريخ التحديث: ديسمبر 2025 — الإصدار 1.2.1

---

## أولاً: لماذا كانت الصور لا تظهر على الويب؟

المشروع كان يعرض الصور على الويب بطريقتين مختلفتين وكلاهما كان به خلل:

### 1. الصور عبر `Image.network` مباشرة (بطاقة المنتج، الصور الشخصية في بعض الشاشات)

محرك رسم Flutter على الويب (CanvasKit) يحمّل الصور عبر JavaScript داخل الرقاقة
الرسومية، وهذا **يتطلب إعدادات CORS** على Firebase Storage. بدون CORS يرفض
المتصفح تحميل الصورة وتظهر رسالة خطأ فقط.

ملف `cors.json` كان موجوداً في المشروع لكن **لم يتم تطبيقه على الحزمة
(Bucket)**، لذلك كل الصور التي تمر عبر هذا المسار كانت تفشل.

### 2. الصور عبر `WebImage` القديم (عنصر `<img>` داخل HtmlElementView)

هذه الطريقة لا تحتاج CORS لكن بها مشاكل معروفة في Flutter Web:

- الصور **تختفي عشوائياً** عند التمرير داخل القوائم الطويلة.
- لا تستجيب للقص `ClipRRect` / `ClipOval` فتظهر مربعة بدل الدائرية.
- ترسم فوق الحوارات والقوائم المنسدلة.

نتيجة الاثنين معاً: الصور إما لا تظهر أو تظهر بشكل خاطئ في أماكن متفرقة.

---

## ثانياً: الحل المطبق (SmartImage)

أُعيدت كتابة المكونين بالكامل مع الحفاظ على نفس الواجهة، فلا حاجة لتغيير أي
شاشة تستدعي `WebImage`:

| الملف | الوصف |
|---|---|
| `lib/core/utils/web_image.dart` | نسخة الويب الذكية |
| `lib/core/utils/mobile_image.dart` | نسخة الموبايل (نفس الواجهة) |

### آلية العمل على الويب

1. **المسار الأساسي:** `Image.network` عبر محرك Flutter — قص صحيح، انزلاق
   سلس، ظهور تحت الحوارات، ومؤشر تحميل أنيق بنسبة التقدم.
2. **المسار الاحتياطي التلقائي:** عند فشل التحميل (بسبب CORS غالباً) يتحول
   المكون **تلقائياً** إلى عنصر `<img>` حقيقي لا يحتاج أي إعداد CORS،
   ويطبّق نفس الزوايا الدائرية عبر CSS (يقرأ أقرب `ClipRRect` / `ClipOval` /
   `CircleAvatar` في شجرة الواجهة).
3. عند فشل المسارين يظهر أيقونة «تعذر تحميل الصورة» بدل الفراغ.

> النتيجة: الصور تظهر **دائماً** — حتى قبل تطبيق CORS — وتظهر **بأفضل
> جودة ممكنة** بعد تطبيق CORS.

### مواضع أخرى أُصلحت بنفس الطريقة

- `product_card.dart` — كانت تستخدم `Image.network` مباشرة (تفشل بدون CORS).
- `join_requests_screen.dart` — نفس المشكلة.
- `home_screen.dart` — صورة المستخدم في القائمة الجانبية كانت تستخدم
  `NetworkImage` بدون معالجة أخطاء.

---

## ثالثاً: خطوة مهمة جداً (مرة واحدة فقط) — تفعيل CORS

هذه الخطوة تحصل على **الجودة الكاملة**: قص مثالي للزوايا + أداء أفضل +
ذاكرة تخزين مؤقت. من جذر المشروع:

### الطريقة 1 — gsutil (الأسهل)

```bash
gsutil cors set cors.json gs://<اسم-الحزمة-الخاص-بك>.firebasestorage.app
```

> اسم الحزمة تجده في **Firebase Console → Storage**، ويبدأ عادة بـ
> `servexia-` أو اسم مشروعك.

### الطريقة 2 — gcloud (الأحدث)

```bash
gcloud storage buckets update gs://<اسم-الحزمة>.firebasestorage.app --cors-file=cors.json
```

### التحقق

```bash
curl -s -I -X OPTIONS \
  -H "Origin: https://موقعك.web.app" \
  -H "Access-Control-Request-Method: GET" \
  "https://firebasestorage.googleapis.com/v0/b/<اسم-الحزمة>/o/test.png"
```

يجب أن ترى `Access-Control-Allow-Origin` في الاستجابة.

---

## رابعاً: تحسين تصميم شاشة الكمبيوتر

### 1. ملف أدوات متجاوبة جديد: `lib/core/utils/responsive.dart`

- نقاط توقف موحدة: موبايل `<600px`، تابلت `600–899px`، كمبيوتر `≥900px`،
  شاشة عريضة `≥1200px`.
- `PageContainer`: حاوية تحصر عرض المحتوى في المنتصف على الشاشات الكبيرة
  بدلاً من التمديد القبيح على شاشة 1920px، وتترك العرض كاملاً على الموبايل.
- `adaptiveGridColumns`: عدد أعمدة الشبكة الأنسب لعرض الشاشة.
- `context.isDesktop` / `context.isMobile` / `context.horizontalGutter`:
  امتدادات جاهزة للاستخدام في أي شاشة.

### 2. الشاشات المطبّق عليها فعلياً

| الشاشة | التحسين |
|---|---|
| `home_screen` (الرئيسية) | المحتوى ومجموعاتك محصورة بعرض 760px موسّطة بدل التمشد على الشاشة كاملة |
| `workspace_screen` (لوحة الفرع) | لوحة المعلومات بعرض أقصى 1280px موسّطة |
| `teamwork_screen` (الفريق) | قائمة الأعضاء بعرض 900px موسّطة |
| `store_home_screen` (المتجر) | البانر بعرض 1280px + البحث 760px + شبكة المنتجات 1280px — كلها موسّطة |
| `store_dashboard_screen` | لوحة تحكم المتجر بعرض 1000px موسّطة |
| `invoice_page` (الفواتير) | نموذج الفاتورة بعرض 900px موسّطة |

لإضافة نفس المعالجة لأي شاشة أخرى، لفّ محتواها:

```dart
import 'package:maintenance/core/utils/responsive.dart';

body: PageContainer(
  maxWidth: 900, // أو Breakpoints.contentMaxWidth للصفحات العريضة
  child: /* المحتوى الحالي */,
),
```

### 3. تحسينات على مستوى التطبيق بالكامل (`main.dart`)

- `VisualDensity.adaptivePlatformDensity`: عناصر الواجهة تصبح أكثر إحكاماً
  وترتيباً تلقائياً على سطح المكتب.
- `scrollbarTheme`: شريط تمرير عريض (8px) مستدير الحواف بلون التطبيق —
  ضروري للتنقل بالفأرة.

---

## خامساً: خطوات إعادة البناء والنشر

```bash
flutter clean
flutter pub get
flutter build web --release
# ثم انشر مجلد build/web على Firebase Hosting:
firebase deploy --only hosting
```

> ملاحظة: بعد تطبيق CORS وانشر النسخة الجديدة، اضغط Ctrl+Shift+R في
> المتصفح لتجاوز ذاكرة التخزين المؤقت القديمة.

---

## سادساً: ملخص كل الملفات المعدلة

| الملف | نوع التغيير |
|---|---|
| `lib/core/utils/web_image.dart` | إعادة كتابة كاملة (SmartImage للويب) |
| `lib/core/utils/mobile_image.dart` | إعادة كتابة (نفس الواجهة للموبايل) |
| `lib/core/utils/responsive.dart` | ملف جديد (أدوات التصميم المتجاوب) |
| `lib/main.dart` | تحسين الثيم للشاشات الكبيرة |
| `lib/features/store/product_card.dart` | استبدال Image.network |
| `lib/features/groups/join_requests_screen.dart` | استبدال Image.network |
| `lib/features/workspace/home_screen.dart` | استبدال NetworkImage + تصميم مكتبي |
| `lib/features/workspace/workspace_screen.dart` | تصميم مكتبي |
| `lib/features/workspace/teamwork_screen.dart` | تصميم مكتبي |
| `lib/features/store/store_home_screen.dart` | تصميم مكتبي |
| `lib/features/store/store_dashboard_screen.dart` | تصميم مكتبي |
| `lib/features/invoices/invoice_page.dart` | تصميم مكتبي |
| `cors.json` | موجود مسبقاً — يُطبق على الحزمة كما في القسم الثالث |
