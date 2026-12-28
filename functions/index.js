"use strict";

/**
 * ============================================================
 * Servexia — الدوال السحابية (functions/index.js) — نسخة مدمجة
 * ============================================================
 * هذا الملف يجمع في ملف واحد:
 *
 * أ) دوال المشروع الأصلية (محفوظة):
 *    1. getPlayRegionalPrice  — سعر الاشتراك الإقليمي من Google Play.
 *    2. sendTaskDataMessage   — رسالة بيانات تذكير مهمة (FCM).
 *    3. sendTopicNotification — إشعار عام لأدمن المنصة (mainAdmin).
 *    4. sendGroupNotification — إشعار أعضاء المجموعة.
 *    5. sendOrderNotification — إشعار طلب جديد لصاحب المتجر.
 *
 * ب) دوال التصحيح من تقارير المراجعة (H2 / E1 / ق3-أ):
 *    6. verifyGooglePlayPurchase — [H2] تحقق خادمي من الشراء عبر
 *       Google Play Developer API ثم كتابة حقول الباقة خادمياً؛
 *       قواعد Firestore تمنع العميل كتابة هذه الحقول
 *       (انظر firestore.rules — إصلاح H2).
 *    7. startFreeTrial — [H2] تسجيل التجربة المجانية خادمياً.
 *    8. adminSetSubscription — [H2] تمديد/تعديل يدوي موثق للأدمن
 *       (بديل الكتابة من العميل التي منعتها القواعد).
 *    9. reconcileMonthTotals — [ق3-أ + M11] مشغّل onWrite على القيود
 *       يحدّث مجاميع الشهور المتأثرة **تزايدياً** (لا يقرأ قيود الشهر
 *       كاملة بعد الآن) + تسوية دورية مجدولة rebuildRecentMonthlyTotals.
 *
 * ج) دوال إصلاحات تقرير المراجعة الشاملة (C1-C6 / H1-H9 / M1-M9):
 *   10. createGroup            — [C4 + H2] إنشاء المجموعة وكل جذور
 *       التهيئة خادمياً مع فرض حدود الباقة واشتراك ساري.
 *   11. leaveGroup              — [C2] مغادرة العضو للمجموعة خادمياً
 *       (كانت تفشل لأن التعديل للمشرف فقط في القواعد).
 *   12. removeMember            — [M7] إزالة عضو بواسطة المشرف + حذف
 *       صورته من Storage خادمياً (كانت تفشل لغير صاحب الملف).
 *   13. deleteGroup              — [C3 + M8] حذف المجموعة المتسلسل
 *       (recursiveDelete) + مسح كل ملفات Storage الخاصة بها.
 *   14. recordAttendance        — [C4 + H3 + H4] تسجيل الحضور/الانصراف
 *       خادمياً: هوية المتصل، وقت السيرفر، إعادة حساب بصمة الوجه،
 *       ونطاق جغرافي اختياري مضبوط في جذر attendance.
 *   15. placeStoreOrder         — [C1 + M2 + M5] إنشاء طلب المتجر
 *       خادمياً: كميات صحيحة، تسعير رسمي من المخزون، عداد رقم الطلب
 *       خادمي — لا كتابة عميل على store_orders ولا counters.
 *   16. restoreAccountingBackup — [H8] استعادة النسخة الاحتياطية
 *       خادمياً مع توثيق كامل (أزيلت الكتابة الواسعة من القواعد).
 *   17. validateJournalEntry    — [H7] مشغّل إنشاء القيود: يبطل فوراً
 *       أي قيد لا يتوافق مجموع سطوره مع إجمالياته المعلنة.
 *   18. enforceInventoryLimit / enforceInvoiceLimit / enforceAssetLimit /
 *       enforceMemberLimit — [H2] فرض حدود الباقة عند الإنشاء
 *       (أصناف/فواتير شهرياً/أصول/أعضاء) وإيقاف الإنشاء بعد انتهاء
 *       الاشتراك — خادمياً لا اعتماد على العميل.
 *   19. googlePlayRtdn          — [M9] مشترك Pub/Sub لإشعارات Google
 *       Play الفورية (تجديد/إلغاء/انتهاء) — لم يعد تجديد الاشتراك
 *       معتمداً على فتح التطبيق.
 *
 * App Check [H9]: الدوال الحساسة مرتبطة بالمعامل APPCHECK_ENFORCE
 * (افتراضياً false = وضع المراقبة: يُسجل الغياب) — للفرض التدريجي:
 *   firebase deploy --only functions --params=APPCHECK_ENFORCE=true
 * (والتطبيق يفعّل App Check من main.dart — انظر الإصلاحات).
 *
 * التهيئة المطلوبة (مرة واحدة — Firebase Secrets):
 *   firebase functions:secrets:set PLAY_SERVICE_ACCOUNT_JSON
 *   firebase functions:secrets:set IPINFO_TOKEN
 *   (PLAY_SERVICE_ACCOUNT_JSON يقبل مفتاح JSON كاملاً أو Base64 منه،
 *    وترتبط الدوال التي تحتاجه به تلقائياً عبر options.secrets —
 *    قيمته تُعرَض للكود كمتغير بيئة بنفس الاسم)
 *
 *   PLAY_PACKAGE_NAME اختياري: يُقرأ من متغير البيئة إن ضُبط، وإلا
 *   تُستخدم القيمة الافتراضية أدناه (com.masry.maintenance).
 *
 * [M9] إعداد RTDN مرة واحدة من Google Play Console:
 *   1) أنشئ موضوع Pub/Sub:  gcloud pubsub topics create play-rtdn
 *   2) في Play Console → Monetization Setup → Real-time developer
 *      notifications → اربط الموضوع أعلاه.
 *   3) انشر هذا المشترك بنفس اسم الموضوع (topic: "play-rtdn").
 *
 * النشر:
 *   firebase deploy --only functions
 * ============================================================
 */

const {setGlobalOptions} = require("firebase-functions/v2");
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onDocumentWritten, onDocumentCreated} =
  require("firebase-functions/v2/firestore");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {onMessagePublished} = require("firebase-functions/v2/pubsub");
const {defineSecret, defineBoolean} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");
const {publicProductFrom} = require("./mirrors");
const {GoogleAuth} = require("google-auth-library");
const {google} = require("googleapis");
const crypto = require("crypto");

setGlobalOptions({region: "us-central1", maxInstances: 10});

// [L8] firebase-admin v13 (محدثة من v12) — تظل خاصية apps متاحة
if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

const PLAY_SERVICE_ACCOUNT_JSON = defineSecret("PLAY_SERVICE_ACCOUNT_JSON");
const IPINFO_TOKEN = defineSecret("IPINFO_TOKEN");

// [H9] فرض App Check تدريجياً: false = مراقبة فقط (تسجيل الغياب)،
// true = رفض أي طلب بلا توكن App Check صالح.
const APPCHECK_ENFORCE = defineBoolean("APPCHECK_ENFORCE", {default: false});

// [M6] سماح مؤقت بإرسال topic أثناء الترحيل إلى الإرسال للأجهزة —
// اضبطه true مؤقتاً (deploy --params=ALLOW_TOPIC_FALLBACK=true) إن
// لزم، ثم أعده false بعد انتشار تحديث التطبيق الذي يسجل توكنات الأجهزة.
const ALLOW_TOPIC_FALLBACK = defineBoolean(
    "ALLOW_TOPIC_FALLBACK", {default: false});

// ضع هنا Android applicationId الفعلي (أو اضبط PLAY_PACKAGE_NAME
// كمتغير بيئة عند النشر لتجاوزه).
const PLAY_PACKAGE_NAME = process.env.PLAY_PACKAGE_NAME || "com.masry.maintenance";
const IPINFO_URL = "https://api.ipinfo.io/lite";
const PRICE_CACHE_TTL_MS = 15 * 60 * 1000;
const regionalPriceCache = new Map();
const countryCache = new Map();
const COUNTRY_CACHE_TTL_MS = 60 * 60 * 1000;

// ============================================================
// [H9] أدوات App Check — فرض تدريجي (مراقبة ← فرض)
// ============================================================

/** خيارات App Check للدوال الحساسة: فرض عند APPCHECK_ENFORCE=true،
 *  وإلا وضع مراقبة (يُسجل غياب التوكن بلا رفض). */
function appCheckOptions(extra = {}) {
  return {enforceAppCheck: APPCHECK_ENFORCE.value(), ...extra};
}

/** [H9] تسجيل غياب توكن App Check (وضع المراقبة) — يستدعى في بداية
 *  الدوال الحساسة. عند تفعيل enforceAppCheck يرفض تلقائياً قبل ذلك. */
function logAppCheckPresence(functionName, request) {
  if (!request.app) {
    logger.warn("AppCheck token missing", {
      function: functionName,
      uid: request.auth ? request.auth.uid : null,
    });
  }
}

// ============================================================
// [M6] محدد معدل بسيط داخل الذاكرة (لكل نسخة) — يمنع إغراق
// الإشعارات. للإنتاج واسع النطاق يُوصى بالتوسيع عبر عدادات
// Firestore أو Rate Limiting خدمة، لكن هذا يمنع الإساءة العشوائية.
// ============================================================
const RATE_WINDOW_MS = 60 * 1000;
const RATE_MAX_PER_MINUTE = 10;
const rateBuckets = new Map();

function enforceRateLimit(key, max = RATE_MAX_PER_MINUTE) {
  const now = Date.now();
  if (rateBuckets.size > 10000) {
    // تنظيف دوري بسيط لمنع تضخم الذاكرة
    for (const [k, arr] of rateBuckets) {
      const fresh = arr.filter((t) => now - t < RATE_WINDOW_MS);
      if (fresh.length === 0) rateBuckets.delete(k);
      else rateBuckets.set(k, fresh);
    }
  }
  const arr = (rateBuckets.get(key) || []).filter(
      (t) => now - t < RATE_WINDOW_MS,
  );
  if (arr.length >= max) {
    throw new HttpsError(
        "resource-exhausted",
        "عدد كبير من المحاولات في وقت قصير — انتظر دقيقة وحاول مجدداً.",
    );
  }
  arr.push(now);
  rateBuckets.set(key, arr);
}

// [إصلاح L7 — تقرير المراجعة الشاملة] أُزيلت القائمة الثابتة
// ADMIN_UIDS — أدمن المنصة يُدار من admins/masry.adminUids
// أو من Custom Claims (admin) فقط.

/** ذاكرة تخزين مؤقت لقائمة أدمن المنصة من Firestore */
let platformAdminUidsCache = null;
let platformAdminUidsCacheAt = 0;
const ADMIN_UIDS_CACHE_TTL_MS = 10 * 60 * 1000;

/**
 * [إصلاح P1-6 + L7] هل هذا المستخدم أدمن منصة؟
 * Custom Claim (admin) أو adminUids في admins/masry (بخزن مؤقت).
 * @param {string} uid
 * @param {Object=} token request.auth.token (للتحقق من الـ claim)
 * @return {Promise<boolean>}
 */
async function isPlatformAdminUid(uid, token) {
  if (token && token.admin === true) return true;
  const now = Date.now();
  if (platformAdminUidsCache === null ||
      now - platformAdminUidsCacheAt > ADMIN_UIDS_CACHE_TTL_MS) {
    try {
      const snap = await db.doc("admins/masry").get();
      const data = snap.exists ? snap.data() : {};
      platformAdminUidsCache = Array.isArray(data.adminUids) ?
        data.adminUids :
        [];
    } catch (error) {
      logger.warn("تعذر قراءة adminUids", {code: error.code});
      platformAdminUidsCache = [];
    }
    platformAdminUidsCacheAt = now;
  }
  return platformAdminUidsCache.includes(uid);
}

/**
 * [إصلاح إداري — حزمة Servexia_Admin_Fixes] هل هذا المستخدم أدمن منصة
 * بنفس مسارات isPlatformAdmin() في قواعد Firestore؟
 *  1. Custom Claim: token.admin == true
 *  2. البريد ضمن admins/masry.admins
 *  3. المعرّف ضمن admins/masry.adminUids
 * دالة isPlatformAdminUid أعلاه لا تفحص البريد (تخدم فحوص العضوية
 * الداخلية)، أما الدوال الإدارية الجديدة فتستخدم هذه الدالة لتبقى
 * متسقة مع القواعد تماماً — حتى لا يرفض السيرفر أدمناً تسمح له
 * القواعد بالقراءة أو العكس.
 * @param {string} uid
 * @param {Object=} token request.auth.token
 * @return {Promise<boolean>}
 */
async function isPlatformAdminCaller(uid, token) {
  if (token && token.admin === true) return true;
  let adminsDoc = {};
  try {
    const snap = await db.collection("admins").doc("masry").get();
    adminsDoc = snap.data() || {};
  } catch (_) {
    adminsDoc = {};
  }
  const email = token && token.email ? String(token.email) : "";
  return Boolean(
      (email &&
        Array.isArray(adminsDoc.admins) &&
        adminsDoc.admins.includes(email)) ||
      (Array.isArray(adminsDoc.adminUids) &&
        adminsDoc.adminUids.includes(uid)));
}

/**
 * [إصلاح إداري] رمي permission-denied إن لم يكن المستدعي أدمن منصة.
 * @param {Object} request طلب الدالة المستدعاة
 */
async function assertPlatformAdmin(request) {
  const uid = request.auth.uid;
  const ok = await isPlatformAdminCaller(uid, request.auth.token);
  if (!ok) {
    throw new HttpsError(
        "permission-denied",
        "هذه العملية لأدمن المنصة فقط.",
    );
  }
}

/**
 * [إصلاح P1-6] فحص عضوية المجموعة المتسق مع قواعد Firestore
 * (isGroupMember): admins[] أو members[] أو teams/{gid}/members/{uid}.confirm.
 * كان فحص sendGroupNotification/sendTaskDataMessage يعتمد على members[]
 * فقط — فيُرسل عضو معلّق (confirm=false) ويُحرم أدمن ليس في members.
 * @param {string} gid
 * @param {string} uid
 * @return {Promise<boolean>}
 */
async function isGroupMember(gid, uid) {
  if (!gid || !uid) return false;
  const groupSnap = await db.doc(`groups/${gid}`).get();
  if (!groupSnap.exists) return false;
  const group = groupSnap.data();
  if (Array.isArray(group.admins) && group.admins.includes(uid)) return true;
  if (Array.isArray(group.members) && group.members.includes(uid)) {
    // العضوية مؤكدة إذا لم يكن هناك سجل teams يفيد بقاء confirm=false
    const memberSnap = await db
        .doc(`teams/${gid}/members/${uid}`).get();
    if (!memberSnap.exists || memberSnap.data().confirm !== false) {
      return true;
    }
  }
  return false;
}

/**
 * يتحقق من صيغة معرّف المنتج.
 * @param {string} value معرّف Google Play product.
 * @return {boolean} هل المعرّف صالح؟
 */
function isValidProductId(value) {
  return typeof value === "string" && /^[A-Za-z0-9._-]{1,150}$/.test(value);
}

/**
 * يستخرج مدة الفوترة من Base Plan.
 * @param {Object} basePlan كائن الخطة الأساسية من Google API.
 * @return {string} مدة الخطة مثل P1M أو P1Y.
 */
function getBillingPeriod(basePlan) {
  return (basePlan && basePlan.autoRenewingBasePlanType &&
    basePlan.autoRenewingBasePlanType.billingPeriodDuration) || "";
}

/**
 * يختار Base Plan النشط المطابق للشهري أو السنوي.
 * @param {Array<Object>} basePlans الخطط الأساسية للاشتراك.
 * @param {string} period monthly أو yearly.
 * @return {?Object} الخطة المطابقة أو null.
 */
function selectBasePlan(basePlans, period) {
  const activePlans = (basePlans || []).filter(
      (item) => item.state === "ACTIVE",
  );
  const expected = period === "monthly" ? "P1M" : "P1Y";
  const match = activePlans.find(
      (item) => getBillingPeriod(item).toUpperCase() === expected,
  );
  if (match) return match;

  // استخدم الخطة الوحيدة فقط إذا لم ترجع Google مدتها.
  if (activePlans.length === 1 && !getBillingPeriod(activePlans[0])) {
    return activePlans[0];
  }
  return null;
}

/**
 * يستخرج عنوان IP الذي استقبلته Cloud Functions.
 * لا نأخذ IP من request.data لأنه قابل للتزوير من العميل.
 * @param {Object} request طلب callable من Firebase.
 * @return {string} عنوان IP.
 */
function getClientIp(request) {
  const rawIp = request.rawRequest && request.rawRequest.ip;
  if (typeof rawIp !== "string" || rawIp.trim() === "") {
    throw new HttpsError(
        "failed-precondition",
        "لم يتمكن الخادم من قراءة عنوان IP للطلب.",
    );
  }

  // Express قد يعيد IPv4 بصيغة IPv4-mapped IPv6.
  return rawIp.trim().replace(/^::ffff:/i, "");
}

