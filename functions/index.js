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
 *    9. reconcileMonthTotals — [ق3-أ] مشغّل onWrite على القيود يعيد
 *       بناء مجاميع الشهور المتأثرة من القيود نفسها (إصلاح ذاتي
 *       لأي عبث بالمجاميع)، وترتيب معاملاته: كل القراءات قبل
 *       الكتابات [E1].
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
 * النشر:
 *   firebase deploy --only functions
 * ============================================================
 */

const {setGlobalOptions} = require("firebase-functions/v2");
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {onDocumentWritten} = require("firebase-functions/v2/firestore");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");
const {GoogleAuth} = require("google-auth-library");
const {google} = require("googleapis");
const crypto = require("crypto");

setGlobalOptions({region: "us-central1", maxInstances: 10});

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

const PLAY_SERVICE_ACCOUNT_JSON = defineSecret("PLAY_SERVICE_ACCOUNT_JSON");
const IPINFO_TOKEN = defineSecret("IPINFO_TOKEN");

// ضع هنا Android applicationId الفعلي (أو اضبط PLAY_PACKAGE_NAME
// كمتغير بيئة عند النشر لتجاوزه).
const PLAY_PACKAGE_NAME = process.env.PLAY_PACKAGE_NAME || "com.masry.maintenance";
const IPINFO_URL = "https://api.ipinfo.io/lite";
const PRICE_CACHE_TTL_MS = 15 * 60 * 1000;
const regionalPriceCache = new Map();
const countryCache = new Map();
const COUNTRY_CACHE_TTL_MS = 60 * 60 * 1000;

// UIDs المسموح لها بإرسال الإشعارات العامة (من Authentication → Users).
const ADMIN_UIDS = ["x1iDYFcfV5RCt2yOZkZBZIUoR0z1"];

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
    {
      secrets: [PLAY_SERVICE_ACCOUNT_JSON, IPINFO_TOKEN],
    },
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

// ============================================================
// 2) sendTaskDataMessage — بيانات تذكير المهمة عبر FCM
// ============================================================
exports.sendTaskDataMessage = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const data = request.data || {};
  const topic = data.topic;
  const taskId = data.taskId;
  const title = data.title;
  const taskDateTime = data.taskDateTime;
  const reminderMinutes = data.reminderMinutes;

  if (!topic || !taskId || !title || !taskDateTime) {
    throw new HttpsError("invalid-argument", "بيانات المهمة غير مكتملة");
  }

  // الـ topic هو groupId: يُسمح فقط لأعضاء نفس المجموعة بالإرسال إليه.
  // هذا يمنع أي مستخدم من الإرسال إلى topic لا ينتمي إليه (مثل mainAdmin).
  const topicId = String(topic);
  if (topicId === "mainAdmin" || topicId.includes("/")) {
    throw new HttpsError("permission-denied", "topic غير مسموح");
  }
  const groupSnap = await admin.firestore().doc(`groups/${topicId}`).get();
  const members = groupSnap.exists ? groupSnap.data().members : null;
  if (!Array.isArray(members) || !members.includes(request.auth.uid)) {
    throw new HttpsError("permission-denied", "لست عضوًا في هذه المجموعة");
  }

  const message = {
    topic: String(topic),
    data: {
      type: "schedule_task",
      taskId: String(taskId),
      title: String(title),
      taskDateTime: String(taskDateTime),
      reminderMinutes: String(reminderMinutes || 15),
    },
    android: {priority: "high"},
  };

  const messageId = await admin.messaging().send(message);
  return {success: true, messageId};
});

