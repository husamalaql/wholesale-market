import { Capacitor } from "@capacitor/core";
import { LiveUpdate } from "@capawesome/capacitor-live-update";
import { initializeDatabase } from "./storage/database.js";
import { deactivateParty, listParties, saveParty } from "./data/parties.js";
import { validateParty } from "./data/party-validation.js";
import { initializeShipmentScreen } from "./shipments-ui.js";
import { initializeSalesScreen } from "./sales-ui.js";
import { initializeFinanceScreen } from "./finance-ui.js";
import { showToast } from "./ui/toast.js";
import { showDialog } from "./ui/dialog.js";
import { APP_VERSION } from "./platform/version.js";
import { createUpdateService } from "./platform/update-service.js";
import { initializeAuthScreen } from "./ui/auth-screen.js";
import { initializeUsersScreen } from "./users-ui.js";
import { startMasterPairingServer } from "./sync/pairing-service.js";

document.querySelector("#app-version").textContent = `الإصدار : ${APP_VERSION}`;
const updateService = createUpdateService();
const updateButton = document.querySelector("#check-updates");
updateButton.addEventListener("click", async () => {
  if (updateButton.disabled) return;
  updateButton.disabled = true;
  updateButton.dataset.state = "checking";
  updateButton.textContent = "جارٍ البحث عن تحديث...";
  try {
    const result = await updateService.checkForUpdate();
    if (!result.available) {
      updateButton.dataset.state = "current";
      updateButton.textContent = "لا يوجد تحديث";
      showToast("التطبيق محدث إلى آخر إصدار متاح.", "success");
      return;
    }
    if (result.type === "apk") {
      updateButton.dataset.state = "available";
      updateButton.textContent = "يوجد تحديث";
      const answer = await showDialog({
        title: "تحديث تطبيق جديد",
        message: `يتوفر إصدار APK جديد ${result.version}. سيتم تنزيل الملف المتوافق مع هذا الجهاز والتحقق منه قبل التثبيت.`,
        details: result.notes || "",
        type: "info",
        actions: [
          { label: result.downloaded ? "تثبيت التحديث" : "تنزيل التحديث", value: "apply", type: "success" },
          { label: "لاحقاً", value: "later", type: "info" }
        ]
      });
      if (answer === "apply") {
        updateButton.dataset.state = "applying";
        updateButton.textContent = "جارٍ تنزيل التحديث";
        await updateService.applyPendingUpdate();
      }
      return;
    }
    updateButton.dataset.state = "available";
    updateButton.textContent = "يوجد تحديث";
    const answer = await showDialog({ title: "تحديث جديد متاح", message: `يتوفر تحديث لواجهة التطبيق بالإصدار ${result.version}. هل تريد تنزيله وتطبيقه الآن؟`, type: "info", actions: [{ label: "تطبيق التحديث", value: "apply", type: "success" }, { label: "لاحقاً", value: "later", type: "info" }] });
    if (answer === "apply") {
      updateButton.dataset.state = "applying";
      updateButton.textContent = "جارٍ تطبيق التحديث";
      await updateService.applyPendingUpdate();
    }
  } catch (error) {
    updateButton.dataset.state = "idle";
    updateButton.textContent = "البحث عن تحديث";
    showToast(error.message || "تعذر التحقق من التحديث.", "error");
  } finally {
    updateButton.disabled = false;
    if (updateButton.dataset.state === "checking") {
      updateButton.dataset.state = "idle";
      updateButton.textContent = "البحث عن تحديث";
    }
  }
});

const databaseStatus = document.querySelector("#database-status");
const recordsList = document.querySelector("#records-list");
const recordForm = document.querySelector("#record-form");
const formFields = document.querySelector("#form-fields");
const formError = document.querySelector("#form-error");
const searchInput = document.querySelector("#record-search");

const definitions = {
  suppliers: {
    title: "الموردون",
    singular: "مورد",
    empty: "لا يوجد موردون مسجلون.",
    fields: [
      { name: "name", label: "اسم المورد", required: true },
      { name: "phone", label: "رقم الهاتف", type: "tel" },
      { name: "address", label: "العنوان" }
    ]
  },
  customers: {
    title: "العملاء",
    singular: "عميل",
    empty: "لا يوجد عملاء مسجلون.",
    fields: [
      { name: "name", label: "اسم العميل", required: true },
      { name: "phone", label: "رقم الهاتف", type: "tel" },
      { name: "address", label: "العنوان" }
    ]
  },
  brokers: {
    title: "الدلالون",
    singular: "دلال",
    empty: "لا يوجد دلالون مسجلون.",
    fields: [
      { name: "name", label: "اسم الدلال", required: true },
      { name: "phone", label: "رقم الهاتف", type: "tel" }
    ]
  },
  products: {
    title: "المنتجات",
    singular: "منتج",
    empty: "لا توجد منتجات مسجلة.",
    fields: [
      { name: "name", label: "اسم المنتج", required: true },
      { name: "unit_name", label: "وحدة البيع", required: true, defaultValue: "كيس" }
    ]
  }
};

