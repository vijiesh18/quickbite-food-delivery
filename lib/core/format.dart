/// Formats rupee amounts: 1299 -> ₹1,299, 49.5 -> ₹49.50.
String money(num value) {
  final cents = (value * 100).round();
  final negative = cents < 0;
  final whole = cents.abs() ~/ 100;
  final frac = cents.abs() % 100;
  final digits = whole.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  final sign = negative ? '-' : '';
  return frac == 0 ? '$sign₹$buf' : '$sign₹$buf.${frac.toString().padLeft(2, '0')}';
}

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  return shortDate(t);
}

String clockTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String shortDate(DateTime t) => '${t.day} ${_months[t.month - 1]}';

String dateTimeLabel(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  final prefix = switch (diff) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => shortDate(t),
  };
  return '$prefix, ${clockTime(t)}';
}

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
