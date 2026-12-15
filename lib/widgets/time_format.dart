import 'package:intl/intl.dart';

/// "9:41 AM" today, "Yesterday", weekday this week, otherwise "12 Mar".
String listTime(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return DateFormat.jm().format(t);
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return DateFormat.E().format(t);
  return DateFormat('d MMM').format(t);
}
