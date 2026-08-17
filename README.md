# ChatFlow — Real-Time Flutter Chat App

A production-grade real-time chat and media sharing app for Android built with Flutter, Firebase, and Riverpod.

---

## ✨ Features (All 4 Phases)

| Phase | Feature |
|---|---|
| **1** | User authentication with Google Sign-In |
| **1** | Chat list with online indicators & unread badges |
| **1** | Left/right message bubbles with read receipts |
| **1** | Date separators between messages |
| **2** | Real-time Firestore message streaming |
| **2** | Automatic online/offline presence tracking |
| **2** | Read receipt status updates (sent → delivered → read) |
| **3** | Image pick from gallery or camera |
| **3** | Local image compression before upload |
| **3** | Firebase Storage upload with progress bar |
| **3** | Image bubble with tap-to-expand full-screen viewer |
| **4** | FCM push notifications (background + terminated) |
| **4** | Foreground notification display |
| **4** | Hive offline cache — instant load on app start |

---

## 🏗️ Tech Stack

| Layer | Technology |
|---|---|
| Framework | Flutter 3.x |
| Backend | Firebase (Firestore, Auth, Storage, FCM) |
| State Mgmt | Riverpod 2.x (AsyncNotifier, StreamProvider) |
| Navigation | go_router 14.x |
| Local Cache | Hive Flutter |
| UI | flutter_animate, shimmer, google_fonts |
| Images | cached_network_image, photo_view |
| Media | image_picker, flutter_image_compress |
| Notifications | firebase_messaging, flutter_local_notifications |

---

## 🚀 Getting Started

### 1. Prerequisites

- Flutter SDK >= 3.10.0 installed and in PATH
- Android Studio or VS Code with Flutter extension
- A Firebase project (free Spark plan works)

### 2. Clone & Install

```bash
cd real_time_chat
flutter pub get
```

### 3. Configure Firebase

#### Option A — FlutterFire CLI (recommended)

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

This auto-generates lib/firebase_options.dart and downloads google-services.json.

#### Option B — Manual

1. Go to https://console.firebase.google.com
2. Create a project, Add Android app
   - Package name: com.example.real_time_chat (or update android/app/build.gradle)
3. Download google-services.json → place in android/app/
4. Open lib/firebase_options.dart and fill in the values from the JSON file

### 4. Enable Firebase Services

In the Firebase Console, enable:

- Authentication: Sign-in method → Google → Enable
- Firestore: Create database → deploy firestore.rules
- Storage: Get started → deploy storage.rules
- Cloud Messaging: Enabled by default

### 5. Run the App

```bash
flutter run
```

---

## Firestore Schema

```
users/{userId}
  id: string
  displayName: string
  photoUrl: string
  isOnline: bool
  lastSeen: timestamp
  fcmToken: string

chats/{chatId}               (chatId = sorted join of two UIDs)
  participants: [uid1, uid2]
  lastMessage: string
  lastMessageTime: timestamp
  lastMessageSenderId: string

  messages/{messageId}
    id: string
    senderId: string
    receiverId: string
    text: string | null
    mediaUrl: string | null
    messageType: 'text' | 'image' | 'audio'
    timestamp: timestamp
    status: 'sent' | 'delivered' | 'read'

Firebase Storage:
  chat_media/{chatId}/{timestamp}_{filename}
```

---

## Troubleshooting

| Issue | Fix |
|---|---|
| google-services.json not found | Place it in android/app/ |
| MissingPluginException for FCM | flutter clean && flutter pub get |
| Images not uploading | Check Storage rules and permissions |
| Hive adapter not registered | Ensure HiveService.init() runs before runApp() |
| minSdk error | android/app/build.gradle minSdk must be >= 23 |
