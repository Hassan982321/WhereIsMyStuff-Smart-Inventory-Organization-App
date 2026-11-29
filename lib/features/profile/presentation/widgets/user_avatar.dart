import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/services/remote_files.dart';
import '../../../../core/sync/sync_tables.dart';
import '../../data/profile_repository.dart';

/// Initials from a display name ("Ayesha Khan" → "AK").
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  final first = parts.first.characters.first;
  final second = parts.length > 1 ? parts.last.characters.first : '';
  return (first + second).toUpperCase();
}

/// Circular avatar showing the user's photo (private bucket, signed URL) or
/// their initials.
class UserAvatar extends ConsumerWidget {
  const UserAvatar({super.key, this.radius = 28, this.name, this.avatarPath, this.version});

  final double radius;

  /// When null, the current user's profile is used.
  final String? name;
  final String? avatarPath;
  final DateTime? version;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(sessionProvider);
    final profile = name == null ? ref.watch(myProfileProvider).value : null;
    final displayName = name ?? profile?.displayName ?? session.actorName;
    final path = avatarPath ?? profile?.avatarPath;
    final ver = version ?? profile?.updatedAt;

    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: c.secondary,
      child: Text(
        session.isGuest && name == null ? '' : initialsOf(displayName),
        style: context.text.titleMedium?.copyWith(color: c.onSecondary, fontSize: radius * 0.62),
      ),
    );
    final guestIcon = CircleAvatar(
      radius: radius,
      backgroundColor: c.secondary,
      child: Icon(Icons.person_rounded, color: c.onSecondary, size: radius),
    );
    final base = session.isGuest && name == null ? guestIcon : fallback;
    if (path == null) return base;

    return FutureBuilder<String?>(
      future: ref.read(remoteFilesProvider).signedUrl(StorageBuckets.avatars, path),
      builder: (context, snap) {
        if (snap.data == null) return base;
        return CircleAvatar(
          radius: radius,
          backgroundColor: c.secondary,
          backgroundImage: CachedNetworkImageProvider(
            snap.data!,
            cacheKey: '${StorageBuckets.avatars}/$path@${ver?.millisecondsSinceEpoch ?? 0}',
          ),
        );
      },
    );
  }
}
