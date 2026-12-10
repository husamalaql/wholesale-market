import { isValidISODate } from "./date-validation.js";
import { initializeDatabase } from "../storage/database.js";
const uid = () => crypto.randomUUID();
/** تعرض الشحنات مع اسم المورد والكميات المستلمة والمتبقية. */
export async function listShipments(search = "", status = "all") {
 const db=await initializeDatabase(), term=String(search).trim(), filters=[], args=[];
 if(term){filters.push("(s.reference_no LIKE ? OR s.vehicle_plate LIKE ? OR u.name LIKE ?)");args.push(`%${term}%`,`%${term}%`,`%${term}%`);}
 if(status!=="all"){filters.push("s.status=?");args.push(status);}
 const r=await db.query(`SELECT s.*,u.name supplier_name,COUNT(i.id) item_count,COALESCE(SUM(i.received_quantity),0) received_total,COALESCE(SUM(i.available_quantity),0) available_total FROM shipments s JOIN suppliers u ON u.id=s.supplier_id LEFT JOIN shipment_items i ON i.shipment_id=s.id ${filters.length?"WHERE "+filters.join(" AND "):""} GROUP BY s.id ORDER BY s.received_at DESC`,args);
 return r.values??[];
}
/** تجلب رأس الشحنة وبنودها والكميات المباعة. */
export async function getShipment(id) {
 const db=await initializeDatabase(),h=await db.query("SELECT s.*,u.name supplier_name FROM shipments s JOIN suppliers u ON u.id=s.supplier_id WHERE s.id=?",[id]);
 if(!h.values?.length)return null;
 const r=await db.query("SELECT i.*,p.name product_name,p.unit_name,i.received_quantity-i.available_quantity sold_quantity FROM shipment_items i JOIN products p ON p.id=i.product_id WHERE i.shipment_id=?",[id]);
 return {...h.values[0],items:r.values??[]};
}
/** تحفظ الشحنة وبنودها في معاملة واحدة وتحمي الشحنات التي لها مبيعات. */
export async function saveShipment(data,id=null) {
 const supplier=String(data.supplier_id??"").trim(),date=String(data.received_at??"").trim(),items=(data.items??[]).map(x=>({product_id:String(x.product_id??""),received_quantity:Number(x.received_quantity),purchase_cost_minor:Number(x.purchase_cost_minor??0)}));
 if(!supplier)throw Error("اختر المورد."); if(!isValidISODate(date))throw Error("تاريخ الاستلام غير صحيح."); if(!items.length)throw Error("أضف منتجاً واحداً على الأقل.");
 const seen=new Set(); for(const x of items){if(!x.product_id||seen.has(x.product_id))throw Error("لا يمكن تكرار المنتج في الشحنة.");seen.add(x.product_id);if(!Number.isSafeInteger(x.received_quantity)||x.received_quantity<=0)throw Error("الكمية يجب أن تكون عدداً صحيحاً أكبر من صفر.");if(!Number.isSafeInteger(x.purchase_cost_minor)||x.purchase_cost_minor<0)throw Error("تكلفة الشراء غير صحيحة.");}
 const db=await initializeDatabase(),sid=id??uid();await db.execute("BEGIN IMMEDIATE;");
 try {
  const s=await db.query("SELECT id FROM suppliers WHERE id=? AND is_active=1",[supplier]);if(!s.values?.length)throw Error("المورد غير موجود أو معطل.");
  for(const x of items){const p=await db.query("SELECT id FROM products WHERE id=? AND is_active=1",[x.product_id]);if(!p.values?.length)throw Error("أحد المنتجات غير موجود أو معطل.");}
  if(id){const old=await db.query("SELECT status FROM shipments WHERE id=?",[id]);if(!old.values?.length||old.values[0].status!=="open")throw Error("الشحنة غير موجودة أو ليست مفتوحة.");
   const sold=await db.query("SELECT COUNT(*) count FROM sale_items x JOIN shipment_items i ON i.id=x.shipment_item_id WHERE i.shipment_id=?",[id]);if(Number(sold.values?.[0]?.count??0))throw Error("لا يمكن تعديل الشحنة بعد تسجيل مبيعات عليها.");
   const adjusted=await db.query("SELECT COUNT(*) count FROM stock_adjustments a JOIN shipment_items i ON i.id=a.shipment_item_id WHERE i.shipment_id=?",[id]);if(Number(adjusted.values?.[0]?.count??0))throw Error("لا يمكن تعديل الشحنة بعد إجراء تسوية على مخزونها.");
   await db.run("UPDATE shipments SET supplier_id=?,reference_no=?,vehicle_plate=?,received_at=?,notes=? WHERE id=?",[supplier,data.reference_no?.trim()||null,data.vehicle_plate?.trim()||null,date,data.notes?.trim()||null,id]);await db.run("DELETE FROM shipment_items WHERE shipment_id=?",[id]);
  } else await db.run("INSERT INTO shipments(id,supplier_id,reference_no,vehicle_plate,received_at,notes) VALUES(?,?,?,?,?,?)",[sid,supplier,data.reference_no?.trim()||null,data.vehicle_plate?.trim()||null,date,data.notes?.trim()||null]);
  for(const x of items)await db.run("INSERT INTO shipment_items(id,shipment_id,product_id,received_quantity,available_quantity,purchase_cost_minor) VALUES(?,?,?,?,?,?)",[uid(),sid,x.product_id,x.received_quantity,x.received_quantity,x.purchase_cost_minor]);
  await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,?,'shipment',?)",[uid(),id?"update":"insert",sid]);await db.execute("COMMIT;");return sid;
 } catch(e){await db.execute("ROLLBACK;");throw e;}
}
/** تغلق الشحنة فقط عندما تنفد الكميات المتبقية. */
export async function closeShipment(id) {
 const db=await initializeDatabase();await db.execute("BEGIN IMMEDIATE;");
 try{const s=await db.query("SELECT status FROM shipments WHERE id=?",[id]);if(!s.values?.length||s.values[0].status!=="open")throw Error("الشحنة ليست مفتوحة.");const q=await db.query("SELECT COALESCE(SUM(available_quantity),0) total FROM shipment_items WHERE shipment_id=?",[id]);if(Number(q.values?.[0]?.total??0)>0)throw Error("لا يمكن إغلاق الشحنة قبل نفاد الكميات المتبقية.");await db.run("UPDATE shipments SET status='closed' WHERE id=?",[id]);await db.run("INSERT INTO audit_logs(id,action,entity_type,entity_id) VALUES(?,'close','shipment',?)",[uid(),id]);await db.execute("COMMIT;");}catch(e){await db.execute("ROLLBACK;");throw e;}
}