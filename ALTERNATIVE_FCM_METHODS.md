# Alternative Methods to Send FCM Push Notifications

## ⚠️ Important Security Note
**Never expose your Firebase Server Key in client-side code!** These alternatives are provided for reference, but each has security implications.

---

## Option 1: Direct FCM HTTP API (⚠️ Security Risk)

### How it works:
Call FCM REST API directly from your Flutter app using HTTP requests.

### Setup:
1. Get your Firebase Server Key:
   - Firebase Console → Project Settings → Cloud Messaging → Server Key

2. Store it securely (use environment variables or secure storage)

### Implementation:

```dart
import 'package:http/http.dart' as http;
import 'dart:convert';

Future<void> _sendFCMNotificationDirect({
  required List<String> tokens,
  required String title,
  required String body,
  required Map<String, String> data,
  required String serverKey, // ⚠️ Keep this secure!
}) async {
  try {
    final url = Uri.parse('https://fcm.googleapis.com/fcm/send');
    
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'key=$serverKey', // ⚠️ Server key
    };
    
    final body = jsonEncode({
      'registration_ids': tokens, // Multiple tokens
      'notification': {
        'title': title,
        'body': body,
        'sound': 'default',
      },
      'data': data,
      'priority': 'high',
      'android': {
        'priority': 'high',
        'notification': {
          'channelId': 'sos_alert_channel',
          'sound': 'default',
          'priority': 'high',
        },
      },
      'apns': {
        'headers': {
          'apns-priority': '10',
        },
        'payload': {
          'aps': {
            'sound': 'default',
            'badge': 1,
          },
        },
      },
    });
    
    final response = await http.post(url, headers: headers, body: body);
    
    if (response.statusCode == 200) {
      print('✅ FCM notification sent successfully');
      print('Response: ${response.body}');
    } else {
      print('❌ Error sending FCM: ${response.statusCode}');
      print('Response: ${response.body}');
    }
  } catch (e) {
    print('❌ Error: $e');
  }
}
```

### ⚠️ Security Warning:
- **Server key can be extracted** from compiled app
- Anyone with the key can send notifications to your users
- **Not recommended for production apps**

---

## Option 2: OneSignal (Free Tier Available)

### Pros:
- ✅ Free tier: 10,000 subscribers
- ✅ No server key needed
- ✅ Easy integration
- ✅ Good analytics

### Cons:
- Requires OneSignal account
- Additional dependency

### Setup:
1. Sign up at [onesignal.com](https://onesignal.com)
2. Create app and get App ID & REST API Key
3. Install package: `flutter pub add onesignal_flutter`

### Implementation:

```dart
import 'package:onesignal_flutter/onesignal_flutter.dart';

Future<void> initializeOneSignal() async {
  await OneSignal.shared.setAppId("YOUR_ONESIGNAL_APP_ID");
  
  // Request permission
  await OneSignal.shared.promptUserForPushNotificationPermission();
  
  // Get player ID (like FCM token)
  String? playerId = await OneSignal.shared.getDeviceState()?.userId;
  
  // Save to Firestore
  await _savePlayerIdToFirestore(playerId);
}

Future<void> sendSOSNotificationViaOneSignal({
  required List<String> playerIds, // OneSignal player IDs
  required String title,
  required String body,
  required Map<String, String> data,
}) async {
  // Use OneSignal REST API or Flutter SDK
  // See OneSignal documentation for implementation
}
```

---

## Option 3: Self-Hosted Backend Server

### Pros:
- ✅ Full control
- ✅ No Cloud Functions billing
- ✅ Can use free hosting (Heroku free tier, Railway, etc.)

### Cons:
- Requires server setup and maintenance
- Need to host somewhere

### Implementation (Node.js Example):

```javascript
// server.js
const express = require('express');
const admin = require('firebase-admin');
const app = express();

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount)
});

app.post('/send-sos-notification', async (req, res) => {
  const { tokens, title, body, data } = req.body;
  
  const message = {
    tokens: tokens,
    notification: { title, body },
    data: data,
    android: { priority: 'high' },
    apns: { headers: { 'apns-priority': '10' } },
  };
  
  try {
    const response = await admin.messaging().sendEachForMulticast(message);
    res.json({ success: true, response });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

app.listen(3000);
```

### Flutter Client:

```dart
Future<void> sendSOSViaBackend({
  required List<String> tokens,
  required String title,
  required String body,
  required Map<String, String> data,
}) async {
  final url = Uri.parse('https://your-server.com/send-sos-notification');
  
  final response = await http.post(
    url,
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'tokens': tokens,
      'title': title,
      'body': body,
      'data': data,
    }),
  );
  
  if (response.statusCode == 200) {
    print('✅ Notification sent via backend');
  }
}
```

---

## Option 4: Firebase Extensions (Free Alternative)

### Pros:
- ✅ Some extensions are free
- ✅ Easy setup
- ✅ Official Firebase support

### Cons:
- Limited options
- May not fit exact needs

### Available Extensions:
- Check Firebase Console → Extensions
- Look for notification-related extensions

---

## Option 5: Firestore-Only Notifications (No Push)

### How it works:
- Store notifications in Firestore
- App listens to Firestore changes
- Show local notifications when app is open

### Pros:
- ✅ Completely free
- ✅ No external services
- ✅ Works when app is open

### Cons:
- ❌ **Doesn't work when app is closed**
- ❌ Not instant (requires app to be running)

### Implementation:

```dart
// Already implemented in your code!
// _sendSOSNotificationToUser() stores notifications in Firestore
// App listens via StreamBuilder in NotificationsScreen

// This works for in-app notifications but NOT for push when app is closed
```

---

## Recommendation

### For Production:
1. **Best:** Use Cloud Functions (free tier is generous)
2. **Alternative:** Self-hosted backend server
3. **Third-party:** OneSignal (if you need more features)

### For Testing/Development:
- Use Firestore-only notifications (works when app is open)
- Or use Cloud Functions free tier

---

## Cost Comparison

| Method | Cost | Works When App Closed |
|--------|------|----------------------|
| Cloud Functions | Free tier: 2M/month | ✅ Yes |
| Direct FCM API | Free | ✅ Yes (⚠️ Security risk) |
| OneSignal | Free: 10K subscribers | ✅ Yes |
| Self-hosted | Free hosting available | ✅ Yes |
| Firestore-only | Free | ❌ No |

---

## Security Best Practices

1. **Never expose server keys** in client code
2. **Use environment variables** for sensitive data
3. **Implement rate limiting** on backend
4. **Validate requests** before sending notifications
5. **Use HTTPS** for all API calls

---

## Quick Decision Guide

- ✅ **Want free + secure?** → Cloud Functions (free tier)
- ✅ **Want free + don't care about security?** → Direct FCM API
- ✅ **Want free + third-party?** → OneSignal
- ✅ **Want control?** → Self-hosted backend
- ✅ **App always open?** → Firestore-only notifications

