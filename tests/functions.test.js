// اختبارات دوال السيرفر على Firebase وهمي (بدون تثبيت أي مكتبة):
//   node --test tests/functions.test.js
const Module=require('module');const orig=Module._load;
const store=new Map();
class TS{constructor(d){this.d=d}toDate(){return this.d}toMillis(){return +this.d}static now(){return new TS(new Date())}static fromDate(d){return new TS(d)}static fromMillis(m){return new TS(new Date(m))}}
const snap=(p)=>({exists:store.has(p),id:p.split('/').pop(),data:()=>store.get(p),ref:doc(p)});
let n=0;
function doc(p){return{id:p.split('/').pop(),path:p,get:async()=>snap(p),create:async v=>{if(store.has(p))throw Object.assign(new Error('exists'),{code:6});store.set(p,v)},set:async(v,o)=>{store.set(p,o&&o.merge?{...store.get(p),...v}:v)},update:async v=>{if(!store.has(p))throw new Error('no doc '+p);store.set(p,{...store.get(p),...v})},delete:async()=>store.delete(p),collection:c=>col(p+'/'+c)}}
function col(p){const list=()=>[...store.keys()].filter(k=>k.startsWith(p+'/')&&k.split('/').length===p.split('/').length+1).map(snap);const q={doc:id=>doc(p+'/'+(id||'auto'+(++n))),where:()=>q,orderBy:()=>q,limit:()=>q,get:async()=>{const d=list();return{docs:d,size:d.length,empty:!d.length,forEach:f=>d.forEach(f)}},count:()=>({get:async()=>({data:()=>({count:list().length})})}),add:async v=>doc(p+'/auto'+(++n)).set(v)};return q}
const db={doc,collection:col,runTransaction:async f=>f({get:r=>r.get(),set:(r,v,o)=>r.set(v,o),update:(r,v)=>r.update(v),delete:r=>r.delete()}),batch:()=>({set(r,v,o){r.set(v,o)},update(r,v){r.update(v)},delete(r){r.delete()},commit:async()=>{}})};
const fs=()=>db;fs.FieldValue={serverTimestamp:()=>TS.now(),arrayUnion:(...a)=>a,arrayRemove:(...a)=>a,delete:()=>null};fs.Timestamp=TS;
const adminM={apps:[1],initializeApp(){},firestore:fs,messaging:()=>({send:async()=>'m'}),storage:()=>({bucket:()=>({deleteFiles:async()=>{}})}),auth:()=>({})};
class HttpsError extends Error{constructor(c,m){super(m);this.code=c}}
const h=(a,b)=>b||a;const param=()=>({value:()=>false});
const any=new Proxy(function(){},{get:(_,k)=>k==='then'?undefined:any,apply:()=>any,construct:()=>any});
Module._load=function(r,...a){
 if(r==='firebase-admin')return adminM;
 if(r.startsWith('firebase-admin/'))return{getFirestore:fs,FieldValue:fs.FieldValue,Timestamp:TS};
 if(r.includes('https'))return{onCall:h,onRequest:h,HttpsError};
 if(r.includes('params'))return{defineBoolean:param,defineString:param,defineSecret:param,defineInt:param};
 if(r.includes('logger'))return{info(){},warn(){},error(){},log(){}};
 if(r.startsWith('firebase-functions'))return{onDocumentCreated:h,onDocumentWritten:h,onSchedule:h,onMessagePublished:h,setGlobalOptions(){},logger:{info(){},warn(){},error(){}}};
 if(r==='googleapis'||r==='google-auth-library')return any;
 return orig.call(this,r,...a)};
const F=require(require('path').join(__dirname,'../functions/index.js'));
const test=require('node:test');const assert=require('node:assert');
const as=(uid,data)=>({auth:{uid,token:{}},data,rawRequest:{headers:{}}});
const seed=()=>{store.clear();
 store.set('groups/g',{adminId:'owner',admins:['owner'],members:['owner','emp']});
 store.set('teams/g/members/emp',{name:'emp',confirm:true});
 store.set('faceEmbedding/g/users/emp',{faceEmbedding:[0.1,0.2,0.3]});
 store.set('stores/g',{isActive:true});
 store.set('inventory/g/items/p',{name:'x',isInStore:true,price:100,quantity:5,cost:60});};
const order=(...q)=>({groupId:'g',items:q.map(quantity=>({productId:'p',quantity})),customerInfo:{name:'ali',phone:'0100000'},shippingAddress:{governorate:'a',city:'b',area:'c',street:'d'}});

test('القيد غير المتوازن يُعزل بلا قيد عكسي',async()=>{seed();
 const d={date:'2026-12-01',totalDebit:100,totalCredit:100,lines:[{code:'1',debit:100},{code:'2',credit:50}]};
 store.set('accounting/g/journalEntries/e',d);
 await F.validateJournalEntry({params:{groupId:'g',entryId:'e'},data:{data:()=>d}});
 assert.ok(!store.has('accounting/g/journalEntries/e'));
 assert.ok(!store.has('accounting/g/journalEntries/reversal_e'));
 assert.ok(store.has('accounting/g/quarantinedEntries/e'));});

test('الطلب لا يتجاوز المخزون حتى لو اتقسم على سطرين',async()=>{seed();
 await assert.rejects(F.placeStoreOrder(as('c1',order(6))),{code:'failed-precondition'});
 await assert.rejects(F.placeStoreOrder(as('c2',order(3,3))),{code:'failed-precondition'});
 assert.strictEqual((await F.placeStoreOrder(as('c3',order(2,3)))).ok,true);});

test('الحضور مرتين لا يمسح الانصراف',async()=>{seed();
 const a={groupId:'g',lat:30,lng:31,faceEmbedding:[0.1,0.2,0.3]};
 await F.recordAttendance(as('emp',{...a,type:'checkIn'}));
 await F.recordAttendance(as('emp',{...a,type:'checkOut'}));
 await assert.rejects(F.recordAttendance(as('emp',{...a,type:'checkIn'})),{code:'already-exists'});
 const k=[...store.keys()].find(k=>k.startsWith('attendance/g/records/'));
 assert.ok(store.get(k).checkOutTime);});

test('نسخة المتجر العامة بلا تكلفة وتُحذف عند الإخفاء',async()=>{seed();
 const ev={params:{groupId:'g',itemId:'p'}};
 await F.syncStoreProduct(ev);
 const pub=store.get('store_products/g/items/p');
 assert.strictEqual(pub.price,100);assert.strictEqual(pub.cost,undefined);
 store.get('inventory/g/items/p').isInStore=false;
 await F.syncStoreProduct(ev);
 assert.ok(!store.has('store_products/g/items/p'));});

test('الاستعادة تتوقف لو تعذرت نسخة الأمان',async()=>{seed();
 store.set('accounting/g/backups/b',{data:{accounts:[],entries:[],root:{}}});
 store.set('accounting/g',{lastEntryNumber:7});
 const real=db.collection;
 db.collection=p=>{if(p==='accounting/g/accounts')throw new Error('boom');return real(p)};
 await assert.rejects(F.restoreAccountingBackup(as('owner',{groupId:'g',backupId:'b'})),{code:'aborted'});
 db.collection=real;
 assert.strictEqual(store.get('accounting/g').lastEntryNumber,7);});
