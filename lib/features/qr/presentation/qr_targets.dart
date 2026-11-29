import 'package:flutter/material.dart';

import '../../../app/router/routes.dart';
import '../../../core/widgets/app_icons.dart';
import '../../items/domain/catalog.dart';
import '../../locations/domain/location_index.dart';
import '../data/qr_repository.dart';

/// Display information for something a QR label points to.
class QrTargetInfo {
  const QrTargetInfo({required this.type, required this.id, required this.title, required this.path, required this.icon, this.homeId});
  final String type;
  final String id;
  final String title;
  final List<String> path;
  final IconData icon;
  final String? homeId;

  String get subtitle => path.length > 1 ? path.sublist(0, path.length - 1).join(' → ') : '';
}

/// Route that opens a QR target.
String routeForQrTarget(String type, String id) => switch (type) {
      QrTargets.item => Routes.item(id),
      QrTargets.room => Routes.roomDetail(id),
      QrTargets.home => Routes.homeDetail(id),
      _ => Routes.spotDetail(id),
    };

/// Looks up a target in the current catalog; null if it no longer exists.
QrTargetInfo? describeQrTarget(Catalog catalog, String type, String id) {
  final idx = catalog.locations;
  switch (type) {
    case QrTargets.item:
      final v = catalog.byId[id];
      if (v == null) return null;
      return QrTargetInfo(type: type, id: id, title: v.name, path: [...v.path, v.name], icon: AppIcons.of(v.category?.icon), homeId: v.item.homeId);
    case QrTargets.home:
      final h = idx.homeById[id];
      if (h == null) return null;
      return QrTargetInfo(type: type, id: id, title: h.name, path: [h.name], icon: AppIcons.of(h.icon), homeId: h.id);
    case QrTargets.room:
      final r = idx.roomById[id];
      if (r == null) return null;
      return QrTargetInfo(type: type, id: id, title: r.name, path: idx.pathFor(ItemPlace(homeId: r.homeId, roomId: r.id), withHome: true), icon: AppIcons.of(r.icon), homeId: r.homeId);
    case QrTargets.location:
      final s = idx.spotById[id];
      if (s == null) return null;
      return QrTargetInfo(type: type, id: id, title: s.name, path: idx.pathFor(idx.placeOfSpot(id), withHome: true), icon: AppIcons.of(s.kind), homeId: s.homeId);
  }
  return null;
}
