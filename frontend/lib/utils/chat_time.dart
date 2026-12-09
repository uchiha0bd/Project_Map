const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// 10:20 AM
String formatClock(DateTime t) {
  final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  final suffix = t.hour >= 12 ? 'PM' : 'AM';
  return '$hour12:$minute $suffix';
}

/// 9 Dec 2026
String formatDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

/// Separator between days inside a conversation: "Today · 9 Dec 2026".
String formatDayLabel(DateTime t, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (isSameDay(t, today)) return 'Today · ${formatDate(t)}';
  if (isSameDay(t, today.subtract(const Duration(days: 1)))) {
    return 'Yesterday · ${formatDate(t)}';
  }
  return formatDate(t);
}

/// Time shown on a conversation card: the clock for today, otherwise "9 Dec".
String formatListTime(DateTime t, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (isSameDay(t, today)) return formatClock(t);
  return '${t.day} ${_months[t.month - 1]}';
}
