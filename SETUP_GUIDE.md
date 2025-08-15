# Quick Setup Guide

## Prerequisites
- Flutter SDK installed
- Firebase project created
- Google Cloud Console project

## Step 1: Firebase Configuration

1. **Create Firebase Project**
   - Go to [Firebase Console](https://console.firebase.google.com/)
   - Create a new project
   - Enable Authentication and Firestore Database

2. **Configure Google Sign-In**
   - In Firebase Console, go to Authentication > Sign-in method
   - Enable Google Sign-In
   - Add your app's SHA-1 fingerprint (for Android)

3. **Set up Firestore**
   - Go to Firestore Database
   - Create database in test mode
   - Set up security rules (see README.md for rules)

## Step 2: Update Firebase Configuration

1. **Install FlutterFire CLI**
   ```bash
   dart pub global activate flutterfire_cli
   ```

2. **Configure Firebase**
   ```bash
   flutterfire configure
   ```

3. **Update firebase_options.dart**
   - Replace placeholder values in `lib/firebase_options.dart` with your actual Firebase configuration
   - You can find these values in your Firebase project settings

## Step 3: Platform-Specific Setup

### Android
1. Download `google-services.json` from Firebase Console
2. Place it in `android/app/`
3. Add SHA-1 fingerprint to Firebase project settings

### iOS
1. Download `GoogleService-Info.plist` from Firebase Console
2. Add it to your iOS project in Xcode
3. Update bundle identifier in Firebase project settings

## Step 4: Run the App

```bash
flutter run
```

## Testing the App

1. **First Run**: You'll see the login screen
2. **Sign In**: Use Google Sign-In to authenticate
3. **Make Admin**: Use the menu option "Make Admin" to enable admin features
4. **Create Challenge**: Use the floating action button to create a challenge
5. **Join Challenge**: Browse challenges and join them
6. **Add Steps**: Use the "Add Steps" feature to simulate step counting

## Common Issues

- **Google Sign-In not working**: Check SHA-1 fingerprint and Firebase configuration
- **Firestore errors**: Ensure security rules are properly configured
- **Build errors**: Run `flutter clean` and `flutter pub get`

## Next Steps

- Configure real step counting integration
- Add push notifications
- Implement more admin features
- Add user profile management 