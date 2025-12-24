# OneSignal Quick Start - Your App Setup

## ✅ Your OneSignal App ID
**App ID:** `c580cc95-afb9-49aa-a898-74e1120cf190`

## 🔑 Get Your REST API Key

1. In OneSignal Dashboard, go to **Settings** (gear icon in top right)
2. Click on **Keys & IDs** in the left sidebar
3. Find **REST API Key** section
4. Click **Show** or **Copy** to reveal your REST API Key
5. It will look something like: `YjA1MjM0NTY3ODkwYWJjZGVmZ2hpams=`

## 📝 Update Your Code

### Step 1: Update `lib/main.dart`

Open `lib/main.dart` and find this section (around line 56):

```dart
await OneSignalService.initialize(
  appId: 'c580cc95-afb9-49aa-a898-74e1120cf190', // ✅ Already set!
  restApiKey: 'YOUR_REST_API_KEY_HERE', // ⚠️ Replace this!
);
```

**Replace `YOUR_REST_API_KEY_HERE` with your actual REST API Key.**

### Step 2: Install Dependencies

Run in terminal:
```bash
flutter pub get
```

### Step 3: Test Your Setup

1. **Run your app:**
   ```bash
   flutter run
   ```

2. **Check logs for:**
   ```
   ✅ OneSignalService initialised successfully
   ✅ [OneSignal] Player ID saved: xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ```

3. **Verify in Firestore:**
   - Go to Firebase Console → Firestore
   - Check `users/{userId}` document
   - Look for `onesignalPlayerId` field
   - Should contain a UUID-like string

4. **Check OneSignal Dashboard:**
   - Go to **Audience** → **All Users**
   - You should see your device listed

## 🚨 Test SOS Notification

1. **Set up two devices:**
   - Device 1: User A (sender)
   - Device 2: User B (receiver, connected to User A)

2. **Trigger SOS from Device 1**

3. **Check Device 2:**
   - Should receive push notification
   - Even if app is closed!

4. **Check OneSignal Dashboard:**
   - Go to **Messages** → **Delivery**
   - You should see the notification was sent

## ✅ What's Already Done

- ✅ OneSignal package installed (`onesignal_flutter`)
- ✅ OneSignalService created
- ✅ SOSService updated to use OneSignal
- ✅ App ID configured: `c580cc95-afb9-49aa-a898-74e1120cf190`
- ✅ Automatic Player ID saving to Firestore
- ✅ Notification handling (tap, foreground, background)

## 🔧 Troubleshooting

### "REST API Key not found"
- Make sure you're looking in **Settings** → **Keys & IDs**
- Click "Show" to reveal the key
- Copy the entire key (it's long!)

### "OneSignalService initialisation failed"
- Check that App ID is correct: `c580cc95-afb9-49aa-a898-74e1120cf190`
- Verify REST API Key is correct
- Make sure you ran `flutter pub get`

### "Player ID not showing in Firestore"
- Wait a few seconds after app starts
- Check that user is logged in
- Check app logs for errors

### "Notifications not received"
- Verify notification permissions are granted
- Check OneSignal Dashboard → Messages → Delivery
- Make sure both devices have OneSignal initialized

## 📱 Next Steps

1. ✅ Get REST API Key from OneSignal Dashboard
2. ✅ Update `lib/main.dart` with REST API Key
3. ✅ Run `flutter pub get`
4. ✅ Test with two devices
5. ✅ Verify notifications work!

## 🎉 You're Almost Done!

Just need to:
1. Get your REST API Key
2. Paste it in `lib/main.dart`
3. Test!