/**
 * يحدد رمز البلد من IP باستخدام IPinfo.
 * @param {string} ip عنوان IP الذي قرأه الخادم.
 * @return {Promise<string>} رمز الدولة بحرفين كبيرين.
 */
async function resolveCountryFromIp(ip) {
  const cached = countryCache.get(ip);
  if (cached && cached.expiresAt > Date.now()) return cached.country;

  const url = `${IPINFO_URL}/${encodeURIComponent(ip)}` +
    `?token=${encodeURIComponent(IPINFO_TOKEN.value())}`;
  const response = await fetch(url, {method: "GET"});

  if (!response.ok) {
    logger.error("IP geolocation provider returned an error", {
      status: response.status,
    });
    throw new HttpsError(
        "unavailable",
        "تعذر تحديد الدولة من عنوان IP. حاول مرة أخرى لاحقًا.",
    );
  }

  const location = await response.json();
  // country_code أساسي عند IPinfo، مع fallback لـ country (احتياطي).
  const country = String(location.country_code || location.country || "").trim().toUpperCase();
  if (!/^[A-Z]{2}$/.test(country)) {
    throw new HttpsError(
        "not-found",
        "لم يتمكن مزود الموقع من تحديد دولة عنوان IP.",
    );
  }

  countryCache.set(ip, {
    country,
    expiresAt: Date.now() + COUNTRY_CACHE_TTL_MS,
  });
  return country;
}

/**
 * يسترجع سعرًا إقليميًا مخزنًا مؤقتًا إن كان صالحًا.
 * @param {string} key مفتاح التخزين المؤقت.
 * @return {?Object} السعر المخزن أو null.
 */
function getCachedPrice(key) {
  const entry = regionalPriceCache.get(key);
  if (!entry) return null;
  if (entry.expiresAt <= Date.now()) {
    regionalPriceCache.delete(key);
    return null;
  }
  return entry.value;
}

/**
 * يقرأ بيانات حساب الخدمة من Secret سواء خُزنت JSON أو Base64.
 * @param {string} secretValue قيمة Firebase Secret.
 * @return {Object} بيانات اعتماد Google Service Account.
 */
function parseServiceAccountSecret(secretValue) {
  const value = String(secretValue || "").trim();
  if (!value) {
    throw new Error("PLAY_SERVICE_ACCOUNT_JSON is empty.");
  }

  try {
    return JSON.parse(value);
  } catch {
    const decoded = Buffer.from(value, "base64").toString("utf8").trim();
    try {
      return JSON.parse(decoded);
    } catch {
      throw new Error(
          "PLAY_SERVICE_ACCOUNT_JSON is neither valid JSON nor valid Base64 JSON.",
      );
    }
  }
}

// ============================================================
// 1) getPlayRegionalPrice — سعر الاشتراك الإقليمي من Google Play
// ============================================================
exports.getPlayRegionalPrice = onCall(
    appCheckOptions({
      secrets: [PLAY_SERVICE_ACCOUNT_JSON, IPINFO_TOKEN],
    }),
    async (request) => {
      const data = request.data || {};
      const productId = data.productId;
      const period = data.period;

      if (!isValidProductId(productId)) {
        throw new HttpsError(
            "invalid-argument",
            "معرّف منتج Google Play غير صالح.",
        );
      }
      if (period !== "monthly" && period !== "yearly") {
        throw new HttpsError(
            "invalid-argument",
            "الفترة يجب أن تكون monthly أو yearly.",
        );
      }

      try {
        // البلد يأتي من IP كما رآه الخادم، وليس من بيانات Flutter.
        const ip = getClientIp(request);
        const country = await resolveCountryFromIp(ip);
        const cacheKey = `${productId}|${period}|${country}`;
        const cached = getCachedPrice(cacheKey);
        if (cached) return cached;

        const credentials = parseServiceAccountSecret(
            PLAY_SERVICE_ACCOUNT_JSON.value(),
        );
        const auth = new GoogleAuth({
          credentials,
          scopes: ["https://www.googleapis.com/auth/androidpublisher"],
        });
        const publisher = google.androidpublisher({version: "v3", auth});
        const apiResponse = await publisher.monetization.subscriptions.get({
          packageName: PLAY_PACKAGE_NAME,
          productId,
        });

        const subscription = apiResponse.data;
        const basePlan = selectBasePlan(subscription.basePlans, period);
        if (!basePlan) {
          throw new HttpsError(
              "not-found",
              "لم يتم العثور على Base Plan نشط للفترة المطلوبة. " +
                "تحقق من إعداد مدة P1M أو P1Y في Play Console.",
          );
        }

        const regionalConfig = (basePlan.regionalConfigs || []).find(
            (item) =>
              String(item.regionCode || "").toUpperCase() === country,
        );
        if (!regionalConfig) {
          throw new HttpsError(
              "not-found",
              `لا يوجد سعر إقليمي مضبوط للبلد ${country}.`,
          );
        }
        if (regionalConfig.newSubscriberAvailability !== true) {
          throw new HttpsError(
              "failed-precondition",
              `الخطة غير متاحة للمشتركين الجدد في البلد ${country}.`,
          );
        }

        const money = regionalConfig.price;
        if (!money || !money.currencyCode) {
          throw new HttpsError(
              "not-found",
              `لم يرجع Google Play سعرًا صالحًا للبلد ${country}.`,
          );
        }

        const units = String(money.units || "0");
        const nanos = Number(money.nanos || 0);
        const amount = Number(units) + nanos / 1000000000;
        if (!Number.isFinite(amount)) {
          throw new HttpsError("data-loss", "قيمة السعر المرجعة غير صالحة.");
        }

        const result = {
          productId,
          basePlanId: basePlan.basePlanId,
          period,
          regionCode: country,
          currencyCode: money.currencyCode,
          amount,
          units,
          nanos,
          source: "google_play_regional_config",
        };

        regionalPriceCache.set(cacheKey, {
          value: result,
          expiresAt: Date.now() + PRICE_CACHE_TTL_MS,
        });
        return result;
      } catch (error) {
        if (error instanceof HttpsError) throw error;
        const responseData = error.response && error.response.data;
        const apiError = responseData && responseData.error;
        const diagnosticMessage = apiError && apiError.message ?
          apiError.message : error.message || String(error);
        logger.error("Google Play API diagnostic", {
          apiStatus: error.response && error.response.status ?
            error.response.status : error.code || "unknown",
          apiCode: error.code || "unknown",
          apiName: error.name || "Error",
          apiMessage: typeof diagnosticMessage === "string" ?
            diagnosticMessage : JSON.stringify(diagnosticMessage),
        });
        throw new HttpsError(
            "unavailable",
            "تعذر جلب السعر من Google Play. راجع سجل التشخيص.",
        );
      }
    },
);

/**
 * [M6] إرسال رسالة FCM إلى أجهزة أعضاء المجموعة المعتمدين — بدل
 * topic العام الذي كان أي عميل معدّل يستطيع الاشتراك به بلا عضوية.
 * يقرأ fcmTokens من مستندات teams/{gid}/members (بحد 500 توكن)،
 * ويستثني بذلك أي مشترك دخيل. عند `assignedTo` (قائمة خرائط الأعضاء
 * المكلفين بمهمة) تُرسل لأجهزتهم فقط.
 * السماح المؤقت topic (ALLOW_TOPIC_FALLBACK) للترحيل فقط.
 * @param {string} gid معرف المجموعة.
 * @param {Object} message رسالة FCM بلا توكن/topic.
 * @param {Object=} opts {assignedTo, fallbackTopic}
 * @return {Promise<Object>}
 */
async function sendToGroupDevices(gid, message, opts = {}) {
  const membersSnap = await db.collection(`teams/${gid}/members`)
      .where("confirm", "==", true).limit(500).get();
  const assignedIds = Array.isArray(opts.assignedTo) ?
    opts.assignedTo.map((m) => String((m && m.id) || "")).filter(Boolean) : null;
  const tokens = new Set();
  membersSnap.forEach((d) => {
    if (assignedIds && !assignedIds.includes(d.id)) return;
    const arr = d.data().fcmTokens;
    if (!Array.isArray(arr)) return;
    arr.forEach((t) => {
      const token = String(t || "").trim();
      if (token && token.length <= 4096) tokens.add(token);
    });
  });
  const tokenList = [...tokens].slice(0, 500);
  if (tokenList.length === 0) {
    if (ALLOW_TOPIC_FALLBACK.value() === true && opts.fallbackTopic) {
      const messageId = await admin.messaging().send({
        ...message,
        topic: gid,
      });
      logger.warn("[M6] topic fallback مستخدم — أوقفه بعد اكتمال الترحيل", {
        gid,
      });
      return {messageId, via: "topic-fallback"};
    }
    // لا أجهزة مسجلة بعد (تحديث التطبيق لم يصل الجميع) — ليست خطأ
    return {skipped: true, via: "devices", deviceCount: 0};
  }
  const response = await admin.messaging().sendEachForMulticast({
    ...message,
    tokens: tokenList,
  });
  if (response.failureCount > 0) {
    logger.warn("FCM multicast failures", {
      gid,
      failureCount: response.failureCount,
      successCount: response.successCount,
    });
  }
  return {messageId: response.responses[0] && response.responses[0].messageId,
    via: "devices", deviceCount: tokenList.length,
    successCount: response.successCount};
}

// ============================================================
// 2) sendTaskDataMessage — بيانات تذكير المهمة عبر FCM
//    [إصلاح M6 — تقرير المراجعة الشاملة]:
//      - لا يُقبل نص المهمة/عنوانها من العميل — الدالة تقرأ المهمة
//        من tasks/{gid}/items/{taskId} وتستخدم عنوانها وتاريخها
//        الرسميين (كان أي عضو يستطيع إرسال أي نص لإزعاج المجموعة).
//      - تقييد الإرسال بصلاحية إضافة مهمة أو بالمشرف + محدد معدل.
//      - الإرسال إلى أجهزة الأعضاء المعتمدين (fcmTokens) بدل topic
//        عام قابل للاشتراك بلا عضوية (مع سماح مؤقت اختياري
//        ALLOW_TOPIC_FALLBACK أثناء ترحيل تحديث التطبيق).
// ============================================================
exports.sendTaskDataMessage = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  logAppCheckPresence("sendTaskDataMessage", request);
  enforceRateLimit(`taskmsg:${request.auth.uid}`);

  const data = request.data || {};
  const groupId = String(data.topic || "").trim();
  const taskId = String(data.taskId || "").trim();
  const reminderMinutes = Number(data.reminderMinutes);

  if (!groupId || !taskId) {
    throw new HttpsError("invalid-argument", "بيانات المهمة غير مكتملة");
  }
  if (groupId === "mainAdmin" || groupId.includes("/")) {
    throw new HttpsError("permission-denied", "topic غير مسموح");
  }

  const groupSnap = await db.doc(`groups/${groupId}`).get();
  if (!groupSnap.exists) {
    throw new HttpsError("not-found", "المجموعة غير موجودة");
  }
  if (!(await isGroupMember(groupId, request.auth.uid))) {
    throw new HttpsError("permission-denied", "لست عضوًا في هذه المجموعة");
  }
  // [M6] الإرسال لصاحب صلاحية إضافة مهمة أو للمشرف فقط
  const isAdmin = Array.isArray(groupSnap.data().admins) &&
    groupSnap.data().admins.includes(request.auth.uid);
  let canAddTask = isAdmin;
  if (!canAddTask) {
    const permSnap = await db
        .doc(`employees_permissions/${groupId}/items/${request.auth.uid}`)
        .get();
    canAddTask = permSnap.exists && permSnap.data()["إضافة مهمة"] === true;
  }
  if (!canAddTask) {
    throw new HttpsError(
        "permission-denied",
        "إرسال تذكيرات المهام يتطلب صلاحية إضافة مهمة",
    );
  }

  // [M6] المهمة تُقرأ من قاعدة البيانات — لا نصوص من العميل
  const taskSnap = await db
      .doc(`tasks/${groupId}/items/${taskId}`)
      .get();
  if (!taskSnap.exists) {
    throw new HttpsError("not-found", "المهمة غير موجودة");
  }
  const task = taskSnap.data();
  const title = String(task.title || "مهمة");
  const taskDateTimeMs = task.taskDateTime &&
    typeof task.taskDateTime.toMillis === "function" ?
      task.taskDateTime.toMillis() :
      Date.now();
  const minutes = Number.isFinite(reminderMinutes) &&
    reminderMinutes >= 0 && reminderMinutes <= 1440 ?
      Math.round(reminderMinutes) :
      15;

  const message = {
    data: {
      type: "schedule_task",
      taskId,
      title,
      taskDateTime: new Date(taskDateTimeMs).toISOString(),
      reminderMinutes: String(minutes),
    },
    android: {priority: "high"},
  };

  const sent = await sendToGroupDevices(groupId, message, {
    assignedTo: Array.isArray(task.assignedTo) ? task.assignedTo : null,
    fallbackTopic: "task",
  });
  return {success: true, ...sent};
});

// ============================================================
// 3) sendTopicNotification — إشعار عام إلى topic mainAdmin
//    [M6] محدد معدل + التحقق من الأدمنية عبر adminUids/Claims فقط
// ============================================================
exports.sendTopicNotification = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  logAppCheckPresence("sendTopicNotification", request);
  enforceRateLimit(`topicmsg:${request.auth.uid}`, 5);
  // [L7] القائمة تُدار من admins/masry.adminUids أو Custom Claim
  if (!(await isPlatformAdminUid(request.auth.uid, request.auth.token))) {
    throw new HttpsError("permission-denied", "غير مصرح لك بإرسال الإشعارات");
  }

  const data = request.data || {};
  const title = String(data.title || "").trim();
  const body = String(data.body || "").trim();
  if (!title || !body) {
    throw new HttpsError("invalid-argument", "العنوان والرسالة مطلوبان");
  }

  const messageId = await admin.messaging().send({
    topic: "mainAdmin",
    notification: {title, body},
    data: {route: "home"},
    android: {
      priority: "high",
      notification: {channelId: "high_importance_channel"},
    },
  });
  return {success: true, messageId};
});

// ============================================================
// 4) sendGroupNotification — إشعار أعضاء مجموعة
//    [إصلاح M6 — تقرير المراجعة الشاملة]:
//      - الإرسال للمشرفين فقط (إعلانات المجموعة ليست لأي عضو).
//      - الإرسال إلى أجهزة الأعضاء المعتمدين (fcmTokens من
//        teams/{gid}/members) بدل topic عام — كان أي شخص يعرف معرف
//        المجموعة يشترك في topic ويستقبل كل إشعاراتها.
//      - محدد معدل لكل مستخدم.
// ============================================================
exports.sendGroupNotification = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  logAppCheckPresence("sendGroupNotification", request);
  enforceRateLimit(`groupmsg:${request.auth.uid}`);

  const data = request.data || {};
  const groupId = String(data.groupId || "").trim();
  const title = String(data.title || "").trim();
  const body = String(data.body || "").trim();
  if (!groupId || !title || !body) {
    throw new HttpsError("invalid-argument", "البيانات غير مكتملة");
  }
  if (groupId === "mainAdmin" || groupId.includes("/")) {
    throw new HttpsError("permission-denied", "topic غير مسموح");
  }

  const groupSnap = await db.doc(`groups/${groupId}`).get();
  if (!groupSnap.exists) {
    throw new HttpsError("not-found", "المجموعة غير موجودة");
  }
  // [M6] إعلانات المجموعة للمشرفين فقط
  const groupData = groupSnap.data();
  const isAdmin = Array.isArray(groupData.admins) &&
    groupData.admins.includes(request.auth.uid);
  if (!isAdmin) {
    throw new HttpsError(
        "permission-denied",
        "إشعارات المجموعة للمشرفين فقط",
    );
  }

  const message = {
    notification: {title, body},
    data: {route: "home"},
    android: {
      priority: "high",
      notification: {channelId: "high_importance_channel"},
    },
  };
  const sent = await sendToGroupDevices(groupId, message);
  return {success: true, ...sent};
});

