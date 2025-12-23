# Cloud Functions Setup Guide

## Prerequisites

1. **Node.js** (version 18 or higher recommended)
   - Check if installed: `node --version`
   - Download from: https://nodejs.org/

2. **Firebase CLI**
   - Install globally: `npm install -g firebase-tools`
   - Login: `firebase login`
   - Verify: `firebase --version`

3. **Firebase Project**
   - Your project ID: `carecompanion-6417b`
   - Already configured in `.firebaserc`

## Setup Steps

### 1. Install Function Dependencies

Navigate to the functions directory and install dependencies:

```bash
cd functions
npm install
```

This will install:
- `firebase-admin` (for Firebase Admin SDK)
- `firebase-functions` (for Cloud Functions)

### 2. Enable Billing (REQUIRED)

**⚠️ IMPORTANT:** Cloud Functions require billing to be enabled on your Firebase project.

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your project: `carecompanion-6417b`
3. Go to **Project Settings** → **Usage and billing**
4. Click **Upgrade** or **Modify plan**
5. Enable billing (Blaze plan is required for Cloud Functions)

**Note:** The free tier includes generous free usage, so you likely won't be charged unless you exceed limits.

### 3. Enable Required APIs

Make sure these APIs are enabled in Google Cloud Console:

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Select project: `carecompanion-6417b`
3. Go to **APIs & Services** → **Library**
4. Enable these APIs:
   - ✅ **Cloud Functions API**
   - ✅ **Cloud Firestore API** (should already be enabled)
   - ✅ **Firebase Cloud Messaging API** (FCM)

### 4. Deploy Cloud Functions

From the project root directory:

```bash
# Deploy all functions
firebase deploy --only functions

# Or deploy specific function
firebase deploy --only functions:processPushNotificationsQueue
```

### 5. Verify Deployment

After deployment, verify:

1. **Check Firebase Console:**
   - Go to Firebase Console → **Functions**
   - You should see `processPushNotificationsQueue` function listed
   - Status should be "Active"

2. **Check Function Logs:**
   ```bash
   firebase functions:log
   ```

3. **Test the Function:**
   - Trigger an SOS alert from your app
   - Check the `pushNotificationsQueue` collection in Firestore
   - Check function logs to see if notifications were sent

## Function Details

### `processPushNotificationsQueue`
- **Trigger:** Firestore document creation in `pushNotificationsQueue` collection
- **Purpose:** Sends push notifications to FCM tokens
- **When it runs:** Automatically triggered when your app adds a document to `pushNotificationsQueue`

## Troubleshooting

### Error: "Billing account not found"
- Enable billing in Firebase Console (see step 2)

### Error: "API not enabled"
- Enable Cloud Functions API in Google Cloud Console (see step 3)

### Error: "Permission denied"
- Make sure you're logged in: `firebase login`
- Verify project: `firebase use carecompanion-6417b`

### Function not triggering
- Check Firestore rules allow writes to `pushNotificationsQueue`
- Check function logs: `firebase functions:log`
- Verify the document is being created in Firestore

### Notifications not received
- Verify FCM tokens exist in `users/{userId}/fcmToken`
- Check function logs for errors
- Verify notification permissions are granted in the app

## Monitoring

### View Function Logs
```bash
firebase functions:log
```

### View in Firebase Console
1. Go to Firebase Console → **Functions**
2. Click on function name
3. View **Logs** tab

### Check Queue Status
Check Firestore collection `pushNotificationsQueue`:
- `status: "pending"` - Waiting to be processed
- `status: "sent"` - Successfully sent
- `status: "error"` - Error occurred (check `errorMessage` field)

## Cost Estimation

Cloud Functions pricing:
- **Free tier:** 2 million invocations/month
- **After free tier:** $0.40 per million invocations

For SOS notifications:
- Each SOS trigger = 1 function invocation
- Very low cost for typical usage

## Next Steps

After setup:
1. ✅ Test SOS trigger from app
2. ✅ Verify notifications are received
3. ✅ Monitor function logs for any issues
4. ✅ Set up alerts if needed (optional)

## Support

If you encounter issues:
1. Check Firebase Console → Functions → Logs
2. Check Firestore → `pushNotificationsQueue` collection
3. Verify FCM tokens exist for test users
4. Check app logs for errors

