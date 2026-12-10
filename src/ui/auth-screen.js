import { authenticateCurrentDevice, getAuthenticationState, setupInitialManager } from "../auth/auth-service.js";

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

/* يعرض شاشة إعداد المدير لأول مرة أو شاشة دخول المستخدم المرتبط بالجهاز. */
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
  title.textContent = state.needsManagerSetup ? "إعداد المدير الرئيسي" : "تسجيل الدخول";
  const subtitle = document.createElement("p");
  subtitle.className = "auth-subtitle";
  subtitle.textContent = state.needsManagerSetup
    ? "أنشئ حساب المدير وكلمة مروره لتهيئة هذا الجهاز الرئيسي."
    : state.registered
      ? "أدخل كلمة المرور الخاصة بالمستخدم المسجل لهذا الجهاز."
      : "هذا الجهاز غير مسجل لمستخدم. يجب ربطه بحساب من الجهاز الرئيسي.";
  card.append(title, subtitle);

  if (!state.needsManagerSetup && !state.registered) {
    const note = document.createElement("p");
    note.className = "auth-error";
    note.textContent = "لن يتم السماح بالدخول قبل تسجيل الجهاز وربطه بحساب معتمد.";
    card.append(note);
    root.append(card);
    appendAuthUpdate(root);
    return null;
  }

  const form = document.createElement("form");
  form.className = "auth-form";
  const fields = state.needsManagerSetup
    ? [
        { name: "display_name", label: "اسم المدير", autocomplete: "name" },
        { name: "username", label: "اسم المستخدم", autocomplete: "username" },
        { name: "password", label: "كلمة المرور", type: "password", autocomplete: "new-password" },
        { name: "confirm_password", label: "تأكيد كلمة المرور", type: "password", autocomplete: "new-password" }
      ]
    : [{ name: "password", label: "كلمة المرور", type: "password", autocomplete: "current-password" }];
  for (const field of fields) {
    const label = document.createElement("label");
    label.className = "auth-field-label";
    label.textContent = field.label;
    const input = document.createElement("input");
    input.name = field.name;
    input.type = field.type || "text";
    input.autocomplete = field.autocomplete;
    input.required = true;
    if (field.type === "password") input.minLength = 6;
    label.append(input);
    form.append(label);
  }
  const error = document.createElement("p");
  error.className = "auth-error";
  error.setAttribute("role", "alert");
  const submit = document.createElement("button");
  submit.className = "auth-submit";
  submit.type = "submit";
  submit.textContent = state.needsManagerSetup ? "إنشاء حساب المدير" : "دخول";
  form.append(error, submit);
  form.addEventListener("submit", async event => {
    event.preventDefault();
    if (submit.disabled) return;
    const values = Object.fromEntries(new FormData(form).entries());
    submit.disabled = true;
    error.textContent = "";
    try {
      let user;
      if (state.needsManagerSetup) {
        if (values.password !== values.confirm_password) throw new Error("كلمتا المرور غير متطابقتين.");
        user = await setupInitialManager(values);
      } else {
        user = await authenticateCurrentDevice(values.password);
      }
      root.replaceChildren();
      app.hidden = false;
      onAuthenticated(user);
    } catch (exception) {
      error.textContent = exception.message || "تعذر تسجيل الدخول.";
      const password = form.querySelector('[name="password"]');
      if (password) { password.value = ""; password.focus(); }
    } finally {
      submit.disabled = false;
    }
  });
  card.append(form);
  appendAuthUpdate(root);
  form.querySelector("input")?.focus();
  return null;
}
