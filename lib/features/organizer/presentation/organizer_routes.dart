import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../subscription/domain/subscription_models.dart';
import '../../subscription/presentation/premium_gate.dart';
import '../../../app/router/navigator_keys.dart';
import '../../../app/router/routes.dart';
import '../../data_transfer/presentation/backup_page.dart';
import '../../data_transfer/presentation/export_page.dart';
import '../../data_transfer/presentation/import_page.dart';
import '../../documents/presentation/document_detail_page.dart';
import '../../documents/presentation/document_edit_page.dart';
import '../../documents/presentation/documents_page.dart';
import '../../lending/presentation/loan_edit_page.dart';
import '../../lending/presentation/loans_page.dart';
import '../../maintenance/presentation/maintenance_page.dart';
import '../../maintenance/presentation/maintenance_task_page.dart';
import '../../reminders/presentation/reminder_edit_page.dart';
import '../../reminders/presentation/reminders_page.dart';
import '../../shopping/presentation/shopping_page.dart';

MaterialPage<void> _dialog(GoRouterState s, Widget child) => MaterialPage<void>(key: s.pageKey, fullscreenDialog: true, child: child);

/// Organizer tools and data transfer routes (pushed above the tab shell).
final List<RouteBase> organizerRoutes = [
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.reminders, builder: (_, _) => const RemindersPage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: Routes.reminderEdit,
    pageBuilder: (_, s) => _dialog(
      s,
      ReminderEditPage(
        reminderId: s.uri.queryParameters['id'],
        itemId: s.uri.queryParameters['item'],
        type: s.uri.queryParameters['type'],
      ),
    ),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.loans, builder: (_, _) => const LoansPage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: Routes.loanEdit,
    pageBuilder: (_, s) => _dialog(s, LoanEditPage(loanId: s.uri.queryParameters['id'], itemId: s.uri.queryParameters['item'])),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.shopping, builder: (_, _) => const ShoppingPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.documents, builder: (_, _) => const DocumentsPage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: Routes.documentEdit,
    // New documents are Premium; existing ones stay editable.
    pageBuilder: (_, s) => _dialog(
      s,
      PremiumGuard(
        feature: PremiumFeature.documentsVault,
        enabled: s.uri.queryParameters['id'] == null,
        child: DocumentEditPage(documentId: s.uri.queryParameters['id'], itemId: s.uri.queryParameters['item']),
      ),
    ),
  ),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: '/document/:id',
    builder: (_, s) => DocumentDetailPage(documentId: s.pathParameters['id']!),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.maintenance, builder: (_, _) => const MaintenancePage()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: '/maintenance/:id',
    builder: (_, s) => MaintenanceTaskPage(taskId: s.pathParameters['id']!),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.exportData, builder: (_, _) => const PremiumGuard(feature: PremiumFeature.export, child: ExportPage())),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.backup, builder: (_, _) => const BackupPage()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: Routes.importData, builder: (_, _) => const ImportPage()),
];
