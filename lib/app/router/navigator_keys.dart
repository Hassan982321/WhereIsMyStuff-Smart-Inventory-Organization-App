import 'package:flutter/material.dart';

/// Root navigator: full-screen routes pushed above the bottom-nav shell use
/// `parentNavigatorKey: rootNavigatorKey`.
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// App-wide snackbars that must survive navigation (e.g. deep-link results).
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>(debugLabel: 'messenger');
