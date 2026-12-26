# الإصلاحات

## تم
- validateJournalEntry: عزل القيد غير المتوازن في quarantinedEntries بدل القيد العكسي (كان يسبب حلقة لا نهائية).
- تكلفة المنتج: العميل يقرأ من store_products (دالة syncStoreProduct)، وأُلغيت القراءة العامة من inventory.
- ملكية المجموعة: adminId ثابت، وغير المالك لا يضيف مشرفين، والحذف عبر deleteGroup فقط.
- الطلبات: رفض ما يتجاوز المخزون.
- الحضور: تسجيل الدخول الثاني لا يمسح الانصراف.
- الاستعادة: تتوقف لو تعذرت نسخة الأمان، وتُحفظ في Storage لو كبرت على Firestore.
- recurring و webInvites: إغلاق ثغرتي الصلاحيات.

## لم يُحل
- تزوير بصمة الوجه: يحتاج تحققاً من الصورة على السيرفر. أضيف فقط سجل تدقيق عند تغيير البصمة.
- App Check: مقفول. فعّله من Firebase Console أولاً، ثم APPCHECK_ENFORCE=true.
- المخزون لا يُحجز للطلبات المعلقة، فقد يتجاوز مجموعها المتاح.
- مجلد firestore-tests غير موجود، والقواعد لم تُختبر.

## ترتيب النشر (مهم)
جرّب أولاً على مشروع Firebase للتجارب.
1. firebase deploy --only functions
2. من مجلد functions: GOOGLE_APPLICATION_CREDENTIALS=key.json node scripts/backfill.js
3. انشر نسخة الويب (hosting) وتحديث التطبيق.
4. firebase deploy --only firestore:rules

بعد الخطوة 4 لن تعرض النسخ القديمة من التطبيق منتجات المتجر للعملاء.

## الاختبارات
node --test tests/functions.test.js
