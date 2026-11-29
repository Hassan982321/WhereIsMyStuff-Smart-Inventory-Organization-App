import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/data/history_writer.dart';
import '../../../core/database/app_database.dart';

/// Display metadata for history events.
class HistoryStyle {
  const HistoryStyle(this.icon, this.tone);
  final IconData icon;

  /// 0 = brand, 1 = success, 2 = warning, 3 = error, 4 = info
  final int tone;
}

abstract final class HistoryFormat {
  static const _fieldNames = {
    'name': 'Name',
    'description': 'Description',
    'category': 'Category',
    'quantity': 'Quantity',
    'condition': 'Condition',
    'purchase_date': 'Purchase date',
    'purchase_price': 'Price',
    'serial_number': 'Serial number',
    'warranty_expires_on': 'Warranty',
    'expires_on': 'Expiry date',
    'notes': 'Notes',
  };

  static HistoryStyle style(String event) => switch (event) {
        HistoryEvents.created => const HistoryStyle(Icons.add_circle_rounded, 1),
        HistoryEvents.updated => const HistoryStyle(Icons.edit_rounded, 0),
        HistoryEvents.moved => const HistoryStyle(Icons.swap_horiz_rounded, 4),
        HistoryEvents.favorited => const HistoryStyle(Icons.favorite_rounded, 3),
        HistoryEvents.unfavorited => const HistoryStyle(Icons.heart_broken_rounded, 0),
        HistoryEvents.markedMissing => const HistoryStyle(Icons.help_rounded, 2),
        HistoryEvents.found => const HistoryStyle(Icons.check_circle_rounded, 1),
        HistoryEvents.archived => const HistoryStyle(Icons.archive_rounded, 0),
        HistoryEvents.restored => const HistoryStyle(Icons.unarchive_rounded, 1),
        HistoryEvents.deleted => const HistoryStyle(Icons.delete_rounded, 3),
        HistoryEvents.lent => const HistoryStyle(Icons.handshake_rounded, 4),
        HistoryEvents.returned => const HistoryStyle(Icons.assignment_return_rounded, 1),
        HistoryEvents.photoAdded => const HistoryStyle(Icons.add_a_photo_rounded, 0),
        _ => const HistoryStyle(Icons.history_rounded, 0),
      };

  /// Main sentence, e.g. "Moved from Kitchen to Garage → Tool box".
  static String title(HistoryEntry e) => switch (e.event) {
        HistoryEvents.created => e.toPath == null || e.toPath == 'Unassigned' ? 'Added' : 'Added to ${e.toPath}',
        HistoryEvents.updated => 'Details updated',
        HistoryEvents.moved => 'Moved from ${e.fromPath ?? 'Unassigned'} to ${e.toPath ?? 'Unassigned'}',
        HistoryEvents.favorited => 'Added to favorites',
        HistoryEvents.unfavorited => 'Removed from favorites',
        HistoryEvents.markedMissing => 'Marked as missing',
        HistoryEvents.found => 'Found',
        HistoryEvents.archived => 'Archived',
        HistoryEvents.restored => 'Restored',
        HistoryEvents.deleted => 'Moved to Recently deleted',
        HistoryEvents.lent => 'Lent',
        HistoryEvents.returned => 'Returned',
        HistoryEvents.photoAdded => 'Photo added',
        _ => e.event,
      };

  /// Readable field changes ("Quantity: 1 → 3").
  static List<String> changes(HistoryEntry e) {
    if (e.changes == null) return const [];
    try {
      final map = jsonDecode(e.changes!) as Map<String, dynamic>;
      return map.entries.map((m) {
        final label = _fieldNames[m.key] ?? m.key;
        final pair = m.value as List<dynamic>;
        if (m.key == 'category' || m.key == 'description' || m.key == 'notes') return '$label changed';
        return '$label: ${_v(pair.first)} → ${_v(pair.last)}';
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  static String _v(Object? v) {
    if (v == null || (v is String && v.isEmpty)) return '—';
    if (v is String) {
      final d = DateTime.tryParse(v);
      if (d != null && v.contains('T')) {
        final l = d.toLocal();
        return '${l.day}/${l.month}/${l.year}';
      }
      return v;
    }
    return '$v';
  }
}
