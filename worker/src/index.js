/**
 * ChatFlow push relay.
 *
 * Sends FCM notifications for new chat messages. This exists because Cloud
 * Functions require the Firebase Blaze plan, while FCM itself does not — so
 * the one piece that genuinely needs a trusted server (holding a service
 * account credential) runs here instead, on Cloudflare's free tier.
 *
 * ## Why this is not an open relay
 *
 * The caller supplies only a chat id and a message id. Everything shown in the
 * notification is read back from Firestore by this Worker using its own
 * credential. A caller therefore cannot choose the recipient, the title or the
 * body — the three things a spam relay would need.
 *
 * Every request must carry a valid Firebase ID token, and the Worker checks
 * that the authenticated user is the message's sender and a participant in the
 * chat. Anyone who extracts this URL from the app can, at most, re-trigger a
 * notification for a message they legitimately sent.
 */

const GOOGLE_JWK_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const TOKEN_URL = 'https://oauth2.googleapis.com/token';

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type',
  'Access-Control-Max-Age': '86400',
};

// Cached across requests handled by the same isolate. Both are safe to reuse:
// the signing keys rotate slowly and the access token carries its own expiry.
let cachedJwks = null;
let cachedJwksAt = 0;
let cachedAccessToken = null;
let cachedAccessTokenExp = 0;

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    if (request.method !== 'POST') {
      return json({ error: 'Use POST' }, 405);
    }

    try {
      const url = new URL(request.url);
      if (url.pathname.replace(/\/+$/, '') === '/call') {
        return await handleCallNotify(request, env);
      }
      return await handleNotify(request, env);
    } catch (err) {
      console.error('Unhandled error:', err && err.stack ? err.stack : err);
      return json({ error: 'Internal error' }, 500);
    }
  },
};

async function handleNotify(request, env) {
  const projectId = env.FIREBASE_PROJECT_ID;
  const serviceAccount = parseServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
  if (!projectId || !serviceAccount) {
    return json({ error: 'Worker is not configured' }, 500);
  }

  // ── Authenticate the caller ───────────────────────────────────────────────
  const authHeader = request.headers.get('Authorization') || '';
  const idToken = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null;
  if (!idToken) return json({ error: 'Missing bearer token' }, 401);

  let callerUid;
  try {
    callerUid = await verifyFirebaseIdToken(idToken, projectId);
  } catch (err) {
    console.log('Token rejected:', err.message);
    return json({ error: 'Invalid token' }, 401);
  }

  const body = await request.json().catch(() => null);
  const chatId = body && body.chatId;
  const messageId = body && body.messageId;
  if (!chatId || !messageId) {
    return json({ error: 'chatId and messageId are required' }, 400);
  }

  const accessToken = await getAccessToken(serviceAccount);

  // ── Read the message and its chat ─────────────────────────────────────────
  const [chat, message] = await batchGet(projectId, accessToken, [
    `chats/${chatId}`,
    `chats/${chatId}/messages/${messageId}`,
  ]);

  if (!chat || !message) return json({ error: 'Not found' }, 404);

  const participants = chat.participants || [];
  const senderId = message.senderId;

  // The caller may only announce their own message, in a chat they belong to.
  if (senderId !== callerUid || !participants.includes(callerUid)) {
    return json({ error: 'Not your message' }, 403);
  }

  const recipientIds = participants.filter((id) => id !== senderId);
  if (recipientIds.length === 0) return json({ sent: 0, reason: 'no recipients' });

  // ── Resolve who to notify ─────────────────────────────────────────────────
  const userDocs = await batchGet(
    projectId,
    accessToken,
    [senderId, ...recipientIds].map((id) => `users/${id}`)
  );

  const sender = userDocs[0];
  const senderName = (sender && sender.displayName) || 'Someone';

  const targets = [];
  userDocs.slice(1).forEach((user, index) => {
    if (!user) return;
    // Respect blocks: don't notify someone about a person they blocked.
    if ((user.blockedUsers || []).includes(senderId)) return;
    if (!user.fcmToken) return;
    targets.push({ userId: recipientIds[index], token: user.fcmToken });
  });

  if (targets.length === 0) return json({ sent: 0, reason: 'no usable tokens' });

  // ── Send ──────────────────────────────────────────────────────────────────
  const isGroup = chat.isGroup === true;
  const title = isGroup
    ? `${senderName} · ${chat.groupName || 'Group'}`
    : senderName;
  const notificationBody = previewFor(message);

  const results = await Promise.all(
    targets.map((target) =>
      sendFcm(projectId, accessToken, {
        token: target.token,
        title,
        body: notificationBody,
        chatId,
        senderId,
      }).then(
        (ok) => ({ target, ok, error: null }),
        (error) => ({ target, ok: false, error })
      )
    )
  );

  const dead = results
    .filter((r) => !r.ok && isDeadToken(r.error))
    .map((r) => r.target.userId);

  if (dead.length > 0) {
    await Promise.all(
      dead.map((userId) => clearFcmToken(projectId, accessToken, userId))
    ).catch((e) => console.error('Token cleanup failed:', e));
  }

  const sent = results.filter((r) => r.ok).length;
  return json({ sent, failed: results.length - sent, prunedTokens: dead.length });
}

