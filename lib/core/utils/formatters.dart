import 'package:intl/intl.dart';

abstract final class Fmt {
  static final _date = DateFormat.yMMMd();
  static final _dateTime = DateFormat.yMMMd().add_jm();
  static final _time = DateFormat.jm();
  static final _day = DateFormat.EEEE();

  static String date(DateTime? d) => d == null ? '—' : _date.format(d.toLocal());
  static String dateTime(DateTime? d) => d == null ? '—' : _dateTime.format(d.toLocal());
  static String time(DateTime d) => _time.format(d.toLocal());

  static String money(double? value, [String? currency]) {
    if (value == null) return '—';
    final f = NumberFormat.simpleCurrency(name: currency);
    return f.format(value);
  }

  /// "just now", "5 min ago", "Yesterday", "3 days ago", or a date.
  static String relative(DateTime? d, {DateTime? now}) {
    if (d == null) return '—';
    final n = now ?? DateTime.now();
    final diff = n.difference(d.toLocal());
    if (diff.isNegative) return date(d);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24 && n.day == d.toLocal().day) return '${diff.inHours} h ago';
    if (diff.inDays < 2) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return date(d);
  }

  /// "in 5 days", "today", "tomorrow", "3 days ago" for due dates.
  static String due(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final l = d.toLocal();
    final day = DateTime(l.year, l.month, l.day);
    final days = day.difference(today).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    if (days == -1) return 'Yesterday';
    if (days > 1 && days < 7) return 'In $days days · ${_day.format(l)}';
    if (days > 1) return 'In $days days';
    return '${-days} days ago';
  }

  static int daysUntil(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final l = d.toLocal();
    return DateTime(l.year, l.month, l.day).difference(today).inDays;
  }

  static String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';
}
