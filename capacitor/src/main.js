import './styles.css';
import { openDatabase } from './core/database.js';

const root = document.querySelector('#app');

/** يعرض نتيجة تهيئة قاعدة البيانات مع توضيح أن واجهات الوظائف لم تكتمل بعد. */
async function start() {
  try {
    await openDatabase();
    root.innerHTML = `
      <main class="startup">
        <div class="startup-mark">س</div>
        <h1>سوق الجملة</h1>
        <section class="status">
          <strong>تم تأسيس بيئة التطبيق الجديدة</strong>
          <small>تم فتح اتصال SQLite وإنشاء مخطط الإصدار الحالي عند عدم وجود قاعدة بيانات.</small>
          <p class="error">هذه نسخة تأسيسية للمطورين؛ وحدات الحسابات والمركبات والمبيعات وتسجيل الدخول لم تُنقل بعد.</p>
        </section>
      </main>`;
  } catch (error) {
    root.innerHTML = `
      <main class="startup">
        <div class="startup-mark">س</div>
        <h1>سوق الجملة</h1>
        <section class="status">
          <strong class="error">تعذر تهيئة قاعدة البيانات</strong>
          <small>${escapeHtml(error?.message ?? String(error))}</small>
        </section>
      </main>`;
  }
}

/** يمنع تفسير رسائل الأخطاء على أنها HTML. */
function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, char => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
  })[char]);
}

start();