/**
 * Wakes the callee's phone for an incoming call.
 *
 * Without this, a call could only be received while the app happened to be
 * running: the incoming-call listener is a Firestore subscription inside the
 * app process, so a closed or evicted app never learns it is being called.
 *
 * Sent at high priority with a short TTL — a call is worthless thirty seconds
 * late — and as a data message, so the app can raise a full-screen incoming
 * call rather than a passive notification.
 */
async function handleCallNotify(request, env) {
  const projectId = env.FIREBASE_PROJECT_ID;
  const serviceAccount = parseServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
  if (!projectId || !serviceAccount) {
    return json({ error: 'Worker is not configured' }, 500);
  }

  const authHeader = request.headers.get('Authorization') || '';
  const idToken = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null;
  if (!idToken) return json({ error: 'Missing bearer token' }, 401);

  let callerUid;
  try {
    callerUid = await verifyFirebaseIdToken(idToken, projectId);
  } catch (err) {
    return json({ error: 'Invalid token' }, 401);
  }

  const body = await request.json().catch(() => null);
  const callId = body && body.callId;
  if (!callId) return json({ error: 'callId is required' }, 400);

  const accessToken = await getAccessToken(serviceAccount);
  const [call] = await batchGet(projectId, accessToken, [`calls/${callId}`]);
  if (!call) return json({ error: 'Not found' }, 404);

  // Only the person placing the call may announce it.
  if (call.callerId !== callerUid) {
    return json({ error: 'Not your call' }, 403);
  }
  if (call.status !== 'ringing') {
    return json({ sent: 0, reason: 'call is no longer ringing' });
  }

  const [callee] = await batchGet(projectId, accessToken, [
    `users/${call.calleeId}`,
  ]);
  if (!callee || !callee.fcmToken) {
    return json({ sent: 0, reason: 'callee has no usable token' });
  }
  if ((callee.blockedUsers || []).includes(callerUid)) {
    return json({ sent: 0, reason: 'blocked' });
  }

  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token: callee.fcmToken,
          // Data-only: the app decides how to present it, which is what allows
          // a full-screen incoming call instead of a notification shade entry.
          data: {
            type: 'incoming_call',
            callId: String(callId),
            callerId: String(call.callerId),
            callerName: String(call.callerName || 'Someone'),
            hasVideo: call.hasVideo ? 'true' : 'false',
          },
          android: {
            priority: 'high',
            // Past this the call has already timed out, so delivering it later
            // would only ring for a call nobody is waiting on.
            ttl: '45s',
          },
          apns: {
            headers: { 'apns-priority': '10', 'apns-push-type': 'background' },
            payload: { aps: { 'content-available': 1 } },
          },
        },
      }),
    }
  );

  if (!response.ok) {
    const detail = await response.text();
    console.error('Call push failed:', response.status, detail);
    return json({ sent: 0, error: 'FCM rejected the call push' }, 502);
  }

  return json({ sent: 1 });
}

/**
 * The notification body.
 *
 * One-to-one text is end-to-end encrypted, so `message.text` holds base64
 * ciphertext that only the recipient's device can read. Pushing it verbatim
 * would put unreadable noise in the tray and hand the ciphertext to Google for
 * no benefit, so encrypted messages get a placeholder.
 */