// ============================================================
// 5) sendOrderNotification — إشعار "طلب جديد" لصاحب المتجر
// [إصلاح P1-6 — مراجعة Servexia] تحصين شامل:
//   قبل: يقبل أي FCM token من أي مستخدم مسجّل — يمكن لأي أحد إزعاج
//   أي جهاز برسائل "طلب جديد" وهمية (والtokens كانت مكشوفة للعامة
//   في stores/{gid}.deviceToken).
//   بعد: العميل يرسل {groupId, itemsCount} فقط:
//   (أ) التحقق أن للمتصل طلباً حقيقياً في store_orders/{groupId}
//       باسمه (أو أنه عضو في المجموعة صاحبة المتجر).
//   (ب) التوكن يُقرأ من الخادم من storeDevices/{gid}.deviceToken
//       (خاص بالمشرف) مع رجوع للمواقع القديمة stores/{gid}.deviceToken
//       أثناء الترحيل — لا يمرر التوكن من العميل أبداً بعد الآن.
// ============================================================
exports.sendOrderNotification = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  logAppCheckPresence("sendOrderNotification", request);
  enforceRateLimit(`ordermsg:${request.auth.uid}`);

  const data = request.data || {};
  const groupId = String(data.groupId || "").trim();
  const itemsCount = Number(data.itemsCount);
  if (!groupId || groupId.includes("/") ||
      !Number.isInteger(itemsCount) || itemsCount < 1 || itemsCount > 999) {
    throw new HttpsError("invalid-argument", "البيانات غير صالحة");
  }

  try {
    // (أ) التحقق من وجود طلب حقيقي للمتصل في هذا المتجر خلال آخر 24 ساعة
    const dayAgo = Date.now() - 24 * 60 * 60 * 1000;
    const ordersSnap = await db.collection(`store_orders/${groupId}/items`)
        .where("customerId", "==", request.auth.uid)
        .orderBy("createdAt", "desc")
        .limit(1)
        .get();
    let hasRecentOrder = false;
    if (!ordersSnap.empty) {
      const created = ordersSnap.docs[0].data().createdAt;
      if (created && typeof created.toMillis === "function") {
        hasRecentOrder = created.toMillis() >= dayAgo;
      }
    }
    if (!hasRecentOrder && !(await isGroupMember(groupId, request.auth.uid))) {
      throw new HttpsError(
          "permission-denied",
          "لا يوجد طلب لك في هذا المتجر",
      );
    }

    // (ب) قراءة التوكن من الخادم: storeDevices الخاص أولاً ثم المتجر
    // القديم للتوافق أثناء الترحيل — لا يُقبل توكن من العميل.
    let deviceToken = "";
    const deviceSnap = await db.doc(`storeDevices/${groupId}`).get();
    if (deviceSnap.exists) {
      deviceToken = String(deviceSnap.data().deviceToken || "").trim();
    }
    if (!deviceToken) {
      const storeSnap = await db.doc(`stores/${groupId}`).get();
      if (storeSnap.exists) {
        deviceToken = String(storeSnap.data().deviceToken || "").trim();
      }
    }
    if (!deviceToken || deviceToken.length > 4096) {
      // لا جهاز مسجّل للمتجر — ليست حالة خطأ يستشعرها العميل
      return {success: true, skipped: true};
    }

    const messageId = await admin.messaging().send({
      token: deviceToken,
      notification: {
        title: "طلب جديد في متجرك",
        body: `هناك طلب على ${itemsCount} منتج`,
      },
      data: {route: "home"},
      android: {
        priority: "high",
        notification: {channelId: "high_importance_channel"},
      },
    });
    return {success: true, messageId};
  } catch (error) {
    if (error instanceof HttpsError) throw error;
    logger.error("sendOrderNotification failed", {code: error.code});
    throw new HttpsError("unavailable", "تعذر إرسال الإشعار");
  }
});

// ============================================================
// أدوات التحقق الخادمي من الاشتراك [H2 / E1]
// ============================================================

/** [متابعة H2 — تقرير v3 Update] معرّف ثابت لرمز الشراء داخل مجموعة
 *  purchaseTokens — تجزئة SHA-256 للرمز (لا يُخزن الرمز نفسه ولا
 *  يظهر في سجلات قواعد البيانات)، لأن ربط الرمز بحساب واحد يجب أن
 *  يبقى سرياً وقابلاً للفهرسة. */
function purchaseTokenDocId(purchaseToken) {
  return crypto
      .createHash("sha256")
      .update(purchaseToken, "utf8")
      .digest("hex");
}

/** حساب خدمة Google Play: يقرأ المفتاح من متغير البيئة
 *  PLAY_SERVICE_ACCOUNT_JSON — وهي الطريقة التي تُعرَض بها
 *  Firebase Secret المرتبطة بالدالة (انظر options.secrets أدناه) —
 *  ويدعم JSON كاملاً أو Base64 منه (parseServiceAccountSecret)،
 *  وإن لم يوجد استخدم بيانات الاعتماد الافتراضية (ADC) لحساب
 *  الخدمة المرفق بالمشروع. */
function androidPublisherClient() {
  const keyJson = String(process.env.PLAY_SERVICE_ACCOUNT_JSON || "").trim();
  let auth;
  if (keyJson) {
    const creds = parseServiceAccountSecret(keyJson);
    auth = new google.auth.JWT({
      email: creds.client_email,
      key: creds.private_key,
      scopes: ["https://www.googleapis.com/auth/androidpublisher"],
    });
  } else {
    // بيانات الاعتماد الافتراضية لحساب الخدمة المرفق بالمشروع
    auth = new google.auth.GoogleAuth({
      scopes: ["https://www.googleapis.com/auth/androidpublisher"],
    });
  }
  return google.androidpublisher({version: "v3", auth});
}

/** استخراج تاريخ الانتهاء من اشتراك v2 (Play Billing Library 5+) */
function subscriptionExpiryFromV2(subscription) {
  const lineItems = subscription.lineItems || [];
  let latest = null;
  for (const item of lineItems) {
    if (item.expiryTime) {
      const t = Date.parse(item.expiryTime);
      if (!latest || t > latest) latest = t;
    }
  }
  if (latest) return new Date(latest);
  if (subscription.expiryTimeMillis) {
    return new Date(Number(subscription.expiryTimeMillis));
  }
  return null;
}

/** خطة من مجموعة plans مطابقة لمعرّف منتج Google Play */
async function findPlanByProductId(productId) {
  const snap = await db.collection("plans").get();
  for (const doc of snap.docs) {
    const p = doc.data() || {};
    const yearly = (p.yearlyProductId || "").toString().trim();
    const monthly = (p.monthlyProductId || "").toString().trim();
    if (yearly === productId || monthly === productId) {
      return {
        id: (p.id || doc.id).toString(),
        maxGroups: p.maxGroups,
        maxInventoryItems: p.maxInventoryItems,
        maxInvoicesPerMonth: p.maxInvoicesPerMonth,
        maxAssets: p.maxAssets,
        maxMembers: p.maxMembers,
        isYearly: yearly === productId,
      };
    }
  }
  return null;
}

/** كتابة حقول الباقة على المستخدم ومجموعاته (خادمياً حصراً)
 *
 * [متابعة H2 — تقرير v3 Update] ربط رمز الشراء بحساب واحد: نفس
 * purchaseToken يمكنه تفعيل حساب واحد فقط — يُخزن (مُجزّأ SHA-256)
 * كمفتاح مستند في purchaseTokens داخل نفس المعاملة، ومحاولة
 * تفعيل حساب آخر بنفس الرمز تُرفض برسالة واضحة. */
async function commitPlanFields(uid, plan, productId, expiredAt, purchaseToken) {
  const now = admin.firestore.Timestamp.now();
  const willDeleteAt = new Date(Date.now() + 100 * 24 * 60 * 60 * 1000); // +100 يوم

  const planFields = {
    maxGroups: plan.maxGroups,
    maxInventoryItems: plan.maxInventoryItems,
    maxInvoicesPerMonth: plan.maxInvoicesPerMonth,
    maxAssets: plan.maxAssets,
    maxMembers: plan.maxMembers,
    id: plan.id,
    expiredAt: admin.firestore.Timestamp.fromDate(expiredAt),
    status: "1",
    subscriptionProductId: productId,
    subscriptionUpdatedAt: now,
  };

  const tokenRef = db
      .collection("purchaseTokens")
      .doc(purchaseTokenDocId(purchaseToken));

  await db.runTransaction(async (tx) => {
    // [H2] الرمز مرتبط بحساب آخر؟ رفض — لا تفعيل متعدد لعملية شراء واحدة
    const tokenSnap = await tx.get(tokenRef);
    if (tokenSnap.exists && tokenSnap.data().uid !== uid) {
      throw new HttpsError(
          "permission-denied",
          "رمز الشراء مرتبط بحساب آخر — لا يمكن تفعيل نفس العملية لحسابين. " +
            "استخدم عملية شراء جديدة لهذا الحساب.",
      );
    }

    // [E1 — تقرير v4 Update] قراءة مجموعات المستخدم **قبل أي كتابة**.
    // Admin SDK يرفض أي tx.get بعد أول tx.set داخل المعاملة
    // (all reads before all writes) — كانت هذه القراءة بعد كتابات
    // users/subscriptions/purchaseTokens فتفشل المعاملة دائماً:
    // العميل يدفع والدالة ترجع internal ويُسترد المبلغ تلقائياً بعد
    // ثلاثة أيام.
    const groupsSnap = await tx.get(
        db.collection("groups").where("adminId", "==", uid),
    );

    tx.set(db.collection("users").doc(uid), planFields, {merge: true});
    tx.set(
        db.collection("subscriptions").doc(uid),
        {
          productId,
          purchaseToken,
          status: "active",
          expiredAt: admin.firestore.Timestamp.fromDate(expiredAt),
          verifiedAt: now,
          source: "google_play",
        },
        {merge: true},
    );
    // [H2] ربط الرمز بهذا الحساب (idempotent — نفس الحساب يتجدد فقط)
    tx.set(
        tokenRef,
        {uid, productId, linkedAt: now},
        {merge: true},
    );
    // تمدد عمر مجموعات المستخدم (منع حذفها) — 100 يوم
    // [E1] المجموعات قُرئت أعلاه قبل أي كتابة — كتابة فقط هنا
    groupsSnap.docs.forEach((g) => {
      tx.set(
          g.ref,
          {willDeleteAt: admin.firestore.Timestamp.fromDate(willDeleteAt)},
          {merge: true},
      );
    });
  });
}

// ============================================================
// 6) verifyGooglePlayPurchase — التحقق الخادمي من شراء اشتراك
//    (يرتبط بمفتاح حساب الخدمة عبر options.secrets فيظهر المفتاح
//     كمتغير بيئة PLAY_SERVICE_ACCOUNT_JSON وقت التشغيل)
// ============================================================
exports.verifyGooglePlayPurchase = onCall(
    appCheckOptions({secrets: [PLAY_SERVICE_ACCOUNT_JSON]}),
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
      }
      logAppCheckPresence("verifyGooglePlayPurchase", request);
      const uid = request.auth.uid;
      const productId = (request.data.productId || "").toString().trim();
      const purchaseToken =
      (request.data.purchaseToken ||
        request.data.serverVerificationId ||
        "")
          .toString()
          .trim();

      if (!productId || !purchaseToken) {
        throw new HttpsError(
            "invalid-argument",
            "معرف المنتج ورمز الشراء مطلوبان للتحقق.",
        );
      }

      const pkg = PLAY_PACKAGE_NAME;
      if (!pkg) {
        throw new HttpsError(
            "failed-precondition",
            "لم يُضبط اسم حزمة التطبيق (PLAY_PACKAGE_NAME) على الخادم.",
        );
      }

      try {
        const publisher = androidPublisherClient();
        // [إصلاح C6 — تقرير المراجعة الشاملة] purchases.subscriptionsv2.get
        // لا يقبل إلا packageName و token — إرسال subscriptionId معه
        // يجعل Google ترفض الطلب فلا يتفعّل الاشتراك بعد الدفع.
        const res = await publisher.purchases.subscriptionsv2.get({
          packageName: pkg,
          token: purchaseToken,
        });
        const subscription = res.data || {};
        const state = String(subscription.subscriptionState || "");

        // [إصلاح H1 — تقرير المراجعة الشاملة] لا يُعتمد معرّف المنتج
        // المرسل من العميل: يُقارن بمعرّف المنتج في رد Google نفسه
        // (lineItems[].productId) — وإلا يستطيع عميل معدّل شراء باقة
        // رخيصة وإرسال معرّف باقة أغلى.
        const lineItems = subscription.lineItems || [];
        const googleProductId = lineItems.length > 0 ?
          String((lineItems[0] || {}).productId || "") :
          "";
        if (!googleProductId || googleProductId !== productId) {
          throw new HttpsError(
              "permission-denied",
              `رمز الشراء لا يطابق المنتج المطلوب (ورد من Google: \
${googleProductId || "غير معروف"}).`,
          );
        }

        // الحالات المقبولة: نشط / في فترة سماح
        const acceptable = [
          "SUBSCRIPTION_STATE_ACTIVE",
          "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
        ];
        if (!acceptable.includes(state)) {
          // الشريان 5+: الشهرية قد تُرجع كاشتراك v1 كلاسيكي — محاولة توافق
          // [متابعة H2 — تقرير v3 Update]: مسار v1 الاحتياطي كان يقبل أي
          // expiryTimeMillis حتى لو كان قديماً منتهياً — فيُفعّل اشتراك
          // v2 منتهٍ عبر v1 ويُكتب status '1' بتاريخ ماضٍ. الآن يُرفض
          // كل تاريخ انتهاء ليس في المستقبل.
          let expiredAt = null;
          try {
            const legacy = await publisher.purchases.subscriptions.get({
              packageName: pkg,
              subscriptionId: productId,
              token: purchaseToken,
            });
            if (legacy.data && legacy.data.expiryTimeMillis) {
              expiredAt = new Date(Number(legacy.data.expiryTimeMillis));
            }
          } catch (_) {
            /* لا توافق — نُكمل بالرفض */
          }
          if (!expiredAt || expiredAt.getTime() <= Date.now()) {
            throw new HttpsError(
                "failed-precondition",
                `حالة الاشتراك غير نشطة (${state || "غير معروفة"}) ولم يُفعّل الاشتراك.`,
            );
          }
          return await activate(uid, productId, purchaseToken, expiredAt);
        }

        const expiredAt = subscriptionExpiryFromV2(subscription);
        if (!expiredAt || expiredAt.getTime() < Date.now() - 24 * 3600 * 1000) {
          throw new HttpsError(
              "failed-precondition",
              "انتهت صلاحية الاشتراك أو تعذر قراءة تاريخ انتهائه.",
          );
        }
        return await activate(uid, productId, purchaseToken, expiredAt);
      } catch (err) {
        if (err instanceof HttpsError) throw err;
        // [إصلاح L4] لا print/console عشوائي — سجل مهيكل يظهر في Logging
        logger.error("Play verification error", {
          code: err.code,
          message: err.message,
        });
        throw new HttpsError(
            "internal",
            "تعذر التحقق من الشراء لدى Google Play — حاول لاحقاً أو استخدم \"استعادة المشتريات\".",
        );
      }

      async function activate(uid, productId, purchaseToken, expiredAt) {
        const plan = await findPlanByProductId(productId);
        if (!plan) {
          throw new HttpsError(
              "failed-precondition",
              `لا توجد باقة نشطة مرتبطة بمعرّف المنتج ${productId}.`,
          );
        }
        await commitPlanFields(uid, plan, productId, expiredAt, purchaseToken);
        return {
          ok: true,
          planId: plan.id,
          expiredAt: expiredAt.toISOString(),
          isYearly: plan.isYearly,
        };
      }
    },
);

// ============================================================
// 7) startFreeTrial — تسجيل التجربة المجانية (كان يُكتب من العميل
//    مباشرة بنفس حقول الباقة — الآن خادمياً كي تمنع القواعد العميل)
// ============================================================
exports.startFreeTrial = onCall(appCheckOptions(), async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  logAppCheckPresence("startFreeTrial", request);
  const uid = request.auth.uid;

  const userDoc = await db.collection("users").doc(uid).get();
  const data = userDoc.data() || {};
  // المستخدم له اشتراك ساري أو جرب سابقاً؟ لا تجربة جديدة
  const expiredAt = data.expiredAt && data.expiredAt.toDate();
  const isPaid = (data.status || "").toString() === "1";
  const alreadyTried = "trialStartedAt" in data;
  if (isPaid || (expiredAt && expiredAt.getTime() > Date.now())) {
    return {ok: true, alreadyActive: true};
  }
  if (alreadyTried) {
    throw new HttpsError(
        "failed-precondition",
        "تمت استهلاك التجربة المجانية لهذا الحساب سابقاً.",
    );
  }

  // [إصلاح M10 — تقرير المراجعة الشاملة] الباقة التجريبية يجب أن تكون
  // مضبوطة صراحة (id = 'trial' أو isTrial = true) — كان يأخذ أول باقة
  // عشوائية فتمنح التجربة حدود باقة غير مقصودة.
  const plansSnap = await db.collection("plans").limit(50).get();
  let plan = null;
  for (const doc of plansSnap.docs) {
    const p = doc.data() || {};
    if ((p.id || "").toString() === "trial" || p.isTrial === true) {
      plan = p;
      break;
    }
  }
  if (!plan) {
    throw new HttpsError(
        "failed-precondition",
        "لا توجد باقة تجريبية مضبوطة (id = 'trial' أو isTrial = true) " +
        "في مجموعة plans — أضفها من شاشة إدارة الباقات ثم أعد المحاولة.",
    );
  }
  const planIdForTrial = (plan.id || "trial").toString();

  const trialDays = 30;
  const trialEnd = new Date(Date.now() + trialDays * 24 * 60 * 60 * 1000);

  await db.runTransaction(async (tx) => {
    tx.set(
        db.collection("users").doc(uid),
        {
          expiredAt: admin.firestore.Timestamp.fromDate(trialEnd),
          status: "0",
          subscriptionProductId: "servexia_monthly",
          subscriptionUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
          maxGroups: plan.maxGroups,
          maxInventoryItems: plan.maxInventoryItems,
          maxInvoicesPerMonth: plan.maxInvoicesPerMonth,
          maxAssets: plan.maxAssets,
          maxMembers: plan.maxMembers,
          id: planIdForTrial,
          users: admin.firestore.FieldValue.arrayUnion(uid),
          trialStartedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        {merge: true},
    );
  });

  return {ok: true, trialEndsAt: trialEnd.toISOString()};
});

