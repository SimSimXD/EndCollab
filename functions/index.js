const functions = require("firebase-functions");
const admin = require("firebase-admin");

admin.initializeApp();

// Legacy SOS notification trigger (not used by new queue-based system)
exports.sendSOSNotification = functions.firestore
  .document("SOSAlerts/{sosId}")
  .onCreate(async (snapshot, context) => {
    const sosData = snapshot.data();
    const senderId = sosData.userId;

    console.log("New SOS from (legacy trigger):", senderId);
    // Kept for backward compatibility if you still use the SOSAlerts collection.
    return null;
  });

// New: process pushNotificationsQueue created by the app (SOSService._sendPushNotificationViaCloudFunction)
exports.processPushNotificationsQueue = functions.firestore
  .document("pushNotificationsQueue/{docId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    const tokens = data.tokens || [];
    const title = data.title || "Notification";
    const body = data.body || "";
    const extraData = data.data || {};

    if (!tokens.length) {
      console.log("No tokens in pushNotificationsQueue doc", context.params.docId);
      await snapshot.ref.update({
        status: "no_tokens",
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return null;
    }

    const message = {
      tokens,
      notification: {
        title,
        body,
      },
      data: extraData,
      // Ensure instant delivery even when app is closed
      android: {
        priority: 'high', // High priority for instant delivery
        ttl: 0, // Time to live: 0 means immediate delivery (no delay)
        notification: {
          channelId: 'sos_alert_channel',
          sound: 'default',
          priority: 'high', // High priority notification
          defaultSound: true,
          defaultVibrateTimings: true,
          visibility: 'public', // Show even on lock screen
          importance: 'high', // High importance for instant delivery
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
            badge: 1,
            contentAvailable: true, // Wake app if needed
            alert: {
              title: title,
              body: body,
            },
            'mutable-content': 1, // Allow notification modification
          },
        },
        headers: {
          'apns-priority': '10', // High priority (10 = immediate, 5 = power-efficient)
        },
      },
      // Web push configuration
      webpush: {
        notification: {
          title: title,
          body: body,
          requireInteraction: true, // Keep notification visible until user interacts
        },
      },
    };

    try {
      console.log(`Sending notifications to ${tokens.length} tokens`);
      console.log(`Title: ${title}`);
      console.log(`Body: ${body}`);
      console.log(`Data:`, extraData);
      
      const response = await admin.messaging().sendEachForMulticast(message);
      console.log("Push notifications sent:", response.successCount, "success,", response.failureCount, "failed");
      
      if (response.failureCount > 0) {
        console.error("Failed tokens:", response.responses
          .map((resp, idx) => resp.success ? null : { token: tokens[idx], error: resp.error })
          .filter(Boolean));
      }

      await snapshot.ref.update({
        status: "sent",
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
        successCount: response.successCount,
        failureCount: response.failureCount,
      });
    } catch (error) {
      console.error("Error sending push notifications from queue:", error);
      await snapshot.ref.update({
        status: "error",
        errorMessage: error.message || String(error),
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }

    return null;
  });