// ============================================================
// 3) sendTopicNotification — إشعار عام إلى topic mainAdmin
// ============================================================
exports.sendTopicNotification = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  if (!ADMIN_UIDS.includes(request.auth.uid)) {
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
// 4) sendGroupNotification — إشعار أعضاء مجموعة (topic = groupId)
// ============================================================
exports.sendGroupNotification = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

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

  const groupSnap = await admin.firestore().doc(`groups/${groupId}`).get();
  if (!groupSnap.exists) {
    throw new HttpsError("not-found", "المجموعة غير موجودة");
  }
  const group = groupSnap.data();
  if (!Array.isArray(group.members) ||
      !group.members.includes(request.auth.uid)) {
    throw new HttpsError("permission-denied", "لست عضوًا في هذه المجموعة");
  }

  const messageId = await admin.messaging().send({
    topic: groupId,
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
// 5) sendOrderNotification — إشعار "طلب جديد" لصاحب المتجر
// ============================================================
exports.sendOrderNotification = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const data = request.data || {};
  const deviceToken = String(data.deviceToken || "").trim();
  const itemsCount = Number(data.itemsCount);
  if (!deviceToken || deviceToken.length > 4096 ||
      !Number.isInteger(itemsCount) || itemsCount < 1 || itemsCount > 999) {
    throw new HttpsError("invalid-argument", "البيانات غير صالحة");
  }

  try {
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
    {secrets: [PLAY_SERVICE_ACCOUNT_JSON]},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
      }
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
        const res = await publisher.purchases.subscriptionsv2.get({
          packageName: pkg,
          subscriptionId: productId,
          token: purchaseToken,
        });
        const subscription = res.data || {};
        const state = String(subscription.subscriptionState || "");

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
        console.error("Play verification error:", err);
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
exports.startFreeTrial = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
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

  // الباقة المجانية الافتراضية (أول باقة أو خطة trial من مجموعة plans)
  const plansSnap = await db.collection("plans").limit(10).get();
  let plan = null;
  for (const doc of plansSnap.docs) {
    const p = doc.data() || {};
    if ((p.id || "").toString() === "trial" || p.isTrial === true) {
      plan = p;
      break;
    }
    if (!plan) plan = p;
  }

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
          maxGroups: plan ? plan.maxGroups : 1,
          maxInventoryItems: plan ? plan.maxInventoryItems : 0,
          maxInvoicesPerMonth: plan ? plan.maxInvoicesPerMonth : 0,
          maxAssets: plan ? plan.maxAssets : 0,
          maxMembers: plan ? plan.maxMembers : 0,
          id: plan ? (plan.id || "main").toString() : "main",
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
exports.adminSetSubscription = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
  }
  const callerUid = request.auth.uid;
  const callerEmail = ((request.auth.token || {}).email || "").toString();

  // أدمن المنصة؟ (نفس مسارات isPlatformAdmin في قواعد الأمان)
  const LEGACY_ADMIN_UID = "x1iDYFcfV5RCt2yOZkZBZIUoR0z1"; // للترحيل فقط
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
    (Array.isArray(adminsDoc.adminUids) && adminsDoc.adminUids.includes(callerUid)) ||
    callerUid === LEGACY_ADMIN_UID;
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
// 9) reconcileMonthTotals — [ملاحظات القسم 3 — تقرير v4 Update]
//    إصلاح ذاتي للمجاميع الشهرية عبر onWrite على القيود
//
// تحقق قواعد monthlyTotals شكلي (شكل الحقول فقط): موظف لديه صلاحية
// إدخال القيود يستطيع كتابة قيم عشوائية في المجاميع، وفحص الاتساق
// يكشف الفرق لكن لا يمنعه. هذه الدالة تجعل القيود مصدر الحقيقة:
// أي كتابة قيد (إنشاء/تعديل/حذف — بما فيها تغيير تاريخه لشهر آخر)
// تعيد حساب مجاميع كل الشهور المتأثرة **من القيود نفسها**، فتُصحَّح
// أي قيمة متلاعب بها تلقائياً عند أول قيد في شهرها.
//
// التفاصيل:
//  - الحساب داخل معاملة: قراءة قيود الشهر + مستند مجاميعه ثم الكتابة
//    (كل القراءات قبل الكتابات — نفس قاعدة [E1]). أي تنافس مع معاملة
//    قيد متزامنة يجبر المعاملة على إعادة المحاولة بإعادة قراءة القيود
//    فتتقارب النتيجة للقيمة الصحيحة.
//  - كتابة كاملة للمستند (لا merge): أي حقول غريبة أو قيم محقونة تُزال.
//  - لا كتابة إذا كانت المجاميع مطابقة (الرصد الشائع بعد أي قيد) —
//    يوفر تكلفة الكتابة ولا يلمس updatedAt.
//  - مستند علامة إعادة البناء الأولي _meta/built — لا يُمس هنا.
//  - التاريخ حقل نصي ISO (كما تكتبه كل مسارات التطبيق) والمفتاح أول
//    7 محارف yyyy-MM.
//
// التكلفة: قراءة قيود الشهر عند كل كتابة قيد (مقبولة للاستخدام
// المتزامن في مجموعات الأعمال الصغيرة — نفس مبدأ أداة التحقق).
// النشر: firebase deploy --only functions:reconcileMonthTotals
// ============================================================
exports.reconcileMonthTotals = onDocumentWritten(
    "accounting/{groupId}/journalEntries/{entryId}",
    async (event) => {
      const groupId = event.params.groupId;
      const before =
      event.data && event.data.before ? event.data.before.data() : null;
      const after =
      event.data && event.data.after ? event.data.after.data() : null;

      // الشهور المتأثرة: تاريخ القيد قبل التعديل وبعده (قد يختلفان عند
      // تغيير تاريخ القيد أو حذفه) — تُصحَّح كلها.
      const ymOf = (d) => {
        if (!d) return null;
        // كائن Timestamp (احتياط) أو سلسلة ISO yyyy-MM-dd...
        const s =
        typeof d === "string" ?
          d :
          typeof d.toDate === "function" ?
            d.toDate().toISOString() :
            "";
        return s.length >= 7 ? s.slice(0, 7).replace("-", "") : null;
      };
      const months = new Set(
          [ymOf(before && before.date), ymOf(after && after.date)].filter(Boolean),
      );
      if (months.size === 0) return;

      const entriesRef = db
          .collection("accounting")
          .doc(groupId)
          .collection("journalEntries");

      for (const ym of months) {
        const y = Number(ym.slice(0, 4));
        const m = Number(ym.slice(4, 6));
        const nextY = m === 12 ? y + 1 : y;
        const nextM = m === 12 ? 1 : m + 1;
        const start = `${ym.slice(0, 4)}-${ym.slice(4, 6)}-01T00:00:00.000`;
        const end =
        `${String(nextY).padStart(4, "0")}-` +
        `${String(nextM).padStart(2, "0")}-01T00:00:00.000`;

        await db.runTransaction(async (tx) => {
          // [E1] كل القراءات قبل أي كتابة — قيود الشهر + المجاميع الحالية
          const snap = await tx.get(
              entriesRef.where("date", ">=", start).where("date", "<", end),
          );
          const totalsRef = db
              .collection("accounting")
              .doc(groupId)
              .collection("monthlyTotals")
              .doc(ym);
          const totalsSnap = await tx.get(totalsRef);

          // نفس منطق expectedMonthlyTotals في التطبيق (الدالة النقية
          // المشتركة) — الأكواد بنقطة أو السطور الصفرية تُتجاهل
          const totals = {};
          snap.docs.forEach((d) => {
            const lines = (d.data() || {}).lines || [];
            lines.forEach((l) => {
              const code = String((l && l.code) || "");
              if (!code || code.includes(".")) return;
              const debit = Number(l.debit) || 0;
              const credit = Number(l.credit) || 0;
              if (!(debit > 0) && !(credit > 0)) return;
              if (!totals[code]) totals[code] = {debit: 0, credit: 0};
              totals[code].debit += debit;
              totals[code].credit += credit;
            });
          });

          // مطابقة؟ لا كتابة (الرصد الشائع بعد أي قيد سليم)
          const stored = (totalsSnap.data() || {}).totals || {};
          if (sameTotals(stored, totals)) return;
          tx.set(totalsRef, {
            totals,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        });
      }
    },
);

/** مقارنة مجاميعين بحساسية فلس واحد (نفس عتبة أداة التحقق في التطبيق) */
function sameTotals(stored, expected) {
  const codes = new Set([...Object.keys(stored), ...Object.keys(expected)]);
  for (const code of codes) {
    const s = stored[code] || {debit: 0, credit: 0};
    const e = expected[code] || {debit: 0, credit: 0};
    if (
      Math.abs((Number(s.debit) || 0) - e.debit) >= 0.005 ||
      Math.abs((Number(s.credit) || 0) - e.credit) >= 0.005
    ) {
      return false;
    }
  }
  return true;
}