// ============================================================
// 8) adminSetSubscription — تمديد/تعديل اشتراك مستخدم يدوياً
//    [متابعة H2 — تقرير v3 Update]
//
// شاشة أدمن المنصة (usersDetails) كانت تكتب expiredAt وstatus مباشرة
// من العميل — وقواعد H2 الجديدة تمنع غير صاحب المستند كتابة حقول
// الاشتراك، فصار المسار معطلاً. هذه الدالة هي البديل الخادمي الموثق:
//  - تتحقق أن المستدعي أدمن منصة (نفس مسارات القواعد: Custom Claim
//    admin، أو قائمة البريد/المعرّفات في admins/masry).
//  - تتحقق من صحة المدخلات (تاريخ في نطاق معقول وحالة 0/1).
//  - تكتب users/{uid} (expiredAt + status) وتمدد عمر مجموعاته
//    (willDeleteAt) وتوثق العملية في platform_audit — كله في معاملة.
// يستدعيها العميل بـ: httpsCallable('adminSetSubscription') مع
// { uid, expiredAtMs, status }.
// ============================================================
exports.adminSetSubscription = onCall(appCheckOptions(), async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  logAppCheckPresence("adminSetSubscription", request);
  const callerUid = request.auth.uid;
  const callerEmail = ((request.auth.token || {}).email || "").toString();

  // أدمن المنصة؟ (نفس مسارات isPlatformAdmin في قواعد الأمان)
  // [إصلاح L7 — تقرير المراجعة الشاملة] أُزيل المعرّف الثابت —
  // أدمن المنصة يُدار من Custom Claims أو admins/masry فقط.
  let adminsDoc = {};
  try {
    const snap = await db.collection("admins").doc("masry").get();
    adminsDoc = snap.data() || {};
  } catch (_) {
    adminsDoc = {};
  }
  const isAdmin =
    (request.auth.token || {}).admin === true ||
    (callerEmail &&
      Array.isArray(adminsDoc.admins) &&
      adminsDoc.admins.includes(callerEmail)) ||
    (Array.isArray(adminsDoc.adminUids) && adminsDoc.adminUids.includes(callerUid));
  if (!isAdmin) {
    throw new HttpsError(
        "permission-denied",
        "هذه العملية لأدمن المنصة فقط.",
    );
  }

  // التحقق من المدخلات
  const targetUid = (request.data.uid || "").toString().trim();
  const expiredAtMs = Number(request.data.expiredAtMs);
  const status = (request.data.status || "1").toString();
  if (!targetUid) {
    throw new HttpsError("invalid-argument", "معرّف المستخدم المستهدف مطلوب.");
  }
  if (
    !Number.isFinite(expiredAtMs) ||
    expiredAtMs < new Date("2020-01-01").getTime() ||
    expiredAtMs > new Date("2100-01-01").getTime()
  ) {
    throw new HttpsError(
        "invalid-argument",
        "تاريخ انتهاء غير صالح — أرسل expiredAtMs بالميلي ثانية.",
    );
  }
  if (status !== "0" && status !== "1") {
    throw new HttpsError("invalid-argument", "status يجب أن يكون '0' أو '1'.");
  }

  const targetSnap = await db.collection("users").doc(targetUid).get();
  if (!targetSnap.exists) {
    throw new HttpsError("not-found", "المستخدم المستهدف غير موجود.");
  }

  const expiredAt = new Date(expiredAtMs);
  // نفس هامش شاشة الأدمن السابق: مجموعات المالك تُبقى 70 يوماً بعد الانتهاء
  const willDeleteAt = new Date(expiredAtMs + 70 * 24 * 60 * 60 * 1000);
  const now = admin.firestore.Timestamp.now();

  await db.runTransaction(async (tx) => {
    // [E1 — تقرير v4 Update] قراءة مجموعات المستخدم المستهدف **قبل أي
    // كتابة** — كانت بعد كتابة users فتفشل المعاملة (Admin SDK يرفض
    // أي قراءة بعد كتابة) ولا يكتمل أي تمديد يدوي من شاشة الأدمن.
    const groupsSnap = await tx.get(
        db.collection("groups").where("adminId", "==", targetUid),
    );
    tx.set(
        db.collection("users").doc(targetUid),
        {
          expiredAt: admin.firestore.Timestamp.fromDate(expiredAt),
          status,
          subscriptionUpdatedAt: now,
          subscriptionNote: "تعديل يدوي موثق من أدمن المنصة",
        },
        {merge: true},
    );
    groupsSnap.docs.forEach((g) => {
      tx.set(
          g.ref,
          {willDeleteAt: admin.firestore.Timestamp.fromDate(willDeleteAt)},
          {merge: true},
      );
    });
    // توثيق العملية في سجل تدقيق المنصة (المشرف يقرأه لاحقاً)
    tx.set(db.collection("platform_audit").doc(), {
      action: "admin_set_subscription",
      actorUid: callerUid,
      actorEmail: callerEmail,
      targetUid,
      expiredAt: admin.firestore.Timestamp.fromDate(expiredAt),
      status,
      groupsUpdated: groupsSnap.size,
      at: now,
    });
  });

  return {ok: true, expiredAt: expiredAt.toISOString(), status};
});

// ============================================================
// 8ب) adminSetAllSubscriptions — فترة السماح الجماعية
//     [إصلاح فترة السماح — حزمة Servexia_Admin_Fixes]
//
// شاشة «فترة السماح» في لوحة الأدمن كانت: تقرأ كل مستندات users من
// العميل، ثم تكتب expiredAt/status عليها مباشرة في batch. كلا الأمرين
// مرفوضان الآن بقواعد H2 (القراءة لصاحب المستند فقط، وكتابة حقول
// الاشتراك من العميل ممنوعة إطلاقاً) — فكان الحفظ يفشل دائماً ولا
// يحدث شيء. هذه الدالة تنفذ العملية الجماعية كاملة على الخادم:
//  - تتحقق أن المستدعي أدمن منصة (بنفس مسارات القواعد).
//  - تمر على كل مستندات users بترقيم صفحات (startAfter) وتكتب
//    expiredAt + status='1' + subscriptionUpdatedAt/Note لكل مستخدم.
//  - تمدد willDeleteAt (الانتهاء + 70 يوماً) لكل مجموعة يملكها
//    كل مستخدم (adminId == uid) — بنفس هامش adminSetSubscription.
//  - توثق العملية في platform_audit.
// ديناميكية: لا عدد مستخدمين ثابت ولا قائمة أسماء — تعمل مع أي
// حجم قاعدة، وتكتب على دفعات (batch) لا تتجاوز حد Firestore (500).
// يستدعيها العميل بـ: httpsCallable('adminSetAllSubscriptions')
// مع { expiredAtMs }.
// ============================================================
exports.adminSetAllSubscriptions = onCall(
    appCheckOptions({timeoutSeconds: 540}),
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
      }
      logAppCheckPresence("adminSetAllSubscriptions", request);
      await assertPlatformAdmin(request);

      const expiredAtMs = Number((request.data || {}).expiredAtMs);
      if (
        !Number.isFinite(expiredAtMs) ||
        expiredAtMs < new Date("2020-01-01").getTime() ||
        expiredAtMs > new Date("2100-01-01").getTime()
      ) {
        throw new HttpsError(
            "invalid-argument",
            "تاريخ انتهاء غير صالح — أرسل expiredAtMs بالميلي ثانية.",
        );
      }

      const expiredAt = new Date(expiredAtMs);
      const willDeleteAt = new Date(
          expiredAtMs + 70 * 24 * 60 * 60 * 1000);
      const now = admin.firestore.Timestamp.now();
      const expiredTs = admin.firestore.Timestamp.fromDate(expiredAt);
      const willDeleteTs =
        admin.firestore.Timestamp.fromDate(willDeleteAt);
      const callerUid = request.auth.uid;
      const callerEmail =
        ((request.auth.token || {}).email || "").toString();

      const PAGE_SIZE = 200;
      const BATCH_LIMIT = 450;
      let usersUpdated = 0;
      let groupsUpdated = 0;
      let lastDoc = null;
      let batch = db.batch();
      let batchOps = 0;

      const flush = async () => {
        if (batchOps > 0) {
          await batch.commit();
          batch = db.batch();
          batchOps = 0;
        }
      };

      // ترقيم صفحات على users — لا افتراض لعدد المستخدمين إطلاقاً
      for (;;) {
        let query = db.collection("users")
            .orderBy(admin.firestore.FieldPath.documentId())
            .limit(PAGE_SIZE);
        if (lastDoc) query = query.startAfter(lastDoc);
        const snap = await query.get();
        if (snap.empty) break;
        lastDoc = snap.docs[snap.docs.length - 1];

        for (const userDoc of snap.docs) {
          const uid = userDoc.id;
          batch.set(
              db.collection("users").doc(uid),
              {
                expiredAt: expiredTs,
                status: "1",
                subscriptionUpdatedAt: now,
                subscriptionNote: "فترة سماح جماعية من أدمن المنصة",
              },
              {merge: true},
          );
          batchOps++;
          usersUpdated++;

          // تمديد عمر مجموعات المالك (نفس سياسة الدالة الفردية)
          const groupsSnap = await db.collection("groups")
              .where("adminId", "==", uid).get();
          for (const g of groupsSnap.docs) {
            batch.set(
                g.ref,
                {willDeleteAt: willDeleteTs},
                {merge: true},
            );
            batchOps++;
            groupsUpdated++;
            if (batchOps >= BATCH_LIMIT) await flush();
          }
          if (batchOps >= BATCH_LIMIT) await flush();
        }
        if (snap.size < PAGE_SIZE) break;
      }
      await flush();

      await db.collection("platform_audit").add({
        action: "admin_set_all_subscriptions",
        actorUid: callerUid,
        actorEmail: callerEmail,
        expiredAt: expiredTs,
        status: "1",
        usersUpdated,
        groupsUpdated,
        at: now,
      });

      logger.info("Grace period applied to all users", {
        usersUpdated,
        groupsUpdated,
        expiredAt: expiredAt.toISOString(),
        by: callerUid,
      });
      return {
        ok: true,
        usersUpdated,
        groupsUpdated,
        expiredAt: expiredAt.toISOString(),
      };
    },
);

// ============================================================
// 8ج) adminCleanupExpiredData — مسح السجلات والبيانات المنتهية
//     [إصلاح مسح السجلات المنتهية — حزمة Servexia_Admin_Fixes]
//
// زر «مسح السجلات المنتهية» كان يستعلم بحقل expiredAt على سجلات
// الحضور — وهو حقل غير موجود في أي سجل (السجلات تُكتب بـ
// dateKey/date/checkInTime من recordAttendance) — فكان يرجع صفر
// دائماً، ثم يحاول حذف كل جذور attendance والمجموعات من العميل
// فترفضه القواعد. الآن التنظيف كله على الخادم (Admin SDK يتجاوز
// القواعد) وبحدود آمنة:
//  - سجلات الحضور الأقدم من مدة الاحتفاظ (افتراضياً 90 يوماً،
//    قابلة للضبط من العميل ضمن 7..3650 يوماً): تُحذف عبر
//    collectionGroup('records') بمفتاح dateKey النصي، مع حذف
//    السجلات القديمة بلا dateKey الأقدم من الحد بتاريخ date/
//    checkInTime — حتى لا يبقى أي سجل قديم مهما كان شكله.
//  - المجموعات التي تجاوزت willDeleteAt (انتهاء الاشتراك + 70
//    يوماً كما تضبطه دوال الاشتراك): تُحذف متسلسلة بنفس مسار
//    deleteGroup (recursiveDelete + ملفات Storage + webInvites).
// كل الحذف على دفعات ≤ 450 عملية، مع سقف اختياري لعدد السجلات
// في المرة الواحدة (maxAttendance) حتى لا يطول الاستدعاء،
// وتوثيق في platform_audit.
// يستدعيها العميل بـ: httpsCallable('adminCleanupExpiredData')
// مع {} أو {retentionDays, maxAttendance, deleteExpiredGroups}.
// ============================================================
const CLEANUP_BATCH_LIMIT = 450;

/** حذف متسلسل لمجموعة — نفس خطوات deleteGroup حرفياً */
async function deleteGroupTree(gid) {
  const roots = [
    "groups", "teams", "tasks", "assets", "inventory",
    "attendance", "invoices", "customersSuppliers",
    "employees_permissions", "faceEmbedding", "faceConsent",
    "store_orders", "stores", "storeDevices", "accounting", "store_products",
  ];
  for (const col of roots) {
    await db.recursiveDelete(db.doc(`${col}/${gid}`));
  }
  const invitesSnap = await db.collection("webInvites")
      .where("groupId", "==", gid).get();
  for (const d of invitesSnap.docs) {
    await d.ref.delete();
  }
  await deleteStoragePrefix(`users/${gid}/`);
  await deleteStoragePrefix(`stores/${gid}/`);
  await deleteStoragePrefix(`accountingBackups/${gid}/`);
}

exports.adminCleanupExpiredData = onCall(
    appCheckOptions({timeoutSeconds: 540, memory: "1GiB"}),
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
      }
      logAppCheckPresence("adminCleanupExpiredData", request);
      await assertPlatformAdmin(request);

      const data = request.data || {};
      let retentionDays = Number(data.retentionDays);
      if (!Number.isFinite(retentionDays) || retentionDays <= 0) {
        retentionDays = 90;
      }
      retentionDays = Math.min(3650, Math.max(7,
          Math.floor(retentionDays)));
      let maxAttendance = Number(data.maxAttendance);
      if (!Number.isFinite(maxAttendance) || maxAttendance <= 0) {
        maxAttendance = 5000;
      }
      maxAttendance = Math.min(20000, Math.floor(maxAttendance));
      const deleteExpiredGroups = data.deleteExpiredGroups !== false;

      const cutoffMs =
        Date.now() - retentionDays * 24 * 60 * 60 * 1000;
      const cutoffKey = new Date(cutoffMs).toISOString().slice(0, 10);
      const cutoffTs = admin.firestore.Timestamp.fromMillis(cutoffMs);

      let deletedAttendance = 0;
      let batch = db.batch();
      let batchOps = 0;
      const flush = async () => {
        if (batchOps > 0) {
          await batch.commit();
          batch = db.batch();
          batchOps = 0;
        }
      };
      const queueDelete = async (ref) => {
        batch.delete(ref);
        batchOps++;
        deletedAttendance++;
        if (batchOps >= CLEANUP_BATCH_LIMIT) await flush();
      };

      // (1) السجلات الحديثة الشكل: dateKey نصي YYYY-MM-DD
      const byKey = await db.collectionGroup("records")
          .where("dateKey", "<", cutoffKey)
          .limit(maxAttendance)
          .get();
      for (const doc of byKey.docs) {
        await queueDelete(doc.ref);
      }

      // (2) السجلات القديمة بلا dateKey: حد التاريخ بـ date
      // (توافق السجلات المكتوبة قبل دالة recordAttendance)
      if (deletedAttendance < maxAttendance) {
        const remaining = maxAttendance - deletedAttendance;
        const byDate = await db.collectionGroup("records")
            .where("date", "<", cutoffTs)
            .limit(remaining)
            .get();
        for (const doc of byDate.docs) {
          const rec = doc.data();
          if (typeof rec.dateKey === "string" &&
              rec.dateKey >= cutoffKey) {
            continue;
          }
          await queueDelete(doc.ref);
        }
      }
      await flush();

      // (3) المجموعات المنتهية تماماً (willDeleteAt في الماضي)
      let deletedGroups = 0;
      if (deleteExpiredGroups) {
        const nowTs = admin.firestore.Timestamp.now();
        const expiredGroups = await db.collection("groups")
            .where("willDeleteAt", "<", nowTs)
            .limit(50)
            .get();
        for (const g of expiredGroups.docs) {
          await deleteGroupTree(g.id);
          deletedGroups++;
        }
      }

      const callerUid = request.auth.uid;
      const callerEmail =
        ((request.auth.token || {}).email || "").toString();
      await db.collection("platform_audit").add({
        action: "admin_cleanup_expired_data",
        actorUid: callerUid,
        actorEmail: callerEmail,
        retentionDays,
        cutoffKey,
        deletedAttendance,
        deletedGroups,
        at: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info("Expired data cleaned", {
        retentionDays,
        cutoffKey,
        deletedAttendance,
        deletedGroups,
        by: callerUid,
      });
      return {
        ok: true,
        deletedAttendance,
        deletedGroups,
        retentionDays,
        cutoffKey,
      };
    },
);

