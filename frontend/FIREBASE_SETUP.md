# Firebase Setup for HireLens Flutter App

## Step 1: Get Firebase Configuration

### For Android:
1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your HireLens project
3. Click on the Android app (or add one if needed)
4. Download `google-services.json`
5. Place it at: `frontend/android/app/google-services.json`

### For iOS (Optional):
1. Add an iOS app in Firebase Console
2. Download `GoogleService-Info.plist`
3. Add to Xcode project

## Step 2: Update build.gradle

The Firebase dependencies are already configured in:
- `frontend/android/app/build.gradle` - google-services plugin added
- `frontend/android/build.gradle` - Firebase dependencies added
- `frontend/pubspec.yaml` - Flutter Firebase packages added

## Step 3: Get Your Server API Key

For backend notifications to work:
1. Go to Firebase Console → Project Settings → Cloud Messaging
2. Copy **Server API Key**
3. Add to backend `config/firebase-credentials.json` (already done)

## Step 4: Run the App

```bash
flutter clean
flutter pub get
flutter build apk --debug
flutter install
```

## Notifications Flow

1. App starts → Firebase initializes
2. App gets FCM token automatically
3. User logs in → App registers token with backend
4. Backend stores token in database
5. When job created → Backend sends push notification
6. App receives notification in foreground/background
7. User sees notification badge

## Testing

Create a job from the employer account:
1. Go to backend logs
2. Watch for `[NOTIFICATION] ✓ Sent successfully to [candidate_name]`
3. Check candidate's device for push notification

## Troubleshooting

- **No notifications?** 
  - Check backend logs for Firebase errors
  - Ensure FCM token was registered: `POST /api/users/{user_id}/fcm-token`
  - Verify `google-services.json` is in correct location

- **App crashes on startup?**
  - Run `flutter clean` and rebuild
  - Check that all Firebase dependencies are installed

- **Token registration fails?**
  - Ensure backend is running and accessible
  - Check that user_id is correct UUID
