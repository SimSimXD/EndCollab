# OneSignal Setup Guide for Care Companion

## ✅ Already Done:
- ✅ OneSignal package added to `pubspec.yaml`
- ✅ OneSignalService created (`lib/services/onesignal_service.dart`)
- ✅ SOSService updated to use OneSignal
- ✅ Main.dart updated with initialization code

## Step 1: Create OneSignal Account

1. Go to [onesignal.com](https://onesignal.com)
2. Sign up for a free account
3. Create a new app
4. Select **Flutter** as your platform

## Step 2: Get Your OneSignal Credentials

After creating your app:
1. Go to **Settings** → **Keys & IDs**
2. Copy your **App ID** (looks like: `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`)
3. Copy your **REST API Key** (keep this secret! Starts with something like `Yj...`)

## Step 3: Install Dependencies

Run:
```bash
flutter pub get
```

This will install `onesignal_flutter` package (already added to `pubspec.yaml`).

## Step 4: Configure OneSignal in Your App

### Update `lib/main.dart`:

Open `lib/main.dart` and find this section (around line 56):

```dart
  // Initialize OneSignal (optional - uncomment and add your credentials)
  // try {
  //   await OneSignalService.initialize(
  //     appId: 'YOUR_ONESIGNAL_APP_ID', // Replace with your OneSignal App ID
  //     restApiKey: 'YOUR_ONESIGNAL_REST_API_KEY', // Replace with your REST API Key
  //   );
  //   print('✅ OneSignalService initialised successfully');
  // } catch (e) {
  //   print('❌ OneSignalService initialisation failed: $e');
  // }
```

**Uncomment and replace with your actual credentials:**

```dart
  // Initialize OneSignal
  try {
    await OneSignalService.initialize(
      appId: 'YOUR_ONESIGNAL_APP_ID', // Replace with your actual App ID
      restApiKey: 'YOUR_ONESIGNAL_REST_API_KEY', // Replace with your actual REST API Key
    );
    print('✅ OneSignalService initialised successfully');
  } catch (e) {
    print('❌ OneSignalService initialisation failed: $e');
  }
```

**Example:**
```dart
await OneSignalService.initialize(
  appId: 'a1b2c3d4-e5f6-7890-abcd-ef1234567890',
  restApiKey: 'YjA1MjM0NTY3ODkwYWJjZGVmZ2hpams=',
);
```

**Note:** The OneSignalService automatically:
- ✅ Requests notification permissions
- ✅ Gets Player ID
- ✅ Saves Player ID to Firestore
- ✅ Handles notification taps
- ✅ Handles foreground notifications

## Step 5: How It Works

The code is already set up! Here's what happens:

1. **OneSignal Initialization**: When app starts, OneSignal gets initialized
2. **Player ID Saved**: OneSignal Player ID is automatically saved to Firestore (`users/{userId}/onesignalPlayerId`)
3. **SOS Trigger**: When SOS is triggered, the app checks if OneSignal is available
4. **Notification Sent**: If OneSignal is initialized, it uses OneSignal; otherwise falls back to Cloud Functions

**No additional Android/iOS configuration needed!** OneSignal Flutter SDK handles it automatically.

1. **Run the app:**
   ```bash
   flutter run
   ```

2. **Check logs for:**
   ```
   ✅ OneSignalService initialised successfully
   ✅ [OneSignal] Player ID saved: xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ```

3. **Verify in Firestore:**
   - Go to Firestore Console
   - Check `users/{userId}` document
   - Look for `onesignalPlayerId` field
   - Should contain a UUID-like string

4. **Test SOS Notification:**
   - Trigger SOS from one device
   - Check if other connected devices receive notification
   - Check OneSignal Dashboard → **Delivery** → **Recent notifications**

5. **Check OneSignal Dashboard:**
   - Go to [OneSignal Dashboard](https://app.onesignal.com)
   - Navigate to **Audience** → **All Users**
   - You should see your test devices listed

## Troubleshooting

### Player ID not showing:
- Make sure OneSignal is initialized before getting player ID
- Wait a few seconds after initialization
- Check OneSignal dashboard → Audience → Users

### Notifications not received:
- Check notification permissions are granted
- Verify OneSignal App ID is correct
- Check OneSignal dashboard for delivery status

### Android build errors:
- Make sure `manifestPlaceholders` is set correctly
- Clean and rebuild: `flutter clean && flutter pub get`

