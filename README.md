# سوق الجملة – Flutter

بداية مشروع Flutter مع صفحة فارغة ونظام تحديث هجين:
- تحديث Dart عبر Shorebird.
- تحديث Android الأصلي عبر APK منشور في GitHub Releases.
- فصل الواجهة وحالة العرض والخدمات وفق MVVM.
- أنماط مستقلة للأزرار والنصوص وToast ونوافذ الرسائل وأحجام الخطوط.

## ترقيم الإصدارات
قيمة الإصدار الظاهرة في `lib/core/constants/app_version.dart`.
- تحديث Dart: زيادة الجزء الرابع، مثل `1.0.0.1` إلى `1.0.0.2`.
- APK جديد: زيادة الجزء الثالث وإعادة الرابع إلى 1، مثل `1.0.0.2` إلى `1.0.1.1`.
- عند إصدار APK حدّث كذلك `version` في `pubspec.yaml`، مثال `1.0.1+2`.

## تهيئة منصة Android
المستودع كان فارغاً، لذلك لا توجد ملفات منصة أو إعدادات SDK سابقة. بعد تثبيت Flutter:
```bash
flutter create --platforms=android .
flutter pub get
```
راجع AndroidManifest الناتج وأضف إذن الإنترنت وإذن طلب تثبيت الحزم عند تجهيز تنزيل APK.

## تهيئة Shorebird
بعد تثبيت Shorebird CLI وتسجيل الدخول:
```bash
shorebird init
shorebird release android --artifact apk
```
احتفظ بملف `shorebird.yaml` الذي ينشئه Shorebird محلياً. لنشر تحديث Dart:
```bash
shorebird patch android
```
تحديث Shorebird يُفعّل عند إعادة تشغيل التطبيق، وليس باستبدال كود Dart الجاري في الذاكرة فوراً.

## تحديث APK
أنشئ GitHub Release عاماً بوسم رباعي مثل `v1.0.1.1` وأرفق ملف APK. لا يحتاج التطبيق إلى رمز وصول لقراءة الإصدارات العامة.

## حدود هذه المرحلة
لم تُنشأ ملفات منصة Android المولدة، ولم يتم ربط التطبيق بحساب Shorebird أو توقيع APK أو بناء نسخة قابلة للتثبيت. يلزم تنفيذ ذلك في بيئة Flutter فعلية قبل الاختبار على جهاز.
