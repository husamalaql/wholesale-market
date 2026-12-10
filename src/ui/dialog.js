/* يحتفظ بمرجع إغلاق النافذة الحالية لإغلاقها من تدفقات التحديث. */
let activeDialogClose = null;

export function closeDialog(value = "close") {
  activeDialogClose?.(value);
}

/* يعرض نافذة رسائل موحدة تبقى في المقدمة ولا تغلق بالنقر خارجها. */
export function showDialog({ title, message = "", details = "", type = "info", actions = [], body = null }) {
  const root = document.getElementById("dialog-root");
  if (!root) return Promise.resolve("close");
  root.replaceChildren();
  root.hidden = false;
  const dialog = document.createElement("dialog");
  dialog.className = "market-message-dialog";
  dialog.dataset.type = type;
  dialog.dir = "rtl";
  const panel = document.createElement("section");
  panel.className = "market-message-panel";
  const content = document.createElement("div");
  content.className = "market-message-content";
  const heading = document.createElement("h2");
  heading.className = "market-message-title";
  heading.textContent = String(title);
  content.append(heading);
  if (message) {
    const text = document.createElement("p");
    text.className = "market-message-text";
    text.textContent = String(message);
    content.append(text);
  }
  if (details) {
    const extra = document.createElement("p");
    extra.className = "market-message-details";
    extra.textContent = String(details);
    content.append(extra);
  }
  if (body) content.append(body);
  const actionsElement = document.createElement("div");
  actionsElement.className = "market-message-actions";
  const toastRoot = document.getElementById("toast-root");
  const toastPlaceholder = toastRoot ? document.createComment("toast-root-placeholder") : null;
  if (toastRoot) { toastRoot.before(toastPlaceholder); dialog.append(toastRoot); }

  let resolveResult;
  let settled = false;
  const result = new Promise(resolve => { resolveResult = resolve; });
  const close = value => {
    if (settled) return;
    settled = true;
    if (dialog.open) dialog.close();
    if (toastRoot) {
      if (toastPlaceholder?.parentNode) toastPlaceholder.replaceWith(toastRoot);
      else if (dialog.contains(toastRoot)) document.body.append(toastRoot);
    }
    dialog.remove();
    root.hidden = true;
    if (activeDialogClose === close) activeDialogClose = null;
    resolveResult(value);
  };
  const buttons = actions.length ? actions : [{ label: "إغلاق", value: "close", type }];
  for (const [index, action] of buttons.entries()) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = index === 0 ? "market-message-primary" : "market-message-secondary";
    button.dataset.type = action.type || type;
    button.textContent = String(action.label);
    button.addEventListener("click", async () => {
      button.disabled = true;
      try {
        const shouldClose = await action.onClick?.();
        if (shouldClose === false) { button.disabled = false; return; }
        close(action.value);
      } catch (error) {
        button.disabled = false;
        throw error;
      }
    });
    actionsElement.append(button);
  }
  panel.append(content, actionsElement);
  dialog.append(panel);
  root.append(dialog);
  dialog.addEventListener("cancel", event => {
    event.preventDefault();
    close("back");
  });
  activeDialogClose = close;
  dialog.showModal();
  return result;
}
