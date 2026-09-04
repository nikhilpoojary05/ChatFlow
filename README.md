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

## Push notifications (Cloudflare Worker)

Sending an FCM notification needs a service-account credential, which cannot
ship inside the app. Firebase's answer is Cloud Functions, which require the
Blaze plan — so that one piece runs as a Cloudflare Worker on its free tier
instead. FCM itself is free on Spark.

Setup lives in [`worker/README.md`](worker/README.md). Once deployed, build with:

```bash
flutter build apk --release --split-per-abi --dart-define=PUSH_RELAY_URL=https://chatflow-push.your-subdomain.workers.dev
```

Without that flag the app skips the notification call and behaves exactly as
before, so a build missing it is degraded rather than broken.

---

## Media storage (Cloudinary)

Photos, video and voice notes are hosted on Cloudinary rather than Firebase
Storage, because enabling Storage on a recently created Firebase project
requires the Blaze plan.

Set it up once:

1. Create a free account at https://cloudinary.com and copy the **Cloud name**.
2. Settings → Upload → Upload presets → *Add upload preset*, with Signing Mode
   set to **Unsigned**.
3. On that preset set max file size 50 MB and restrict the allowed formats to
   `jpg, jpeg, png, gif, webp, mp4, mov, m4a, aac`. Because unsigned uploads
   carry no secret, these restrictions are what limit abuse.

Pass the values at build time:

```bash
flutter build apk --release --split-per-abi --dart-define=CLOUDINARY_CLOUD_NAME=your_cloud --dart-define=CLOUDINARY_UPLOAD_PRESET=your_preset
```

Without them the app runs normally and only media uploads fail, with a message
saying they are not configured.

**Delivery URLs are public.** They are long and effectively unguessable, but
unlike the Firebase Storage rules they are not access-controlled — anyone given
a media link can open it without being in the conversation. `storage.rules` is
kept in the repo in case you later migrate back to Firebase Storage.

---

## Deploying Backend Config

Security rules and composite indexes are **not** deployed by `flutter build`.
Ship them explicitly whenever they change:

```bash
firebase deploy --only firestore:rules,firestore:indexes,functions
```

Add `--dry-run` to validate rules without publishing them.

Firestore refuses any query that has no matching composite index, so
`firestore.indexes.json` must be deployed alongside the rules — otherwise
marking messages read and listening for incoming calls both fail at runtime.

---

## Firestore Schema

```
users/{userId}
  id: string
  displayName: string
  photoUrl: string
  isOnline: bool
  lastSeen: timestamp         heartbeat; presence older than 2 min reads as offline
  email: string
  username: string            (unique, lowercase)
  about: string
  fcmToken: string
  blockedUsers: [uid]

  security/{doc}              2FA secrets — owner-only

usernames/{username}          uniqueness index
  uid: string

public_keys/{userId}          X25519 public key for E2EE
  publicKey: string           (base64)
  updatedAt: timestamp

chats/{chatId}                (1-on-1: sorted join of two UIDs; group: uuid)
  participants: [uid, ...]
  lastMessage: string
  lastMessageTime: timestamp
  lastMessageSenderId: string
  typingUsers: { uid: bool }
  unreadCounts: { uid: int }   denormalised badge counts
  isGroup: bool
  groupName: string | null
  groupPhotoUrl: string | null

  messages/{messageId}
    id: string
    senderId: string
    receiverId: string        (group chats: the chatId)
    text: string | null       (ciphertext when isEncrypted)
    mediaUrl: string | null
    messageType: 'text' | 'image' | 'video' | 'audio'
    timestamp: timestamp
    status: 'sent' | 'delivered' | 'read'
    reactions: { emoji: [uid] }
    isEncrypted: bool
    nonce: string | null      (base64, AES-GCM IV)
    mac: string | null        (base64)
    deletedForEveryone: bool
    isForwarded: bool

calls/{callId}                WebRTC signalling
  callerId, calleeId, status, offer, answer
  {callerCandidates,calleeCandidates}/{doc}

Firebase Storage:
  chat_media/{chatId}/{timestamp}_{filename}    participants only
  avatars/{userId}.{ext}                        owner writes, all read
```

### End-to-end encryption

Text in 1-on-1 chats is encrypted with AES-GCM under a key derived by X25519
ECDH. The private key lives only in platform secure storage, so:

- **Signing in on a new device generates a fresh key pair** and republishes the
  public key. Messages sent to the old key can no longer be decrypted, and show
  as *"Unable to decrypt this message"*. There is no key backup or multi-device
  sync yet.
- The chat-list preview and push notification body are stored/sent server-side
  and therefore show `🔒 Message` rather than the text.
- Group messages and media are **not** encrypted.

---

## Troubleshooting

| Issue | Fix |
|---|---|
| google-services.json not found | Place it in android/app/ |
| MissingPluginException for FCM | flutter clean && flutter pub get |
| Images not uploading | Check Storage rules and permissions |
| Hive adapter not registered | Ensure HiveService.init() runs before runApp() |
| minSdk error | android/app/build.gradle minSdk must be >= 23 |
| "The query requires an index" | Deploy `firestore.indexes.json` (see above) |
| Calls never connect | Deploy `firestore.rules` — the `calls/` collection needs an explicit rule, or Firestore default-denies all signalling |
| Media upload fails | Set the Cloudinary --dart-define values (see above) |
| Notification body is gibberish | Redeploy `functions/` — encrypted messages must not be pushed verbatim |
