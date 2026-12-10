import { assignUserToDevice, createManagedUser, listManagedUsers, listRegisteredDevices } from "./auth/auth-service.js";
import { createPairingCode, getPairingServerInfo } from "./sync/pairing-service.js";
import { showToast } from "./ui/toast.js";
import { initializeDatabase } from "./storage/database.js";

/* تتيح للمدير إنشاء حسابات الدلالين والصندوق ومراجعة الأجهزة المرتبطة. */
export function initializeUsersScreen(manager) {
  const panel = document.querySelector("#users-screen");
  const form = panel.querySelector("#user-form");
  const list = panel.querySelector("#users-list");
  const devices = panel.querySelector("#registered-devices");
  const error = panel.querySelector("#user-error");
  const pairingCode = panel.querySelector("#pairing-code-value");
  const pairingInfo = panel.querySelector("#pairing-server-info");
  const deviceSelect = panel.querySelector("#pair-device-select");
  const userSelect = panel.querySelector("#pair-user-select");
  const home = [...document.querySelectorAll(".welcome-panel,main > .management-panel:not(#users-screen):not(#shipments-screen):not(#sales-screen):not(#finance-screen),main > .section-heading,.module-grid,.system-status")];

  async function loadBrokers() {
    const db = await initializeDatabase();
    const result = await db.query("SELECT id,name FROM brokers WHERE is_active=1 ORDER BY name");
    const select = form.querySelector('[name="broker_id"]');
    select.replaceChildren();
    const empty = document.createElement("option");
    empty.value = "";
    empty.textContent = "اختر الدلال";
    select.append(empty);
    for (const broker of result.values ?? []) {
      const option = document.createElement("option");
      option.value = broker.id;
      option.textContent = broker.name;
      select.append(option);
    }
  }

  async function render() {
    list.replaceChildren();
    devices.replaceChildren();
    const [users, registered] = await Promise.all([listManagedUsers(manager), listRegisteredDevices(manager)]);
    for (const user of users) {
      const row = document.createElement("article");
      row.className = "record-card";
      const details = document.createElement("div");
      details.className = "record-details";
      const title = document.createElement("strong");
      title.textContent = user.display_name + " — " + ({ manager: "مدير", broker: "دلال", cashier: "الصندوق" }[user.role] || user.role);
      const meta = document.createElement("span");
      meta.textContent = "اسم المستخدم: " + user.username + (user.broker_name ? " • " + user.broker_name : "");
      const device = document.createElement("span");
      device.textContent = user.device_id ? "الجهاز: " + (user.device_name || user.device_id) : "لم يُربط بجهاز بعد";
      details.append(title, meta, device);
      row.append(details);
      list.append(row);
    }
    deviceSelect.replaceChildren();
    userSelect.replaceChildren();
    const pendingDevices = registered.filter(item => item.pairing_status === "pending");
    for (const item of pendingDevices) {
      const option = document.createElement("option");
      option.value = item.id;
      option.textContent = item.device_name || item.id;
      deviceSelect.append(option);
    }
    for (const user of users.filter(item => item.role !== "manager" && Number(item.is_active) === 1)) {
      const option = document.createElement("option");
      option.value = user.id;
      option.textContent = user.display_name + (user.role === "broker" ? " — دلال" : " — الصندوق");
      userSelect.append(option);
    }
    panel.querySelector("#pair-device-assign").disabled = !pendingDevices.length || !userSelect.options.length;
    for (const item of registered) {
      const row = document.createElement("article");
      row.className = "record-card";
      const details = document.createElement("div");
      details.className = "record-details";
      const title = document.createElement("strong");
      title.textContent = item.device_name || item.id;
      const meta = document.createElement("span");
      meta.textContent = (item.device_role === "master" ? "الجهاز الرئيسي" : "جهاز فرعي") + " • " + (item.display_name || (item.pairing_status === "pending" ? "بانتظار موافقة المدير" : "غير مرتبط بمستخدم"));
      details.append(title, meta);
      row.append(details);
      devices.append(row);
    }
    if (!users.length) {
      const empty = document.createElement("p");
      empty.className = "empty-state";
      empty.textContent = "لا توجد حسابات مستخدمين.";
      list.append(empty);
    }
  }

  document.querySelector("#users-module").onclick = async () => {
    await loadBrokers();
    home.forEach(element => { element.hidden = true; });
    panel.hidden = false;
    await render();
  };
  panel.querySelector("#users-back").onclick = () => {
    panel.hidden = true;
    home.forEach(element => { element.hidden = false; });
  };
  form.querySelector('[name="role"]').onchange = () => {
    form.querySelector('[data-field="broker_id"]').hidden = form.querySelector('[name="role"]').value !== "broker";
  };
  panel.querySelector("#pairing-code-create").onclick = async () => {
    try {
      const code = await createPairingCode(manager);
      pairingCode.textContent = code;
      const info = getPairingServerInfo();
      pairingInfo.textContent = "عناوين الجهاز الرئيسي: " + (info?.addresses || []).map(ip => ip + ":" + (info.port || 38765)).join(" ، ");
      showToast("تم إنشاء رمز ربط صالح لعشر دقائق ولمرة واحدة.", "success");
    } catch (exception) { showToast(exception.message || "تعذر إنشاء رمز الربط.", "error"); }
  };
  panel.querySelector("#pair-device-assign").onclick = async () => {
    try {
      await assignUserToDevice(manager, deviceSelect.value, userSelect.value);
      await render();
      showToast("تم اعتماد الجهاز وربطه بحساب المستخدم.", "success");
    } catch (exception) { showToast(exception.message || "تعذر اعتماد الجهاز.", "error"); }
  };
  form.onsubmit = async event => {
    event.preventDefault();
    error.textContent = "";
    const data = Object.fromEntries(new FormData(form).entries());
    try {
      await createManagedUser(manager, data);
      form.reset();
      form.querySelector('[data-field="broker_id"]').hidden = true;
      await render();
      showToast("تم إنشاء حساب المستخدم.", "success");
    } catch (exception) {
      error.textContent = exception.message || "تعذر إنشاء حساب المستخدم.";
    }
  };
}
