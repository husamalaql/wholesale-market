/// يحدد طريقة إدخال كلمة المرور التي تحفظ مع حساب المستخدم.
enum PasswordType {
  text,
  fourDigits,
  sixDigits;

  String get storageValue => name;

  int? get digitCount {
    switch (this) {
      case PasswordType.text:
        return null;
      case PasswordType.fourDigits:
        return 4;
      case PasswordType.sixDigits:
        return 6;
    }
  }

  static PasswordType fromStorage(String? value) {
    return PasswordType.values.firstWhere(
      (type) => type.storageValue == value,
      orElse: () => PasswordType.text,
    );
  }
}

/// حالات الانتقال بين شاشات تأسيس التطبيق وتسجيل الدخول.
enum AuthStatus {
  loading,
  institutionRegistration,
  firstUserRegistration,
  login,
  deviceBlocked,
  dashboard,
  error,
}
