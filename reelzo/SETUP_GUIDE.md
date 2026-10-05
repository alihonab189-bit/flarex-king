# Reelzo — Complete Setup & Build Guide

This guide takes you from zero to a published Reelzo app. Total time: ~15 minutes.

---

## 1. Prerequisites

| Tool | Version | Check |
|---|---|---|
| Flutter SDK | 3.47+ stable | `flutter --version` |
| Java JDK | 17 or 21 (full JDK, not JRE!) | `javac -version` |
| Android SDK | platform 36 + build-tools 36 | `sdkmanager --list_installed` |
| Android device/emulator | API 24+ | `flutter devices` |

> ⚠️ The build machine needs a **full JDK** (with `javac`). A JRE-only install
> fails with `does not provide the required capabilities: [JAVA_COMPILER]`.
> If that happens: `apt install openjdk-21-jdk-headless` or install Temurin.

Install Flutter: https://docs.flutter.dev/get-started/install/linux

---

## 2. Run in Demo Mode (no configuration)

```bash
cd reelzo
flutter pub get
flutter run
```

That's it. FLAREX NET needs no keys and no cloud — it runs fully
**Demo Mode**: every feature is fully interactive against a seeded dataset
bundled in `assets/data/demo_dataset.json`. Media is generated gradient art —
the app works completely offline.

Demo account: **you.reelzo** (verified creator account with 128K followers).

Demo credentials (all accepted in demo mode):
- Email login: any email + any password (min 6 chars)
- Phone login: any number, OTP is always `123456`
- Google/Apple: one tap

---

## 3. Build the release APK

```bash
flutter build apk --release --target-platform android-arm64
```

Output: `build/app/outputs/flutter-apk/app-release.apk`

> 💡 This environment builds with unstripped native libraries (the NDK strip
> tool is stubbed). If your APK is >100 MB, either install the real NDK
> (`sdkmanager "ndk;28.2.13676358"`) or post-process:
> `strip --strip-unneeded lib/arm64-v8a/*.so` → re-zip → `zipalign` →
> `apksigner sign` (see `scripts/strip_apk.sh`).

For a universal APK (all ABIs):
```bash
flutter build apk --release
```

### Signing for Play Store
1. Create an upload keystore:
```bash
keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA \
        -keysize 2048 -validity 10000 -alias reelzo
```
2. Add to `android/key.properties`:
```properties
storePassword=***
keyPassword=***
keyAlias=reelzo
storeFile=/home/you/upload-keystore.jks
```
3. Reference it in `android/app/build.gradle.kts` (signingConfigs block) and rebuild.

---

## 4. FLAREX NET (production)

Nothing to configure. FLAREX KING ships its own complete network stack:

- **RzNodeDB** — embedded database engine (journal + snapshots).
- **RzChunkVault** — opaque 3GB device vault (chunked, deduped).
- **RzMesh / RzSync** — FLAREX DIRECT mesh transport + sync brain.
- **RzAgent** — the per-device smart AI agent (starts automatically).

There is NO Firebase, NO cloud account, NO API key. The network is
independent, device-to-device, and faster than internet routing.

## 4.1 Create the project
1. https://console.firebase.google.com → **Add project**
2. Add an **Android app** with package `com.reelzo.reelzo`
3. Enable:
   - **Authentication** → Email/Password, Phone, Google, Apple providers
   - **Cloud Firestore** (production rules)
   - **Storage**
   - **Cloud Messaging**

### 4.2 Wire the keys — two options

**Option A (recommended): dart-defines**
```bash
flutter build apk --release \
  --dart-define=RZ_API_KEY=AIza... \
  --dart-define=RZ_APP_ID=1:123456789:android:abc123 \
  --dart-define=RZ_SENDER_ID=123456789 \
  --dart-define=RZ_PROJECT_ID=reelzo-prod \
  --dart-define=RZ_STORAGE_BUCKET=reelzo-prod.appspot.com
```

**Option B: hardcode** them in `lib/firebase_options.dart` (replace the
String.fromEnvironment defaults).

Reelzo checks `RZ_API_KEY` at boot: present → Firebase mode; absent → Demo mode.

### 4.3 Firestore data model

