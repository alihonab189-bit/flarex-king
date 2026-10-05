import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/login_screen.dart';
import '../../features/auth/onboarding_screen.dart';
import '../../features/auth/signup_screen.dart';
import '../../features/auth/splash_screen.dart';
import '../../features/chat/call_screen.dart';
import '../../features/chat/chat_list_screen.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/chat/group_screens.dart';
import '../../features/chat/message_requests_screen.dart';
import '../../features/creator/analytics_screen.dart';
import '../../features/creator/creator_dashboard_screen.dart';
import '../../features/creator/monetization_screen.dart';
import '../../features/creator/promotions_screen.dart';
import '../../features/explore/explore_screen.dart';
import '../../features/explore/search_screen.dart';
import '../../features/feed/home_screen.dart';
import '../../features/feed/post_detail_screen.dart';
import '../../features/live/go_live_screen.dart';
import '../../features/live/live_discover_screen.dart';
import '../../features/live/live_viewer_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/profile/archive_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/followers_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/qr_screen.dart';
import '../../features/profile/saved_screen.dart';
import '../../features/profile/user_profile_screen.dart';
import '../../features/reels/camera_screen.dart';
import '../../features/reels/reel_editor_screen.dart';
import '../../features/reels/reels_screen.dart';
import '../../features/stories/sponsored_story_screen.dart';
import '../../features/sports/match_viewer_screen.dart';
import '../../features/sports/sports_screen.dart';
import '../../features/sports/subscription_screen.dart';
import '../../features/settings/account_settings_screen.dart';
import '../../features/settings/about_screen.dart';
import '../../features/settings/help_support_screen.dart';
import '../../features/settings/net_hub_screen.dart';
import '../../features/settings/notification_settings_screen.dart';
import '../../features/settings/privacy_settings_screen.dart';
import '../../features/settings/security_settings_screen.dart';
import '../../features/settings/settings_hub_screen.dart';
import '../../features/settings/wellness_screen.dart';
import '../../features/social/audio_room_screen.dart';
import '../../features/social/audio_rooms_screen.dart';
import '../../features/social/events_screen.dart';
import '../../features/social/hashtag_screen.dart';
import '../../features/social/marketplace_screen.dart';
import '../../features/social/music_picker_screen.dart';
import '../../features/creator/scheduled_screen.dart';
import '../../features/feed/comments_screen.dart';
import '../../features/profile/profile_tools_screen.dart';
import '../../features/shell/create_sheet.dart';
import '../../features/shell/main_shell.dart';
import '../../features/stories/story_create_screen.dart';
import '../../features/stories/story_viewer_screen.dart';
import '../../models/user_model.dart';
import '../theme/app_colors.dart';
import '../utils/rz_toast.dart';

