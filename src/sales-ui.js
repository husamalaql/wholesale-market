import { createSale, getSale, listAvailableSaleItems, listSales } from "./data/sales.js";
import { initializeDatabase } from "./storage/database.js";
import { listFinancialAccounts } from "./data/finance.js";
import { showToast } from "./ui/toast.js";
import { showDialog } from "./ui/dialog.js";

/** تهيئ شاشة المبيعات ونماذجها وتربطها بوظائف SQLite. */
export function initializeSalesScreen(currentUser = null) {
  const panel = document.querySelector("#sales-screen");
  const home = [...document.querySelectorAll(".welcome-panel,main > .management-panel:not(#shipments-screen):not(#users-screen):not(#sales-screen):not(#users-screen),main > .section-heading,.module-grid,.system-status")];
  const list = panel.querySelector("#sales-list");
  const form = panel.querySelector("#sale-form");
  const rows = panel.querySelector("#sale-items");
  const error = panel.querySelector("#sale-error");
  const search = panel.querySelector("#sale-search");
  const filter = panel.querySelector("#sale-type-filter");
  let stock = [];

  async function loadChoices() {
    const db = await initializeDatabase();
    const [customers, brokers, accounts] = await Promise.all([
      db.query("SELECT id,name FROM customers WHERE is_active=1 ORDER BY name"),
      db.query("SELECT id,name FROM brokers WHERE is_active=1 ORDER BY name"),
      listFinancialAccounts()
    ]);
    const customerSelect = form.querySelector('[name="customer_id"]');
    const brokerSelect = form.querySelector('[name="broker_id"]');
    customerSelect.replaceChildren(new Option("بدون تحديد", ""));
    (customers.values ?? []).forEach(x => customerSelect.add(new Option(x.name, x.id)));
    brokerSelect.replaceChildren(new Option("بدون تحديد", ""));
    (brokers.values ?? []).forEach(x => brokerSelect.add(new Option(x.name, x.id)));
    if (currentUser?.role === "broker") {
      brokerSelect.value = currentUser.broker_id || "";
      brokerSelect.disabled = true;
    }
    const accountSelect = form.querySelector('[name="financial_account_id"]');
    accountSelect.replaceChildren(new Option("اختر حساب القبض", ""));
    accounts.forEach(x => accountSelect.add(new Option(x.name, x.id)));
    stock = await listAvailableSaleItems();
  }

  function field(label, name, value, type = "number") {
    const wrapper = document.createElement("label");
    wrapper.className = "form-field";
    const caption = document.createElement("span");
    caption.textContent = label;
    const input = document.createElement("input");
    input.name = name;
    input.type = type;
    input.value = value;
    input.min = "0";
    input.step = "1";
    input.required = true;
    wrapper.append(caption, input);
    return wrapper;
  }

  function addItemRow() {
    const row = document.createElement("div");
    row.className = "sale-item-row";
    const productLabel = document.createElement("label");
    productLabel.className = "form-field";
    const caption = document.createElement("span");
    caption.textContent = "المنتج / الشحنة";
    const select = document.createElement("select");
    select.name = "shipment_item_id";
    select.required = true;
    select.add(new Option("اختر مخزوناً متاحاً", ""));
    stock.forEach(item => {
      const label = `${item.product_name} — ${item.supplier_name} — ${item.reference_no || item.received_at} (متبقي ${item.available_quantity})`;
      select.add(new Option(label, item.shipment_item_id));
    });
    productLabel.append(caption, select);
    const quantity = field("الكمية", "quantity", "1");
    quantity.querySelector("input").min = "1";
    quantity.querySelector("input").max = "1";
    const price = field("سعر الكيس", "unit_price_minor", "", "number");
    const market = field("عمولة السوق", "market_commission_minor", "0");
    const broker = field("عمولة الدلال", "broker_commission_minor", "0");
    const remove = document.createElement("button");
    remove.type = "button";
    remove.className = "danger-button";
    remove.textContent = "إزالة";
    remove.addEventListener("click", () => row.remove());
    select.addEventListener("change", () => {
      const chosen = stock.find(x => x.shipment_item_id === select.value);
      quantity.querySelector("input").max = String(chosen?.available_quantity ?? 1);
    });
    row.append(productLabel, quantity, price, market, broker, remove);
    rows.append(row);
  }

  function resetForm() {
    form.reset();
    rows.replaceChildren();
    form.hidden = true;
    error.textContent = "";
  }

  function syncCustomerRequirement() {
    form.querySelector('[name="customer_id"]').required = form.querySelector('[name="sale_type"]').value === "credit";
  }

  function syncCashAccountRequirement() {
    form.querySelector('[name="financial_account_id"]').required = form.querySelector('[name="sale_type"]').value === "cash";
  }

  async function openForm() {
    await loadChoices();
    form.reset();
    rows.replaceChildren();
    form.querySelector('[name="sold_at"]').value = new Date().toISOString().slice(0, 10);
    syncCustomerRequirement();
    syncCashAccountRequirement();
    addItemRow();
    error.textContent = "";
    form.hidden = false;
  }

  function money(value) {
    return new Intl.NumberFormat("en-US", { maximumFractionDigits: 0 }).format(Number(value || 0));
  }

  async function render() {
    list.replaceChildren();
    try {
      const records = await listSales(search.value, filter.value, currentUser?.role === "broker" ? currentUser.broker_id : null);
      panel.querySelector("#sales-count").textContent = "عدد الفواتير: " + records.length;
      if (!records.length) {
        const empty = document.createElement("p");
        empty.className = "empty-state";
        empty.textContent = "لا توجد فواتير مطابقة.";
        list.append(empty);
        return;
      }
      records.forEach(record => {
        const card = document.createElement("article");
        card.className = "record-card";
        const details = document.createElement("div");
        details.className = "record-details";
        const title = document.createElement("strong");
        title.textContent = record.sale_no;
        const meta = document.createElement("span");
        meta.textContent = `${record.sold_at} • ${record.sale_type === "cash" ? "نقدي" : "آجل"} • ${record.customer_name || "عميل غير محدد"}`;
        const total = document.createElement("span");
        total.textContent = `الإجمالي: ${money(record.gross_total)} • عمولة السوق: ${money(record.market_commission_total)} • عمولة الدلال: ${money(record.broker_commission_total)}`;
        details.append(title, meta, total);
        const actions = document.createElement("div");
        actions.className = "record-actions";
        const view = document.createElement("button");
        view.type = "button";
        view.className = "quiet-button";
        view.textContent = "التفاصيل";
        view.addEventListener("click", async () => {
          const sale = await getSale(record.id, currentUser?.role === "broker" ? currentUser.broker_id : null);
          if (!sale) return;
          const lines = sale.items.map(item =>
            `${item.product_name} — ${item.supplier_name} — كمية ${item.quantity} × ${money(item.unit_price_minor)}`
          );
          await showDialog({ title: "تفاصيل الفاتورة " + sale.sale_no, message: `الفاتورة: ${sale.sale_no}\nالتاريخ: ${sale.sold_at}\nالنوع: ${sale.sale_type === "cash" ? "نقدي" : "آجل"}\nالعميل: ${sale.customer_name || "غير محدد"}\nالدلال: ${sale.broker_name || "غير محدد"}\n\n${lines.join("\n")}\n\nالإجمالي: ${money(sale.items.reduce((sum, item) => sum + item.quantity * item.unit_price_minor, 0))}`, type: "info", actions: [{ label: "إغلاق", value: "close", type: "info" }] });
        });
        actions.append(view);
        card.append(details, actions);
        list.append(card);
      });
    } catch (reason) {
      error.textContent = reason.message || "تعذر تحميل الفواتير.";
    }
  }

  document.querySelector("#sales-module").addEventListener("click", async () => {
    await loadChoices();
    home.forEach(element => element.hidden = true);
    panel.hidden = false;
    await render();
  });
  panel.querySelector("#sale-back").addEventListener("click", () => {
    panel.hidden = true;
    home.forEach(element => element.hidden = false);
    resetForm();
  });
  panel.querySelector("#sale-add").addEventListener("click", openForm);
  panel.querySelector("#sale-cancel").addEventListener("click", resetForm);
  panel.querySelector("#sale-add-item").addEventListener("click", addItemRow);
  search.addEventListener("input", render);
  filter.addEventListener("change", render);

  form.querySelector('[name="sale_type"]').addEventListener("change", () => { syncCustomerRequirement(); syncCashAccountRequirement(); });

  form.addEventListener("submit", async event => {
    event.preventDefault();
    const items = [...rows.querySelectorAll(".sale-item-row")].map(row => ({
      shipment_item_id: row.querySelector('[name="shipment_item_id"]').value,
      quantity: Number(row.querySelector('[name="quantity"]').value),
      unit_price_minor: Number(row.querySelector('[name="unit_price_minor"]').value),
      market_commission_minor: Number(row.querySelector('[name="market_commission_minor"]').value),
      broker_commission_minor: Number(row.querySelector('[name="broker_commission_minor"]').value)
    }));
    const data = Object.fromEntries(new FormData(form).entries());
    data.items = items;
    if (currentUser?.role === "broker") data.broker_id = currentUser.broker_id;
    try {
      const saved = await createSale(data);
      resetForm();
      await render();
      showToast("تم حفظ الفاتورة " + saved.sale_no, "success");
    } catch (reason) {
      error.textContent = reason.message || "تعذر حفظ الفاتورة.";
    }
  });
}
