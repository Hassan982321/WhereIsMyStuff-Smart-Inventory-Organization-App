/// Form validators shared by the authentication screens (unit tested).
abstract final class AuthValidators {
  static final _email = RegExp(r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$");

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Please enter your email.';
    if (s.length > 254 || !_email.hasMatch(s)) return 'Please enter a valid email address.';
    return null;
  }

  /// Login only checks presence (server decides correctness).
  static String? passwordPresent(String? v) => (v == null || v.isEmpty) ? 'Please enter your password.' : null;

  /// New passwords: at least 8 characters with a letter and a number.
  static String? newPassword(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return 'Please choose a password.';
    if (s.length < 8) return 'Use at least 8 characters.';
    if (s.length > 72) return 'Use at most 72 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'[0-9]').hasMatch(s)) {
      return 'Include at least one letter and one number.';
    }
    return null;
  }

  static String? confirm(String? v, String original) {
    if (v == null || v.isEmpty) return 'Please confirm your password.';
    if (v != original) return 'Passwords don’t match.';
    return null;
  }

  static String? name(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Please enter your name.';
    if (s.length > 60) return 'Names can be at most 60 characters.';
    return null;
  }

  /// 0 = empty, 1 weak, 2 fair, 3 good, 4 strong.
  static int strength(String s) {
    if (s.isEmpty) return 0;
    var score = 0;
    if (s.length >= 8) score++;
    if (s.length >= 12) score++;
    if (RegExp(r'[A-Za-z]').hasMatch(s) && RegExp(r'[0-9]').hasMatch(s)) score++;
    if (RegExp(r'[A-Z]').hasMatch(s) && RegExp(r'[a-z]').hasMatch(s)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(s)) score++;
    if (s.length < 8) return 1;
    return score.clamp(1, 4);
  }

  static String strengthLabel(int s) => switch (s) {
        0 => '',
        1 => 'Weak',
        2 => 'Fair',
        3 => 'Good',
        _ => 'Strong',
      };
}
