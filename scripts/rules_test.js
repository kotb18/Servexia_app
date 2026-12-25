// ============================================================
// [إصلاح L9 — تقرير المراجعة الشاملة]
//
// هذا السكربت القديم لم يكن قابلاً للتشغيل: لا يوجد مجلد test،
// والاعتماديات مربوطة بمسار جهاز آخر (/tmp/node_modules) والقواعد
// بمسار مطلق (/home/z/my-project/servexia/firestore.rules).
//
// حُوِّل بالكامل إلى حزمة اختبارات قابلة للتشغيل مع المشروع:
//
//   firestore-tests/
//     package.json      (@firebase/rules-unit-testing + jest + firebase-tools)
//     tests/rules.test.js  — 27 اختباراً يغطي إصلاحات C1-C5/H2-H8/M2-M6
//
// التشغيل:
//   cd firestore-tests
//   npm install            (مرة واحدة — يتطلب Java 17+ للمحاكي)
//   npx firebase emulators:exec --only firestore "npm test"
//
// تشغيل سريع داخل CI (بعد تثبيت firebase-tools عالمياً):
//   firebase emulators:exec --only firestore "cd firestore-tests && npm test"
// ============================================================

console.log(
  'تم نقل اختبارات قواعد Firestore إلى firestore-tests/ — شغّلها هناك:\n' +
  '  cd firestore-tests && npm install\n' +
  '  npx firebase emulators:exec --only firestore "npm test"',
);
process.exit(0);
