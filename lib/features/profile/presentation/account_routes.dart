import 'package:go_router/go_router.dart';

import '../../../app/router/navigator_keys.dart';
import '../../../app/router/routes.dart';
import '../../authentication/presentation/pages/forgot_password_page.dart';
import '../../authentication/presentation/pages/login_page.dart';
import '../../authentication/presentation/pages/reset_password_page.dart';
import '../../authentication/presentation/pages/signup_page.dart';
import '../../authentication/presentation/pages/verify_email_page.dart';
import '../../household/presentation/pages/activity_feed_page.dart';
import '../../household/presentation/pages/household_page.dart';
import '../../settings/presentation/pages/appearance_page.dart';
import '../../settings/presentation/pages/categories_page.dart';
import '../../settings/presentation/pages/help_about_pages.dart';
import '../../settings/presentation/pages/legal_page.dart';
import '../../settings/presentation/pages/notification_settings_page.dart';
import '../../settings/presentation/pages/privacy_page.dart';
import '../../settings/presentation/pages/tags_page.dart';
import '../../subscription/domain/subscription_models.dart';
import '../../subscription/presentation/pages/admin_payments_page.dart';
import '../../subscription/presentation/pages/payment_page.dart';
import '../../subscription/presentation/pages/subscription_page.dart';
import 'pages/account_page.dart';

/// Authentication, account, household and settings routes.
final List<RouteBase> accountRoutes = [
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.login, builder: (_, _) => const LoginPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.signup, builder: (_, _) => const SignUpPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.forgotPassword, builder: (_, _) => const ForgotPasswordPage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: Routes.verifyEmail,
    builder: (_, s) => VerifyEmailPage(email: s.uri.queryParameters['email'] ?? ''),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.resetPassword, builder: (_, _) => const ResetPasswordPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.household, builder: (_, _) => const HouseholdPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.activity, builder: (_, _) => const ActivityFeedPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.account, builder: (_, _) => const AccountPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.appearance, builder: (_, _) => const AppearancePage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.notificationSettings, builder: (_, _) => const NotificationSettingsPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.privacy, builder: (_, _) => const PrivacyPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.categories, builder: (_, _) => const CategoriesPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.tags, builder: (_, _) => const TagsPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.help, builder: (_, _) => const HelpPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.about, builder: (_, _) => const AboutPage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: Routes.premium,
    builder: (_, s) => SubscriptionPage(
      feature: PremiumFeature.values.where((f) => f.name == s.uri.queryParameters['feature']).firstOrNull,
    ),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.premiumPay, builder: (_, _) => const PaymentPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.adminPayments, builder: (_, _) => const AdminPaymentsPage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: '/legal/:doc',
    builder: (_, s) => LegalPage(doc: s.pathParameters['doc'] ?? 'terms'),
  ),
];
