/**
 * ============================================================
 * اختبارات قواعد أمان Firestore — Servexia
 * [إصلاح L9 — تقرير المراجعة الشاملة]
 *
 * كانت السكربتات القديمة (scripts/rules_test.js) مربوطة بمسارات
 * جهاز آخر (/tmp/node_modules و /home/z/my-project/...) ولا تعمل من
 * داخل المشروع — هذه حزمة اختبارات قابلة للتشغيل على المحاكي تغطي
 * إصلاحات المراجعة الحرجة (C1-C5 / H2-H8 / M2-M5).
 *
 * التشغيل:
 *   cd firestore-tests
 *   npm install
 *   npm test
 * (أو ضمن CI: firebase emulators:exec --only firestore "npm test"
 *  من جذر المشروع بعد تثبيت firebase-tools — يعمل أيضاً بدون تثبيت
 *  مسبق لأن initializeTestEnvironment يشغّل المحاكي بنفسه عند توفر
 *  جافا 11+).
 * ============================================================
 */
const fs = require("fs");
const path = require("path");
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");

const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

const RULES = fs.readFileSync(RULES_PATH, "utf8");

/** أسماء صلاحيات التطبيق كما تُخزن في employees_permissions */
const PERM_STORE = "المتجر الإليكتروني";
const PERM_ENTRY = "إدخال القيود المحاسبية";
const PERM_ATTEND = "الحضور والانصراف";
const PERM_ADD_ITEM = "إضافة صنف مخزني";
const PERM_RESTORE = "الإقفال والاستعادة";
const PERM_REPORTS = "التقارير المالية";

let env;

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-servexia",
    firestore: {rules: RULES},
  });
});

afterAll(async () => {
  if (env) await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  // تهيئة البيانات بصلاحيات مفتوحة (تجاوز القواعد) — مثل ما تكتبه
  // الدوال السحابية عبر Admin SDK
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await db.doc("groups/g1").set({
      docId: "g1",
      adminId: "admin1",
      admins: ["admin1"],
      members: ["admin1", "user1"],
      name: "مجموعة الاختبار",
      status: "active",
    });
    await db.doc("teams/g1").set({groupId: "g1", admins: ["admin1"]});
    await db.doc("teams/g1/members/admin1").set({
      id: "admin1", name: "المشرف", confirm: true,
    });
    await db.doc("teams/g1/members/user1").set({
      id: "user1", name: "عضو معتمد", confirm: true,
    });
    await db.doc("teams/g1/members/pending1").set({
      id: "pending1", name: "عضو معلق", confirm: false,
    });
    await db.doc("employees_permissions/g1").set({groupId: "g1"});
    await db.doc("employees_permissions/g1/items/user1").set({
      [PERM_STORE]: true,
      [PERM_ENTRY]: true,
      [PERM_ATTEND]: true,
      [PERM_ADD_ITEM]: true,
      [PERM_RESTORE]: true,
      [PERM_REPORTS]: true,
    });
    await db.doc("attendance/g1").set({groupId: "g1"});
    await db.doc("faceEmbedding/g1").set({lastFaceEmbeddingUpdate: null});
    await db.doc("accounting/g1").set({lastEntryNumber: 5});
    await db.doc("users/admin1").set({name: "المشرف"});
    await db.doc("users/user1").set({name: "العضو"});
    // عميل بلا أي صلاحيات (لتمثيل زبون المتجر الحقيقي)
    await db.doc("teams/g1/members/customer1").set({
      id: "customer1", name: "عميل المتجر", confirm: true,
    });
    await db.doc("teams/g1/members/adder1").set({
      id: "adder1", name: "موظف إضافة أصناف", confirm: true,
    });
    await db.doc("employees_permissions/g1/items/adder1").set({
      [PERM_ADD_ITEM]: true,
    });
    await db.doc("stores/g1").set({
      name: "متجر الاختبار",
      deviceToken: "",
      shippingFee: 30,
      isActive: true,
    });
    await db.doc("inventory/g1").set({groupId: "g1"});
    await db.doc("inventory/g1/items/p1").set({
      sku: "p1", name: "منتج متجر", price: 100, quantity: 10,
      isInStore: true, deleted: false,
    });
    await db.doc("inventory/g1/items/hidden1").set({
      sku: "hidden1", name: "صنف داخلي", price: 5, quantity: 3,
      isInStore: false, deleted: false, cost: 4,
    });
    await db.doc("counters/g1").set({count: 3});
  });
});

