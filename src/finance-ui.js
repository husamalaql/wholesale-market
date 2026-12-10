import {
  createFinancialAccount,listFinancialAccounts,recordCustomerReceipt,recordSupplierPayment,
  recordSupplierAdvance,recordMarketExpense,recordShipmentExpense,transferBetweenAccounts,
  listJournalEntries,getFinancialSummary,getPartyStatement
} from "./data/finance.js";
import { initializeDatabase } from "./storage/database.js";
import { listSales } from "./data/sales.js";
import { createBasketType,recordBasketMovement,listBasketBalances,recordSaleReturn,recordStockAdjustment,getOperationalReports,listReturnableSaleItems,listStockAdjustableItems } from "./data/operations.js";

/** تهيئ لوحة الحسابات والعمليات المالية والأمانات والتقارير. */
export function initializeFinanceScreen() {
  const panel=document.querySelector("#finance-screen");
  const home=[...document.querySelectorAll(".welcome-panel,main > .management-panel:not(#shipments-screen):not(#users-screen):not(#sales-screen):not(#users-screen):not(#finance-screen):not(#users-screen),main > .section-heading,.module-grid,.system-status")];
  const accountForm=panel.querySelector("#account-form");
  const movementForm=panel.querySelector("#movement-form");
  const basketForm=panel.querySelector("#basket-form");
  const reportBox=panel.querySelector("#finance-report");
  const statementType=panel.querySelector("#statement-party-type");
  const statementParty=panel.querySelector("#statement-party");
  const statementFrom=panel.querySelector("#statement-from");
  const statementTo=panel.querySelector("#statement-to");
  const statementSummary=panel.querySelector("#party-statement-summary");
  const statementList=panel.querySelector("#party-statement-list");
  const error=panel.querySelector("#finance-error");
  let accounts=[],parties={},shipments=[],basketTypes=[],returnableItems=[];
  const today=new Date().toISOString().slice(0,10);
  panel.querySelector("#report-from").value=today.slice(0,8)+"01";
  panel.querySelector("#report-to").value=today;
  statementFrom.value=today.slice(0,8)+"01";
  statementTo.value=today;

  const money=value=>new Intl.NumberFormat("en-US",{maximumFractionDigits:0}).format(Number(value||0));
  const option=(select,label,items)=>{select.replaceChildren(new Option(label,""));items.forEach(x=>select.add(new Option(x.name,x.id)));};

  async function loadChoices(){
    const db=await initializeDatabase();
    const [a,s,c,b,sh,bt,sales,stockItems]=await Promise.all([
      listFinancialAccounts(),
      db.query("SELECT id,name FROM suppliers WHERE is_active=1 ORDER BY name"),
      db.query("SELECT id,name FROM customers WHERE is_active=1 ORDER BY name"),
      db.query("SELECT id,name FROM brokers WHERE is_active=1 ORDER BY name"),
      db.query("SELECT id,COALESCE(reference_no,'شحنة')||' — '||u.name name FROM shipments s JOIN suppliers u ON u.id=s.supplier_id WHERE s.status='open' ORDER BY s.received_at DESC"),
      db.query("SELECT id,name FROM basket_types WHERE is_active=1 ORDER BY name"),
      listSales(),
      listStockAdjustableItems()
    ]);
    accounts=a;parties={suppliers:s.values??[],customers:c.values??[],brokers:b.values??[]};shipments=sh.values??[];basketTypes=bt.values??[];
    option(movementForm.elements.financial_account_id,"اختر الحساب",accounts);
    option(movementForm.elements.source_account_id,"من حساب",accounts);
    option(movementForm.elements.destination_account_id,"إلى حساب",accounts);
    option(movementForm.elements.supplier_id,"اختر المورد",parties.suppliers);
    option(movementForm.elements.customer_id,"اختر العميل",parties.customers);
    option(movementForm.elements.shipment_id,"اختر الشحنة",shipments);
    option(basketForm.elements.basket_type_id,"نوع السلة",basketTypes);
    option(basketForm.elements.party_id,"الطرف",[]);
    const returnForm=panel.querySelector("#sale-return-form");
    option(returnForm.elements.sale_id,"اختر الفاتورة",sales.map(s=>({id:s.id,name:s.sale_no+" • "+s.sold_at+" • "+(s.customer_name||"بدون عميل")})));
    option(returnForm.elements.sale_item_id,"اختر بند البيع",[]);
    const stockForm=panel.querySelector("#stock-adjustment-form");
    option(stockForm.elements.shipment_item_id,"اختر بند المخزون",stockItems.map(item=>({
      id:item.id,
      name:item.product_name+" — "+item.supplier_name+" — متاح "+item.available_quantity
    })));
    updateStatementParties();
    renderAccounts();
  }

  function renderAccounts(){
    const list=panel.querySelector("#financial-accounts");list.replaceChildren();
    if(!accounts.length){list.innerHTML='<p class="empty-state">لا توجد حسابات مالية. أضف حساباً أولاً.</p>';return;}
    accounts.forEach(a=>{
      const card=document.createElement("article");card.className="record-card";
      const details=document.createElement("div");details.className="record-details";
      const title=document.createElement("strong");title.textContent=a.name;
      const meta=document.createElement("span");meta.textContent=a.account_type+" • "+a.currency_code;
      const balance=document.createElement("span");balance.textContent="الرصيد: "+money(a.balance_minor);
      details.append(title,meta,balance);card.append(details);list.append(card);
    });
  }

  function updateStatementParties(){
    const type=statementType.value;
    const rows=parties[type==="supplier"?"suppliers":type==="customer"?"customers":"brokers"]??[];
    option(statementParty,"اختر الطرف",rows);
    statementSummary.replaceChildren();
    statementList.replaceChildren();
  }

  async function renderPartyStatement(){
    error.textContent="";
    statementSummary.replaceChildren();
    statementList.replaceChildren();
    const type=statementType.value, id=statementParty.value;
    if(!id){error.textContent="اختر الطرف لعرض كشف حسابه.";return;}
    try{
      const result=await getPartyStatement(type,id,statementFrom.value,statementTo.value);
      const metrics=[
        ["الرصيد الافتتاحي",result.opening_balance_minor],
        ["الرصيد الختامي",result.closing_balance_minor]
      ];
      metrics.forEach(([label,value])=>{
        const card=document.createElement("div");card.className="summary-metric";
        const caption=document.createElement("span");caption.textContent=label;
        const amount=document.createElement("strong");amount.textContent=money(value);
        card.append(caption,amount);statementSummary.append(card);
      });
      if(!result.entries.length){
        const empty=document.createElement("p");empty.className="empty-state";
        empty.textContent="لا توجد حركات للطرف خلال الفترة المحددة.";
        statementList.append(empty);return;
      }
      const labels={
        sale:"مبيعات",sale_return:"مرتجع مبيعات",customer_receipt:"قبض عميل",
        supplier_settlement:"تسوية مورد",supplier_advance:"سلفة مورد",shipment_expense:"مصروف شحنة"
      };
      result.entries.forEach(entry=>{
        const card=document.createElement("article");card.className="record-card";
        const details=document.createElement("div");details.className="record-details";
        const title=document.createElement("strong");title.textContent=labels[entry.source_type]||entry.source_type;
        const meta=document.createElement("span");meta.textContent=entry.entry_date+" • "+(entry.source_id||"");
        const values=document.createElement("span");
        values.textContent="مدين: "+money(entry.debit_minor)+" • دائن: "+money(entry.credit_minor)+" • الرصيد: "+money(entry.running_balance);
        details.append(title,meta,values);card.append(details);statementList.append(card);
      });
    }catch(exception){error.textContent=exception.message||"تعذر تحميل كشف الحساب.";}
  }

  async function renderJournal(){
    const list=panel.querySelector("#journal-list");list.replaceChildren();
    const entries=await listJournalEntries();
    entries.forEach(e=>{
      const card=document.createElement("article");card.className="record-card";
      const d=document.createElement("div");d.className="record-details";
      const t=document.createElement("strong");t.textContent=e.entry_no+" — "+e.description;
      const m=document.createElement("span");m.textContent=e.entry_date+" • مدين "+money(e.debit_total)+" • دائن "+money(e.credit_total);
      d.append(t,m);card.append(d);list.append(card);
    });
    if(!entries.length)list.innerHTML='<p class="empty-state">لا توجد قيود بعد.</p>';
  }

  function showMovementFields(){
    const type=movementForm.elements.operation.value;
    const show=(name,yes)=>movementForm.querySelector('[data-field="'+name+'"]').hidden=!yes;
    show("supplier_id",["supplier_payment","supplier_advance"].includes(type));
    show("customer_id",type==="customer_receipt");
    show("shipment_id",type==="shipment_expense");
    show("expense_type",["market_expense","shipment_expense"].includes(type));
    show("financial_account_id",["customer_receipt","supplier_payment","supplier_advance","market_expense","shipment_expense"].includes(type));
    show("source_account_id",type==="transfer");show("destination_account_id",type==="transfer");
  }

  accountForm.addEventListener("submit",async e=>{
    e.preventDefault();error.textContent="";
    try{const d=Object.fromEntries(new FormData(accountForm));await createFinancialAccount(d);accountForm.reset();await loadChoices();}
    catch(x){error.textContent=x.message||"تعذر إنشاء الحساب.";}
  });

  movementForm.elements.operation.addEventListener("change",showMovementFields);
  movementForm.addEventListener("submit",async e=>{
    e.preventDefault();error.textContent="";
    const d=Object.fromEntries(new FormData(movementForm));d.amount_minor=Number(d.amount_minor);d.date=d.movement_date;
    try{
      const methods={customer_receipt:recordCustomerReceipt,supplier_payment:recordSupplierPayment,supplier_advance:recordSupplierAdvance,market_expense:recordMarketExpense,shipment_expense:recordShipmentExpense,transfer:transferBetweenAccounts};
      await methods[d.operation](d);movementForm.reset();await loadChoices();await renderJournal();await renderSummary();
    }catch(x){error.textContent=x.message||"تعذر حفظ الحركة المالية.";}
  });

  basketForm.elements.party_type.addEventListener("change",()=>{
    const type=basketForm.elements.party_type.value;
    option(basketForm.elements.party_id,"اختر الطرف",parties[type==="supplier"?"suppliers":type==="customer"?"customers":"brokers"]);
  });
  basketForm.addEventListener("submit",async e=>{
    e.preventDefault();error.textContent="";
    try{await recordBasketMovement(Object.fromEntries(new FormData(basketForm)));basketForm.reset();await renderBaskets();}
    catch(x){error.textContent=x.message||"تعذر حفظ حركة السلال.";}
  });
  panel.querySelector("#basket-type-form").addEventListener("submit",async e=>{
    e.preventDefault();try{await createBasketType(panel.querySelector("#basket-type-name").value);panel.querySelector("#basket-type-name").value="";await loadChoices();}
    catch(x){error.textContent=x.message||"تعذر إضافة نوع السلة.";}
  });

  async function loadReturnableItems(){
    const form=panel.querySelector("#sale-return-form");
    returnableItems=await listReturnableSaleItems(form.elements.sale_id.value);
    option(form.elements.sale_item_id,"اختر بند البيع",returnableItems.map(item=>({
      id:item.id,
      name:item.product_name+" — متبقي "+item.remaining_quantity+" "+item.unit_name
    })));
    form.elements.quantity.max="";
  }

  async function renderBaskets(){
    const list=panel.querySelector("#basket-balances");list.replaceChildren();
    const rows=await listBasketBalances();
    rows.forEach(x=>{const card=document.createElement("article");card.className="record-card";const d=document.createElement("div");d.className="record-details";const t=document.createElement("strong");t.textContent=x.party_name+" — "+x.basket_name;const m=document.createElement("span");m.textContent="العهدة القائمة: "+x.outstanding;d.append(t,m);card.append(d);list.append(card);});
    if(!rows.length)list.innerHTML='<p class="empty-state">لا توجد عهد سلال قائمة.</p>';
  }

  async function renderSummary(){
    const from=panel.querySelector("#report-from").value,to=panel.querySelector("#report-to").value;
    try{
      const s=await getFinancialSummary(from,to),r=await getOperationalReports(from,to);
      reportBox.replaceChildren();
      const values=[
        ["إجمالي المبيعات",r.sales.gross_total],["مرتجعات المبيعات",r.sales.return_total],["صافي المبيعات",r.sales.net_total],["عدد الفواتير",r.sales.invoice_count],
        ["عمولة السوق الصافية",s.market_commissions],["عمولة الدلال",r.commissions.broker_total],
        ["مصروفات السوق",r.expenses.market_total],["مصروفات الشحنات",r.expenses.shipment_total],["ذمم العملاء",s.customer_receivables],
        ["مستحقات الموردين",s.supplier_payables],["سلف الموردين",s.supplier_advances],
        ["صافي عمولة السوق بعد المصروفات",Number(s.market_commissions||0)-Number(s.market_expenses||0)]
      ];
      values.forEach(([label,value])=>{const card=document.createElement("div");card.className="summary-metric";const name=document.createElement("span");name.textContent=label;const number=document.createElement("strong");number.textContent=money(value);card.append(name,number);reportBox.append(card);});
      const stockTitle=document.createElement("h3");stockTitle.textContent="المخزون المتبقي";reportBox.append(stockTitle);
      r.stock.forEach(x=>{const p=document.createElement("p");p.className="report-line";p.textContent=x.product_name+" — "+x.supplier_name+" — "+x.available_quantity+" متبقي";reportBox.append(p);});
    }catch(x){error.textContent=x.message||"تعذر إنشاء التقرير.";}
  }
  statementType.addEventListener("change",updateStatementParties);
  panel.querySelector("#statement-run").addEventListener("click",renderPartyStatement);
  panel.querySelector("#report-run").addEventListener("click",renderSummary);

  panel.querySelector("#finance-module").addEventListener("click",async()=>{
    await loadChoices();home.forEach(x=>x.hidden=true);panel.hidden=false;showMovementFields();await renderJournal();await renderBaskets();await renderSummary();
  });
  panel.querySelector("#finance-back").addEventListener("click",()=>{panel.hidden=true;home.forEach(x=>x.hidden=false);});
  panel.querySelector("#sale-return-form").elements.sale_id.addEventListener("change",loadReturnableItems);
  panel.querySelector("#sale-return-form").elements.sale_item_id.addEventListener("change",event=>{
    const item=returnableItems.find(row=>row.id===event.target.value);
    const quantity=panel.querySelector("#sale-return-form").elements.quantity;
    quantity.max=String(item?.remaining_quantity??"");
    if(item&&Number(quantity.value)>item.remaining_quantity)quantity.value=String(item.remaining_quantity);
  });
  panel.querySelector("#sale-return-form").addEventListener("submit",async e=>{
    e.preventDefault();error.textContent="";
    const d=Object.fromEntries(new FormData(e.currentTarget));
    try{const lineId=d.sale_item_id;await recordSaleReturn({sale_id:d.sale_id,return_date:d.return_date,notes:d.notes,items:[{sale_item_id:lineId,quantity:Number(d.quantity),condition_type:d.condition_type}]});e.currentTarget.reset();await loadReturnableItems();await renderJournal();}
    catch(x){error.textContent=x.message||"تعذر تسجيل المرتجع.";}
  });
  panel.querySelector("#stock-adjustment-form").addEventListener("submit",async e=>{
    e.preventDefault();error.textContent="";
    try{await recordStockAdjustment(Object.fromEntries(new FormData(e.currentTarget)));e.currentTarget.reset();await loadChoices();}
    catch(x){error.textContent=x.message||"تعذر تسوية المخزون.";}
  });
}
