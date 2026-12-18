import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
class Validators {
  static final RegExp _name = RegExp(
    r'^[\p{L}]+(?: [\p{L}]+)*$',
    unicode: true,
  );
  static final RegExp _email = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$',
  );
  static final RegExp _phone = RegExp(r'^(\+92|0)3[0-9]{9}$');

  static String cleanName(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String? name(String? v) {
    final s = cleanName(v ?? '');
    if (s.isEmpty) return tr('Enter your full name');
    if (s.length < 2) return tr('Name is too short');
    if (s.length > 50) return tr('Name is too long');
    if (!_name.hasMatch(s)) return tr('Letters only (no numbers or symbols)');
    return null;
  }

  static String? email(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return tr('Enter your email');
    if (s.length > 254 || !_email.hasMatch(s)) {
      return tr('Enter a valid email address');
    }
    return null;
  }

  /// Required mobile number (FR-01): 03001234567 or +923001234567.
  static String? phone(String? v) {
    final s = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (s.isEmpty) return tr('Enter your mobile number');
    if (!_phone.hasMatch(s)) return tr('Enter a valid mobile number, e.g. 03001234567');
    return null;
  }

  /// Login (FR-02): mobile number or email.
  static String? mobileOrEmail(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return tr('Enter your mobile number or email');
    if (_phone.hasMatch(s.replaceAll(RegExp(r'[\s-]'), ''))) return null;
    if (_email.hasMatch(s)) return null;
    return tr('Enter a valid mobile number or email');
  }

  /// Optional phone number (Pakistan: 03001234567 or +923001234567).
  static String? phoneOptional(String? v) {
    final s = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (s.isEmpty) return null;
    if (!_phone.hasMatch(s)) return tr('Enter a valid phone number');
    return null;
  }

  static String? newPassword(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return tr('Enter a password');
    if (s.length < 8) return tr('Min. 8 characters');
    if (s.length > 72) return tr('Password is too long');
    if (!RegExp(r'[A-Z]').hasMatch(s) ||
        !RegExp(r'[a-z]').hasMatch(s) ||
        !RegExp(r'[0-9]').hasMatch(s) ||
        !RegExp(r'[^A-Za-z0-9]').hasMatch(s)) {
      return tr('Use uppercase, lowercase, a number and a special character');
    }
    return null;
  }

  static String? Function(String?) sameAs(String Function() other) =>
      (String? v) => v == other() ? null : 'Passwords do not match';

  static String? loginPassword(String? v) {
    if (v == null || v.isEmpty) return tr('Enter your password');
    return null;
  }

  /// 0 (empty) .. 4 (strong), shown as the strength bar on reset / signup.
  static int strength(String s) {
    if (s.isEmpty) return 0;
    var n = 0;
    if (s.length >= 8) n++;
    if (RegExp(r'[A-Z]').hasMatch(s) && RegExp(r'[a-z]').hasMatch(s)) n++;
    if (RegExp(r'[0-9]').hasMatch(s)) n++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(s) || s.length >= 12) n++;
    return n;
  }
}