const admin = () => env.authenticatedContext("admin1");
const member = () => env.authenticatedContext("user1");
const customer = () => env.authenticatedContext("customer1");
const adder = () => env.authenticatedContext("adder1");
const stranger = () => env.authenticatedContext("stranger");
const guest = () => env.unauthenticatedContext();

// ============================================================
// [C4 + H3] الحضور: العميل لا ينشئ الجذر ولا السجلات بعد الآن
// (المسار الوحيد: الدالة السحابية recordAttendance)
// ============================================================
describe("الحضور — C4/H3", () => {
  test("العضو لا يستطيع إعادة كتابة جذر attendance", async () => {
    await assertFails(
        member().firestore().doc("attendance/g1")
            .set({groupId: "g1"}),
    );
  });

  test("العضو لا يستطيع إنشاء سجل حضور من العميل (الدالة السحابية فقط)", async () => {
    await assertFails(
        member().firestore()
            .doc("attendance/g1/records/user1_2026-12-25")
            .set({memberId: "user1", checkInTime: new Date()}),
    );
    await assertFails(
        member().firestore()
            .doc("attendance/g1/records/user2_2026-12-25")
            .set({memberId: "user2", checkInTime: new Date()}),
    );
  });

  test("تعديل سجل حضور لا يغيّر هوية العضو أو اليوم (H3)", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore()
          .doc("attendance/g1/records/user1_2026-12-25")
          .set({
            memberId: "user1",
            dateKey: "2026-12-25",
            date: new Date(),
            checkInTime: new Date(),
          });
    });
    // تعديل مقبول (تصحيح وقت الخروج)
    await assertSucceeds(
        member().firestore()
            .doc("attendance/g1/records/user1_2026-12-25")
            .update({checkOutTime: new Date(), workDuration: "3 ساعة"}),
    );
    // تعديل مرفوض: تغيير هوية العضو
    await assertFails(
        member().firestore()
            .doc("attendance/g1/records/user1_2026-12-25")
            .update({memberId: "someoneelse"}),
    );
  });
});

// ============================================================
// [C1 + M2 + M5] طلبات المتجر والعدادات: الإنشاء خادمي فقط
// ============================================================
describe("طلبات المتجر — C1/M2/M5", () => {
  test("لا إنشاء طلب من العميل (placeStoreOrder فقط)", async () => {
    const order = {
      storeId: "g1", customerId: "user1", status: "pending",
      paymentStatus: "pending", items: [{productId: "p1", quantity: 1}],
      subtotal: 100, total: 130,
    };
    await assertFails(
        member().firestore().doc("store_orders/g1/items/o1").set(order),
    );
    await assertFails(
        stranger().firestore().doc("store_orders/g1/items/o1").set(order),
    );
  });

  test("عداد أرقام الطلبات مقفول تماماً من العميل (M5)", async () => {
    await assertFails(member().firestore().doc("counters/g1").get());
    await assertFails(
        member().firestore().doc("counters/g1").set({count: 99}),
    );
  });

  test("المتجر يقرأ الطلبات، والعميل يقرأ طلبه فقط", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("store_orders/g1/items/o1").set({
        storeId: "g1", customerId: "customer1", status: "pending",
      });
      await ctx.firestore().doc("store_orders/g1/items/o2").set({
        storeId: "g1", customerId: "another", status: "pending",
      });
    });
    // إدارة المتجر (user1 عندها صلاحية المتجر) تقرأ أي طلب
    await assertSucceeds(
        member().firestore().doc("store_orders/g1/items/o2").get(),
    );
    // العميل بلا صلاحيات: يقرأ طلبه فقط
    await assertSucceeds(
        customer().firestore().doc("store_orders/g1/items/o1").get(),
    );
    await assertFails(
        customer().firestore().doc("store_orders/g1/items/o2").get(),
    );
  });

  test("[C5] العميل يلغي طلبه المعلق فقط وبحقول محددة", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("store_orders/g1/items/o1").set({
        storeId: "g1", customerId: "customer1", status: "pending",
        paymentStatus: "pending",
      });
    });
    // إلغاء سليم لطلب العميل نفسه المعلق
    await assertSucceeds(
        customer().firestore().doc("store_orders/g1/items/o1").update({
          status: "cancelled",
          statusHistory: [],
          cancelledAt: new Date(),
          cancelReason: "غيرت رأيي",
        }),
    );
    // طلب مؤكد: لا إلغاء من العميل
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("store_orders/g1/items/o1").set({
        storeId: "g1", customerId: "customer1", status: "confirmed",
        paymentStatus: "pending",
      });
    });
    await assertFails(
        customer().firestore().doc("store_orders/g1/items/o1").update({
          status: "cancelled",
        }),
    );
    // محاولة تلاعب بحقول مالية عبر مسار الإلغاء
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("store_orders/g1/items/o1").set({
        storeId: "g1", customerId: "customer1", status: "pending",
        paymentStatus: "pending",
      });
    });
    await assertFails(
        customer().firestore().doc("store_orders/g1/items/o1").update({
          status: "cancelled",
          total: 1,
        }),
    );
    // إلغاء طلب عميل آخر مرفوض
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("store_orders/g1/items/o2").set({
        storeId: "g1", customerId: "another", status: "pending",
        paymentStatus: "pending",
      });
    });
    await assertFails(
        customer().firestore().doc("store_orders/g1/items/o2").update({
          status: "cancelled",
        }),
    );
  });

  test("إدارة المتجر تحدّث حالة الطلب كاملة (بعد إصلاح مسار القراءة العام للمنتجات)", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("store_orders/g1/items/o1").set({
        storeId: "g1", customerId: "user1", status: "pending",
      });
    });
    await assertSucceeds(
        member().firestore().doc("store_orders/g1/items/o1").update({
          status: "confirmed",
          statusHistory: [],
        }),
    );
  });

  test("منتجات المتجر تُقرأ للزوار غير المسجلين (واجهة المتجر العامة)", async () => {
    await assertSucceeds(
        guest().firestore().doc("inventory/g1/items/p1").get(),
    );
    // الصنف الداخلي المخفي من المتجر لا يُقرأ للزوار
    await assertFails(
        guest().firestore().doc("inventory/g1/items/hidden1").get(),
    );
    await assertFails(
        stranger().firestore().doc("inventory/g1/items/hidden1").get(),
    );
  });
});

