const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

const db = () => admin.firestore();

/**
 * Builds the notification body for a message.
 *
 * Text in 1-on-1 chats is end-to-end encrypted, so `messageData.text` holds
 * base64 ciphertext that only the recipient's device can read. Pushing it
 * verbatim leaked unreadable gibberish into the notification tray (and shipped
 * ciphertext through Google's servers for no benefit), so encrypted messages
 * get a generic placeholder instead.
 */
function buildBody(messageData) {
  switch (messageData.messageType) {
    case "image":
      return "📷 Photo";
    case "video":
      return "🎥 Video";
    case "audio":
      return "🎤 Voice message";
    default:
      break;
  }
  if (messageData.deletedForEveryone) return "This message was deleted.";
  if (messageData.isEncrypted) return "🔒 New message";
  const text = (messageData.text || "").trim();
  if (!text) return "New message";
  // Keep the tray tidy — Android truncates around here anyway.
  return text.length > 200 ? `${text.slice(0, 197)}…` : text;
}

/** Removes FCM tokens that the service reports as permanently dead. */
async function pruneDeadTokens(responses, recipients) {
  const dead = [];
  responses.forEach((res, i) => {
    if (res.success) return;
    const code = res.error && res.error.code;
    if (
      code === "messaging/invalid-registration-token" ||
      code === "messaging/registration-token-not-registered" ||
      code === "messaging/invalid-argument"
    ) {
      dead.push(recipients[i].userId);
    } else {
      console.error(`Send failed for ${recipients[i].userId}:`, res.error);
    }
  });

  if (dead.length === 0) return;
  console.log(`Pruning stale FCM tokens for: ${dead.join(", ")}`);
  const batch = db().batch();
  for (const userId of dead) {
    batch.update(db().collection("users").doc(userId), {
      fcmToken: admin.firestore.FieldValue.delete(),
    });
  }
  await batch.commit();
}

exports.onNewMessage = onDocumentCreated(
  "chats/{chatId}/messages/{messageId}",
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;

    const messageData = snapshot.data();
    if (!messageData) return;

    const senderId = messageData.senderId;
    const chatId = event.params.chatId;

    const chatDoc = await db().collection("chats").doc(chatId).get();
    if (!chatDoc.exists) {
      console.log(`Chat ${chatId} does not exist.`);
      return;
    }

    const chat = chatDoc.data();
    const participants = chat.participants || [];

    // Every participant except the sender. The previous implementation used
    // `participants.find(...)`, which picked a single recipient — in a group
    // chat only one arbitrary member ever got notified.
    const receiverIds = participants.filter((id) => id !== senderId);
    if (receiverIds.length === 0) {
      console.log("No recipients for this message.");
      return;
    }

    const [senderDoc, ...receiverDocs] = await db().getAll(
      db().collection("users").doc(senderId),
      ...receiverIds.map((id) => db().collection("users").doc(id))
    );

    const senderName =
      (senderDoc.exists && senderDoc.data().displayName) || "Someone";

    const recipients = [];
    for (const doc of receiverDocs) {
      if (!doc.exists) continue;
      const data = doc.data();

      // Respect blocks — don't notify someone about a person they blocked.
      if ((data.blockedUsers || []).includes(senderId)) continue;

      const token = data.fcmToken;
      if (!token) continue;

      recipients.push({ userId: doc.id, token });
    }

    if (recipients.length === 0) {
      console.log("No recipients with a usable FCM token.");
      return;
    }

    const isGroup = chat.isGroup === true;
    const title = isGroup
      ? `${senderName} · ${chat.groupName || "Group"}`
      : senderName;

    const message = {
      tokens: recipients.map((r) => r.token),
      notification: { title, body: buildBody(messageData) },
      data: {
        chatId: String(chatId),
        senderId: String(senderId),
        click_action: "FLUTTER_NOTIFICATION_CLICK",
      },
      android: {
        priority: "high",
        collapseKey: chatId,
        notification: {
          channelId: "chat_messages", // Must match AppConstants.notificationChannelId
          sound: "default",
          tag: chatId, // Coalesce per-conversation instead of stacking endlessly.
        },
      },
      apns: {
        headers: { "apns-collapse-id": chatId },
        payload: { aps: { sound: "default", threadId: chatId } },
      },
    };

    try {
      const response = await admin.messaging().sendEachForMulticast(message);
      console.log(
        `Sent to ${response.successCount}/${recipients.length} device(s).`
      );
      if (response.failureCount > 0) {
        await pruneDeadTokens(response.responses, recipients);
      }
    } catch (error) {
      console.error("Error dispatching notifications:", error);
    }
  }
);
