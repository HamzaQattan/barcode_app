class Validators {
  static final _email = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

  static final _username = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{3,19}$');

  static String? fullName(String? value) {
    if ((value ?? '').trim().isEmpty) return 'أدخل الاسم الكامل';
    return null;
  }

  static String? username(String? value) {
    if ((value ?? '').trim().isEmpty) return 'أدخل اسم المستخدم';
    return null;
  }

  static String? newUsername(String? value) {
    final requiredError = username(value);
    if (requiredError != null) return requiredError;
    if (!_username.hasMatch(value!.trim())) {
      return 'استخدم ٤ إلى ٢٠ حرفاً إنجليزياً أو رقماً أو _، وابدأ بحرف';
    }
    return null;
  }

  static final _digits = RegExp(r'^[0-9]+$');
  static final _localizedDigits = RegExp(r'[٠-٩۰-۹]');

  static String normalizeUniversityNumber(String value) =>
      value.trim().replaceAllMapped(
        _localizedDigits,
        (match) {
          final code = match[0]!.codeUnitAt(0);
          return '${code - (code >= 0x06F0 ? 0x06F0 : 0x0660)}';
        },
      );

  static String studentLoginIdentifier(String value) {
    final number = normalizeUniversityNumber(value);
    return _digits.hasMatch(number) ? number : value.trim();
  }

  static String? universityNumber(String? value) {
    if (!_digits.hasMatch(normalizeUniversityNumber(value ?? ''))) {
      return 'أدخل الرقم الجامعي بالأرقام';
    }
    return null;
  }

  static String? email(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'حقل البريد مطلوب';
    if (!_email.hasMatch(text)) return 'البريد غير صالح';
    return null;
  }

  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) return 'حقل كلمة المرور مطلوب';
    return null;
  }

  static String? newPassword(String? value) {
    if (value == null || value.trim().isEmpty) return 'أدخل كلمة المرور';
    if (value.length < 8) return 'أدخل 8 أحرف على الأقل';
    return null;
  }
}
