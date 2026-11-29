/// App version shown in About / support emails. Keep in sync with pubspec.yaml.
abstract final class AppVersion {
  static const name = '1.0.4';
  static const build = 5;
  static const label = 'v$name ($build)';

  /// Official support address (see `Support` in support_contact.dart).
  static const supportEmail = 'WhereIsMyStuff.support@gmail.com';
}