// ============================================================
// 9) reconcileMonthTotals — [M11 — تقرير المراجعة الشاملة]
//    تحديث تزايدي للمجاميع الشهرية: قبل هذا الإصلاح كانت كل كتابة
//    قيد تقرأ **كل** قيود الشهر (تكلفة وبطء يتضخمان مع البيانات).
//    الآن: دلتا السطور قبل/بعد تُطبق على مستند مجاميع الشهر داخل
//    معاملة صغيرة (قراءة مستند واحد + كتابة) — مع تسوية دورية
//    مجدولة rebuildRecentMonthlyTotals تعيد بناء الشهور الحديثة من
//    القيود نفسها (تصحح أي تلاعب أو انحراف تراكمي).
//    السلوك المحاسبي مطابق لـ MonthlyTotalsService في التطبيق
//    (القيد المبطَل يبقى محسوباً ويُعادله قيده العكسي — لا فرق بين
//    بناء العميل والسيرفر).
// ============================================================
exports.reconcileMonthTotals = onDocumentWritten(
    "accounting/{groupId}/journalEntries/{entryId}",
    async (event) => {
      const groupId = event.params.groupId;
      const before =
      event.data && event.data.before ? event.data.before.data() : null;
      const after =
      event.data && event.data.after ? event.data.after.data() : null;

      // [إصلاح تكرار المجاميع — ديسمبر 2026]
      // العميل يكتب دلتا المجاميع داخل معاملة القيد نفسها
      // (MonthlyTotalsService.applyLinesInTransaction) عند كل إنشاء أو
      // تعديل قيد. كان هذا المشغّل يطبّق الدلتا نفسها مرة أخرى بعد
      // الالتزام فتُحسب كل قيد مرتين في مجاميع الشهر (ويتضاعف الرصيد).
      // الآن يقتصر دوره على الحذف الخادمي فقط (عزل قيد غير متوازن في
      // validateJournalEntry أو تنظيف إداري) لأنه المسار الوحيد الذي لا
      // يمر بمعاملة العميل ولا يخصم العميل أثره بنفسه.
      if (after) return;
      if (!before) return;

      const ymOf = (d) => {
        if (!d) return null;
        const s =
        typeof d === "string" ?
          d :
          typeof d.toDate === "function" ?
            d.toDate().toISOString() :
            "";
        return s.length >= 7 ? s.slice(0, 7).replace("-", "") : null;
      };
      const beforeYm = ymOf(before && before.date);
      const afterYm = ymOf(after && after.date);
      const months = new Set([beforeYm, afterYm].filter(Boolean));
      if (months.size === 0) return;

      // [M11] دلتا السطور لكل شهر (نفس منطق lineDeltas في التطبيق:
      // الأكواد بلا نقطة، والسطور الصفرية تُتجاهل)
      const linesOf = (entry) => {
        const lines = (entry && entry.lines) || [];
        const out = [];
        for (const l of lines) {
          if (!l) continue;
          const code = String(l.code || "");
          const debit = Number(l.debit) || 0;
          const credit = Number(l.credit) || 0;
          if (!(debit > 0) && !(credit > 0)) continue;
          if (!code || code.includes(".")) continue;
          out.push({code, debit, credit});
        }
        return out;
      };
      const deltaFor = (month) => {
        const delta = {};
        const add = (lines, sign) => {
          for (const l of lines) {
            if (!delta[l.code]) delta[l.code] = {debit: 0, credit: 0};
            delta[l.code].debit += sign * l.debit;
            delta[l.code].credit += sign * l.credit;
          }
        };
        if (month === beforeYm) add(linesOf(before), -1);
        if (month === afterYm) add(linesOf(after), +1);
        return delta;
      };

      for (const ym of months) {
        const delta = deltaFor(ym);
        if (Object.keys(delta).length === 0) continue;
        const totalsRef = db
            .collection("accounting")
            .doc(groupId)
            .collection("monthlyTotals")
            .doc(ym);
        await db.runTransaction(async (tx) => {
          // [E1] قراءة واحدة قبل الكتابة
          const snap = await tx.get(totalsRef);
          const stored = (snap.data() || {}).totals || {};
          const merged = {...stored};
          for (const [code, d] of Object.entries(delta)) {
            const cur = merged[code] || {debit: 0, credit: 0};
            merged[code] = {
              debit: round2((Number(cur.debit) || 0) + d.debit),
              credit: round2((Number(cur.credit) || 0) + d.credit),
            };
          }
          tx.set(totalsRef, {
            totals: merged,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        });
      }
    },
);

/** تقريب لمستوى الفلس (نفس عتبة التطبيق) */
function round2(v) {
  return Math.round((Number(v) || 0) * 100) / 100;
}

/**
 * [M11] التسوية الدورية: إعادة بناء مجاميع الشهرين الحالي والسابق
 * لكل مجموعة بها قيود حديثة — من القيود نفسها (المصدر الموثوق)،
 * فتُصحَّح أي قيمة متلاعب بها أو أي انحراف تراكمي. تعمل يومياً 3 صباحاً.
 */
exports.reconcileRecentMonthlyTotals = onSchedule(
    {
      schedule: "0 3 * * *",
      timeZone: "Africa/Cairo",
      timeoutSeconds: 540,
      memory: "512MiB",
    },
    async () => {
      const now = new Date();
      const prevMonthStart = new Date(now.getFullYear(), now.getMonth() - 1, 1);
      const str = `${prevMonthStart.getFullYear()}-${String(
          prevMonthStart.getMonth() + 1,
      ).padStart(2, "0")}-01T00:00:00.000`;

      // مجموعات لها قيود في النطاق (استعلام مجموعة واحدة الحقل مفهرس تلقائياً)
      const recent = await db.collectionGroup("journalEntries")
          .where("date", ">=", str).get();
      const groupMonths = new Map();
      recent.forEach((d) => {
        // مسار: accounting/{gid}/journalEntries/{entryId}
        const gid = d.ref.parent.parent.id;
        if (!groupMonths.has(gid)) groupMonths.set(gid, new Set());
        const dateStr = String((d.data() || {}).date || "");
        if (dateStr.length >= 7) {
          groupMonths.get(gid).add(dateStr.slice(0, 7).replace("-", ""));
        }
      });

      for (const [gid, months] of groupMonths) {
        for (const ym of months) {
          await rebuildMonthTotals(gid, ym);
        }
      }
      logger.info("reconcileRecentMonthlyTotals done", {
        groups: groupMonths.size,
      });
    },
);

/** إعادة بناء مجاميع شهر واحد من قيوده (قراءة الشهر + كتابة) */
async function rebuildMonthTotals(gid, ym) {
  const y = Number(ym.slice(0, 4));
  const m = Number(ym.slice(4, 6));
  const nextY = m === 12 ? y + 1 : y;
  const nextM = m === 12 ? 1 : m + 1;
  const start = `${ym.slice(0, 4)}-${ym.slice(4, 6)}-01T00:00:00.000`;
  const end =
  `${String(nextY).padStart(4, "0")}-` +
  `${String(nextM).padStart(2, "0")}-01T00:00:00.000`;

  const snap = await db
      .collection(`accounting/${gid}/journalEntries`)
      .where("date", ">=", start)
      .where("date", "<", end)
      .get();

  const totals = {};
  snap.forEach((d) => {
    const lines = (d.data() || {}).lines || [];
    lines.forEach((l) => {
      const code = String((l && l.code) || "");
      if (!code || code.includes(".")) return;
      const debit = Number(l.debit) || 0;
      const credit = Number(l.credit) || 0;
      if (!(debit > 0) && !(credit > 0)) return;
      if (!totals[code]) totals[code] = {debit: 0, credit: 0};
      totals[code].debit = round2(totals[code].debit + debit);
      totals[code].credit = round2(totals[code].credit + credit);
    });
  });

  const totalsRef = db
      .collection("accounting")
      .doc(gid)
      .collection("monthlyTotals")
      .doc(ym);
  await totalsRef.set({
    totals,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
}


// ============================================================
// ج) دوال إصلاحات تقرير المراجعة الشاملة — الجزء الثاني (ملحق)
//    (يُدمج تلقائياً في نهاية index.js — لا يُستورد منفصلاً)
// ============================================================

/** إدخال سجل تدقيق محاسبي بنفس بنية AuditService في التطبيق */
function auditLog(groupId, action, details, performedBy, affectedIds = {}) {
  return db.collection(`accounting/${groupId}/auditLog`).add({
    action,
    details,
    performedBy: performedBy || "",
    performedByName: "Servexia Cloud",
    affectedIds,
    at: admin.firestore.FieldValue.serverTimestamp(),
    appVersion: "servexia-audit-1",
  });
}

/** التحقق من صلاحية موظف في مجموعة (نفس hasPermission في القواعد) */
async function hasPermission(gid, uid, permKey) {
  if (!gid || !uid) return false;
  const groupSnap = await db.doc(`groups/${gid}`).get();
  if (groupSnap.exists) {
    const g = groupSnap.data();
    if (Array.isArray(g.admins) && g.admins.includes(uid)) return true;
  }
  const permSnap = await db
      .doc(`employees_permissions/${gid}/items/${uid}`).get();
  return permSnap.exists && permSnap.data()[permKey] === true;
}

/** [H2] حدود باقة المالك: من مستند المستخدم مباشرة (تكتبها الدوال
 *  الخادمية عند الشراء/التجربة) — لا مصدر آخر. */
async function ownerLimits(gid) {
  const groupSnap = await db.doc(`groups/${gid}`).get();
  if (!groupSnap.exists) {
    throw new HttpsError("not-found", "المجموعة غير موجودة.");
  }
  const adminId = String(groupSnap.data().adminId || "");
  const userSnap = adminId ?
    await db.collection("users").doc(adminId).get() :
    null;
  const u = (userSnap && userSnap.exists ? userSnap.data() : null) || {};
  const expiredAt = u.expiredAt && typeof u.expiredAt.toDate === "function" ?
    u.expiredAt.toDate() :
    null;
  return {
    adminId,
    expiredAt,
    maxInventoryItems: Number(u.maxInventoryItems ?? 0),
    maxInvoicesPerMonth: Number(u.maxInvoicesPerMonth ?? 0),
    maxAssets: Number(u.maxAssets ?? 0),
    maxMembers: Number(u.maxMembers ?? 0),
    maxGroups: Number(u.maxGroups ?? 3),
  };
}

// ============================================================
// 10) createGroup — [C4 + H2] إنشاء المجموعة وكل جذور التهيئة خادمياً
//     كان الإنشاء من العميل: بلا فحص اشتراك ولا عدّ حدود، ويكتب جذوراً
//     صارت (بعد تقفيل القواعد) خادمية الحصر.
// ============================================================
exports.createGroup = onCall(appCheckOptions(), async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  logAppCheckPresence("createGroup", request);
  enforceRateLimit(`createGroup:${request.auth.uid}`, 5);
  const uid = request.auth.uid;

  const data = request.data || {};
  const name = String(data.name || "").trim();
  const adminName = String(data.adminName || "").trim() || "admin";
  const area = String(data.area || "").trim();
  const purpose = String(data.purpose || "").trim();
  const phone = String(data.phone || "").trim();
  const photoURL = String(data.photoURL || "").trim();
  const userGmail = String(data.userGmail || "").trim();
  const fcmToken = String(data.fcmToken || "").trim();
  const faceEmbedding = Array.isArray(data.faceEmbedding) ?
    data.faceEmbedding.filter((v) => typeof v === "number") :
    null;

  if (name.length < 1 || name.length > 60) {
    throw new HttpsError("invalid-argument", "اسم المجموعة مطلوب (1-60 حرفاً).");
  }
  if (purpose.length > 300) {
    throw new HttpsError("invalid-argument", "الغرض طويل جداً.");
  }
  const rawPermissions = (data.permissions && typeof data.permissions === "object") ?
    data.permissions : {};
  const allowedPerms = [
    "المخازن", "إضافة صنف مخزني", "الفواتير والمشتريات",
    "العملاء والموردين", "المتجر الإليكتروني", "الأصول والمعدات",
    "إضافة أصل أو معدة", "إضافة مهمة", "إنهاء المهام",
    "طلبات الانضمام", "الحضور والانصراف", "التقارير المالية",
    "إدخال القيود المحاسبية", "التسويات المحاسبية", "الإقفال والاستعادة",
  ];
  const permissions = {};
  for (const k of allowedPerms) {
    permissions[k] = rawPermissions[k] === true;
  }

  // [H2] اشتراك ساري إلزامي — لا إنشاء بعد انتهاء الصلاحية
  const userSnap = await db.collection("users").doc(uid).get();
  const u = userSnap.data() || {};
  const expiredAt = u.expiredAt && typeof u.expiredAt.toDate === "function" ?
    u.expiredAt.toDate() :
    null;
  if (!expiredAt) {
    throw new HttpsError(
        "failed-precondition",
        "لا يوجد اشتراك على حسابك — ابدأ التجربة المجانية أو اشترِ باقة أولاً.",
    );
  }
  if (expiredAt.getTime() <= Date.now()) {
    throw new HttpsError(
        "failed-precondition",
        "انتهت صلاحية اشتراكك — جدّده لإنشاء مجموعات جديدة.",
    );
  }

  // [H2] عدد المجموعات ضد حد الباقة
  const maxGroups = Number(u.maxGroups) > 0 ? Number(u.maxGroups) : 3;
  const countSnap = await db.collection("groups")
      .where("adminId", "==", uid).count().get();
  const currentGroups = countSnap.data().count;
  if (currentGroups >= maxGroups) {
    throw new HttpsError(
        "resource-exhausted",
        `وصلت إلى الحد الأقصى للمجموعات في باقتك (${maxGroups}) — قم بالترقية.`,
    );
  }

  // إنشاء المجموعة وكل جذور التهيئة دفعة واحدة
  const gid = db.collection("groups").doc().id;
  const now = admin.firestore.FieldValue.serverTimestamp();
  const willDeleteAt = admin.firestore.Timestamp.fromDate(
      new Date(Date.now() + 100 * 24 * 60 * 60 * 1000),
  );
  const batch = db.batch();

  batch.set(db.doc(`groups/${gid}`), {
    docId: gid,
    name,
    adminId: uid,
    admins: [uid],
    adminName,
    area,
    purpose,
    members: [uid],
    status: "active",
    createdAt: now,
    willDeleteAt,
  });

  batch.set(db.doc(`teams/${gid}`), {
    groupId: gid,
    admins: [uid],
    ...(fcmToken ? {adminToken: fcmToken} : {}),
  });

  const memberData = {
    name: adminName,
    id: uid,
    job: "مدير المجموعة",
    ...(phone ? {phone} : {}),
    joinedAt: admin.firestore.Timestamp.now(),
    confirm: true,
    photoURL,
    userGmail,
    ...(fcmToken ? {fcmTokens: [fcmToken]} : {}),
  };
  batch.set(db.doc(`teams/${gid}/members/${uid}`), memberData);

  // [C4] جذر الحضور يُنشأ مرة واحدة هنا — التطبيق لم يعد يكتبه أبداً
  batch.set(db.doc(`attendance/${gid}`), {groupId: gid});

  batch.set(db.doc(`employees_permissions/${gid}`), {groupId: gid});
  batch.set(db.doc(`employees_permissions/${gid}/items/${uid}`), {
    ...permissions,
    employeeId: uid,
    employeeName: adminName,
    updatedAt: now,
  });

  batch.set(db.doc(`inventory/${gid}`), {groupId: gid});
  batch.set(db.doc(`tasks/${gid}`), {groupId: gid});
  batch.set(db.doc(`customersSuppliers/${gid}`), {groupId: gid});
  batch.set(db.doc(`assets/${gid}`), {groupId: gid});

  batch.set(db.doc(`faceEmbedding/${gid}`), {
    lastFaceEmbeddingUpdate: now,
  });
  if (faceEmbedding && faceEmbedding.length > 0) {
    batch.set(db.doc(`faceEmbedding/${gid}/users/${uid}`), {
      faceEmbedding,
      updatedAt: now,
    });
  }

  await batch.commit();
  return {ok: true, groupId: gid};
});

// ============================================================
// 11) leaveGroup — [C2] مغادرة العضو للمجموعة خادمياً
//     كانت المحاولة تعدّل groups/members من العميل — ممنوعة في
//     القواعد للمشرف فقط — فكان زر المغادرة يفشل دائماً.
// ============================================================
exports.leaveGroup = onCall(appCheckOptions(), async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  logAppCheckPresence("leaveGroup", request);
  enforceRateLimit(`leave:${request.auth.uid}`, 5);
  const uid = request.auth.uid;
  const gid = String((request.data || {}).groupId || "").trim();
  if (!gid) {
    throw new HttpsError("invalid-argument", "معرف المجموعة مطلوب.");
  }

  const groupSnap = await db.doc(`groups/${gid}`).get();
  if (!groupSnap.exists) {
    throw new HttpsError("not-found", "المجموعة غير موجودة.");
  }
  const group = groupSnap.data();
  const memberSnap = await db.doc(`teams/${gid}/members/${uid}`).get();
  const inMembers = Array.isArray(group.members) &&
    group.members.includes(uid);
  const inAdmins = Array.isArray(group.admins) && group.admins.includes(uid);
  if (!inMembers && !inAdmins && !memberSnap.exists) {
    throw new HttpsError(
        "permission-denied",
        "لست عضواً في هذه المجموعة.",
    );
  }

  // [C2] المشرف الوحيد لا يستطيع المغادرة — الإدارة أو الحذف
  if (inAdmins && group.admins.length <= 1) {
    throw new HttpsError(
        "failed-precondition",
        "أنت المشرف الوحيد — انقل الإدارة لعضو آخر أو احذف المجموعة.",
    );
  }

  const batch = db.batch();
  if (inAdmins) {
    batch.update(db.doc(`groups/${gid}`), {
      admins: admin.firestore.FieldValue.arrayRemove(uid),
    });
  }
  if (inMembers) {
    batch.update(db.doc(`groups/${gid}`), {
      members: admin.firestore.FieldValue.arrayRemove(uid),
    });
  }
  if (memberSnap.exists) {
    batch.delete(db.doc(`teams/${gid}/members/${uid}`));
  }
  const teamSnap = await db.doc(`teams/${gid}`).get();
  if (teamSnap.exists && Array.isArray(teamSnap.data().admins) &&
      teamSnap.data().admins.includes(uid)) {
    batch.update(db.doc(`teams/${gid}`), {
      admins: admin.firestore.FieldValue.arrayRemove(uid),
    });
  }
  batch.delete(db.doc(`employees_permissions/${gid}/items/${uid}`));
  batch.delete(db.doc(`faceEmbedding/${gid}/users/${uid}`));
  batch.delete(db.doc(`faceConsent/${gid}/users/${uid}`));
  await batch.commit();

  // [M7] ملفات العضو في Storage تُحذف خادمياً (قواعد Storage تسمح
  // لصاحب الملف فقط — العضو يغادر فلا يمكنه حذف صور وجهه لاحقاً)
  await deleteStoragePrefix(`users/${gid}/${uid}`);

  await auditLog(
      gid,
      "member_left_group",
      `مغادرة العضو ${uid} المجموعة "${group.name || gid}" ` +
      "(حذف العضوية والصلاحيات وبصمة الوجه وصورة العضو من التخزين).",
      uid,
  );
  return {ok: true};
});

// ============================================================
// 12) removeMember — [M7] إزالة عضو بواسطة المشرف + حذف صورته
//     كانت الدعوة من العميل تفشل عند حذف صورة العضو المُزال من
//     Storage (القاعدة تسمح لصاحب الملف فقط).
// ============================================================
exports.removeMember = onCall(appCheckOptions(), async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  logAppCheckPresence("removeMember", request);
  enforceRateLimit(`removeMember:${request.auth.uid}`, 10);
  const callerUid = request.auth.uid;
  const data = request.data || {};
  const gid = String(data.groupId || "").trim();
  const memberId = String(data.memberId || "").trim();
  if (!gid || !memberId) {
    throw new HttpsError("invalid-argument", "معرفا المجموعة والعضو مطلوبان.");
  }

  const groupSnap = await db.doc(`groups/${gid}`).get();
  if (!groupSnap.exists) {
    throw new HttpsError("not-found", "المجموعة غير موجودة.");
  }
  const group = groupSnap.data();
  const callerIsAdmin = Array.isArray(group.admins) &&
    group.admins.includes(callerUid);
  if (!callerIsAdmin && !(await isPlatformAdminUid(callerUid,
      request.auth.token))) {
    throw new HttpsError(
        "permission-denied",
        "إزالة الأعضاء لمشرف المجموعة فقط.",
    );
  }
  if (memberId === String(group.adminId || "")) {
    throw new HttpsError(
        "failed-precondition",
        "لا يمكن إزالة مالك المجموعة.",
    );
  }
  const memberSnap = await db.doc(`teams/${gid}/members/${memberId}`).get();
  if (!memberSnap.exists && !(
    Array.isArray(group.members) && group.members.includes(memberId)
  )) {
    throw new HttpsError("not-found", "العضو غير موجود في المجموعة.");
  }
  if (Array.isArray(group.admins) && group.admins.includes(memberId) &&
      group.admins.length <= 1) {
    throw new HttpsError(
        "failed-precondition",
        "لا يمكن إزالة المشرف الوحيد للمجموعة.",
    );
  }

  const memberName = String((memberSnap.data() || {}).name || memberId);
  const batch = db.batch();
  if (Array.isArray(group.admins) && group.admins.includes(memberId)) {
    batch.update(db.doc(`groups/${gid}`), {
      admins: admin.firestore.FieldValue.arrayRemove(memberId),
    });
  }
  if (Array.isArray(group.members) && group.members.includes(memberId)) {
    batch.update(db.doc(`groups/${gid}`), {
      members: admin.firestore.FieldValue.arrayRemove(memberId),
    });
  }
  if (memberSnap.exists) {
    batch.delete(db.doc(`teams/${gid}/members/${memberId}`));
  }
  const teamSnap = await db.doc(`teams/${gid}`).get();
  if (teamSnap.exists && Array.isArray(teamSnap.data().admins) &&
      teamSnap.data().admins.includes(memberId)) {
    batch.update(db.doc(`teams/${gid}`), {
      admins: admin.firestore.FieldValue.arrayRemove(memberId),
    });
  }
  batch.delete(db.doc(`employees_permissions/${gid}/items/${memberId}`));
  batch.delete(db.doc(`faceEmbedding/${gid}/users/${memberId}`));
  batch.delete(db.doc(`faceConsent/${gid}/users/${memberId}`));
  await batch.commit();

  // [M7] صورة العضو المُزال تُحذف من السيرفر بصلاحيات Admin
  await deleteStoragePrefix(`users/${gid}/${memberId}`);

  await auditLog(
      gid,
      "member_removed",
      `إزالة العضو "${memberName}" (${memberId}) من المجموعة ` +
      `"${group.name || gid}" وحذف صورته وبصمة وجهه من التخزين.`,
      callerUid,
  );
  return {ok: true};
});

/** [M7/M8] حذف كل الملفات تحت بادئة في Storage (يبتلع الغياب) */
async function deleteStoragePrefix(prefix) {
  try {
    const bucket = admin.storage().bucket();
    await bucket.deleteFiles({prefix, force: true});
  } catch (error) {
    logger.warn("deleteStoragePrefix skipped", {
      prefix,
      code: error.code || "unknown",
    });
  }
}

// ============================================================
// 13) deleteGroup — [C3 + M8] الحذف المتسلسل للمجموعة خادمياً
//     كانت الباتش من العميل تفشل: حذف حركات المخزون ممنوع، ومسار
//     tasks/.../works بلا قاعدة أصلاً — وكان حذف "مجلد" Storage
//     يترك كل الملفات داخله يتيمة.
// ============================================================
exports.deleteGroup = onCall(
    appCheckOptions({timeoutSeconds: 540, memory: "1GiB"}),
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
      }
      logAppCheckPresence("deleteGroup", request);
      enforceRateLimit(`deleteGroup:${request.auth.uid}`, 2);
      const uid = request.auth.uid;
      const gid = String((request.data || {}).groupId || "").trim();
      if (!gid) {
        throw new HttpsError("invalid-argument", "معرف المجموعة مطلوب.");
      }

      const groupSnap = await db.doc(`groups/${gid}`).get();
      if (!groupSnap.exists) {
        throw new HttpsError("not-found", "المجموعة غير موجودة.");
      }
      const group = groupSnap.data();
      const callerIsAdmin = Array.isArray(group.admins) &&
        group.admins.includes(uid);
      if (!callerIsAdmin && !(await isPlatformAdminUid(uid,
          request.auth.token))) {
        throw new HttpsError(
            "permission-denied",
            "حذف المجموعة لمالكها فقط.",
        );
      }

      // [C3] الحذف المتسلسل بصلاحيات Admin — يشمل كل المجموعات الفرعية
      const roots = [
        "groups", "teams", "tasks", "assets", "inventory",
        "attendance", "invoices", "customersSuppliers",
        "employees_permissions", "faceEmbedding", "faceConsent",
        "store_orders", "stores", "storeDevices", "accounting", "store_products",
      ];
      for (const col of roots) {
        await db.recursiveDelete(db.doc(`${col}/${gid}`));
      }

      // دعوات الويب المرتبطة (تُحذف بالاستعلام لأن مفتاحها كود الدعوة)
      const invitesSnap = await db.collection("webInvites")
          .where("groupId", "==", gid).get();
      for (const d of invitesSnap.docs) {
        await d.ref.delete();
      }

      // [M8] ملفات Storage الخاصة بالمجموعة تُمسح كاملة (كانت تبقى
      // يتيمة: حذف مرجع مجلد لا يحذف محتواه)
      await deleteStoragePrefix(`users/${gid}/`);
      await deleteStoragePrefix(`stores/${gid}/`);
      await deleteStoragePrefix(`accountingBackups/${gid}/`);

      logger.info("Group deleted", {gid, by: uid});
      return {ok: true};
    },
);

