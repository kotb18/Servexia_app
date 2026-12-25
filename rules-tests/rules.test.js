"use strict";
const {test, before, after, beforeEach} = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {initializeTestEnvironment, assertSucceeds: ok, assertFails: no} =
  require("@firebase/rules-unit-testing");
const {doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, query,
  where, writeBatch, arrayRemove} = require("firebase/firestore");

let env;
const INV = "الفواتير والمشتريات";
const G = "g1";

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-servexia",
    firestore: {rules: fs.readFileSync(path.join(__dirname, "..", "firestore.rules"), "utf8")},
  });
});
after(async () => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const put = (p, d) => setDoc(doc(db, p), d);
    await put("admins/masry", {admins: [], adminUids: []});
    await put(`groups/${G}`, {adminId: "owner", admins: ["owner"], members: ["owner", "emp"]});
    await put("users/owner", {id: "basic", phone: "1"});
    await put("ownerPlans/owner", {id: "basic"});
    await put(`teams/${G}/members/emp`, {confirm: true});
    await put(`employees_permissions/${G}/items/emp`, {[INV]: true});
    await put(`employees_permissions/${G}/items/gone`, {[INV]: true});
    await put(`inventory/${G}/items/p1`, {quantity: 5, cost: 3, price: 10});
    await put(`accounting/${G}`, {initialized: true, lockedUntil: "2026-11-30"});
    await put("webInvites/123456", {groupId: G, expiresAt: Date.now() + 600000});
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const guest = () => env.unauthenticatedContext().firestore();

const order = (extra = {}) => ({
  customerId: "buyer", status: "pending", paymentStatus: "pending",
  linkedInvoiceId: null, erpStatus: "pending", erpLastError: "",
  items: [{quantity: 1}], total: 10, subtotal: 10, ...extra,
});

function invoiceBatch(db, date) {
  const b = writeBatch(db);
  b.set(doc(db, `invoices/${G}/items/i1`), {total: 10});
  b.set(doc(db, `accounting/${G}/journalEntries/auto_i1`), {
    isAutoEntry: true, invoiceId: "i1", date,
    totalDebit: 10, totalCredit: 10, lines: [{}, {}],
  });
  return b.commit();
}

test("الموظف يقرأ المجموعة وخطة المالك لا ملفه", async () => {
  await ok(getDoc(doc(as("emp"), `groups/${G}`)));
  await ok(getDocs(query(collection(as("emp"), "groups"), where("members", "array-contains", "emp"))));
  await ok(getDoc(doc(as("emp"), "ownerPlans/owner")));
  await no(getDoc(doc(as("emp"), "users/owner")));
});

test("الانضمام: قراءة ملفه ثم طلب غير معتمد", async () => {
  const me = doc(as("new"), `teams/${G}/members/new`);
  await ok(getDoc(me));
  await no(setDoc(me, {confirm: true}));
  await ok(setDoc(me, {confirm: false}));
  await no(getDoc(doc(as("new"), `groups/${G}`)));
});

test("إنشاء مجموعة دفعة واحدة", async () => {
  const db = as("u2");
  const b = writeBatch(db);
  b.set(doc(db, "groups/g2"), {adminId: "u2", admins: ["u2"], members: ["u2"]});
  b.set(doc(db, "teams/g2"), {groupId: "g2"});
  b.set(doc(db, "teams/g2/members/u2"), {confirm: true});
  b.set(doc(db, "employees_permissions/g2"), {groupId: "g2"});
  b.set(doc(db, "employees_permissions/g2/items/u2"), {[INV]: true});
  b.set(doc(db, "inventory/g2"), {groupId: "g2"});
  b.set(doc(db, "tasks/g2"), {groupId: "g2"});
  b.set(doc(db, "attendance/g2"), {groupId: "g2"});
  await ok(b.commit());
});

test("مغادرة المجموعة", async () => {
  const db = as("emp");
  const b = writeBatch(db);
  b.delete(doc(db, `teams/${G}/members/emp`));
  b.delete(doc(db, `employees_permissions/${G}/items/emp`));
  b.update(doc(db, `groups/${G}`), {members: arrayRemove("emp")});
  await ok(b.commit());
});

test("صلاحية بلا عضوية لا تكفي", async () => {
  await no(setDoc(doc(as("gone"), `invoices/${G}/items/x`), {total: 1}));
});

test("فاتورة الكاشير مع قيدها", async () => {
  await ok(invoiceBatch(as("emp"), "2026-12-24T10:00:00.000"));
});

test("يوم الإقفال مقفل", async () => {
  await no(invoiceBatch(as("emp"), "2026-11-30T15:00:00.000"));
});

test("المتجر: عام بلا تكلفة", async () => {
  await ok(getDocs(collection(guest(), `store_products/${G}/items`)));
  await no(getDoc(doc(guest(), `inventory/${G}/items/p1`)));
});

test("الطلب: نظيف فقط", async () => {
  const at = (id) => doc(as("buyer"), `store_orders/${G}/items/${id}`);
  await ok(setDoc(at("a"), order()));
  await no(setDoc(at("b"), order({paymentStatus: "paid"})));
  await no(setDoc(at("c"), order({linkedInvoiceId: "zz"})));
});

test("الدعوات: get دون سرد", async () => {
  await ok(getDoc(doc(as("new"), "webInvites/123456")));
  await no(getDocs(collection(as("new"), "webInvites")));
});

test("الحضور لنفسه فقط", async () => {
  const rec = (id) => doc(as("emp"), `attendance/${G}/records/${id}`);
  await ok(setDoc(rec("emp_d"), {memberId: "emp"}));
  await no(setDoc(rec("owner_d"), {memberId: "owner"}));
  await ok(updateDoc(rec("emp_d"), {checkOutTime: 1}));
});

test("المالك لا يُنتزع، والمجموعة لا تُحذف من العميل", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `groups/${G}`), {admins: ["owner", "emp"]});
  });
  await no(updateDoc(doc(as("emp"), `groups/${G}`), {adminId: "emp"}));
  await no(deleteDoc(doc(as("owner"), `groups/${G}`)));
});