let currentEntity = "suppliers";
let editingId = null;
let databaseReady = false;

/** ينشئ عناصر النموذج من تعريفات الحقول دون إدراج قيم المستخدم كنص HTML. */
function buildForm(entity, values = {}) {
  formFields.replaceChildren();
  for (const field of definitions[entity].fields) {
    const wrapper = document.createElement("label");
    wrapper.className = "form-field";
    const caption = document.createElement("span");
    caption.textContent = field.label;
    const input = document.createElement("input");
    input.name = field.name;
    input.type = field.type ?? "text";
    input.required = Boolean(field.required);
    input.value = values[field.name] ?? field.defaultValue ?? "";
    input.autocomplete = "off";
    wrapper.append(caption, input);
    formFields.append(wrapper);
  }
}

/** يعرض السجلات النشطة ويضيف أزرار التحرير والتعطيل لكل سجل. */
async function renderRecords() {
  if (!databaseReady) return;
  recordsList.replaceChildren();
  try {
    const records = await listParties(currentEntity, searchInput.value);
    document.querySelector("#records-count").textContent = `عدد ${definitions[currentEntity].title}: ${records.length}`;
    if (!records.length) {
      const empty = document.createElement("p");
      empty.className = "empty-state";
      empty.textContent = definitions[currentEntity].empty;
      recordsList.append(empty);
      return;
    }
    for (const record of records) {
      const card = document.createElement("article");
      card.className = "record-card";
      const details = document.createElement("div");
      details.className = "record-details";
      const name = document.createElement("strong");
      name.textContent = record.name;
      const secondary = document.createElement("span");
      secondary.textContent = currentEntity === "products"
        ? record.unit_name
        : [record.phone, record.address].filter(Boolean).join(" • ") || "لا توجد تفاصيل إضافية";
      details.append(name, secondary);
      const actions = document.createElement("div");
      actions.className = "record-actions";
      const edit = document.createElement("button");
      edit.type = "button";
      edit.className = "quiet-button";
      edit.textContent = "تعديل";
      edit.addEventListener("click", () => openEditor(record));
      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "danger-button";
      remove.textContent = "تعطيل";
      remove.addEventListener("click", async () => {
        const answer = await showDialog({ title: "تأكيد تعطيل السجل", message: `تعطيل السجل «${record.name}»؟ سيبقى محفوظاً لحماية العمليات السابقة.`, type: "warning", actions: [{ label: "تعطيل", value: "confirm", type: "warning" }, { label: "إلغاء", value: "cancel", type: "info" }] });
        if (answer !== "confirm") return;
        try {
          await deactivateParty(currentEntity, record.id);
          await renderRecords();
          showToast("تم تعطيل السجل.", "success");
        } catch (error) {
          showToast(error.message || "تعذر تعطيل السجل.", "error");
          showFormError(error.message || "تعذر تعطيل السجل.");
        }
      });
      actions.append(edit, remove);
      card.append(details, actions);
      recordsList.append(card);
    }
  } catch (error) {
    console.error("تعذر تحميل السجلات:", error);
    document.querySelector("#records-count").textContent = "تعذر تحميل البيانات.";
  }
}

/** يفتح نموذج الإضافة أو يملؤه ببيانات السجل المطلوب تعديله. */
function openEditor(record = null) {
  editingId = record?.id ?? null;
  buildForm(currentEntity, record ?? {});
  document.querySelector("#form-title").textContent = editingId
    ? `تعديل ${definitions[currentEntity].singular}`
    : `إضافة ${definitions[currentEntity].singular}`;
  formError.textContent = "";
  recordForm.hidden = false;
  formFields.querySelector("input")?.focus();
}

/** يخفي النموذج ويعيد وضع الإضافة الافتراضي. */
function closeEditor() {
  recordForm.reset();
  recordForm.hidden = true;
  editingId = null;
  formError.textContent = "";
}

