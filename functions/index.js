const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

exports.onNewMessage = onDocumentCreated(
  "chats/{chatId}/messages/{messageId}",
  async (event) => {
    const messageData = event.data.data();
    if (!messageData) return;

    const senderId = messageData.senderId;
    const text = messageData.text;

    // The chat document has a 'participants' array.
    // We need to find the participant who is NOT the sender.
    const chatId = event.params.chatId;
    const chatDoc = await admin.firestore().collection("chats").doc(chatId).get();
    
    if (!chatDoc.exists) {
      console.log("Chat doc does not exist.");
      return;
    }

    const participants = chatDoc.data().participants || [];
    const receiverId = participants.find((id) => id !== senderId);

    if (!receiverId) {
      console.log("No receiver found.");
      return;
    }

    // Get the receiver's FCM token
    const receiverDoc = await admin.firestore().collection("users").doc(receiverId).get();
    if (!receiverDoc.exists) {
      console.log("Receiver doc does not exist.");
      return;
    }

    const fcmToken = receiverDoc.data().fcmToken;
    if (!fcmToken) {
      console.log(`Receiver ${receiverId} does not have an FCM token.`);
      return;
    }

    // Get the sender's display name
    const senderDoc = await admin.firestore().collection("users").doc(senderId).get();
    const senderName = senderDoc.exists ? senderDoc.data().displayName : "Someone";

    // Send the notification
    const payload = {
      token: fcmToken,
      notification: {
        title: senderName,
        body: text,
      },
      data: {
        chatId: chatId,
        click_action: "FLUTTER_NOTIFICATION_CLICK",
      },
      android: {
        priority: "high",
        notification: {
          channelId: "chat_messages", // Must match AppConstants.notificationChannelId
          sound: "default",
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
            badge: 1,
          },
        },
      },
    };

    try {
      const response = await admin.messaging().send(payload);
      console.log("Successfully sent message:", response);
    } catch (error) {
      console.error("Error sending message:", error);
      
      // If token is unregistered, remove it from the database
      if (
        error.code === "messaging/invalid-registration-token" ||
        error.code === "messaging/registration-token-not-registered"
      ) {
        console.log(`Token for ${receiverId} is invalid. Removing.`);
        await admin.firestore().collection("users").doc(receiverId).update({
          fcmToken: admin.firestore.FieldValue.delete(),
        });
      }
    }
  }
);