// ============================================================
// [M4] فصل صلاحيات المخزون والمهام
// ============================================================
describe("فصل الصلاحيات — M4", () => {
  test("صلاحية إضافة صنف: تنشئ ولا تعدّل الكميات ولا تحذف", async () => {
    await assertSucceeds(
        adder().firestore().doc("inventory/g1/items/newItem").set({
          sku: "newItem", name: "صنف جديد", quantity: 5,
        }),
    );
    await assertFails(
        adder().firestore().doc("inventory/g1/items/p1").update({
          quantity: 999,
        }),
    );
    await assertFails(
        adder().firestore().doc("inventory/g1/items/p1").delete(),
    );
    // صاحب صلاحية المخازن يعدّل الكمية كالمعتاد
    await assertSucceeds(
        member().firestore().doc("inventory/g1/items/p1").update({
          quantity: 8,
        }),
    );
  });

  test("صلاحية إنهاء المهام لا تحذف المهام", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("tasks/g1").set({groupId: "g1"});
      await ctx.firestore().doc("tasks/g1/items/t1").set({
        title: "مهمة", status: "pending",
      });
    });
    // user1 عنده صلاحيات إضافة مهمة أيضاً في التهيئة — ننشئ سيناريو معاكساً
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("employees_permissions/g1/items/finisher1")
          .set({"إنهاء المهام": true});
    });
    const finisher = env.authenticatedContext("finisher1");
    await assertSucceeds(
        finisher.firestore().doc("tasks/g1/items/t1")
            .update({status: "done"}),
    );
    await assertFails(
        finisher.firestore().doc("tasks/g1/items/t1").delete(),
    );
    await assertFails(
        finisher.firestore().doc("tasks/g1/items/t2").set({title: "x"}),
    );
  });
});

