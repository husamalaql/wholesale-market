/* يعرض إشعاراً قصيراً بألوان مستقلة لكل نوع، ويتيح إغلاقه بالسحب الأفقي. */
export function showToast(message, type = "info", { shake = false } = {}) {
  const root = document.getElementById("toast-root");
  if (!root) return;
  const safeType = ["success", "error", "info", "warning"].includes(type) ? type : "info";
  root.replaceChildren();
  const toast = document.createElement("div");
  toast.className = shake ? "toast toast-shake" : "toast";
  toast.dataset.type = safeType;
  toast.setAttribute("role", safeType === "error" ? "alert" : "status");
  const text = document.createElement("span");
  text.className = "toast-message";
  text.textContent = String(message);
  toast.append(text);
  root.append(toast);

  let startX = 0, startY = 0, activePointerId = null;
  const dismissalTimer = window.setTimeout(() => {
    if (toast.isConnected) toast.remove();
  }, 5000);

  toast.addEventListener("pointerdown", (event) => {
    if (!event.isPrimary || (event.pointerType === "mouse" && event.button !== 0)) return;
    activePointerId = event.pointerId;
    startX = event.clientX;
    startY = event.clientY;
    toast.setPointerCapture(event.pointerId);
  });
  toast.addEventListener("pointermove", (event) => {
    if (event.pointerId !== activePointerId) return;
    const deltaX = event.clientX - startX;
    const deltaY = event.clientY - startY;
    if (Math.abs(deltaX) <= Math.abs(deltaY) || Math.abs(deltaX) < 8) return;
    toast.style.transition = "none";
    toast.style.transform = `translateX(${deltaX}px)`;
    toast.style.opacity = String(Math.max(.35, 1 - Math.abs(deltaX) / toast.offsetWidth));
  });
  const finishSwipe = (event, cancelled = false) => {
    if (event.pointerId !== activePointerId) return;
    const deltaX = event.clientX - startX;
    activePointerId = null;
    if (!cancelled && Math.abs(deltaX) >= Math.max(72, toast.offsetWidth * .22)) {
      window.clearTimeout(dismissalTimer);
      toast.style.transition = "transform 180ms ease, opacity 180ms ease";
      toast.style.transform = `translateX(${deltaX > 0 ? "110%" : "-110%"})`;
      toast.style.opacity = "0";
      window.setTimeout(() => toast.remove(), 180);
      return;
    }
    toast.style.transition = "transform 180ms ease, opacity 180ms ease";
    toast.style.transform = "";
    toast.style.opacity = "";
  };
  toast.addEventListener("pointerup", (event) => finishSwipe(event));
  toast.addEventListener("pointercancel", (event) => finishSwipe(event, true));
}
