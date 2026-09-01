# ChatFlow push relay

Sends FCM notifications for new chat messages.

Firebase's own answer to this is Cloud Functions, which need the Blaze plan.
FCM itself is free on Spark — the only thing Blaze buys is somewhere trusted to
run the code, because sending a notification requires a service-account
credential that must never ship inside the app. This Worker is that trusted
place, on Cloudflare's free tier (100,000 requests/day).

## How it fits together

```
app sends message ──▶ Firestore
        │
        └──▶ POST /  (Firebase ID token, { chatId, messageId })
                 │
              Worker ── verifies the ID token
                     ── reads the message + chat + users from Firestore
                     ── checks the caller really sent that message
                     └─▶ FCM ──▶ recipients' devices
```

### Why it isn't an open spam relay

The caller sends **only two identifiers**. Every word of the notification is
read back from Firestore by the Worker using its own credential, so a caller
cannot pick the recipient, the title, or the body — the three things a spam
relay needs.

On top of that, each request must carry a valid Firebase ID token, and the
Worker rejects anything where the authenticated user is not both the message's
sender and a participant in the chat. Someone who extracts the URL from the APK
can, at most, re-send a notification for a message they genuinely sent.

## Setup

### 1. Get a service account key

Firebase Console → **Project settings** → **Service accounts** →
**Generate new private key**. A JSON file downloads.

Treat it like a password: it can read and write your entire Firestore. Never
commit it, and never put it in `wrangler.jsonc`.

### 2. Deploy

```bash
cd worker
npm install
npx wrangler login
npx wrangler deploy
```

### 3. Add the key as an encrypted secret

```bash
npx wrangler secret put FIREBASE_SERVICE_ACCOUNT
```

Paste the **entire contents** of the JSON file when prompted, then press Enter.
Cloudflare encrypts it; it is not readable from the dashboard afterwards.

### 4. Point the app at the Worker

`wrangler deploy` prints a URL like
`https://chatflow-push.<your-subdomain>.workers.dev`. Build with it:

```bash
flutter build apk --release --split-per-abi --dart-define=PUSH_RELAY_URL=https://chatflow-push.your-subdomain.workers.dev
```

Without `PUSH_RELAY_URL` the app runs exactly as before and simply skips the
notification call, so a build missing the flag is degraded rather than broken.

## Checking it works

```bash
npx wrangler tail
```

Then send a message from the app. A successful request logs nothing and returns
`{"sent":1}`; rejections log the reason.

Common responses:

| Response | Meaning |
|---|---|
| `401 Invalid token` | The ID token expired or the project id doesn't match |
| `403 Not your message` | The caller is not the sender, or not in the chat |
| `404 Not found` | The message or chat document doesn't exist yet |
| `{"sent":0,"reason":"no usable tokens"}` | Nobody has registered an FCM token — check `users/<uid>.fcmToken` |

## Limits and costs

Cloudflare's free tier allows 100,000 requests per day, which is one per
message sent. FCM itself is free and unlimited. Nothing here needs a card.

The Worker holds one access token and Google's signing keys in memory per
isolate, so a busy period costs roughly one token exchange, not one per message.

## Known gaps

- **One device per user.** `users/<uid>.fcmToken` is a single string, so signing
  in on a second device silently stops notifications on the first. Moving to a
  `tokens` subcollection is the fix.
- **Notifications are not end-to-end encrypted.** One-to-one text is, so the
  body is a `🔒 New message` placeholder rather than the message itself. Group
  messages and media captions are sent in the clear, as they are already stored.
