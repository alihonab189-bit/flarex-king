/// Global app-wide constants for Reelzo.
class AppConstants {
  AppConstants._();

  static const appName = 'FLAREX KING';
  static const tagline = 'Reel. Share. Go Viral.';
  static const version = '4.8.0';
  static const build = '42'; // versionCode — one source for every row

  // Networking / caching
  static const networkTimeout = Duration(seconds: 20);
  static const maxCaptionLength = 2200;
  static const maxHashtagsPerPost = 30;
  static const maxStoryDurationSec = 15;
  static const maxReelDurationSec = 90;
  static const disappearingMessageOptions = ['Off', '24h', '7d', '90d'];

  // Pagination
  static const feedPageSize = 10;
  static const reelsPageSize = 6;
  static const commentsPageSize = 20;

  // Demo mode simulated latencies (feels real, stays snappy)
  static const fastLatency = Duration(milliseconds: 350);
  static const mediumLatency = Duration(milliseconds: 700);
}
