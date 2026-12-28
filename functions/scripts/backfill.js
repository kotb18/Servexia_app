"use strict";

// تشغيل لمرة واحدة باستخدام Application Default Credentials:
//   gcloud auth application-default login
//   node scripts/backfill.js
//
// يتطلب أن تكون هوية Google المصادق بها لديها صلاحيات Firestore المناسبة.
// يضيف ownerPlans و store_products دون تعديل البيانات الأصلية.

const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();

(async () => {
  const writer = db.bulkWriter();
  const users = await db.collection("users").get();
  users.forEach((u) => writer.set(db.doc(`ownerPlans/${u.id}`), ownerPlanFrom(u.data())));

  let products = 0;
  const groups = await db.collection("inventory").listDocuments();
  for (const g of groups) {
    const items = await g.collection("items").where("isInStore", "==", true).get();
    items.forEach((d) => {
      const pub = publicProductFrom(d.data());
      if (pub) {
        writer.set(db.doc(`store_products/${g.id}/items/${d.id}`), pub);
        products++;
      }
    });
  }

  // [إصلاح استعلام الفروع] يسجّل مسؤول المجموعة الرئيسية على كل فرع
  // قائم (mainGroupAdminUid) حتى تصبح قراءة الفروع ممكنة بقواعد
  // Firestore بعد تقييد الاستعلام به. آمن للتكرار.
  let branches = 0;
  const allGroups = await db.collection("groups").get();
  for (const g of allGroups.docs) {
    const data = g.data() || {};
    const mainId = String(data.mainGroupId || "");
    if (!mainId) continue;
    const mainSnap = await db.doc(`groups/${mainId}`).get();
    const adminUid = String((mainSnap.data() || {}).adminId || "");
    if (!adminUid || data.mainGroupAdminUid === adminUid) continue;
    writer.set(g.ref, {mainGroupAdminUid: adminUid}, {merge: true});
    branches++;
  }
  await writer.close();
  console.log(`ownerPlans: ${users.size}, store_products: ${products}, ` +
    `branchAdminUids: ${branches}`);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