// ============================================================
// 14) recordAttendance — [C4 + H3 + H4] تسجيل الحضور/الانصراف
//     خادمياً: هوية المتصل ملزمة (لا تزوير لزميل)، وقت السيرفر،
//     إعادة حساب بصمة الوجه على السيرفر، ونطاق جغرافي اختياري.
// ============================================================
const ATTENDANCE_FACE_THRESHOLD = 0.8;
const BUSINESS_TIMEZONE = process.env.BUSINESS_TIMEZONE || "Africa/Cairo";

/** تشابه جيب التمام بين متجهين رقميين (نفس دالة التطبيق) */
function cosineSimilarity(v1, v2) {
  if (!Array.isArray(v1) || !Array.isArray(v2) ||
      v1.length === 0 || v1.length !== v2.length) {
    return 0;
  }
  let dot = 0;
  let n1 = 0;
  let n2 = 0;
  for (let i = 0; i < v1.length; i++) {
    const a = Number(v1[i]) || 0;
    const b = Number(v2[i]) || 0;
    dot += a * b;
    n1 += a * a;
    n2 += b * b;
  }
  const denom = Math.sqrt(n1) * Math.sqrt(n2);
  return denom > 0 ? dot / denom : 0;
}

/** مسافة هافرسين بالأمتار بين نقطتين */
function haversineMeters(lat1, lng1, lat2, lng2) {
  const toRad = (d) => (d * Math.PI) / 180;
  const R = 6371000;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a = Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

/** مفتاح اليوم (YYYY-MM-DD) بتوقيت العمل التجاري */
function businessDateKey(now) {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: BUSINESS_TIMEZONE,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(now);
}

exports.recordAttendance = onCall(appCheckOptions(), async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  logAppCheckPresence("recordAttendance", request);
  enforceRateLimit(`attendance:${request.auth.uid}`, 20);
  const uid = request.auth.uid;
  const data = request.data || {};
  const gid = String(data.groupId || "").trim();
  const type = String(data.type || "").trim();
  const lat = Number(data.lat);
  const lng = Number(data.lng);
  const liveEmbedding = Array.isArray(data.faceEmbedding) ?
    data.faceEmbedding.map(Number) : null;
  const locationName = String(data.locationName || "").slice(0, 200);

  if (!gid || (type !== "checkIn" && type !== "checkOut")) {
    throw new HttpsError("invalid-argument",
        "groupId و type (checkIn/checkOut) مطلوبان.");
  }
  if (!Number.isFinite(lat) || !Number.isFinite(lng) ||
      Math.abs(lat) > 90 || Math.abs(lng) > 180) {
    throw new HttpsError("invalid-argument", "موقع غير صالح.");
  }

  // [H3] العضوية المعتمدة إلزامية
  if (!(await isGroupMember(gid, uid))) {
    throw new HttpsError("permission-denied",
        "لست عضواً معتمداً في هذه المجموعة.");
  }

  const memberSnap = await db.doc(`teams/${gid}/members/${uid}`).get();
  const memberName = String((memberSnap.data() || {}).name || "عضو");
  const memberPhoto = String((memberSnap.data() || {}).photoURL || "");

  // [H4] التحقق من بصمة الوجه على السيرفر — لا يُعتمد فحص الجهاز
  const faceSnap = await db.doc(`faceEmbedding/${gid}/users/${uid}`).get();
  const storedEmbedding =
    (faceSnap.exists && Array.isArray(faceSnap.data().faceEmbedding)) ?
      faceSnap.data().faceEmbedding :
      null;
  if (!storedEmbedding || !liveEmbedding) {
    throw new HttpsError("failed-precondition",
        "سجّل بصمة الوجه أولاً من شاشة الحضور.");
  }
  const similarity = cosineSimilarity(liveEmbedding, storedEmbedding);
  if (similarity < ATTENDANCE_FACE_THRESHOLD) {
    throw new HttpsError("permission-denied",
        `وجه غير مطابق (تشابه ${(similarity * 100).toFixed(1)}%).`);
  }

  // [H4] النطاق الجغرافي المضبوط في جذر attendance (اختياري):
  // geofenceLat/geofenceLng/geofenceRadiusMeters يضبطها المشرف من
  // Firebase Console — عند ضبطها يُرفض التسجيل من خارج النطاق.
  const rootSnap = await db.doc(`attendance/${gid}`).get();
  const root = rootSnap.data() || {};
  const gfLat = Number(root.geofenceLat);
  const gfLng = Number(root.geofenceLng);
  const gfRadius = Number(root.geofenceRadiusMeters);
  let distanceM = null;
  if (Number.isFinite(gfLat) && Number.isFinite(gfLng) &&
      Number.isFinite(gfRadius) && gfRadius > 0) {
    distanceM = Math.round(
        haversineMeters(lat, lng, gfLat, gfLng));
    if (distanceM > gfRadius) {
      throw new HttpsError(
          "out-of-range",
          `أنت خارج نطاق العمل المسموح (${distanceM} م من المقر — الحد ${gfRadius} م).`,
      );
    }
  }

  const now = new Date();
  const dateKey = businessDateKey(now);
  const docId = `${uid}_${dateKey}`;
  const recordRef = db.doc(`attendance/${gid}/records/${docId}`);

  // [H3] وقت السيرفر هو المرجع الوحيد — لا طوابع زمنية من العميل
  if (type === "checkIn") {
    const record = {
      memberId: uid,
      name: memberName,
      photoURL: memberPhoto,
      dateKey,
      date: admin.firestore.Timestamp.fromDate(now),
      checkInTime: admin.firestore.Timestamp.fromDate(now),
      checkInLat: lat,
      checkInLng: lng,
      locationIn: locationName,
      faceSimilarity: Math.round(similarity * 1000) / 1000,
      verifiedBy: "server",
      // [إصلاح مسح السجلات المنتهية] السجلات الجديدة تحمل تاريخ
      // انتهاء صريحاً (بعد 90 يوماً) ليعمل التنظيف المستقبلي عليها
      // مباشرة — السجلات القديمة تُنظّف عبر dateKey/date في
      // adminCleanupExpiredData.
      expiredAt: admin.firestore.Timestamp.fromMillis(
          now.getTime() + 90 * 24 * 60 * 60 * 1000),
    };
    // create() يفشل لو السجل موجود، فلا يُمسح وقت الانصراف
    try {
      await recordRef.create(record);
    } catch (error) {
      if (error.code === 6) {
        throw new HttpsError("already-exists", "تم تسجيل الحضور اليوم بالفعل.");
      }
      throw error;
    }
    await auditLog(
        gid,
        "attendance_recorded",
        `تسجيل حضور "${memberName}" (${uid}) يوم ${dateKey} — ` +
        `وقت السيرفر ${now.toISOString()}، تشابه الوجه ` +
        `${(similarity * 100).toFixed(1)}%` +
        `${distanceM != null ? `، داخل النطاق (${distanceM} م)` : ""}.`,
        uid,
    );
    return {ok: true, type: "checkIn", record};
  }

  // checkOut
  let snap = await recordRef.get();
  let targetRef = recordRef;
  if (!snap.exists) {
    // توافق مع سجلات اليوم المكتوبة قبل هذا الإصدار (المعرف القديم)
    const legacyRef = db.doc(
        `attendance/${gid}/records/${uid}_${dateKey}T00:00:00.000`);
    const legacySnap = await legacyRef.get();
    if (legacySnap.exists) {
      snap = legacySnap;
      targetRef = legacyRef;
    }
  }
  if (!snap.exists) {
    throw new HttpsError("failed-precondition",
        "لم يتم تسجيل الدخول بعد.");
  }
  const existing = snap.data();
  if (existing.checkOutTime) {
    throw new HttpsError("failed-precondition",
        "تم تسجيل الخروج بالفعل.");
  }
  const checkInAt = existing.checkInTime &&
    typeof existing.checkInTime.toDate === "function" ?
    existing.checkInTime.toDate() :
    now;
  const durationMs = now.getTime() - checkInAt.getTime();
  const hours = Math.floor(durationMs / 3600000);
  const minutes = Math.floor((durationMs % 3600000) / 60000);
  const workDuration = `${hours} ساعة و ${minutes} دقيقة`;

  const update = {
    checkOutTime: admin.firestore.Timestamp.fromDate(now),
    checkOutLat: lat,
    checkOutLng: lng,
    locationOut: locationName,
    workDuration,
    checkOutFaceSimilarity: Math.round(similarity * 1000) / 1000,
    // [إصلاح مسح السجلات المنتهية] تثبيت/تحديث تاريخ الانتهاء عند
    // الانصراف أيضاً (سجلات اليوم القديمة الشكل قد تفتقده).
    expiredAt: admin.firestore.Timestamp.fromMillis(
        now.getTime() + 90 * 24 * 60 * 60 * 1000),
  };
  await targetRef.update(update);
  await auditLog(
      gid,
      "attendance_recorded",
      `تسجيل انصراف "${memberName}" (${uid}) يوم ${dateKey} — ` +
      `مدة العمل ${workDuration} بتوقيت السيرفر.`,
      uid,
  );
  return {
    ok: true,
    type: "checkOut",
    record: {...existing, ...update, dateKey},
  };
});

