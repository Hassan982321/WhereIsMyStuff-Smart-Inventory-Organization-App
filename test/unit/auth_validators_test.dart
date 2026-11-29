import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/features/authentication/domain/auth_validators.dart';

void main() {
  group('email', () {
    test('accepts valid addresses (trimmed)', () {
      expect(AuthValidators.email('a@b.co'), isNull);
      expect(AuthValidators.email('  ayesha.khan+home@mail.example.pk '), isNull);
    });
    test('rejects empty and malformed', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email(null), isNotNull);
      expect(AuthValidators.email('no-at-sign'), isNotNull);
      expect(AuthValidators.email('a@b'), isNotNull);
      expect(AuthValidators.email('a b@c.com'), isNotNull);
    });
  });

  group('new password', () {
    test('requires 8+ chars with a letter and a number', () {
      expect(AuthValidators.newPassword('abc123'), contains('8'));
      expect(AuthValidators.newPassword('abcdefgh'), contains('number'));
      expect(AuthValidators.newPassword('12345678'), contains('letter'));
      expect(AuthValidators.newPassword('secret123'), isNull);
      expect(AuthValidators.newPassword(''), isNotNull);
    });
    test('rejects overly long passwords', () {
      expect(AuthValidators.newPassword('a1' * 40), isNotNull);
    });
  });

  test('confirm must match', () {
    expect(AuthValidators.confirm('secret123', 'secret123'), isNull);
    expect(AuthValidators.confirm('secret124', 'secret123'), isNotNull);
    expect(AuthValidators.confirm('', 'secret123'), isNotNull);
  });

  test('name required and bounded', () {
    expect(AuthValidators.name('Ayesha'), isNull);
    expect(AuthValidators.name('   '), isNotNull);
    expect(AuthValidators.name('x' * 61), isNotNull);
  });

  test('login password only checks presence', () {
    expect(AuthValidators.passwordPresent('x'), isNull);
    expect(AuthValidators.passwordPresent(''), isNotNull);
  });

  test('strength meter grows with complexity', () {
    expect(AuthValidators.strength(''), 0);
    expect(AuthValidators.strength('abc'), 1);
    final fair = AuthValidators.strength('secret123');
    final strong = AuthValidators.strength('Secret-123-long!');
    expect(strong, greaterThan(fair));
    expect(strong, 4);
    expect(AuthValidators.strengthLabel(4), 'Strong');
  });
}
