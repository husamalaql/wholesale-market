import { authenticateCurrentDevice, getAuthenticationState, setupInitialManager } from "../auth/auth-service.js";
import { pairDevice, checkPairingStatus } from "../sync/pairing-service.js";

function appendAuthUpdate(root) {
  const area = document.createElement("div");
  area.className = "auth-update-area";
  const button = document.createElement("button");
  button.type = "button";
  button.className = "auth-update-button";
  button.textContent = "البحث عن تحديث";
  button.addEventListener("click", () => document.querySelector("#check-updates")?.click());
  const version = document.createElement("p");
  version.className = "auth-version";
  version.textContent = document.querySelector("#app-version")?.textContent || "الإصدار : 1.0.1.1";
  area.append(button, version);
  root.append(area);
}
function makeField(name, caption, type = "text", minLength = 0) {
  const label = document.createElement("label");
  label.className = "auth-field-label";
  label.textContent = caption;
  const input = document.createElement("input");
  input.name = name;
  input.type = type;
  input.required = true;
  input.autocomplete = "off";
  if (minLength) input.minLength = minLength;
  label.append(input);
  return { label, input };
}
function showPairForm(card, onDone, showCheck = true, onBack = null) {
  const form = document.createElement("form");
  form.className = "auth-form";
  const address = makeField("address", "عنوان الجهاز الرئيسي (IP:PORT)");
  address.input.placeholder = "مثال: 192.168.1.10:38765";
  address.input.autocapitalize = "off";
  address.input.spellcheck = false;
  const addressHint = document.createElement("small");
  addressHint.className = "auth-field-hint";
  addressHint.textContent = "أدخل عنوان IP للجهاز الرئيسي المتصل بنفس شبكة Wi-Fi، مع المنفذ 38765.";
  const code = makeField("code", "رمز الربط (32 خانة)", "password", 32);
  code.input.maxLength = 32;
  code.input.autocapitalize = "off";
  code.input.spellcheck = false;
  const codeHint = document.createElement("small");
  codeHint.className = "auth-field-hint";
  codeHint.textContent = "أنشئ الرمز من الجهاز الرئيسي عبر: المستخدمون والأجهزة ← إنشاء رمز ربط. الرمز صالح لعشر دقائق ولمحاولة واحدة.";
  const error = document.createElement("p");
  error.className = "auth-error";
  error.setAttribute("role", "alert");
  const submit = document.createElement("button");
  submit.type = "submit";
  submit.className = "auth-submit";
  submit.textContent = "إرسال طلب الربط";
  const check = document.createElement("button");
  check.type = "button";
  check.className = "auth-secondary";
  check.textContent = "التحقق من موافقة المدير";
  check.hidden = !showCheck;
  check.addEventListener("click", async () => {
    check.disabled = true;
    error.textContent = "";
    try {
      const result = await checkPairingStatus();
      if (result.assigned) { await onDone(); return; }
      error.textContent = "طلب الربط بانتظار موافقة المدير على الجهاز الرئيسي.";
    } catch (exception) { error.textContent = exception.message || "تعذر التحقق من حالة الربط."; }
    finally { check.disabled = false; }
  });
  form.append(address.label, addressHint, code.label, codeHint, error, submit);
  form.addEventListener("submit", async event => {
    event.preventDefault();
    submit.disabled = true;
    error.textContent = "";
    try {
      await pairDevice(address.input.value, code.input.value);
      code.input.value = "";
      error.textContent = "تم إرسال طلب الربط. وافق على الجهاز من لوحة المدير ثم اضغط التحقق.";
      check.hidden = false;
    } catch (exception) { error.textContent = exception.message || "تعذر ربط الجهاز."; }
    finally { submit.disabled = false; }
  });
  card.append(form, check);
  if (onBack) {
    const back = document.createElement("button");
    back.type = "button";
    back.className = "auth-secondary";
    back.textContent = "العودة إلى إعداد الجهاز الرئيسي";
    back.addEventListener("click", onBack);
    card.append(back);
  }
}

