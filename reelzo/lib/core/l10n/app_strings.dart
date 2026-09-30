import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/settings_providers.dart';

/// Lightweight app-level localization. English is the source of truth;
/// Bengali (বাংলা) ships fully translated for the most visible surfaces —
/// navigation, hubs and common actions. Missing keys fall back to English.
class RzL10n {
  RzL10n._();

  static const _bn = <String, String>{
    // Shell nav
    'Home': 'হোম',
    'Explore': 'এক্সপ্লোর',
    'Reels': 'রিলস',
    // Common actions
    'Settings & privacy': 'সেটিংস ও প্রাইভেসি',
    'Account settings': 'অ্যাকাউন্ট সেটিংস',
    'Account management': 'অ্যাকাউন্ট ম্যানেজমেন্ট',
    'Privacy': 'প্রাইভেসি',
    'Security': 'সিকিউরিটি',
    'Notifications': 'নোটিফিকেশন',
    'App preferences': 'অ্যাপ প্রেফারেন্স',
    'Dark theme': 'ডার্ক থিম',
    'Language': 'ভাষা',
    'Accessibility': 'অ্যাক্সেসিবিলিটি',
    'Your data': 'আপনার ডেটা',
    'Download your information': 'আপনার তথ্য ডাউনলোড করুন',
    'About': 'অ্যাপ সম্পর্কে',
    'Log out': 'লগ আউট',
    'Deactivate account': 'অ্যাকাউন্ট নিষ্ক্রিয় করুন',
    'Delete account': 'অ্যাকাউন্ট ডিলিট করুন',
    'Saved': 'সেভ করা',
    'Archive': 'আর্কাইভ',
    'Followers': 'ফলোয়ার',
    'Following': 'ফলোইং',
    'Follow': 'ফলো করুন',
    'Message': 'মেসেজ',
    'Messages': 'মেসেজ',
    'Share': 'শেয়ার',
    'Comment': 'কমেন্ট',
    'Send': 'পাঠান',
    'Create': 'তৈরি করুন',
    'Search': 'খুঁজুন',
    'Live': 'লাইভ',
    'Audio rooms': 'অডিও রুম',
    'Marketplace': 'মার্কেটপ্লেস',
    'Events': 'ইভেন্ট',
    'Creator studio': 'ক্রিয়েটর স্টুডিও',
    'Your activity': 'আপনার অ্যাক্টিভিটি',
    'Edit profile': 'প্রোফাইল এডিট',
    'Add music': 'মিউজিক যোগ করুন',
    'Translate': 'অনুবাদ',
    'See translation': 'অনুবাদ দেখুন',
    'Posts': 'পোস্ট',
    'Post': 'পোস্ট',
    'Story': 'স্টোরি',
    'Go live': 'লাইভে যান',
    'Data usage & media quality': 'ডেটা ব্যবহার ও মিডিয়া কোয়ালিটি',
    'Account Center': 'অ্যাকাউন্ট সেন্টার',
    'Terms & Privacy Policy': 'শর্তাবলি ও প্রাইভেসি পলিসি',
    'Version': 'ভার্সন',
    'Login': 'লগইন',
    'Nothing saved yet': 'এখনও কিছু সেভ করা নেই',
    'Search chats': 'চ্যাট খুঁজুন',
    'New group': 'নতুন গ্রুপ',
    'Group info': 'গ্রুপ তথ্য',
    'Leave group': 'গ্রুপ ছেড়ে দিন',
    'Scheduled & drafts': 'শিডিউল ও ড্রাফট',
    'Welcome back': 'স্বাগতম',
  };

  static String t(WidgetRef ref, String key) {
    final lang = ref.watch(settingsProvider).language;
    if (lang == 'বাংলা') return _bn[key] ?? key;
    return key;
  }

  /// Static helper for non-widget contexts.
  static String tLang(String lang, String key) {
    if (lang == 'বাংলা') return _bn[key] ?? key;
    return key;
  }
}
