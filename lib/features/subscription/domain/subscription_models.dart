import 'package:flutter/material.dart';

/// Monthly price shown in the app. The server decides the real amount
/// (`private.premium_price_pkr()`), so changing this never changes a payment.
const premiumPriceRs = 100;
const premiumPeriodDays = 30;

/// Features that need Premium. [serverEnforced] ones are also blocked by the
/// database (RLS / RPC checks), not only hidden in the app.
enum PremiumFeature {
  familySharing(
    'Family sharing',
    'Create a household, invite people by email and share homes.',
    Icons.groups_rounded,
    serverEnforced: true,
  ),
  documentsVault(
    'Documents vault',
    'Keep passports, ID cards, warranties and insurance with expiry reminders.',
    Icons.folder_special_rounded,
    serverEnforced: true,
  ),
  movingMode(
    'Moving-home mode',
    'Pack boxes, mark fragile items, track destinations and a moving checklist.',
    Icons.local_shipping_rounded,
  ),
  insights(
    'Insights & charts',
    'Inventory value, items by room, expiring soon and storage health.',
    Icons.insights_rounded,
  ),
  labelSheets(
    'QR label printing',
    'Print ready-made labels as PDF — one label or a full A4 sheet of 24.',
    Icons.print_rounded,
  ),
  export(
    'CSV & PDF export',
    'Export your inventory as a spreadsheet or a printable PDF report.',
    Icons.ios_share_rounded,
  );

  const PremiumFeature(this.title, this.description, this.icon, {this.serverEnforced = false});
  final String title;
  final String description;
  final IconData icon;
  final bool serverEnforced;
}

/// What stays free for everyone.
const freeFeatures = <String>[
  'Unlimited homes, rooms, containers and items',
  'Photos, search and the “Where is it?” helper',
  'QR codes: create, save to gallery, share and scan',
  'Reminders, lending tracker, shopping list, maintenance',
  'Cloud sync and backup across your devices',
  'Backup ZIP, restore and CSV import',
];

/// Where users send the Premium payment. Logos are the official brand files
/// (assets/payments, from the brands' own sites via Wikimedia Commons) and
/// are shown unaltered on a white tile, as the brands present them.
enum PaymentMethod {
  jazzcash('JazzCash', '03129540791', 'Nisar Hussain', Color(0xFFEE2327), 'assets/payments/jazzcash.png'),
  easypaisa('Easypaisa', '03129540791', 'Nisar Hussain', Color(0xFF22B05C), 'assets/payments/easypaisa.png');

  const PaymentMethod(this.label, this.accountNumber, this.accountName, this.brandColor, this.logoAsset);
  final String label;
  final String accountNumber;
  final String accountName;
  final Color brandColor;
  final String logoAsset;

  /// How to send the money in that app (wording kept generic: menus differ
  /// slightly between app versions).
  String get howToSend => switch (this) {
        jazzcash => 'Open the JazzCash app → Send Money → Mobile Account, enter $accountNumber '
            '(shows $accountName) and send Rs. $premiumPriceRs.',
        easypaisa => 'Open the Easypaisa app → Send Money → Easypaisa Account, enter $accountNumber '
            '(shows $accountName) and send Rs. $premiumPriceRs.',
      };

  static PaymentMethod? parse(String? s) => values.where((m) => m.name == s).firstOrNull;
}

enum PaymentStatus {
  pending('Pending verification'),
  approved('Approved'),
  rejected('Rejected');

  const PaymentStatus(this.label);
  final String label;

  static PaymentStatus parse(String? s) => values.where((v) => v.name == s).firstOrNull ?? PaymentStatus.pending;
}

/// Subscription state as reported by the server (`my_subscription()`).
class SubscriptionStatus {
  const SubscriptionStatus({
    required this.isPremium,
    this.startedAt,
    this.expiresAt,
    this.checkedAt,
    this.serverTime,
    this.pendingRequestId,
    this.lastRequestStatus,
    this.lastRequestNote,
    this.fromCache = false,
  });