/* يعرض إعداد الجهاز الرئيسي أو ربط الجهاز الفرعي أو تسجيل دخول المستخدم المعتمد. */
export async function initializeAuthScreen(onAuthenticated) {
  const root = document.getElementById("auth-root");
  const app = document.querySelector(".app-shell");
  app.hidden = true;
  root.replaceChildren();
  const state = await getAuthenticationState();
  const card = document.createElement("section");
  card.className = "auth-card";
  const title = document.createElement("h1");
  title.className = "auth-title";
  title.textContent = state.needsManagerSetup ? "إعداد المدير الرئيسي" : state.needsDeviceRegistration ? "تسجيل الجهاز الفرعي" : "تسجيل الدخول";
  const subtitle = document.createElement("p");
  subtitle.className = "auth-subtitle";
  subtitle.textContent = state.needsManagerSetup
    ? "أنشئ حساب المدير وكلمة مروره لتهيئة الجهاز الرئيسي."
    : state.needsDeviceRegistration
      ? "أدخل عنوان الجهاز الرئيسي ورمز الربط ثم انتظر اعتماد المدير."
      : "أدخل كلمة المرور الخاصة بالمستخدم المسجل لهذا الجهاز.";
  card.append(title, subtitle);

  if (state.needsDeviceRegistration) {
    showPairForm(card, () => initializeAuthScreen(onAuthenticated), true);
    root.append(card);
    appendAuthUpdate(root);
    return null;
  }
  if (state.needsManagerSetup) {
    const form = document.createElement("form");
    form.className = "auth-form";
    const name = makeField("display_name", "اسم المدير");
    const username = makeField("username", "اسم المستخدم");
    const password = makeField("password", "كلمة المرور", "password");
    const confirm = makeField("confirm_password", "تأكيد كلمة المرور", "password");
    const error = document.createElement("p");
    error.className = "auth-error";
    error.setAttribute("role", "alert");
    const submit = document.createElement("button");
    submit.type = "submit";
    submit.className = "auth-submit";
    submit.textContent = "إنشاء حساب المدير";
    form.append(name.label, username.label, password.label, confirm.label, error, submit);
    form.addEventListener("submit", async event => {
      event.preventDefault();
      submit.disabled = true;
      error.textContent = "";
      const values = Object.fromEntries(new FormData(form).entries());
      try {
        if (values.password !== values.confirm_password) throw new Error("كلمتا المرور غير متطابقتين.");
        const user = await setupInitialManager({
          username: values.username,
          displayName: values.display_name,
          password: values.password
        });
        root.replaceChildren();
        app.hidden = false;
        onAuthenticated(user);
      } catch (exception) { error.textContent = exception.message || "تعذر إعداد المدير."; }
      finally { submit.disabled = false; }
    });
    const pairToggle = document.createElement("button");
    pairToggle.type = "button";
    pairToggle.className = "auth-secondary";
    pairToggle.textContent = "تسجيل هذا الجهاز كجهاز فرعي";
    const pairCard = document.createElement("section");
    pairCard.className = "auth-pair-card";
    pairCard.hidden = true;
    pairToggle.addEventListener("click", () => {
      form.hidden = true;
      pairToggle.hidden = true;
      pairCard.hidden = false;
      showPairForm(pairCard, () => initializeAuthScreen(onAuthenticated), false, () => {
        pairCard.replaceChildren();
        pairCard.hidden = true;
        form.hidden = false;
        pairToggle.hidden = false;
      });
    });
    card.append(form, pairToggle, pairCard);
    root.append(card);
    appendAuthUpdate(root);
    return null;
  }
  if (!state.registered) {
    const note = document.createElement("p");
    note.className = "auth-error";
    note.textContent = "هذا الجهاز غير مسجل. أعد ربطه بالجهاز الرئيسي.";
    card.append(note);
    root.append(card);
    appendAuthUpdate(root);
    return null;
  }

  const form = document.createElement("form");
  form.className = "auth-form";
  const password = makeField("password", "كلمة المرور", "password");
  const error = document.createElement("p");
  error.className = "auth-error";
  error.setAttribute("role", "alert");
  const submit = document.createElement("button");
  submit.type = "submit";
  submit.className = "auth-submit";
  submit.textContent = "دخول";
  form.append(password.label, error, submit);
  form.addEventListener("submit", async event => {
    event.preventDefault();
    if (submit.disabled) return;
    submit.disabled = true;
    error.textContent = "";
    try {
      const user = await authenticateCurrentDevice(password.input.value);
      root.replaceChildren();
      app.hidden = false;
      onAuthenticated(user);
    } catch (exception) {
      error.textContent = exception.message || "تعذر تسجيل الدخول.";
      password.input.value = "";
      password.input.focus();
    } finally { submit.disabled = false; }
  });
  card.append(form);
  root.append(card);
  appendAuthUpdate(root);
  password.input.focus();
  return null;
}