```
users/{uid}                 # RzUser fields (see lib/models/user_model.dart)
users/{uid}/followers/{uid}
users/{uid}/following/{uid}
posts/{postId}              # Post fields, subcollection:
posts/{postId}/comments/{commentId}
reels/{reelId}
stories/{uid}/items/{itemId}
chats/{chatId}              # Conversation, subcollection:
chats/{chatId}/messages/{messageId}
lives/{liveId}              # LiveSession, comments as subcollection
notifications/{uid}/items/{notificationId}
```

### 4.4 Suggested security rules
```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid} {
      allow read: if true;
      allow write: if request.auth.uid == uid;
    }
    match /posts/{id} {
      allow read: if true;
      allow create: if request.auth != null;
      allow update, delete: if request.auth.uid == resource.data.userId;
    }
    match /chats/{chatId}/{document=**} {
      allow read, write: if request.auth.uid in resource.data.participantIds;
    }
  }
}
```

---

## 5. Project map (where to change what)

| Want to… | Edit |
|---|---|
| Change brand colors / gradient | `lib/core/theme/app_colors.dart` |
| Change typography & radii | `lib/core/theme/reelzo_theme.dart` |
| Add a screen | create in `lib/features/<name>/` + register in `lib/core/router/app_router.dart` |
| Swap demo data for real | implement the same repository contract in `lib/data/repositories/` |
| Tune the recommendation mix | `ContentRepository.recommendedFeed()` |
| Change feed ranking order | `ContentRepositoryImpl.followingFeed()` sort |
| Edit demo content | `assets/data/demo_dataset.json` (then `flutter pub get`) |
| Regenerate demo artwork | `python3 ../scripts/gen_demo_assets.py` |
| Regenerate the app icon | `python3 ../scripts/gen_app_icon.py` |
| Push notification tokens | `notification_repository.dart` (FCM stub ready) |

---

## 6. Feature checklist → screens

| Feature | Screen file |
|---|---|
| Splash + session restore | `features/auth/splash_screen.dart` |
| Onboarding (3 pages) | `features/auth/onboarding_screen.dart` |
| Login (email/phone/OAuth) | `features/auth/login_screen.dart` |
| Signup | `features/auth/signup_screen.dart` |
| Home feed + stories tray | `features/feed/home_screen.dart` |
| Post card (all interactions) | `features/feed/post_card.dart` |
| Comments sheet | `features/feed/comments_sheet.dart` |
| Create sheet + composer | `features/shell/create_sheet.dart` |
| Reels feed | `features/reels/reels_screen.dart` |
| Camera capture UI | `features/reels/camera_screen.dart` |
| Reel editor (trim/filters/…) | `features/reels/reel_editor_screen.dart` |
| Story viewer (stickers) | `features/stories/story_viewer_screen.dart` |
| Story composer | `features/stories/story_create_screen.dart` |
| Chat inbox / thread / calls / requests | `features/chat/*` |
| Live grid / room / go-live | `features/live/*` |
| Creator dashboard / analytics / money / ads | `features/creator/*` |
| Explore + search | `features/explore/*` |
| Notifications | `features/notifications/notifications_screen.dart` |
| Profile / user profile / edit / followers / saved / archive | `features/profile/*` |
| Settings hub / privacy / security / notifications / account | `features/settings/*` |

---

## 7. Troubleshooting

| Symptom | Fix |
|---|---|
| `JAVA_COMPILER` missing | Install full JDK (see §1), set `JAVA_HOME` |
| `[CXX1101] NDK … did not have a source.properties` | A half-installed NDK exists — `rm -rf $ANDROID_HOME/ndk` and let AGP reinstall, or install the full NDK |
| `configureCMakeRelWithDebInfo` fails | A plugin uses JNI. This project pins `path_provider_android: 2.2.10` in `dependency_overrides` — keep it, or install the NDK |
| Gradle daemon killed | Lower `org.gradle.jvmargs` in `android/gradle.properties` (low-RAM machines) |
| Fonts look wrong on first build | `flutter clean && flutter pub get` |
| Demo images missing | Ensure `assets/demo/**` folders exist and `flutter pub get` ran |

---

## 8. Publishing checklist

- [ ] Bump `version` in `pubspec.yaml`
- [ ] Replace debug signing with upload keystore (§3)
- [ ] Set `RZ_*` dart-defines in CI
- [ ] Add a privacy policy URL (required for social apps)
- [ ] Test on a real device with `flutter run --release`