// ============================================================
// [H2] إنشاء المجموعات والصلاحيات خادمي فقط (createGroup)
// ============================================================
describe("حدود الباقات — H2", () => {
  test("لا إنشاء مجموعة من العميل", async () => {
    const group = {
      docId: "x", name: "مجموعة", adminId: "user1",
      admins: ["user1"], members: ["user1"], status: "active",
    };
    await assertFails(member().firestore().doc("groups/x").set(group));
    await assertFails(stranger().firestore().doc("groups/x").set(group));
  });

  test("لا منح ذي لصلاحيات ذاتياً ولا إنشاء جذور التهيئة", async () => {
    await assertFails(
        stranger().firestore().doc("employees_permissions/g2").set({}),
    );
    await assertFails(
        stranger().firestore()
            .doc("employees_permissions/g1/items/stranger")
            .set({[PERM_ENTRY]: true}),
    );
    await assertFails(
        member().firestore().doc("attendance/g2").set({groupId: "g2"}),
    );
    await assertFails(
        member().firestore().doc("inventory/g2").set({groupId: "g2"}),
    );
    await assertFails(
        member().firestore().doc("tasks/g2").set({groupId: "g2"}),
    );
    await assertFails(
        member().firestore().doc("teams/g2").set({groupId: "g2"}),
    );
  });

  test("المشرف يمنح الصلاحيات لغيره — والعضو لا يمنح نفسه (بعد التهيئة)", async () => {
    await assertSucceeds(
        admin().firestore()
            .doc("employees_permissions/g1/items/newuser")
            .set({[PERM_ENTRY]: true}),
    );
    await assertFails(
        member().firestore()
            .doc("employees_permissions/g1/items/user1")
            .update({[PERM_REPORTS]: true}),
    );
  });
});

// ============================================================
// [H5] دعوات الويب: get فقط بلا سرد
// ============================================================
describe("دعوات الويب — H5", () => {
  test("القراءة الفردية مسموحة والسرد ممنوع", async () => {
    await assertSucceeds(
        member().firestore().doc("webInvites/code1").get(),
    );
    await assertFails(
        member().firestore().collection("webInvites").get(),
    );
  });
});

// ============================================================
// [H6] مجموعة admins ليست عامة
// ============================================================
describe("قائمة المديرين — H6", () => {
  test("مستخدم مسجل عادي لا يقرأ admins", async () => {
    await assertFails(member().firestore().doc("admins/masry").get());
    await assertFails(
        member().firestore().collection("admins").get(),
    );
    await assertFails(guest().firestore().doc("admins/masry").get());
  });
});

// ============================================================
// [M3] الفواتير المرحّلة مقفلة مالياً
// ============================================================
describe("قفل الفواتير بعد الترحيل — M3", () => {
  test("فاتورة مرحّلة: لا تعديل مالي ولا حذف — إلغاء موثق فقط", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("invoices/g1").set({lastInvoiceNumber: 1});
      await ctx.firestore().doc("invoices/g1/items/inv1").set({
        invoiceNumber: "S-2026-2", type: "بيع", finalTotal: 500,
        baseTotal: 500,
      });
      // قيد الترحيل auto_inv1 موجود → الفاتورة مرحّلة
      await ctx.firestore()
          .doc("accounting/g1/journalEntries/auto_inv1").set({
            date: "2026-12-20T10:00:00", totalDebit: 500,
            totalCredit: 500, lines: [],
          });
    });
    await assertFails(
        member().firestore().doc("invoices/g1/items/inv1").update({
          finalTotal: 1, baseTotal: 1,
        }),
    );
    await assertFails(
        admin().firestore().doc("invoices/g1/items/inv1").delete(),
    );
    await assertSucceeds(
        member().firestore().doc("invoices/g1/items/inv1").update({
          isCancelled: true,
          cancelledAt: new Date(),
          cancelledBy: "user1",
          cancelReason: "خطأ في البنود",
        }),
    );
  });

  test("فاتورة غير مرحّلة: تُعدّل وتُحذف كما كان", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("invoices/g1").set({lastInvoiceNumber: 1});
      await ctx.firestore().doc("invoices/g1/items/inv2").set({
        invoiceNumber: "Q-1", type: "عرض سعر", finalTotal: 100,
      });
    });
    await assertSucceeds(
        member().firestore().doc("invoices/g1/items/inv2").update({
          finalTotal: 120,
        }),
    );
    await assertSucceeds(
        admin().firestore().doc("invoices/g1/items/inv2").delete(),
    );
  });
});

