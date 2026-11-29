/// Every route path in the app. Use the helpers to build parameterized paths.
/// Full map: docs/02-screens-and-navigation.md.
abstract final class Routes {
  // Launch & auth
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const login = '/auth/login';
  static const signup = '/auth/signup';
  static const forgotPassword = '/auth/forgot';
  static const verifyEmail = '/auth/verify'; // ?email=
  static const resetPassword = '/auth/reset';

  // Shell tabs
  static const home = '/home';
  static const items = '/items';
  static const locations = '/locations';
  static const profile = '/profile';

  // Items
  static const newItem = '/item-new'; // ?home=&room=&spot=&name=
  static String item(String id) => '/item/$id';
  static String editItem(String id) => '/item/$id/edit';
  static String itemHistory(String id) => '/item/$id/history';
  static const favorites = '/favorites';
  static const archive = '/archive';
  static const trash = '/trash';
  static const missing = '/missing';

  // Locations, boxes, QR
  static String homeDetail(String id) => '/place/home/$id';
  static String roomDetail(String id) => '/place/room/$id';
  static String spotDetail(String id) => '/place/spot/$id';
  static const boxes = '/boxes';
  static const moving = '/moving';
  static const scan = '/scan';
  static String qrCode(String type, String id) => '/qr/$type/$id';
  static const qrLabels = '/qr-labels'; // extra: List<QrLabelRequest>
  static String qrResolve(String token) => '/q/$token';

  // Discover
  static const search = '/search'; // ?q=
  static const assistant = '/assistant';
  static const insights = '/insights';
  static const recommendations = '/recommendations';
  static const notifications = '/notifications';

  // Organizer
  static const reminders = '/reminders';
  static const reminderEdit = '/reminder-edit'; // ?id=&item=&type=
  static const loans = '/loans';
  static const loanEdit = '/loan-edit'; // ?id=&item=
  static const shopping = '/shopping';
  static const documents = '/documents';
  static const documentEdit = '/document-edit'; // ?id=&item=
  static String document(String id) => '/document/$id';
  static const maintenance = '/maintenance';
  static String maintenanceTask(String id) => '/maintenance/$id';
  static const exportData = '/export';
  static const backup = '/backup';
  static const importData = '/import';

  // Account & settings
  static const household = '/household';
  static const activity = '/activity';
  static const account = '/settings/account';
  static const appearance = '/settings/appearance';
  static const notificationSettings = '/settings/notifications';
  static const privacy = '/settings/privacy';
  static const categories = '/settings/categories';
  static const tags = '/settings/tags';
  static const help = '/help';
  static const about = '/about';
  static String legal(String doc) => '/legal/$doc'; // privacy | terms

  // Premium
  static const premium = '/premium'; // ?feature=<PremiumFeature.name>
  static String premiumFor(Object feature) => '/premium?feature=${(feature as Enum).name}';
  static const premiumPay = '/premium/pay';
  static const adminPayments = '/admin/payments';

  static const authRoutes = {login, signup, forgotPassword, verifyEmail, resetPassword};
}