function previewFor(message) {
  if (message.deletedForEveryone) return 'This message was deleted.';

  switch (message.messageType) {
    case 'image':
      return '📷 Photo';
    case 'video':
      return '🎥 Video';
    case 'audio':
      return '🎤 Voice message';
    default:
      break;
  }

  if (message.isEncrypted) return '🔒 New message';
  const text = (message.text || '').trim();
  if (!text) return 'New message';
  return text.length > 200 ? `${text.slice(0, 197)}…` : text;
}

// ── Firebase ID token verification ──────────────────────────────────────────

async function verifyFirebaseIdToken(idToken, projectId) {
  const [headerB64, payloadB64, signatureB64] = idToken.split('.');
  if (!headerB64 || !payloadB64 || !signatureB64) throw new Error('Malformed');

  const header = JSON.parse(decodeBase64Url(headerB64));
  const payload = JSON.parse(decodeBase64Url(payloadB64));

  if (header.alg !== 'RS256') throw new Error('Unexpected algorithm');
  if (payload.aud !== projectId) throw new Error('Wrong audience');
  if (payload.iss !== `https://securetoken.google.com/${projectId}`) {
    throw new Error('Wrong issuer');
  }

  const now = Math.floor(Date.now() / 1000);
  if (payload.exp <= now) throw new Error('Expired');
  if (payload.iat > now + 300) throw new Error('Issued in the future');
  if (!payload.sub) throw new Error('No subject');

  const jwks = await getJwks();
  const jwk = jwks.keys.find((k) => k.kid === header.kid);
  if (!jwk) throw new Error('Unknown signing key');

  const key = await crypto.subtle.importKey(
    'jwk',
    jwk,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['verify']
  );

  const valid = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    key,
    base64UrlToBytes(signatureB64),
    new TextEncoder().encode(`${headerB64}.${payloadB64}`)
  );
  if (!valid) throw new Error('Bad signature');

  return payload.sub;
}

async function getJwks() {
  // Google rotates these daily; an hour of caching is well inside that.
  if (cachedJwks && Date.now() - cachedJwksAt < 3600_000) return cachedJwks;

  const response = await fetch(GOOGLE_JWK_URL);
  if (!response.ok) throw new Error('Could not fetch signing keys');
  cachedJwks = await response.json();
  cachedJwksAt = Date.now();
  return cachedJwks;
}

// ── Google service-account access token ─────────────────────────────────────

function parseServiceAccount(raw) {
  if (!raw) return null;
  try {
    return typeof raw === 'string' ? JSON.parse(raw) : raw;
  } catch (e) {
    console.error('FIREBASE_SERVICE_ACCOUNT is not valid JSON');
    return null;
  }
}

async function getAccessToken(serviceAccount) {
  const now = Math.floor(Date.now() / 1000);
  // Refresh a minute early so a token cannot expire mid-request.
  if (cachedAccessToken && cachedAccessTokenExp > now + 60) {
    return cachedAccessToken;
  }

  const claims = {
    iss: serviceAccount.client_email,
    scope: [
      'https://www.googleapis.com/auth/firebase.messaging',
      'https://www.googleapis.com/auth/datastore',
    ].join(' '),
    aud: TOKEN_URL,
    iat: now,
    exp: now + 3600,
  };

  const header = { alg: 'RS256', typ: 'JWT' };
  const unsigned = `${encodeBase64Url(JSON.stringify(header))}.${encodeBase64Url(
    JSON.stringify(claims)
  )}`;

  const key = await importPrivateKey(serviceAccount.private_key);
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(unsigned)
  );
  const assertion = `${unsigned}.${bytesToBase64Url(new Uint8Array(signature))}`;

  const response = await fetch(TOKEN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });

  if (!response.ok) {
    throw new Error(`Token exchange failed: ${await response.text()}`);
  }

  const data = await response.json();
  cachedAccessToken = data.access_token;
  cachedAccessTokenExp = now + (data.expires_in || 3600);
  return cachedAccessToken;
}

async function importPrivateKey(pem) {
  const body = pem
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s/g, '');
  const bytes = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey(
    'pkcs8',
    bytes,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign']
  );
}

// ── Firestore REST ──────────────────────────────────────────────────────────