final _shellKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rzRootNavKey,
    initialLocation: '/splash',
    debugLogDiagnostics: false,
    routes: [
      GoRoute(
          path: '/splash',
          builder: (c, s) => const SplashScreen(),
          routes: [
            GoRoute(
                path: 'onboarding',
                builder: (c, s) => const OnboardingScreen()),
          ]),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (c, s) => const SignupScreen()),

      // Main tab shell
      ShellRoute(
        navigatorKey: _shellKey,
        builder: (c, s, child) => MainShell(location: s.uri.path, child: child),
        routes: [
          GoRoute(path: '/home', builder: (c, s) => const HomeScreen()),
          GoRoute(
              path: '/explore',
              builder: (c, s) => const ExploreScreen(),
              routes: [
                GoRoute(
                    path: 'search',
                    builder: (c, s) => const SearchScreen()),
              ]),
          GoRoute(path: '/reels', builder: (c, s) => const ReelsScreen()),
          GoRoute(
              path: '/chats',
              builder: (c, s) => const ChatListScreen(),
              routes: [
                GoRoute(
                    path: 'requests',
                    builder: (c, s) => const MessageRequestsScreen()),
              ]),
          GoRoute(path: '/profile', builder: (c, s) => const ProfileScreen()),
        ],
      ),

      // Full-screen routes
      GoRoute(path: '/notifications', builder: (c, s) => const NotificationsScreen()),
      GoRoute(
          path: '/post/:id',
          builder: (c, s) =>
              PostDetailScreen(postId: s.pathParameters['id']!)),
      GoRoute(path: '/chat/:id', builder: (c, s) => ChatScreen(id: s.pathParameters['id']!)),
      GoRoute(
          path: '/call/:id',
          builder: (c, s) => CallScreen(
                peerId: s.pathParameters['id']!,
                video: s.uri.queryParameters['video'] == '1',
              )),
      GoRoute(path: '/story/:userId', builder: (c, s) => StoryViewerScreen(userId: s.pathParameters['userId']!)),
      // Sponsored story (ads) — full-screen, opened from the tray tile.
      GoRoute(
          path: '/sponsored-story',
          builder: (c, s) => SponsoredStoryScreen(
              adIndex: int.tryParse(s.uri.queryParameters['i'] ?? '') ?? 0)),
      GoRoute(path: '/story-create', builder: (c, s) => const StoryCreateScreen()),
      GoRoute(path: '/camera', builder: (c, s) => const CameraScreen()),
      GoRoute(path: '/reel-editor', builder: (c, s) => const ReelEditorScreen()),
      GoRoute(path: '/live', builder: (c, s) => const LiveDiscoverScreen()),
      GoRoute(path: '/live/:id', builder: (c, s) => LiveViewerScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/go-live', builder: (c, s) => const GoLiveScreen()),
      // Sports live + subscription
      GoRoute(path: '/sports', builder: (c, s) => const SportsScreen()),
      GoRoute(
          path: '/match/:id',
          builder: (c, s) =>
              MatchViewerScreen(matchId: s.pathParameters['id']!)),
      GoRoute(
          path: '/subscription', builder: (c, s) => const SubscriptionScreen()),
      GoRoute(path: '/user/:id', builder: (c, s) => UserProfileScreen(userId: s.pathParameters['id']!)),
      GoRoute(
          path: '/followers/:id',
          builder: (c, s) => FollowersScreen(
                userId: s.pathParameters['id']!,
                initialTab: (s.extra is int) ? s.extra as int : 0,
              )),
      GoRoute(path: '/edit-profile', builder: (c, s) => const EditProfileScreen()),
      // Comments as a FULL SCREEN page — immune to nav-bar/keyboard overlap.
      GoRoute(path: '/comments/:id', builder: (c, s) => CommentsScreen(postId: s.pathParameters['id']!)),
      // Profile ⋯ tools as a FULL SCREEN page.
      GoRoute(path: '/profile-tools', builder: (c, s) => const ProfileToolsScreen()),
      GoRoute(path: '/saved', builder: (c, s) => const SavedScreen()),
      GoRoute(path: '/archive', builder: (c, s) => const ArchiveScreen()),
      // Social ecosystem
      GoRoute(path: '/audio-rooms', builder: (c, s) => const AudioRoomsScreen()),
      GoRoute(path: '/audio-room/:id', builder: (c, s) => AudioRoomScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/marketplace', builder: (c, s) => const MarketplaceScreen()),
      GoRoute(path: '/events', builder: (c, s) => const EventsScreen()),
      GoRoute(
          path: '/events/fundraisers',
          builder: (c, s) => const EventsScreen(initialTab: 1)),
      GoRoute(path: '/music-picker', builder: (c, s) => const MusicPickerScreen()),
      GoRoute(path: '/hashtag/:tag', builder: (c, s) => HashtagScreen(tag: s.pathParameters['tag']!)),
      GoRoute(path: '/qr-code', builder: (c, s) => const QrScreen()),
      GoRoute(path: '/group-create', builder: (c, s) => const GroupCreateScreen()),
      GoRoute(path: '/group-info/:id', builder: (c, s) => GroupInfoScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/creator', builder: (c, s) => const CreatorDashboardScreen()),
      GoRoute(path: '/creator/scheduled', builder: (c, s) => const ScheduledScreen()),
      GoRoute(path: '/analytics', builder: (c, s) => const AnalyticsScreen()),
      GoRoute(path: '/monetization', builder: (c, s) => const MonetizationScreen()),
      GoRoute(path: '/promotions', builder: (c, s) => const PromotionsScreen()),
      GoRoute(path: '/settings', builder: (c, s) => const SettingsHubScreen()),
      GoRoute(path: '/net', builder: (c, s) => const NetHubScreen()),
      GoRoute(path: '/settings/privacy', builder: (c, s) => const PrivacySettingsScreen()),
      GoRoute(path: '/settings/security', builder: (c, s) => const SecuritySettingsScreen()),
      GoRoute(path: '/settings/notifications', builder: (c, s) => const NotificationSettingsScreen()),
      GoRoute(path: '/settings/account', builder: (c, s) => const AccountSettingsScreen()),
      GoRoute(path: '/settings/wellness', builder: (c, s) => const WellnessScreen()),
      GoRoute(
          path: '/settings/help',
          builder: (c, s) => const HelpSupportScreen()),
      GoRoute(
          path: '/settings/about', builder: (c, s) => const AboutScreen()),
    ],
  );
});

/// Create action — modal sheet (Post / Reel / Story / Live / Collab).
void openCreateSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (_) => const CreateSheet(),
  );
}

void snackbar(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFF3A1216) : RzColors.surfaceHigh,
      duration: const Duration(milliseconds: 1800),
    ),
  );
}

/// Shared enum for account switching.
const List<(String, AccountType)> kAccountTypeOptions = [
  ('Personal', AccountType.personal),
  ('Creator', AccountType.creator),
  ('Business', AccountType.business),
];