// ============================================================
// 15) placeStoreOrder — [C1 + M2 + M5] إنشاء طلبات المتجر خادمياً
//     القواعد أغلقت الإنشاء من العميل نهائياً (كان يفشل أصلاً عند
//     كتابة مستند الجذر بلا قاعدة) — هذه الدالة مسار الإنشاء الوحيد:
//     كميات صحيحة، تسعير رسمي، paymentStatus=pending دائماً، ورقم
//     طلب من عدادٍ خادمي لا يمكن قفزه.
// ============================================================
exports.placeStoreOrder = onCall(
    appCheckOptions({timeoutSeconds: 60}),
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated",
            "يرجى تسجيل الدخول لإتمام الطلب.");
      }
      logAppCheckPresence("placeStoreOrder", request);
      enforceRateLimit(`order:${request.auth.uid}`, 5);
      const uid = request.auth.uid;
      const data = request.data || {};
      const gid = String(data.groupId || "").trim();
      if (!gid) {
        throw new HttpsError("invalid-argument", "معرف المتجر مطلوب.");
      }

      const rawItems = Array.isArray(data.items) ? data.items : [];
      if (rawItems.length === 0 || rawItems.length > 100) {
        throw new HttpsError("invalid-argument",
            "السلة فارغة أو أكبر من الحد المسموح.");
      }
      const paymentMethodRaw = String(data.paymentMethod || "cashOnDelivery");
      const paymentMethod = ["cashOnDelivery", "bankTransfer", "fawry", "card"]
          .includes(paymentMethodRaw) ? paymentMethodRaw : "cashOnDelivery";

      const storeSnap = await db.doc(`stores/${gid}`).get();
      if (!storeSnap.exists || storeSnap.data().isActive === false) {
        throw new HttpsError("failed-precondition",
            "المتجر غير متاح حالياً.");
      }
      const storeData = storeSnap.data() || {};
      const shippingFee = Math.max(0,
          Math.min(100000, Number(storeData.shippingFee) || 0));

      // قراءة المنتجات الرسمية (سعر المخزون هو المرجع — لا أسعار عميل)
      const productIds = [...new Set(rawItems.map((it) =>
        String((it && it.productId) || "").trim()).filter(Boolean))];
      const productData = new Map();
      for (const pid of productIds) {
        const pSnap = await db.doc(`inventory/${gid}/items/${pid}`).get();
        if (!pSnap.exists) {
          throw new HttpsError("invalid-argument",
              `منتج غير موجود: ${pid}`);
        }
        const p = pSnap.data() || {};
        if (p.deleted === true || p.isInStore !== true) {
          throw new HttpsError("invalid-argument",
              `المنتج "${p.name || pid}" غير متاح في المتجر.`);
        }
        productData.set(pid, p);
      }

      // بنود الطلب بتسعير رسمي
      const items = [];
      let subtotal = 0;
      for (const raw of rawItems) {
        const pid = String((raw && raw.productId) || "").trim();
        const quantity = Number(raw && raw.quantity);
        if (!pid || !Number.isInteger(quantity) ||
            quantity < 1 || quantity > 9999) {
          throw new HttpsError("invalid-argument",
              "كمية غير صالحة — أعد المحاولة بسلة صحيحة.");
        }
        const p = productData.get(pid);
        const price = Math.max(0,
            Number(p.storePrice ?? p.price) || 0);
        const lineTotal = Math.round(price * quantity * 100) / 100;
        subtotal += lineTotal;
        items.push({
          productId: pid,
          inventoryItemId: pid,
          name: String(p.name || pid),
          image: Array.isArray(p.imagesList) && p.imagesList.length > 0 ?
            p.imagesList[0] : null,
          price,
          quantity,
          total: lineTotal,
          selectedColor: raw.selectedColor || null,
          selectedSize: raw.selectedSize || null,
          selectedAttributes:
            (raw.selectedAttributes && typeof raw.selectedAttributes === "object") ?
              raw.selectedAttributes : null,
        });
      }
      // فحص المخزون على مجموع كل سطور المنتج الواحد
      const requested = new Map();
      for (const it of items) {
        requested.set(it.productId, (requested.get(it.productId) || 0) + it.quantity);
      }
      for (const [pid, qty] of requested) {
        const p = productData.get(pid);
        const available = Number(p.quantity) || 0;
        if (qty > available) {
          throw new HttpsError("failed-precondition",
              `الكمية المطلوبة من "${p.name || pid}" أكبر من المتاح (${available}).`);
        }
      }
      subtotal = Math.round(subtotal * 100) / 100;
      const total = Math.round((subtotal + shippingFee) * 100) / 100;

      const customerInfo = (data.customerInfo && typeof data.customerInfo === "object") ?
        data.customerInfo : {};
      const shippingAddress =
        (data.shippingAddress && typeof data.shippingAddress === "object") ?
          data.shippingAddress : {};
      const cleanAddress = {};
      for (const k of ["governorate", "city", "area", "street",
        "building", "floor", "apartment", "landmark", "notes"]) {
        if (shippingAddress[k] !== undefined && shippingAddress[k] !== null) {
          cleanAddress[k] = String(shippingAddress[k]).slice(0, 200);
        }
      }
      if (!cleanAddress.governorate || !cleanAddress.city ||
          !cleanAddress.area || !cleanAddress.street) {
        throw new HttpsError("invalid-argument",
            "بيانات عنوان الشحن غير مكتملة.");
      }
      const name = String(customerInfo.name || "").trim();
      const phone = String(customerInfo.phone || "").trim();
      if (name.length < 2 || phone.length < 5) {
        throw new HttpsError("invalid-argument",
            "الاسم ورقم الهاتف مطلوبان.");
      }

      const orderId = crypto.randomUUID();
      const orderRef = db.doc(`store_orders/${gid}/items/${orderId}`);
      const counterRef = db.doc(`counters/${gid}`);

      // [M5] رقم الطلب من عداد خادمي داخل معاملة واحدة
      const orderNumber = await db.runTransaction(async (tx) => {
        const counterSnap = await tx.get(counterRef);
        const current = counterSnap.exists ?
          Number(counterSnap.data().count) || 0 :
          0;
        const next = current + 1;
        tx.set(counterRef, {count: next});
        tx.set(orderRef, {
          storeId: gid,
          customerId: uid,
          orderNumber: `#${String(next).padStart(4, "0")}`,
          items,
          customerInfo: {
            name: name.slice(0, 100),
            phone: phone.slice(0, 30),
            email: customerInfo.email ?
              String(customerInfo.email).slice(0, 120) : null,
            whatsapp: customerInfo.whatsapp ?
              String(customerInfo.whatsapp).slice(0, 30) : null,
          },
          shippingAddress: cleanAddress,
          status: "pending",
          paymentMethod,
          // [M2] paymentStatus لا يأتي من العميل أبداً
          paymentStatus: "pending",
          subtotal,
          shippingFee,
          discount: 0,
          couponCode: null,
          total,
          notes: data.notes ? String(data.notes).slice(0, 500) : null,
          linkedInvoiceId: "",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          statusHistory: [{
            status: "pending",
            note: "تم إنشاء الطلب",
            timestamp: admin.firestore.Timestamp.now(),
          }],
          erpStatus: "pending",
          erpLastError: "",
        });
        return `#${String(next).padStart(4, "0")}`;
      });

      return {ok: true, orderId, orderNumber, subtotal, shippingFee, total};
    },
);

// ============================================================
// 16) restoreAccountingBackup — [H8] استعادة النسخة خادمياً موثقة
//     (أُزيلت الكتابة الواسعة على القيود من قواعد العميل)
// ============================================================
exports.restoreAccountingBackup = onCall(
    appCheckOptions({timeoutSeconds: 540, memory: "1GiB"}),
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
      }
      logAppCheckPresence("restoreAccountingBackup", request);
      const uid = request.auth.uid;
      const data = request.data || {};
      const gid = String(data.groupId || "").trim();
      const backupId = String(data.backupId || "").trim();
      const restoredByName = String(data.restoredByName || "").slice(0, 80);
      if (!gid || !backupId) {
        throw new HttpsError("invalid-argument",
            "معرفا المجموعة والنسخة مطلوبان.");
      }

      // صلاحية "الإقفال والاستعادة" (أو مشرف) — نفس شرط الشاشة سابقاً
      const groupSnap = await db.doc(`groups/${gid}`).get();
      const isAdmin = groupSnap.exists && Array.isArray(groupSnap.data().admins) &&
        groupSnap.data().admins.includes(uid);
      if (!isAdmin &&
          !(await hasPermission(gid, uid, "الإقفال والاستعادة"))) {
        throw new HttpsError("permission-denied",
            "الاستعادة تتطلب صلاحية الإقفال والاستعادة.");
      }

      const backupSnap = await db.doc(
          `accounting/${gid}/backups/${backupId}`).get();
      if (!backupSnap.exists) {
        throw new HttpsError("not-found", "النسخة الاحتياطية غير موجودة.");
      }
      const backupData = (backupSnap.data() || {}).data || {};
      const accounts = (backupData.accounts || [])
          .filter((a) => a && typeof a === "object");
      const entries = (backupData.entries || [])
          .filter((e) => e && typeof e === "object");
      const rootData = backupData.root || {};

      // (0) نسخة أمان تلقائية للوضع الحالي قبل الاستعادة
      // لا استعادة بدون نسخة أمان: Firestore أولاً، ولو المستند أكبر من
      // الحد (1MB) تُحفظ ملف JSON في Storage، ولو فشل الاثنان تتوقف العملية.
      let safetyBackupId = null;
      try {
        const accountsSnap = await db.collection(
            `accounting/${gid}/accounts`).get();
        const entriesSnap = await db.collection(
            `accounting/${gid}/journalEntries`).get();
        const rootSnap = await db.doc(`accounting/${gid}`).get();
        const safetyData = {
          accounts: accountsSnap.docs.map((d) =>
            ({id: d.id, ...d.data()})),
          entries: entriesSnap.docs.map((d) =>
            ({id: d.id, ...d.data()})),
          root: rootSnap.exists ? rootSnap.data() : {},
        };
        const safetyRef = db.collection(
            `accounting/${gid}/backups`).doc();
        try {
          await safetyRef.set({
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
            createdByName: "نسخة أمان تلقائية قبل الاستعادة (خادمية)",
            data: safetyData,
          });
          safetyBackupId = safetyRef.id;
        } catch (_) {
          const path = `accountingBackups/${gid}/safety_${safetyRef.id}.json`;
          await admin.storage().bucket().file(path).save(
              JSON.stringify(safetyData), {contentType: "application/json"});
          safetyBackupId = path;
        }
      } catch (error) {
        logger.error("safety backup failed", {gid, code: error.code || "unknown"});
        throw new HttpsError("aborted",
            "تعذر حفظ نسخة الأمان، فلم تتم الاستعادة ولم تتغير البيانات.");
      }

      const backupAccountCodes = new Set(accounts.map((a) =>
        String(a.code || "")).filter(Boolean));
      const currentAccounts = await db.collection(
          `accounting/${gid}/accounts`).get();
      let deactivatedAccounts = 0;
      for (const d of currentAccounts.docs) {
        if (!backupAccountCodes.has(d.id)) {
          await d.ref.update({
            isActive: false,
            deactivatedByRestore: true,
            restoredFromBackupId: backupId,
          });
          deactivatedAccounts++;
        }
      }
      for (const account of accounts) {
        const code = String(account.code || "");
        if (!code) continue;
        const accountData = {...account};
        delete accountData.id;
        await db.doc(`accounting/${gid}/accounts/${code}`).set(accountData);
      }

      // (2) القيود: عكس كل قيد أحدث من النسخة (موثق) ثم استعادة قيودها
      const currentEntries = await db.collection(
          `accounting/${gid}/journalEntries`).get();
      const backupEntryIds = new Set(entries.map((e) =>
        String(e.id || "")).filter(Boolean));
      const postBackupEntries = [];
      let currentMaxNumber = Number(rootData.lastEntryNumber) || 0;
      currentEntries.forEach((d) => {
        const num = Number((d.data() || {}).entryNumber) || 0;
        if (num > currentMaxNumber) currentMaxNumber = num;
        if (backupEntryIds.has(d.id)) return;
        if ((d.data() || {}).restoreReversal === true) return;
        if ((d.data() || {}).isVoided === true) return;
        postBackupEntries.push(d);
      });

      const now = admin.firestore.Timestamp.now();
      let nextNumber = currentMaxNumber;
      let reversedEntries = 0;
      for (const d of postBackupEntries) {
        const original = d.data();
        const lines = (original.lines || [])
            .filter((l) => l && typeof l === "object");
        const reversalLines = lines.map((l) => ({
          code: String(l.code || ""),
          name: String(l.name || ""),
          debit: Number(l.credit) || 0,
          credit: Number(l.debit) || 0,
        })).filter((l) => l.debit > 0 || l.credit > 0);
        if (reversalLines.length === 0) continue;
        const total = reversalLines.reduce(
            (s, l) => s + (Number(l.debit) || 0), 0);
        await db.doc(
            `accounting/${gid}/journalEntries/reversal_${d.id}`).set({
          entryNumber: ++nextNumber,
          reference: String(original.reference || ""),
          date: String(original.date || ""),
          description: `عكس قيد بعد الاستعادة — ${original.description || d.id}`,
          source: "restore",
          isAutoEntry: true,
          lines: reversalLines,
          totalDebit: total,
          totalCredit: total,
          createdAt: now,
          createdByName: restoredByName || "استعادة خادمية",
          reversalOf: d.id,
          restoreReversal: true,
          restoreReversalReason: `استعادة النسخة ${backupId}`,
        });
        reversedEntries++;
      }

      for (const entry of entries) {
        const id = String(entry.id || "");
        const entryData = {...entry};
        delete entryData.id;
        const ref = id ?
          db.doc(`accounting/${gid}/journalEntries/${id}`) :
          db.collection(`accounting/${gid}/journalEntries`).doc();
        await ref.set(entryData);
      }

      // (3) الجذر: بيانات النسخة + استمرار الترقيم من الأعلى
      await db.doc(`accounting/${gid}`).set({
        ...rootData,
        lastEntryNumber: nextNumber,
        restoredAt: admin.firestore.FieldValue.serverTimestamp(),
        restoredFromBackupId: backupId,
      });

      // (4) إعادة بناء المجاميع الشهرية كلها لهذه المجموعة من القيود
      const rebuilt = await db.collection(
          `accounting/${gid}/journalEntries`).get();
      const monthsMap = new Map();
      rebuilt.forEach((d) => {
        const dateStr = String((d.data() || {}).date || "");
        if (dateStr.length < 7) return;
        const ym = dateStr.slice(0, 7).replace("-", "");
        if (!monthsMap.has(ym)) monthsMap.set(ym, {});
        const totals = monthsMap.get(ym);
        for (const l of ((d.data() || {}).lines || [])) {
          const code = String((l && l.code) || "");
          if (!code || code.includes(".")) continue;
          const debit = Number(l.debit) || 0;
          const credit = Number(l.credit) || 0;
          if (!(debit > 0) && !(credit > 0)) continue;
          if (!totals[code]) totals[code] = {debit: 0, credit: 0};
          totals[code].debit = round2(totals[code].debit + debit);
          totals[code].credit = round2(totals[code].credit + credit);
        }
      });
      const monthWrites = [];
      monthsMap.forEach((totals, ym) => {
        monthWrites.push(db.doc(
            `accounting/${gid}/monthlyTotals/${ym}`).set({
          totals,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        }));
      });
      monthWrites.push(db.doc(`accounting/${gid}/monthlyTotals/_meta`).set({
        built: true,
        builtAt: admin.firestore.FieldValue.serverTimestamp(),
        sourceEntries: rebuilt.size,
      }));
      await Promise.all(monthWrites);

      // (5) توثيق إلزامي في سجل التدقيق
      await auditLog(
          gid,
          "backup_restored",
          `استعادة النسخة الاحتياطية ${backupId} (خادمية) — ` +
          `حسابات: ${accounts.length}، تعطيل أحدث: ${deactivatedAccounts}، ` +
          `قيود مستعادة: ${entries.length}، عكس أحدث: ${reversedEntries}` +
          `${safetyBackupId ?
            ` — نسخة أمان تلقائية: ${safetyBackupId}` :
            " (تعذرت نسخة الأمان!)"}` +
          `${restoredByName ? ` — بواسطة: ${restoredByName}` : ""}`,
          uid,
          {backup: backupId,
            ...(safetyBackupId ? {safetyBackup: safetyBackupId} : {})},
      );

      return {
        ok: true,
        restoredAccounts: accounts.length,
        deactivatedAccounts,
        restoredEntries: entries.length,
        reversedEntries,
        safetyBackupId,
      };
    },
);

