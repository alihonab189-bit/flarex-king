/// Number/time formatting helpers used across Reelzo.
class RzFormatters {
  RzFormatters._();

  /// 1234 → "1.2K", 5600000 → "5.6M"
  static String compact(num n) {
    if (n < 1000) return '$n';
    if (n < 1000000) {
      final v = n / 1000;
      return v < 10 ? '${v.toStringAsFixed(1)}K' : '${(v).round()}K';
    }
    final v = n / 1000000;
    return v < 10 ? '${v.toStringAsFixed(1)}M' : '${(v).round()}M';
  }

  /// Minutes-ago → human string.
  static String timeAgo(int minutesAgo) {
    if (minutesAgo < 1) return 'now';
    if (minutesAgo < 60) return '${minutesAgo}m';
    final h = minutesAgo ~/ 60;
    if (h < 24) return '${h}h';
    final d = h ~/ 24;
    if (d < 7) return '${d}d';
    final w = d ~/ 7;
    if (w < 5) return '${w}w';
    return '${d ~/ 30}mo';
  }

  static String clockFromMinutesAgo(int minutesAgo) {
    final t = DateTime.now().subtract(Duration(minutes: minutesAgo));
    final hh = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final mm = t.minute.toString().padLeft(2, '0');
    final ap = t.hour >= 12 ? 'PM' : 'AM';
    return '$hh:$mm $ap';
  }

  static String views(num n) => '${compact(n)} views';
}
