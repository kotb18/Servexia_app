"use strict";
// يُشغّل مرة واحدة قبل نشر القواعد الجديدة:
//   GOOGLE_APPLICATION_CREDENTIALS=key.json node scripts/backfill.js
// يضيف فقط ownerPlans و store_products ولا يعدل البيانات الأصلية.
const admin = require("firebase-admin");
const {ownerPlanFrom, publicProductFrom} = require("../mirrors");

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
  await writer.close();
  console.log(`ownerPlans: ${users.size}, store_products: ${products}`);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
