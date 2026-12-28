"use strict";

// نسخ محدودة من بيانات خاصة — تستخدمها الدوال وسكربت backfill

/** خطة المالك كما يراها أعضاء مجموعاته */
function ownerPlanFrom(user) {
  if (!user) return null;
  const out = {};
  if (user.id !== undefined) out.id = user.id;
  if (user.expiredAt !== undefined) out.expiredAt = user.expiredAt;
  return out;
}

const PUBLIC_FIELDS = ["sku", "name", "unit", "quantity", "price", "storePrice",
  "storeDescription", "imagesList", "colors", "sizes", "createdAt",
  "isInStore", "deleted"];

/** منتج المتجر العام: قائمة حقول مسموحة (بلا cost/coast/ملاحظات) */
function publicProductFrom(item) {
  if (!item || item.isInStore !== true || item.deleted === true) return null;
  const out = {};
  for (const k of PUBLIC_FIELDS) {
    if (item[k] !== undefined) out[k] = item[k];
  }
  // Older inventory records used imageUrl instead of imagesList.
  const hasImages = out.imagesList && out.imagesList.length > 0;
  if (!hasImages && item.imageUrl) {
    out.imagesList = Array.isArray(item.imageUrl) ? item.imageUrl : [item.imageUrl];
  }
  return out;
}

module.exports = {ownerPlanFrom, publicProductFrom};