// ============================================================
// 17) validateJournalEntry — [H7] مشغّل إنشاء القيود: القاعدة تقارن
//     الإجماليين المعلنين فقط؛ هذه الدالة تتحقق أن مجموع السطور
//     نفسها يطابقهما — أي قيد متلاعب به يُبطل فوراً بقيد عكسي موثق.
// ============================================================
exports.validateJournalEntry = onDocumentCreated(
    "accounting/{groupId}/journalEntries/{entryId}",
    async (event) => {
      const gid = event.params.groupId;
      const entryId = event.params.entryId;
      const data = (event.data && event.data.data()) || null;
      if (!data) return;
      if (data.isVoided === true) return;

      const lines = Array.isArray(data.lines) ? data.lines : [];
      const declaredDebit = Number(data.totalDebit) || 0;
      const declaredCredit = Number(data.totalCredit) || 0;
      const sumDebit = lines.reduce(
          (s, l) => s + (Number(l && l.debit) || 0), 0);
      const sumCredit = lines.reduce(
          (s, l) => s + (Number(l && l.credit) || 0), 0);
      const eps = 0.005;
      const valid = lines.length >= 2 &&
        Math.abs(sumDebit - declaredDebit) < eps &&
        Math.abs(sumCredit - declaredCredit) < eps &&
        Math.abs(declaredDebit - declaredCredit) < eps &&
        declaredDebit > 0;
      if (valid) return;

      // إبطال موثق بقيد عكسي (نفس سياسة voidEntry في التطبيق)
      // القيد غير المتوازن يُعزل ولا يُولَّد له قيد عكسي (العكسي كان غير
      // متوازن هو الآخر فيُطلق الدالة من جديد بلا نهاية).
      const batch = db.batch();
      batch.set(db.doc(`accounting/${gid}/quarantinedEntries/${entryId}`), {
        ...data,
        quarantinedAt: admin.firestore.FieldValue.serverTimestamp(),
        quarantineReason: "مجموع السطور لا يطابق الإجماليات المعلنة",
      });
      batch.delete(db.doc(`accounting/${gid}/journalEntries/${entryId}`));
      await batch.commit();

      await auditLog(
          gid,
          "entry_quarantined",
          `عزل القيد ${entryId}: totalDebit=${declaredDebit}، ` +
          `مجموع سطور المدين=${sumDebit.toFixed(2)}، totalCredit=${declaredCredit}، ` +
          `مجموع سطور الدائن=${sumCredit.toFixed(2)}.`,
          "system",
          {entry: entryId},
      );
    },
);

// ============================================================
// 18) فرض حدود الباقة عند الإنشاء — [H2] خادمياً
//     القراءة الوحيدة لكل مشغّل: مستند مالك المجموعة + عدّ واحد.
//     أي إنشاء يتجاوز الحد أو يحدث بعد انتهاء الاشتراك يُتراجع فوراً
//     مع توثيق في سجل التدقيق.
// ============================================================
async function rejectIfSubscriptionExpired(gid, contextName) {
  const limits = await ownerLimits(gid);
  if (!limits.expiredAt) return limits;
  if (limits.expiredAt.getTime() > Date.now()) return limits;
  await auditLog(
      gid,
      "plan_limit_blocked",
      `رفض ${contextName}: انتهى اشتراك المالك ` +
      `(${limits.expiredAt.toISOString()}) — التجديد مطلوب للمتابعة.`,
      "system",
  );
  throw new Error(`subscription_expired:${contextName}`);
}

exports.enforceInventoryLimit = onDocumentCreated(
    "inventory/{groupId}/items/{itemId}",
    async (event) => {
      const gid = event.params.groupId;
      const itemId = event.params.itemId;
      try {
        const limits = await rejectIfSubscriptionExpired(
            gid, "إضافة صنف مخزني");
        if (limits.maxInventoryItems <= 0) return;
        const count = (await db.collection(`inventory/${gid}/items`)
            .count().get()).data().count;
        if (count > limits.maxInventoryItems) {
          await db.doc(`inventory/${gid}/items/${itemId}`).delete();
          await auditLog(
              gid,
              "plan_limit_blocked",
              `رفض إضافة الصنف ${itemId}: تجاوز حد الباقة ` +
              `(${count} > ${limits.maxInventoryItems} صنفاً) — قم بالترقية.`,
              "system",
              {item: itemId},
          );
        }
      } catch (e) {
        if (String(e.message || e).startsWith("subscription_expired")) {
          await db.doc(`inventory/${gid}/items/${itemId}`).delete();
          return;
        }
        logger.error("enforceInventoryLimit", {gid, error: String(e)});
      }
    },
);

exports.enforceInvoiceLimit = onDocumentCreated(
    "invoices/{groupId}/items/{invoiceId}",
    async (event) => {
      const gid = event.params.groupId;
      const invoiceId = event.params.invoiceId;
      try {
        const limits = await rejectIfSubscriptionExpired(
            gid, "إصدار فاتورة");
        if (limits.maxInvoicesPerMonth <= 0) return;
        const monthStart = new Date();
        monthStart.setDate(1);
        monthStart.setHours(0, 0, 0, 0);
        const count = (await db.collection(`invoices/${gid}/items`)
            .where("createdAt", ">=",
                admin.firestore.Timestamp.fromDate(monthStart))
            .count().get()).data().count;
        if (count > limits.maxInvoicesPerMonth) {
          await db.doc(`invoices/${gid}/items/${invoiceId}`).delete();
          await auditLog(
              gid,
              "plan_limit_blocked",
              `رفض إصدار الفاتورة ${invoiceId}: تجاوز حد الباقة الشهري ` +
              `(${count} > ${limits.maxInvoicesPerMonth} فاتورة) — قم بالترقية.`,
              "system",
              {invoice: invoiceId},
          );
        }
      } catch (e) {
        if (String(e.message || e).startsWith("subscription_expired")) {
          await db.doc(`invoices/${gid}/items/${invoiceId}`).delete();
          return;
        }
        logger.error("enforceInvoiceLimit", {gid, error: String(e)});
      }
    },
);

exports.enforceAssetLimit = onDocumentCreated(
    "assets/{groupId}/items/{assetId}",
    async (event) => {
      const gid = event.params.groupId;
      const assetId = event.params.assetId;
      try {
        const limits = await rejectIfSubscriptionExpired(
            gid, "إضافة أصل");
        if (limits.maxAssets <= 0) return;
        const count = (await db.collection(`assets/${gid}/items`)
            .count().get()).data().count;
        if (count > limits.maxAssets) {
          await db.doc(`assets/${gid}/items/${assetId}`).delete();
          await auditLog(
              gid,
              "plan_limit_blocked",
              `رفض إضافة الأصل ${assetId}: تجاوز حد الباقة ` +
              `(${count} > ${limits.maxAssets} أصلاً) — قم بالترقية.`,
              "system",
              {asset: assetId},
          );
        }
      } catch (e) {
        if (String(e.message || e).startsWith("subscription_expired")) {
          await db.doc(`assets/${gid}/items/${assetId}`).delete();
          return;
        }
        logger.error("enforceAssetLimit", {gid, error: String(e)});
      }
    },
);

exports.enforceMemberLimit = onDocumentWritten(
    "teams/{groupId}/members/{uid}",
    async (event) => {
      const gid = event.params.groupId;
      const uid = event.params.uid;
      const before = event.data && event.data.before ?
        event.data.before.data() : null;
      const after = event.data && event.data.after ?
        event.data.after.data() : null;
      if (!after || after.confirm !== true) return;
      if (before && before.confirm === true) return; // ليس اعتماداً جديداً
      try {
        // مالك المجموعة لا يستهلك مقعداً من حد الأعضاء (وإلا رُفض إنشاء
        // مجموعته الأولى عند maxMembers = 0 في بعض الخطط)
        const ownerGroupSnap = await db.doc(`groups/${gid}`).get();
        if (ownerGroupSnap.exists &&
            String(ownerGroupSnap.data().adminId || "") === uid) {
          return;
        }
        const limits = await rejectIfSubscriptionExpired(
            gid, "اعتماد عضو جديد");
        if (limits.maxMembers <= 0) return;
        const count = (await db.collection(`teams/${gid}/members`)
            .where("confirm", "==", true)
            .count().get()).data().count;
        if (count > limits.maxMembers) {
          // إعادة الطلب لحالة غير معتمدة بدل حذفه (المشرف يرى ويعالج)
          await db.doc(`teams/${gid}/members/${uid}`).update({
            confirm: false,
            pendingReason:
              "تجاوز حد أعضاء الباقة — قم بالترقية لاعتماد هذا العضو.",
          });
          await db.doc(`groups/${gid}`).update({
            members: admin.firestore.FieldValue.arrayRemove(uid),
          });
          await auditLog(
              gid,
              "plan_limit_blocked",
              `إيقاف اعتماد العضو ${uid}: تجاوز حد الباقة ` +
              `(${count} > ${limits.maxMembers} عضواً) — قم بالترقية.`,
              "system",
              {member: uid},
          );
        }
      } catch (e) {
        if (String(e.message || e).startsWith("subscription_expired")) {
          await db.doc(`teams/${gid}/members/${uid}`).update({
            confirm: false,
            pendingReason: "انتهى اشتراك المالك — لا يمكن اعتماد أعضاء جدد.",
          });
          await db.doc(`groups/${gid}`).update({
            members: admin.firestore.FieldValue.arrayRemove(uid),
          });
          return;
        }
        logger.error("enforceMemberLimit", {gid, error: String(e)});
      }
    },
);

// ============================================================
// 19) googlePlayRtdn — [M9] مشترك إشعارات Google Play الفورية
//     (تجديد/إلغاء/انتهاء/استرداد) — التجديد لم يعد ينتظر فتح
//     التطبيق. الموضوع: play-rtdn (انظر تعليمات الإعداد أعلى).
// ============================================================
exports.googlePlayRtdn = onMessagePublished(
    {
      topic: "play-rtdn",
      secrets: [PLAY_SERVICE_ACCOUNT_JSON],
    },
    async (event) => {
      const message = event.data && event.data.message ? event.data.message : {};
      // Google Play يرسل الإشعار JSON مشفراً base64 داخل message.data
      let payload = {};
      try {
        payload = JSON.parse(
            Buffer.from(String(message.data || ""), "base64").toString("utf8"));
      } catch (_) {
        payload = {};
      }
      const notice = (payload && (payload.subscriptionNotification ||
        payload.voidedPurchaseNotification)) || {};
      const purchaseToken = String(notice.purchaseToken || "");
      const eventType = String(notice.notificationType || "UNKNOWN");
      if (!purchaseToken) {
        logger.warn("RTDN بلا purchaseToken — يُتجاهل", {eventType});
        return;
      }

      const tokenSnap = await db.collection("purchaseTokens")
          .doc(purchaseTokenDocId(purchaseToken)).get();
      if (!tokenSnap.exists) {
        logger.info("RTDN لرمز غير مربوط بحساب — يُتجاهل", {eventType});
        return;
      }
      const uid = String(tokenSnap.data().uid || "");
      const linkedProductId = String(tokenSnap.data().productId || "");

      try {
        const publisher = androidPublisherClient();
        const res = await publisher.purchases.subscriptionsv2.get({
          packageName: PLAY_PACKAGE_NAME,
          token: purchaseToken,
        });
        const subscription = res.data || {};
        const state = String(subscription.subscriptionState || "");
        const expiredAt = subscriptionExpiryFromV2(subscription);
        const lineItems = subscription.lineItems || [];
        const productId = lineItems.length > 0 ?
          String(lineItems[0].productId || linkedProductId) :
          linkedProductId;

        const activeStates = [
          "SUBSCRIPTION_STATE_ACTIVE",
          "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
          "SUBSCRIPTION_STATE_ON_HOLD",
          "SUBSCRIPTION_STATE_CANCELED",
        ];
        const stillEntitled = expiredAt &&
          expiredAt.getTime() > Date.now() &&
          activeStates.includes(state);

        if (stillEntitled && productId) {
          // تجديد/استمرار: مد تاريخ الانتهاء وحياة المجموعات
          const plan = await findPlanByProductId(productId);
          if (plan) {
            await commitPlanFields(
                uid, plan, productId, expiredAt, purchaseToken);
          }
        } else {
          // انتهاء فعلي (بعد فترة السماح): انعكاس فوري على الحساب
          const now = admin.firestore.Timestamp.now();
          const willDeleteAt = new Date(
              Date.now() + 70 * 24 * 60 * 60 * 1000);
          const userRef = db.collection("users").doc(uid);
          await userRef.set({
            status: "0",
            subscriptionUpdatedAt: now,
            ...(expiredAt ?
              {expiredAt: admin.firestore.Timestamp.fromDate(expiredAt)} :
              {}),
          }, {merge: true});
          const groupsSnap = await db.collection("groups")
              .where("adminId", "==", uid).get();
          for (const g of groupsSnap.docs) {
            await g.ref.set({
              willDeleteAt:
                admin.firestore.Timestamp.fromDate(willDeleteAt),
            }, {merge: true});
          }
        }

        await db.collection("platform_audit").add({
          action: "google_play_rtdn",
          eventType,
          uid,
          productId,
          state,
          expiredAt: expiredAt ?
            admin.firestore.Timestamp.fromDate(expiredAt) : null,
          at: admin.firestore.FieldValue.serverTimestamp(),
        });
      } catch (error) {
        logger.error("googlePlayRtdn failed", {
          eventType,
          uid,
          code: error.code || "unknown",
          message: error.message,
        });
      }
    },
);

/** نسخة المتجر العامة من الصنف (بدون التكلفة والملاحظات). */
exports.syncStoreProduct = onDocumentWritten(
    "inventory/{groupId}/items/{itemId}",
    async (event) => {
      const {groupId, itemId} = event.params;
      const target = db.doc(`store_products/${groupId}/items/${itemId}`);
      // نقرأ الحالة الحالية لا حالة الحدث، فالأحداث قد تصل بغير ترتيب
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(db.doc(`inventory/${groupId}/items/${itemId}`));
        const pub = snap.exists ? publicProductFrom(snap.data()) : null;
        if (pub) {
          tx.set(target, pub);
        } else {
          tx.delete(target);
        }
      });
    },
);

/** أثر تدقيقي لأي تغيير في بصمة الوجه حتى يراه المشرف. */
exports.auditFaceChange = onDocumentWritten(
    "faceEmbedding/{groupId}/users/{userId}",
    async (event) => {
      const {groupId, userId} = event.params;
      // لا نكتب سجلاً لمجموعة محذوفة
      if (!(await db.doc(`groups/${groupId}`).get()).exists) return;
      const before = event.data.before.exists;
      const after = event.data.after.exists;
      const what = !before ? "تسجيل" : (!after ? "حذف" : "تغيير");
      await auditLog(groupId, "face_embedding_changed",
          `${what} بصمة وجه العضو ${userId}.`, "system", {member: userId});
    },
);
