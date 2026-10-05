import '../../models/message_model.dart';
import '../../models/live_model.dart';
import '../../models/app_notification.dart';
import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../local/rz_store.dart';
import 'demo_social.dart' show AudioRoom, Fundraiser, MarketItem, RzEvent;

/// Loads the bundled demo dataset (assets/data/demo_dataset.json) and
/// keeps the current user session pointer. In FLAREX NET this file is
/// unused; repositories talk to Firestore instead.
class DemoData {
  DemoData._();
  static DemoData? _instance;
  static DemoData get I => _instance ??= DemoData._();

  List<RzUser> users = [];
  List<Post> posts = [];
  List<Reel> reels = [];
  List<StoryGroup> stories = [];
  List<Highlight> highlights = [];
  List<Conversation> conversations = [];
  List<LiveSession> lives = [];
  List<RzNotification> notifications = [];
  List<String> trendingTags = [];
  List<String> trendingAudio = [];
  List<String> suggestedSearches = [];

  /// Comment threads keyed by post id / 'reel_<id>' — persisted so the
  /// user's comments (and photo attachments) survive restarts.
  final Map<String, List<Comment>> commentsByPost = {};

  /// REAL follow graph: userId → set of users who follow them.
  /// (followGraph[X] = the people who follow X; the union of keys where
  /// X appears in the set = the people X follows.)
  final Map<String, Set<String>> followGraph = {};

  /// Pending follow requests for PRIVATE accounts: {'from': userId, 'to': userId}.
  final List<Map<String, String>> followRequests = [];