function showFormError(message) {
  formError.textContent = message;
  recordForm.hidden = false;
}

/** يبدل نوع البيانات النشط ويحدث أزرار التبويب والقائمة. */
async function selectEntity(entity) {
  if (!definitions[entity]) return;
  currentEntity = entity;
  closeEditor();
  document.querySelectorAll(".entity-tab").forEach((tab) => {
    const selected = tab.dataset.entity === entity;
    tab.classList.toggle("active", selected);
    tab.setAttribute("aria-pressed", String(selected));
  });
  searchInput.value = "";
  searchInput.placeholder = entity === "products" ? "ابحث باسم المنتج أو الوحدة" : "ابحث بالاسم أو الهاتف";
  await renderRecords();
}

document.querySelectorAll(".entity-tab").forEach((tab) => {
  tab.addEventListener("click", () => selectEntity(tab.dataset.entity));
});
document.querySelector("#add-record").addEventListener("click", () => openEditor());
document.querySelector("#cancel-edit").addEventListener("click", closeEditor);
searchInput.addEventListener("input", renderRecords);

recordForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  const values = Object.fromEntries(new FormData(recordForm).entries());
  const validation = validateParty(currentEntity, values);
  if (!validation.valid) {
    showFormError(validation.message);
    return;
  }
  try {
    await saveParty(currentEntity, values, editingId);
    closeEditor();
    await renderRecords();
    showToast("تم حفظ البيانات بنجاح.", "success");
  } catch (error) {
    showFormError(error.message || "تعذر حفظ البيانات.");
  }
});

/* يطبق صلاحيات واجهة كل دور بعد نجاح مصادقة الجهاز والمستخدم. */
function applyRoleAccess(user) {
  const badge = document.querySelector("#device-role");
  badge.textContent = user.role === "manager" ? "المدير الرئيسي" : user.role === "broker" ? "الدلال" : "الصندوق";
  if (user.role === "broker") {
    document.querySelector(".management-panel[aria-labelledby='management-title']")?.setAttribute("hidden", "");
    document.querySelector("#shipments-module")?.setAttribute("hidden", "");
    document.querySelector("#finance-module")?.setAttribute("hidden", "");
    document.querySelector("#finance-screen")?.setAttribute("hidden", "");
    document.querySelector("#users-module")?.setAttribute("hidden", "");
  } else if (user.role === "cashier") {
    document.querySelector(".management-panel[aria-labelledby='management-title']")?.setAttribute("hidden", "");
    document.querySelector("#shipments-module")?.setAttribute("hidden", "");
    document.querySelector("#sales-module")?.setAttribute("hidden", "");
    document.querySelector("#sales-screen")?.setAttribute("hidden", "");
    document.querySelector("#users-module")?.setAttribute("hidden", "");
  }
}

/* يهيئ SQLite ثم يطلب مصادقة المستخدم المخصص لهذا الجهاز قبل إظهار بيانات النظام. */
async function startApplication() {
  try {
    if (Capacitor.isNativePlatform()) {
      try { await LiveUpdate.ready(); }
      catch (error) { console.error("تعذر تأكيد جاهزية حزمة OTA:", error); }
    }
    await initializeDatabase();
    await initializeAuthScreen((user) => {
      databaseReady = true;
      applyRoleAccess(user);
      initializeShipmentScreen();
      initializeSalesScreen(user);
      initializeFinanceScreen();
      if (user.role === "manager") {
        initializeUsersScreen(user);
        startMasterPairingServer(user).then(info => {
          document.querySelector("#sync-status").textContent = "خادم تسجيل الأجهزة جاهز: " + (info.addresses || []).map(ip => ip + ":" + info.port).join(" ، ");
        }).catch(error => {
          document.querySelector("#sync-status").textContent = error.message || "تعذر تشغيل خادم تسجيل الأجهزة.";
        });
      }
      databaseStatus.textContent = "SQLite جاهزة على هذا الجهاز.";
      databaseStatus.dataset.state = "ready";
      renderRecords();
    });
  } catch (error) {
    console.error("تعذر تهيئة قاعدة البيانات أو المصادقة:", error);
    showToast(error.message || "تعذر تهيئة قاعدة البيانات.", "error");
    databaseStatus.textContent = "تعذر فتح SQLite. تحقق من تشغيل التطبيق على Android.";
    databaseStatus.dataset.state = "error";
    document.querySelector("#records-count").textContent = "إدارة البيانات متاحة بعد تشغيل قاعدة البيانات.";
  }
}

startApplication();