  static const free = SubscriptionStatus(isPremium: false);

  final bool isPremium;
  final DateTime? startedAt;
  final DateTime? expiresAt;

  /// Device time of the last successful server check.
  final DateTime? checkedAt;

  /// Server clock at the last check (detects a device clock moved backwards).
  final DateTime? serverTime;
  final String? pendingRequestId;
  final PaymentStatus? lastRequestStatus;
  final String? lastRequestNote;

  /// True when shown from the offline cache.
  final bool fromCache;

  bool get hasPendingPayment => pendingRequestId != null;

  /// Had Premium before, but it ran out.
  bool get isExpired => !isPremium && expiresAt != null;

  int? get daysLeft => expiresAt == null || !isPremium ? null : expiresAt!.difference(DateTime.now()).inDays;

  Map<String, Object?> toJson(String userId) => {
    'user': userId,
    'premium': isPremium,
    'started': startedAt?.toIso8601String(),
    'expires': expiresAt?.toIso8601String(),
    'checked': checkedAt?.toIso8601String(),
    'server': serverTime?.toIso8601String(),
  };

  /// Restores the cached status — but only trusts Premium while the expiry
  /// date has not passed, the cache is at most 7 days old, and the device
  /// clock was not moved back before the last server check.
  static SubscriptionStatus fromCacheJson(Map<String, dynamic> j, String userId, DateTime now) {
    DateTime? d(String k) => j[k] == null ? null : DateTime.tryParse(j[k] as String);
    if (j['user'] != userId) return free;
    final expires = d('expires');
    final checked = d('checked');
    final server = d('server');
    final clockOk = server == null || now.isAfter(server.subtract(const Duration(hours: 1)));
    final fresh = checked != null && now.difference(checked) < const Duration(days: 7) && !now.isBefore(checked);
    final premium = j['premium'] == true && expires != null && expires.isAfter(now) && clockOk && fresh;
    return SubscriptionStatus(
      isPremium: premium,
      startedAt: d('started'),
      expiresAt: expires,
      checkedAt: checked,
      serverTime: server,
      fromCache: true,
    );
  }
}

class PaymentRequest {
  const PaymentRequest({
    required this.id,
    required this.amount,
    required this.method,
    required this.reference,
    required this.status,
    required this.createdAt,
    this.note,
    this.reviewedAt,
    this.periodEnd,
    this.userEmail,
    this.userName,
    this.userId,
    this.screenshotPath,
    this.currentExpiresAt,
  });

  final String id;
  final int amount;
  final PaymentMethod? method;
  final String reference;
  final PaymentStatus status;
  final DateTime createdAt;
  final String? note;
  final DateTime? reviewedAt;
  final DateTime? periodEnd;

  // Admin view only.
  final String? userEmail;
  final String? userName;
  final String? userId;
  final String? screenshotPath;
  final DateTime? currentExpiresAt;

  factory PaymentRequest.fromRow(Map<String, dynamic> r) {
    DateTime? d(String k) => r[k] == null ? null : DateTime.tryParse('${r[k]}')?.toLocal();
    return PaymentRequest(
      id: r['id'] as String,
      amount: (r['amount_pkr'] as num?)?.toInt() ?? premiumPriceRs,
      method: PaymentMethod.parse(r['method'] as String?),
      reference: (r['transaction_ref'] as String?) ?? '',
      status: PaymentStatus.parse(r['status'] as String?),
      createdAt: d('created_at') ?? DateTime.now(),
      note: r['admin_note'] as String?,
      reviewedAt: d('reviewed_at'),
      periodEnd: d('period_end'),
      userEmail: r['user_email'] as String?,
      userName: r['display_name'] as String?,
      userId: r['user_id'] as String?,
      screenshotPath: r['screenshot_path'] as String?,
      currentExpiresAt: d('current_expires_at'),
    );
  }
}