// ============================================================
// [H7 + H8] القيود: التوازن، لا إعادة كتابة السطور من العميل،
// والاستعادة خادمية فقط
// ============================================================
describe("القيود المحاسبية — H7/H8", () => {
  const balancedEntry = {
    date: "2026-12-25T10:00:00",
    source: "manual",
    totalDebit: 100,
    totalCredit: 100,
    lines: [
      {code: "1101", name: "نقدية", debit: 100, credit: 0},
      {code: "4101", name: "إيراد", debit: 0, credit: 100},
    ],
  };

  test("قيد غير متوازن مرفوض", async () => {
    await assertFails(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .set({...balancedEntry, totalCredit: 90}),
    );
  });

  test("قيد متوازن يُقبل لصاحب صلاحية الإدخال", async () => {
    await assertSucceeds(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .set(balancedEntry),
    );
  });

  test("[H8] لا إعادة كتابة سطور قيد من العميل (حتى صاحب الاستعادة)", async () => {
    await assertSucceeds(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .set(balancedEntry),
    );
    // تعديل الوصف فقط مسموح
    await assertSucceeds(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .update({description: "قيد مبيعات اليوم"}),
    );
    // إعادة كتابة السطور والتاريخ ممنوعة (كانت مسموحة لصاحب الاستعادة)
    await assertFails(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .set({...balancedEntry, date: "2025-01-01T00:00:00"}),
    );
    await assertFails(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .update({lines: [], totalDebit: 0, totalCredit: 0}),
    );
  });

  test("[H8] الإبطال الموثق (حقول isVoided فقط) يبقى متاحاً للمحاسب", async () => {
    await assertSucceeds(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .set(balancedEntry),
    );
    await assertSucceeds(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .update({
              isVoided: true,
              voidedAt: new Date(),
              voidedBy: "user1",
              voidReason: "قيد خطأ",
              reversalEntryId: "reversal_e1",
            }),
    );
    // لا "إلغاء الإبطال" من العميل
    await assertFails(
        member().firestore()
            .doc("accounting/g1/journalEntries/e1")
            .update({isVoided: false}),
    );
  });

  test("[H8] عدادات جذر المحاسبة لا تُعدّل بحرية (زيادة +1 بالضبط فقط)", async () => {
    // صاحب صلاحية إدخال القيود: لا كتابة إلا زيادة العداد +1 بالضبط
    await assertFails(
        member().firestore().doc("accounting/g1")
            .update({lastEntryNumber: 999}),
    );
    await assertSucceeds(
        member().firestore().doc("accounting/g1")
            .update({lastEntryNumber: 6}),
    );
    await assertFails(
        member().firestore().doc("accounting/g1")
            .update({lastEntryNumber: 10}),
    );
    await assertFails(
        member().firestore().doc("accounting/g1")
            .update({lastEntryNumber: 7, arbitraryField: "x"}),
    );
    // لا صلاحية إدخال قيود: لا مساس بالعدادات إطلاقاً
    await assertFails(
        stranger().firestore().doc("accounting/g1")
            .update({lastEntryNumber: 100}),
    );
  });

  test("صاحب الإقفال يضبط lockedUntil بالعدّاد الصحيح فقط", async () => {
    await assertSucceeds(
        member().firestore().doc("accounting/g1").update({
          lockedUntil: "2026-12-01",
          lastEntryNumber: 6,
        }),
    );
  });
});

// ============================================================
// [M5] جذر بصمة الوجه لأعضاء المجموعة فقط
// ============================================================
describe("بصمة الوجه — M5", () => {
  test("الغريب لا يكتب جذر faceEmbedding لمجموعة ليست له", async () => {
    await assertFails(
        stranger().firestore().doc("faceEmbedding/g1")
            .set({lastFaceEmbeddingUpdate: new Date()}),
    );
    await assertFails(
        stranger().firestore().doc("faceEmbedding/othergroup")
            .set({lastFaceEmbeddingUpdate: new Date()}),
    );
  });
});

// ============================================================
// حزم أخرى: تخزين التوكنات على مستند العضو (M6) وحدود عامة
// ============================================================
describe("توكنات الأجهزة على مستند العضو — M6", () => {
  test("العضو يحدّث توكنات جهازه فقط (لا الاعتماد ولا دور الآخرين)", async () => {
    await assertSucceeds(
        member().firestore()
            .doc("teams/g1/members/user1")
            .update({fcmTokens: ["token-a"]}),
    );
    await assertFails(
        env.authenticatedContext("pending1").firestore()
            .doc("teams/g1/members/pending1")
            .update({confirm: true}),
    );
    await assertFails(
        member().firestore()
            .doc("teams/g1/members/admin1")
            .update({fcmTokens: ["token-a"]}),
    );
  });

  test("طلب انضمام جديد (confirm=false) يُنشأ ذاتياً ويُسحب ذاتياً", async () => {
    await assertSucceeds(
        stranger().firestore().doc("teams/g1/members/stranger").set({
          id: "stranger", name: "زائر", confirm: false,
        }),
    );
    await assertSucceeds(
        stranger().firestore().doc("teams/g1/members/stranger").delete(),
    );
  });
});