/** Fetches several documents at once, returning plain objects (null if absent). */
async function batchGet(projectId, accessToken, paths) {
  const base = `projects/${projectId}/databases/(default)/documents`;
  const response = await fetch(
    `https://firestore.googleapis.com/v1/${base}:batchGet`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ documents: paths.map((p) => `${base}/${p}`) }),
    }
  );

  if (!response.ok) {
    throw new Error(`Firestore read failed: ${await response.text()}`);
  }

  // Results come back in arbitrary order, so map them by name.
  const results = await response.json();
  const byName = new Map();
  for (const entry of results) {
    if (entry.found) {
      byName.set(entry.found.name, decodeFields(entry.found.fields || {}));
    }
  }
  return paths.map((p) => byName.get(`${base}/${p}`) || null);
}

async function clearFcmToken(projectId, accessToken, userId) {
  const base = `projects/${projectId}/databases/(default)/documents`;
  await fetch(
    `https://firestore.googleapis.com/v1/${base}/users/${userId}?updateMask.fieldPaths=fcmToken`,
    {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ fields: {} }),
    }
  );
}

/** Converts Firestore's typed REST representation into plain JavaScript. */
function decodeFields(fields) {
  const out = {};
  for (const [key, value] of Object.entries(fields)) {
    out[key] = decodeValue(value);
  }
  return out;
}

function decodeValue(value) {
  if (value.stringValue !== undefined) return value.stringValue;
  if (value.booleanValue !== undefined) return value.booleanValue;
  if (value.integerValue !== undefined) return Number(value.integerValue);
  if (value.doubleValue !== undefined) return value.doubleValue;
  if (value.timestampValue !== undefined) return value.timestampValue;
  if (value.nullValue !== undefined) return null;
  if (value.arrayValue !== undefined) {
    return (value.arrayValue.values || []).map(decodeValue);
  }
  if (value.mapValue !== undefined) {
    return decodeFields(value.mapValue.fields || {});
  }
  return null;
}

// ── FCM ─────────────────────────────────────────────────────────────────────

async function sendFcm(projectId, accessToken, { token, title, body, chatId, senderId }) {
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token,
          // Deliberately data-only, with no `notification` block.
          //
          // A notification payload is rendered by Android itself whenever the
          // app is not in the foreground. That sounds convenient, and it is
          // why messages appeared reliably - but a system-rendered
          // notification is not the app's, so it cannot carry the app's Reply,
          // Mark as read and Mute buttons. Those existed only in the
          // foreground, where the app builds the notification itself.
          //
          // Data-only means the app renders it in every state, so the actions
          // are always there. The cost is that delivery now depends on the
          // background isolate waking, which is why priority stays high.
          data: {
            chatId: String(chatId),
            senderId: String(senderId),
            title: String(title),
            body: String(body),
            click_action: 'FLUTTER_NOTIFICATION_CLICK',
          },
          android: {
            priority: 'high',
            collapse_key: chatId,
          },
          apns: {
            headers: { 'apns-collapse-id': chatId },
            payload: { aps: { sound: 'default', 'thread-id': chatId } },
          },
        },
      }),
    }
  );

  if (!response.ok) {
    const text = await response.text();
    const error = new Error(`FCM ${response.status}: ${text}`);
    error.status = response.status;
    error.detail = text;
    throw error;
  }
  return true;
}

/** Whether FCM is telling us this token will never work again. */
function isDeadToken(error) {
  if (!error) return false;
  if (error.status === 404) return true;
  const detail = error.detail || '';
  return (
    detail.includes('UNREGISTERED') ||
    detail.includes('INVALID_ARGUMENT') ||
    detail.includes('registration-token-not-registered')
  );
}

// ── Small helpers ───────────────────────────────────────────────────────────

function json(payload, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { 'Content-Type': 'application/json', ...CORS_HEADERS },
  });
}

function decodeBase64Url(value) {
  return new TextDecoder().decode(base64UrlToBytes(value));
}

function base64UrlToBytes(value) {
  const padded = value.replace(/-/g, '+').replace(/_/g, '/');
  const binary = atob(padded + '='.repeat((4 - (padded.length % 4)) % 4));
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

function encodeBase64Url(value) {
  return bytesToBase64Url(new TextEncoder().encode(value));
}

function bytesToBase64Url(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
