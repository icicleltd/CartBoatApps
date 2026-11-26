/// The ONE password rule for every "choose a password" screen (sign up, become a
/// seller, reset password). The server enforces the same rule, so keep the two
/// identical. Sign-in must NOT use it: existing accounts may have older, weaker passwords.
///
///  * 8 to 72 characters (counted in UTF-16 code units, like the server's string length)
///  * a lowercase letter (a-z)
///  * an uppercase letter (A-Z)
///  * a digit (0-9)
///  * a special character: anything that is not a letter or a digit (a space counts)
///
/// Letters and digits are matched by their ASCII form for the lower/upper/digit checks, and
/// by their Unicode class for the special check. A non-ASCII letter such as "é" or "ক" is
/// therefore never counted as a special character, and never as the lower/upper/digit one,
/// so a password that passes here also passes a server that matches either way.
const int kPasswordMinLength = 8;
const int kPasswordMaxLength = 72;

final RegExp _lower = RegExp(r'[a-z]');
final RegExp _upper = RegExp(r'[A-Z]');
final RegExp _digit = RegExp(r'[0-9]');
final RegExp _special = RegExp(r'[^\p{L}\p{N}]', unicode: true);

/// Which of the five requirements a password meets. Pure, so the validator and the
/// live checklist share the same logic.
class PasswordChecks {
  const PasswordChecks({
    required this.length,
    required this.lower,
    required this.upper,
    required this.digit,
    required this.special,
    required this.tooLong,
  });

  /// At least [kPasswordMinLength] characters.
  final bool length;
  final bool lower;
  final bool upper;
  final bool digit;
  final bool special;

  /// More than [kPasswordMaxLength] characters. Not one of the five listed requirements.
  final bool tooLong;

  /// The five requirements in display order.
  List<bool> get all => [length, lower, upper, digit, special];

  int get metCount => all.where((m) => m).length;

  bool get allMet => metCount == 5 && !tooLong;
}

PasswordChecks passwordChecks(String? password) {
  final v = password ?? '';
  return PasswordChecks(
    length: v.length >= kPasswordMinLength,
    lower: _lower.hasMatch(v),
    upper: _upper.hasMatch(v),
    digit: _digit.hasMatch(v),
    special: _special.hasMatch(v),
    tooLong: v.length > kPasswordMaxLength,
  );
}

/// 0 (too short) to 4 (strong), for the strength bar. A password that is long enough
/// scores by how many of the four character classes it has (at least 1).
int passwordScore(String password) {
  final c = passwordChecks(password);
  if (!c.length) return 0;
  final classes = [c.lower, c.upper, c.digit, c.special].where((m) => m).length;
  return classes < 1 ? 1 : classes;
}

/// Form validator for a NEW password. Returns English text that `AuthField` translates
/// (every message has an entry in the l10n tables); the first unmet requirement is named.
String? strongPasswordValidator(String? v) {
  if (v == null || v.isEmpty) return 'Password is required';
  final c = passwordChecks(v);
  if (!c.length) return 'Use at least 8 characters';
  if (c.tooLong) return 'Use at most 72 characters';
  if (!c.lower) return 'Add at least one lowercase letter';
  if (!c.upper) return 'Add at least one uppercase letter';
  if (!c.digit) return 'Add at least one number';
  if (!c.special) return 'Add at least one special character';
  return null;
}

/// Validator for the "confirm password" field: [password] reads the password field live.
String? Function(String?) confirmPasswordValidator(String Function() password) {
  return (v) {
    if (v == null || v.isEmpty) return 'Confirm your password';
    return v == password() ? null : 'Passwords do not match';
  };
}
